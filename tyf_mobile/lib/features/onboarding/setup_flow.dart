import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/navigation/page_route.dart';
import '../account/data/account.dart';
import '../accounts/data/account_balances.dart';
import '../notifications/notifications.dart';
import '../sms/sms_scan_screen.dart';
import '../sms/sms_tracking.dart';
import '../transactions/data/entry_repository.dart';
import 'data/setup_controller.dart';
import 'data/setup_prefs.dart';
import 'widgets/setup_accounts_step.dart';
import 'widgets/setup_all_set_step.dart';
import 'widgets/setup_budget_step.dart';
import 'widgets/setup_name_step.dart';
import 'widgets/setup_primitives.dart';
import 'widgets/setup_tracking_step.dart';

export 'widgets/setup_primitives.dart' show SetupButton, SetupStepShell;

/// First-run setup: name → accounts → budget → tracking → "All set".
/// Each step saves as soon as it's continued (or skipped) and records
/// where the user is, so a killed app reopens on the same step.
class SetupFlow extends ConsumerStatefulWidget {
  const SetupFlow({
    super.key,
    required this.initialStep,
    required this.onExit,
    required this.onFinished,
  });

  /// 0-3 for the steps, 4 for "All set".
  final int initialStep;

  /// Back from step 1: return to the intro.
  final VoidCallback onExit;

  /// "Go to my calendar".
  final Future<void> Function() onFinished;

  @override
  ConsumerState<SetupFlow> createState() => _SetupFlowState();
}

const _stepCount = 4;

final _inr = NumberFormat.decimalPattern('en_IN');

class _SetupFlowState extends ConsumerState<SetupFlow> {
  late int _step = widget.initialStep.clamp(0, _stepCount);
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

  // ── Build ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final page = switch (_step) {
      0 => _stepShell(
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
      1 => _stepShell(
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
      2 => _stepShell(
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
      3 => _stepShell(
        heading: 'Let TYF do the\ntracking',
        hint: 'Both are optional and can be changed later in Settings.',
        continueLabel: 'Finish',
        onSkip: () => _run(() async {
          setState(() => _reminderOn = false);
          await _saveTracking();
        }),
        onContinue: () async {
          // _run saves, then moves to "All set" (step 4). Push Scan SMS
          // only once that's done, so Back/Done returns to "All set".
          await _run(_saveTracking);
          if (context.mounted &&
              _step == _stepCount &&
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
      _ => SetupAllSetStep(reminderOn: _reminderOn, onDone: widget.onFinished),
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
