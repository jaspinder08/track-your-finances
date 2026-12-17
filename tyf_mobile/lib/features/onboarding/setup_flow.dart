import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/navigation/page_route.dart';
import '../account/data/account.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/palette.dart';
import '../../core/utils/errors.dart';
import '../accounts/data/account_balances.dart';
import '../couple/data/couple_controller.dart';
import '../couple/data/sync_service.dart';
import '../couple/data/workspace.dart';
import '../notifications/notifications.dart';
import '../sms/sms_scan_screen.dart';
import '../sms/sms_tracking.dart';
import '../transactions/data/entry_repository.dart';
import 'data/setup_controller.dart';
import 'data/setup_prefs.dart';
import 'widgets/setup_accounts_step.dart';
import 'widgets/setup_all_set_step.dart';
import 'widgets/setup_budget_step.dart';
import 'widgets/setup_choice_step.dart';
import 'widgets/setup_couple_steps.dart';
import 'widgets/setup_name_step.dart';
import 'widgets/setup_primitives.dart';
import 'widgets/setup_tracking_step.dart';

export 'widgets/setup_primitives.dart' show SetupButton, SetupStepShell;

/// First-run setup. After the name, you choose how you'll use TYF:
/// - Just me: accounts → budget → tracking → "All set" (no sign-in).
/// - With my partner, setting it up: the same, then an invite code.
/// - With my partner, joining: the code, then tracking (accounts and
///   budget come from the partner's space).
/// Each step saves as soon as it's continued (or skipped) and records
/// where the user is, so a killed app reopens on the same step.
class SetupFlow extends ConsumerStatefulWidget {
  const SetupFlow({
    super.key,
    required this.initialStep,
    required this.onExit,
    required this.onFinished,
  });

  /// Position in the current path; the last one is "All set".
  final int initialStep;

  /// Back from step 1: return to the intro.
  final VoidCallback onExit;

  /// "Go to my calendar".
  final Future<void> Function() onFinished;

  @override
  ConsumerState<SetupFlow> createState() => _SetupFlowState();
}

enum _Stage { name, mode, role, join, accounts, budget, tracking, invite, done }

const _personal = 'personal';
const _couple = 'couple';
const _start = 'start';
const _joinRole = 'join';

final _inr = NumberFormat.decimalPattern('en_IN');

class _SetupFlowState extends ConsumerState<SetupFlow> {
  late int _step = widget.initialStep;

  /// How TYF will be used ([_personal] or [_couple]) and, for a couple,
  /// whether this phone is setting it up or joining.
  String? _mode;
  String? _role;

  List<_Stage> get _path => [
    _Stage.name,
    _Stage.mode,
    if (_mode == _couple) _Stage.role,
    if (_mode == _couple && _role == _joinRole) ...[
      _Stage.join,
      _Stage.tracking,
    ] else ...[
      _Stage.accounts,
      _Stage.budget,
      _Stage.tracking,
      if (_mode == _couple) _Stage.invite,
    ],
    _Stage.done,
  ];

  int get _stepCount => _path.length - 1;
  _Stage get _stage => _path[_step.clamp(0, _stepCount)];

  // Joining / inviting
  final _code = TextEditingController();
  String? _coupleError;
  String? _inviteCode;
  bool _busy = false;
  bool _forward = true;

  // Step 1
  final _name = TextEditingController();

  // Step 2
  final _picked = <String>{};
  final _balances = {
    for (final c in setupAccountChoices) c.account: TextEditingController(),
  };

  // Step 3
  int _totalRupees = 25000;
  bool _repeatMonthly = true;
  late final _total = TextEditingController(text: _inr.format(_totalRupees));

  // Step 4
  bool _reminderOn = true;
  String? _reminderError;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _restore();
  }

  /// Refills the steps from what was saved before the app was closed.
  Future<void> _restore() async {
    final prefs = ref.read(sharedPreferencesProvider);
    _mode = prefs?.getString(SetupKeys.mode);
    _role = prefs?.getString(SetupKeys.role);
    _step = _step.clamp(0, _stepCount);
    _name.text = ref.read(localProfileNameProvider) ?? '';
    final saved = prefs?.getStringList(SetupKeys.accounts);
    _picked.addAll(saved ?? const ['Cash', 'Bank account']);
    final total = prefs?.getInt(SetupKeys.budgetTotal);
    if (total != null && total > 0) {
      _totalRupees = total ~/ 100;
      _total.text = _inr.format(_totalRupees);
    }
    final notif = ref.read(notificationPrefsProvider);
    if (prefs?.containsKey('notif_daily') ?? false) {
      _reminderOn = notif.dailyReminder;
    }
    final entries = await ref.read(entriesProvider.future);
    final balances = accountBalances(entries, DateTime.now());
    if (!mounted) return;
    setState(() {
      for (final c in setupAccountChoices) {
        final b = balances[c.account] ?? 0;
        final shown = c.account == 'Credit card' ? -b : b;
        if (shown > 0) _balances[c.account]!.text = _inr.format(shown ~/ 100);
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _total.dispose();
    for (final c in _balances.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _goTo(int step) async {
    FocusScope.of(context).unfocus();
    await ref.read(sharedPreferencesProvider)?.setInt(SetupKeys.step, step);
    if (!mounted) return;
    setState(() {
      _forward = step > _step;
      _step = step;
    });
    SemanticsService.announce(
      step < _stepCount ? 'Step ${step + 1} of $_stepCount' : 'All set',
      Directionality.of(context),
    );
  }

  void _back() {
    if (_step == 0) {
      widget.onExit();
    } else if (_step < _stepCount) {
      _goTo(_step - 1);
    }
  }

  /// Like [_run], but the action moves on by itself (or stays to show an
  /// error).
  Future<void> _runInPlace(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(Future<void> Function() save) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await save();
      if (mounted) await _goTo(_step + 1);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Saving ────────────────────────────────────────────────────────

  Future<void> _saveName() =>
      ref.read(setupControllerProvider.notifier).saveName(_name.text);

  /// Saves the picked accounts and makes each one's balance read its
  /// starting amount (through the app's balance-adjustment entries, so
  /// re-running the step never doubles anything).
  Future<void> _saveAccounts({bool useDefaults = false}) async {
    if (useDefaults) {
      _picked
        ..clear()
        ..addAll(const ['Cash', 'Bank account']);
      for (final c in _balances.values) {
        c.clear();
      }
    }
    await ref
        .read(setupControllerProvider.notifier)
        .saveAccounts(
          orderedAccounts: [for (final c in setupAccountChoices) c.account],
          picked: _picked,
          balancesRupees: {
            for (final c in setupAccountChoices)
              c.account: parseRupees(_balances[c.account]!.text),
          },
        );
  }

  /// Saves the overall monthly budget (without auto-generating category splits).
  Future<void> _saveBudget({bool skip = false}) => ref
      .read(setupControllerProvider.notifier)
      .saveBudget(
        totalRupees: skip ? 0 : _totalRupees,
        repeatMonthly: _repeatMonthly,
      );

  /// Turns the reminder on if it's still switched on (this is when the
  /// notification permission is asked for).
  Future<void> _saveTracking() async {
    final ctl = ref.read(notificationPrefsProvider.notifier);
    final on = ref.read(notificationPrefsProvider).dailyReminder;
    if (_reminderOn && !on) {
      final ok = await ctl.setDailyReminder(true);
      if (!ok && mounted) setState(() => _reminderOn = false);
    } else if (!_reminderOn && on) {
      await ctl.setDailyReminder(false);
    }
  }

  Future<void> _saveChoice(String key, String? value) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (value == null) {
      await prefs?.remove(key);
    } else {
      await prefs?.setString(key, value);
    }
  }

  /// Joins the partner's space, then fills this phone from it.
  Future<void> _join() async {
    final code = normalizeInviteCode(_code.text);
    if (code.length != 8) {
      setState(() => _coupleError = 'Enter the 8-character code.');
      return;
    }
    setState(() => _coupleError = null);
    try {
      final ws = await ref
          .read(coupleProvider.notifier)
          .join(code: code, name: _name.text.trim());
      if (ws == null) return; // sign-in cancelled
      // A new install has nothing to merge: take the partner's data.
      await ref.read(syncEngineProvider)?.startFresh();
      ref.read(syncProvider.notifier).refreshLocal();
      await ref
          .read(coupleProvider.notifier)
          .addOwnAccounts(_name.text.trim());
      if (mounted) await _goTo(_step + 1);
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              _coupleError = e is JoinException ? e.message : friendlyError(e),
        );
      }
    }
  }

  /// Creates the shared space, uploads this phone's setup, makes a code.
  Future<void> _createInvite() async {
    setState(() {
      _busy = true;
      _coupleError = null;
    });
    try {
      final wasCouple = ref.read(coupleProvider).isCouple;
      final invite = await ref
          .read(coupleProvider.notifier)
          .invite(name: _name.text.trim());
      if (invite == null) return;
      if (!wasCouple) await ref.read(syncEngineProvider)?.push(all: true);
      if (mounted) setState(() => _inviteCode = invite.code);
    } catch (e) {
      if (mounted) {
        setState(
          () => _coupleError = 'Couldn’t create the code. ${friendlyError(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Joining failed and they'd rather not wait: continue as Just me.
  Future<void> _useAlone() async {
    setState(() {
      _mode = _personal;
      _role = null;
      _coupleError = null;
    });
    await _saveChoice(SetupKeys.mode, _personal);
    await _saveChoice(SetupKeys.role, null);
    await _goTo(_path.indexOf(_Stage.accounts));
  }

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final page = switch (_stage) {
      _Stage.name => _stepShell(
        heading: 'What should we\ncall you?',
        hint: 'Just your first name is fine.',
        canContinue: _name.text.trim().isNotEmpty,
        onContinue: () => _run(_saveName),
        child: SetupNameStep(
          controller: _name,
          onSubmit: () {
            if (_name.text.trim().isNotEmpty) _run(_saveName);
          },
        ),
      ),
      _Stage.mode => _stepShell(
        heading: 'How will you\nuse TYF?',
        hint: 'You can change this later.',
        canContinue: _mode != null,
        onContinue: () => _run(() => _saveChoice(SetupKeys.mode, _mode)),
        child: SetupChoiceStep(
          selected: _mode,
          onSelected: (v) => setState(() => _mode = v),
          choices: const [
            SetupChoice(
              value: _personal,
              title: 'Just me',
              description: 'Private, on this phone. No account needed.',
              icon: AppIcons.personOutlineRounded,
              color: AppPalette.violet,
            ),
            SetupChoice(
              value: _couple,
              title: 'With my partner',
              description:
                  'One shared space on both your phones. Each of you signs '
                  'in with Google.',
              icon: AppIcons.usersRounded,
              color: AppPalette.green,
            ),
          ],
        ),
      ),
      _Stage.role => _stepShell(
        heading: 'Are you starting\nor joining?',
        hint: 'One of you sets it up; the other joins with a code.',
        canContinue: _role != null,
        onContinue: () => _run(() => _saveChoice(SetupKeys.role, _role)),
        child: SetupChoiceStep(
          selected: _role,
          onSelected: (v) => setState(() => _role = v),
          choices: const [
            SetupChoice(
              value: _start,
              title: 'I’m setting it up',
              description: 'You add the accounts, then invite your partner.',
              icon: AppIcons.homeOutlined,
              color: AppPalette.violet,
            ),
            SetupChoice(
              value: _joinRole,
              title: 'My partner invited me',
              description: 'Enter the 8-character code they sent you.',
              icon: AppIcons.keyOutlined,
              color: AppPalette.green,
            ),
          ],
        ),
      ),
      _Stage.join => _stepShell(
        heading: 'Enter your\npartner’s code',
        hint: 'Find it in the message they sent you.',
        continueLabel: 'Join',
        canContinue: normalizeInviteCode(_code.text).length == 8,
        onContinue: () => _runInPlace(_join),
        child: SetupJoinStep(
          controller: _code,
          error: _coupleError,
          onChanged: () => setState(() => _coupleError = null),
          onSubmit: () => _runInPlace(_join),
          onUseAlone: _useAlone,
        ),
      ),
      _Stage.invite => _stepShell(
        heading: 'Invite your\npartner',
        hint: 'Send them a code to join your shared space.',
        skipLabel: 'Later',
        onSkip: () => _run(() async {}),
        canContinue: _inviteCode != null,
        onContinue: () => _run(() async {}),
        child: SetupInviteStep(
          code: _inviteCode,
          error: _coupleError,
          busy: _busy,
          onCreate: _createInvite,
        ),
      ),
      _Stage.accounts => _stepShell(
        heading: 'Where do you keep\nyour money?',
        hint: 'Pick the ones you use. Add a starting balance if you like.',
        skipLabel: 'Set up later',
        onSkip: () => _run(() => _saveAccounts(useDefaults: true)),
        onContinue: () => _run(_saveAccounts),
        child: SetupAccountsStep(
          picked: _picked,
          balances: _balances,
          onToggle: (a) => setState(
            () => _picked.contains(a) ? _picked.remove(a) : _picked.add(a),
          ),
          onBalanceChanged: () => setState(() {}),
          onSubmit: () => _run(_saveAccounts),
        ),
      ),
      _Stage.budget => _stepShell(
        heading: 'Set a monthly\nbudget',
        hint: 'How much do you want to spend in a month?',
        canContinue: _totalRupees > 0,
        onSkip: () => _run(() => _saveBudget(skip: true)),
        onContinue: () => _run(_saveBudget),
        child: SetupBudgetStep(
          totalRupees: _totalRupees,
          repeatMonthly: _repeatMonthly,
          controller: _total,
          onTotal: (r) => setState(() => _totalRupees = r),
          onQuick: (r) => setState(() {
            _totalRupees = r;
            _total.text = _inr.format(r);
          }),
          onRepeatChanged: (v) => setState(() => _repeatMonthly = v),
          onSubmit: () {
            if (_totalRupees > 0) _run(_saveBudget);
          },
        ),
      ),
      _Stage.tracking => _stepShell(
        heading: 'Let TYF do the\ntracking',
        hint: 'Both are optional and can be changed later in Settings.',
        continueLabel: _path[_step + 1] == _Stage.done ? 'Finish' : 'Continue',
        onSkip: () => _run(() async {
          setState(() => _reminderOn = false);
          await _saveTracking();
        }),
        onContinue: () async {
          // _run saves, then moves to "All set" (step 4). Push Scan SMS
          // only once that's done, so Back/Done returns to "All set".
          await _run(_saveTracking);
          if (context.mounted &&
              _stage != _Stage.tracking &&
              ref.read(smsTrackingProvider) == SmsAccess.allowed) {
            await Navigator.of(
              context,
            ).push(appPageRoute<void>(const SmsScanScreen(onboarding: true)));
          }
        },
        child: SetupTrackingStep(
          reminderOn: _reminderOn,
          reminderError: _reminderError,
          onReminder: (v) async {
            setState(() {
              _reminderOn = v;
              _reminderError = null;
            });
            if (!v) return;
            final ok = await ref
                .read(notificationPrefsProvider.notifier)
                .setDailyReminder(true);
            if (!ok && mounted) {
              setState(() {
                _reminderOn = false;
                _reminderError =
                    'Notifications are off for TYF. Allow them in your '
                    'phone\'s settings.';
              });
            }
          },
        ),
      ),
      _Stage.done => SetupAllSetStep(
        reminderOn: _reminderOn,
        onDone: widget.onFinished,
      ),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnimatedSwitcher(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          final incoming = child.key == ValueKey(_step);
          final dx = (_forward == incoming) ? 0.06 : -0.06;
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                begin: Offset(dx, 0),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(key: ValueKey(_step), child: page),
      ),
    );
  }

  Widget _stepShell({
    required String heading,
    required String hint,
    required Widget child,
    required VoidCallback onContinue,
    VoidCallback? onSkip,
    String skipLabel = 'Skip',
    bool canContinue = true,
    String continueLabel = 'Continue',
  }) {
    return SetupStepShell(
      step: _step + 1,
      total: _stepCount,
      heading: heading,
      hint: hint,
      onBack: _back,
      onSkip: _busy ? null : onSkip,
      skipLabel: skipLabel,
      continueLabel: continueLabel,
      onContinue: canContinue && !_busy ? onContinue : null,
      busy: _busy,
      child: child,
    );
  }
}
