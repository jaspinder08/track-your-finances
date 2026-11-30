import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/theme_controller.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/utils/money.dart';
import '../account/data/account.dart';
import '../accounts/account_balances.dart';
import '../budgets/data/budget_repository.dart';
import '../categories/data/category_repository.dart';
import '../notifications/notifications.dart';
import '../sms/sms_scan_screen.dart';
import '../sms/sms_tracking.dart';
import '../transactions/data/entry_repository.dart';
import 'setup_prefs.dart';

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

/// Account choices in step 2, mapped to the app's fixed account names.
const _accountChoices = [
  (
    account: 'Cash',
    label: 'Cash',
    icon: PhosphorIconsFill.money,
    color: Color(0xFF1E9E74),
  ),
  (
    account: 'Bank account',
    label: 'Bank account',
    icon: PhosphorIconsFill.bank,
    color: Color(0xFF2496C4),
  ),
  (
    account: 'Wallet',
    label: 'UPI wallet',
    icon: PhosphorIconsFill.wallet,
    color: Color(0xFF7C5CE6),
  ),
  (
    account: 'Credit card',
    label: 'Credit card',
    icon: PhosphorIconsFill.creditCard,
    color: Color(0xFFE0457B),
  ),
];

/// The suggested budget split, as shares of the monthly total.
const _defaultSplit = {
  'Food': 0.32,
  'Bills': 0.28,
  'Travel': 0.20,
  'Shopping': 0.20,
};

const _quickBudgets = [15000, 25000, 40000]; // rupees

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
    for (final c in _accountChoices) c.account: TextEditingController(),
  };

  // Step 3
  int _totalRupees = 25000;
  late final _total = TextEditingController(text: _inr.format(_totalRupees));
  Map<String, double> _split = Map.of(_defaultSplit);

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
    _name.text = ref.read(accountProvider).name ?? '';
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
      for (final c in _accountChoices) {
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
      ref.read(accountProvider.notifier).rename(_name.text);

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
    await ref.read(sharedPreferencesProvider)?.setStringList(
      SetupKeys.accounts,
      [
        for (final c in _accountChoices)
          if (_picked.contains(c.account)) c.account,
      ],
    );
    final now = DateTime.now();
    final notifier = ref.read(entriesProvider.notifier);
    final balances = accountBalances(
      await ref.read(entriesProvider.future),
      now,
    );
    for (final c in _accountChoices) {
      final typed = _parseRupees(_balances[c.account]!.text) * 100;
      var target = _picked.contains(c.account) ? typed : 0;
      // A card balance is money owed.
      if (c.account == 'Credit card') target = -target;
      final draft = adjustmentFor(
        c.account,
        balances[c.account] ?? 0,
        target,
        now,
      );
      if (draft != null) await notifier.add(draft);
    }
  }

  /// Saves one budget per category in the split (or clears them).
  Future<void> _saveBudget({bool skip = false}) async {
    await ref.read(categoriesProvider.future); // creates the defaults
    final budgets = ref.read(budgetsProvider.notifier);
    final existing = await ref.read(budgetsProvider.future);
    final total = skip ? 0 : _totalRupees;
    for (final name in _defaultSplit.keys) {
      final share = _split[name];
      if (total > 0 && share != null) {
        await budgets.save(
          CategoryBudget(
            category: name,
            limitPaise: (total * share).round() * 100,
          ),
        );
      } else if (existing.any((b) => b.category == name)) {
        await budgets.remove(name);
      }
    }
    await ref
        .read(sharedPreferencesProvider)
        ?.setInt(
          SetupKeys.budgetTotal,
          total > 0 && _split.isNotEmpty ? total * 100 : 0,
        );
  }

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
        child: _NameStep(
          controller: _name,
          onSubmit: () {
            if (_name.text.trim().isNotEmpty) _run(_saveName);
          },
        ),
      ),
      1 => _stepShell(
        heading: 'Where do you keep\nyour money?',
        hint: 'Pick the ones you use. Add a starting balance if you like.',
        onSkip: () => _run(() => _saveAccounts(useDefaults: true)),
        onContinue: () => _run(_saveAccounts),
        child: _AccountsStep(
          picked: _picked,
          balances: _balances,
          onToggle: (a) => setState(
            () => _picked.contains(a) ? _picked.remove(a) : _picked.add(a),
          ),
          onBalanceChanged: () => setState(() {}),
        ),
      ),
      2 => _stepShell(
        heading: 'Set a monthly\nbudget',
        hint: 'How much do you want to spend in a month?',
        canContinue: _totalRupees > 0,
        onSkip: () => _run(() => _saveBudget(skip: true)),
        onContinue: () => _run(_saveBudget),
        child: _BudgetStep(
          totalRupees: _totalRupees,
          controller: _total,
          split: _split,
          onTotal: (r) => setState(() => _totalRupees = r),
          onQuick: (r) => setState(() {
            _totalRupees = r;
            _total.text = _inr.format(r);
          }),
          onSplit: (s) => setState(() => _split = s),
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
        onContinue: () => _run(_saveTracking),
        child: _TrackingStep(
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
      _ => _AllSet(reminderOn: _reminderOn, onDone: widget.onFinished),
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
      continueLabel: continueLabel,
      onContinue: canContinue && !_busy ? onContinue : null,
      busy: _busy,
      child: child,
    );
  }
}

int _parseRupees(String s) =>
    int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Heading for setup screens: Manrope 800, 28px.
TextStyle _headingStyle(BuildContext context) => TextStyle(
  fontFamily: 'Manrope',
  fontWeight: FontWeight.w800,
  fontSize: 28,
  height: 1.18,
  letterSpacing: -0.6,
  color: Theme.of(context).colorScheme.onSurface,
);

// ═════════════════════════════════════════════════════════════════════
// Shared step shell
// ═════════════════════════════════════════════════════════════════════

/// Back arrow, "Step X of 4", optional Skip, a 4-part progress bar, the
/// heading and hint, the step's content, and a Continue button pinned
/// above the keyboard.
class SetupStepShell extends StatelessWidget {
  const SetupStepShell({
    super.key,
    required this.step,
    required this.total,
    required this.heading,
    required this.hint,
    required this.onBack,
    required this.onContinue,
    required this.child,
    this.onSkip,
    this.continueLabel = 'Continue',
    this.busy = false,
  });

  final int step;
  final int total;
  final String heading;
  final String hint;
  final VoidCallback onBack;
  final VoidCallback? onSkip;
  final VoidCallback? onContinue;
  final String continueLabel;
  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: onBack,
                      tooltip: 'Back',
                      icon: const Icon(PhosphorIconsRegular.caretLeft),
                    ),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'Step $step of $total',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: onSkip == null && step == 1
                          ? null
                          : TextButton(
                              onPressed: onSkip,
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                foregroundColor: scheme.onSurfaceVariant,
                              ),
                              child: const Text('Skip'),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < total; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: AnimatedContainer(
                          duration: reduce
                              ? Duration.zero
                              : const Duration(milliseconds: 260),
                          height: 5,
                          decoration: BoxDecoration(
                            color: i < step
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(heading, style: _headingStyle(context)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      hint,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    child,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SetupButton(
                label: continueLabel,
                onPressed: onContinue,
                busy: busy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width 54px primary button.
class SetupButton extends StatelessWidget {
  const SetupButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: busy ? () {} : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        child: busy
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: scheme.onPrimary,
                  semanticsLabel: 'Saving',
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// A selectable panel: card fill, hairline border, 2px accent when on.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.selected = false, this.onTap});
  final Widget child;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(14);
    return Material(
      color: scheme.cardFill(),
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? scheme.primary : scheme.cardBorder,
              width: selected ? 1.5 : 0.75,
            ),
          ),
          // Keeps content still when the border thickens.
          padding: EdgeInsets.all(selected ? 15.25 : 16),
          child: child,
        ),
      ),
    );
  }
}

class _IconSquare extends StatelessWidget {
  const _IconSquare(this.icon, this.color, {this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(icon, color: Colors.white, size: size * 0.5),
  );
}

/// Formats digits with Indian grouping as you type: 125000 -> 1,25,000.
class _IndianDigits extends TextInputFormatter {
  const _IndianDigits({this.max = 99999999});
  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final n = int.parse(digits.length > 9 ? digits.substring(0, 9) : digits);
    if (n > max) return oldValue;
    final text = _inr.format(n);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════
// Step 1 · Name
// ═════════════════════════════════════════════════════════════════════

class _NameStep extends StatelessWidget {
  const _NameStep({required this.controller, required this.onSubmit});
  final TextEditingController controller;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FieldLabel('Your first name'),
        TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.givenName],
          maxLength: 30,
          onSubmitted: (_) => onSubmit(),
          style: theme.textTheme.titleMedium,
          decoration: _fieldDecoration(context).copyWith(
            counterText: '',
            helperText: 'Shown on your home screen and in monthly reports.',
            helperStyle: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            semanticCounterText: '',
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

InputDecoration _fieldDecoration(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.hero),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    filled: true,
    fillColor: scheme.cardFill(),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    enabledBorder: border(scheme.cardBorder, 0.75),
    border: border(scheme.cardBorder, 0.75),
    focusedBorder: border(scheme.primary, 1.2),
  );
}

// ═════════════════════════════════════════════════════════════════════
// Step 2 · Accounts
// ═════════════════════════════════════════════════════════════════════

class _AccountsStep extends StatelessWidget {
  const _AccountsStep({
    required this.picked,
    required this.balances,
    required this.onToggle,
    required this.onBalanceChanged,
  });

  final Set<String> picked;
  final Map<String, TextEditingController> balances;
  final ValueChanged<String> onToggle;
  final VoidCallback onBalanceChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final c in _accountChoices) ...[
          _AccountCard(
            label: c.label,
            icon: c.icon,
            color: c.color,
            isCard: c.account == 'Credit card',
            selected: picked.contains(c.account),
            balance: balances[c.account]!,
            onTap: () => onToggle(c.account),
            onBalanceChanged: onBalanceChanged,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.isCard,
    required this.selected,
    required this.balance,
    required this.onTap,
    required this.onBalanceChanged,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool isCard;
  final bool selected;
  final TextEditingController balance;
  final VoidCallback onTap;
  final VoidCallback onBalanceChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    final amount = _parseRupees(balance.text);
    final what = isCard ? 'Amount owed' : 'Starting balance';
    final subtitle = !selected
        ? 'Tap to add'
        : '$what ${Money.format(amount * 100)}';

    return _Panel(
      selected: selected,
      onTap: onTap,
      child: Column(
        children: [
          Semantics(
            button: true,
            checked: selected,
            label: '$label, $subtitle',
            excludeSemantics: true,
            onTap: onTap,
            child: Row(
              children: [
                _IconSquare(icon, color),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => onTap(),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    side: BorderSide(color: scheme.outline, width: 1.5),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !selected
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: balance,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [_IndianDigits()],
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => onBalanceChanged(),
                      decoration: _fieldDecoration(context).copyWith(
                        labelText: '$what (optional)',
                        prefixText: '₹ ',
                        isDense: true,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════
// Step 3 · Budget
// ═════════════════════════════════════════════════════════════════════

class _BudgetStep extends ConsumerWidget {
  const _BudgetStep({
    required this.totalRupees,
    required this.controller,
    required this.split,
    required this.onTotal,
    required this.onQuick,
    required this.onSplit,
  });

  final int totalRupees;
  final TextEditingController controller;
  final Map<String, double> split;
  final ValueChanged<int> onTotal;
  final ValueChanged<int> onQuick;
  final ValueChanged<Map<String, double>> onSplit;

  Future<void> _edit(BuildContext context, String name) async {
    final current = (totalRupees * split[name]!).round();
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _SplitEditor(name: name, rupees: current),
    );
    if (result == null) return;
    final next = Map.of(split);
    if (result <= 0 || totalRupees == 0) {
      next.remove(name);
    } else {
      next[name] = result / totalRupees;
    }
    onSplit(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cats = ref.watch(categorySetProvider).expense;
    final monthStart = ref.watch(monthStartDayProvider);
    final entries = split.entries.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Monthly budget in rupees',
          textField: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('₹', style: _amountStyle(context)),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [_IndianDigits(max: 9999999)],
                  style: _amountStyle(context),
                  cursorColor: scheme.primary,
                  onChanged: (s) => onTotal(_parseRupees(s)),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: '0',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final r in _quickBudgets)
              _QuickChip(
                label: '₹${r ~/ 1000}k',
                semantic: Money.format(r * 100),
                selected: totalRupees == r,
                onTap: () => onQuick(r),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: _FieldLabel('Suggested split')),
            if (split.length < _defaultSplit.length)
              TextButton(
                onPressed: () => onSplit(Map.of(_defaultSplit)),
                child: const Text('Reset'),
              ),
          ],
        ),
        _Panel(
          child: entries.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No categories left. Tap Reset to split the budget again.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          color: scheme.outlineVariant.withValues(alpha: 0.4),
                        ),
                      _SplitRow(
                        name: entries[i].key,
                        glyph: cats
                            .where((c) => c.name == entries[i].key)
                            .firstOrNull
                            ?.emoji,
                        rupees: (totalRupees * entries[i].value).round(),
                        onTap: () => _edit(context, entries[i].key),
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'My month starts on',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: monthStart,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  menuMaxHeight: 320,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  icon: const Icon(PhosphorIconsRegular.caretDown, size: 16),
                  items: [
                    for (var d = 1; d <= 28; d++)
                      DropdownMenuItem(value: d, child: Text(ordinal(d))),
                  ],
                  onChanged: (d) {
                    if (d != null) {
                      ref.read(monthStartDayProvider.notifier).set(d);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

TextStyle _amountStyle(BuildContext context) => TextStyle(
  fontFamily: 'Manrope',
  fontWeight: FontWeight.w800,
  fontSize: 44,
  height: 1.1,
  letterSpacing: -1,
  color: Theme.of(context).colorScheme.onSurface,
  fontFeatures: const [FontFeature.tabularFigures()],
);

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.semantic,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String semantic;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppRadius.hero);
    return Semantics(
      button: true,
      selected: selected,
      label: semantic,
      excludeSemantics: true,
      child: Material(
        color: selected ? scheme.primary : scheme.cardFill(),
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: selected ? scheme.primary : scheme.cardBorder,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: selected ? scheme.onPrimary : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplitRow extends StatelessWidget {
  const _SplitRow({
    required this.name,
    required this.glyph,
    required this.rupees,
    required this.onTap,
  });

  final String name;
  final String? glyph;
  final int rupees;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final amount = Money.format(rupees * 100);
    return Semantics(
      button: true,
      label: '$name, $amount. Edit or remove',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              CategoryTile(name: name, glyph: glyph, size: 36),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                amount,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                PhosphorIconsRegular.caretRight,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet: change one category's amount, or remove it.
/// Pops the new amount in rupees, or 0 to remove.
class _SplitEditor extends StatefulWidget {
  const _SplitEditor({required this.name, required this.rupees});
  final String name;
  final int rupees;

  @override
  State<_SplitEditor> createState() => _SplitEditorState();
}

class _SplitEditorState extends State<_SplitEditor> {
  late final _c = TextEditingController(text: _inr.format(widget.rupees));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.name} budget',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [_IndianDigits(max: 9999999)],
            decoration: _fieldDecoration(
              context,
            ).copyWith(labelText: 'Amount per month', prefixText: '₹ '),
            onSubmitted: (s) => Navigator.pop(context, _parseRupees(s)),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, 0),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FinanceColors.expenseOf(context),
                    ),
                    child: const Text('Remove'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, _parseRupees(_c.text)),
                    child: const Text('Save'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════
// Step 4 · Tracking
// ═════════════════════════════════════════════════════════════════════

class _TrackingStep extends ConsumerWidget {
  const _TrackingStep({
    required this.reminderOn,
    required this.reminderError,
    required this.onReminder,
  });

  final bool reminderOn;
  final String? reminderError;
  final ValueChanged<bool> onReminder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sms = ref.watch(smsTrackingProvider);
    final smsCtl = ref.read(smsTrackingProvider.notifier);
    final time = ref.watch(notificationPrefsProvider).reminderTime;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (smsSupported) ...[
          _ToggleCard(
            icon: PhosphorIconsRegular.chatCircleText,
            title: 'Read bank SMS',
            body:
                'Turns payment messages into entries. Only payment SMS, '
                'read on your phone, never uploaded.',
            value: sms != SmsAccess.off,
            onChanged: (v) => v ? smsCtl.enable() : smsCtl.disable(),
            footer: switch (sms) {
              SmsAccess.off => null,
              SmsAccess.allowed => Text(
                'Allowed',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: FinanceColors.incomeOf(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
              SmsAccess.notAllowed || SmsAccess.blocked => Row(
                children: [
                  Text(
                    'Not allowed',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: FinanceColors.expenseOf(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: smsCtl.enable,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(
                      sms == SmsAccess.blocked ? 'Open settings' : 'Try again',
                    ),
                  ),
                ],
              ),
            },
          ),
          const SizedBox(height: 12),
        ],
        _ToggleCard(
          icon: PhosphorIconsRegular.bell,
          title: 'Daily reminder',
          body: 'A nudge to log today\'s spending.',
          value: reminderOn,
          onChanged: onReminder,
          footer: reminderError != null
              ? Text(
                  reminderError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FinanceColors.expenseOf(context),
                  ),
                )
              : reminderOn
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    button: true,
                    label: 'Reminder time, ${time.format(context)}. Change',
                    excludeSemantics: true,
                    child: Material(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: time,
                            helpText: 'Remind me at',
                          );
                          if (t != null) {
                            await ref
                                .read(notificationPrefsProvider.notifier)
                                .setReminderTime(t);
                          }
                        },
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                time.format(context),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                PhosphorIconsRegular.caretDown,
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

class _ToggleCard extends StatelessWidget {
  const _ToggleCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.value,
    required this.onChanged,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: scheme.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(value: value, onChanged: onChanged),
                    ],
                  ),
                ),
                if (footer != null) ...[const SizedBox(height: 8), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════
// All set
// ═════════════════════════════════════════════════════════════════════

class _AllSet extends ConsumerStatefulWidget {
  const _AllSet({required this.reminderOn, required this.onDone});
  final bool reminderOn;
  final Future<void> Function() onDone;

  @override
  ConsumerState<_AllSet> createState() => _AllSetState();
}

class _AllSetState extends ConsumerState<_AllSet> {
  late final Future<int> _smsCount = countSmsPaymentsThisMonth();
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefs = ref.watch(sharedPreferencesProvider);
    final name = ref.watch(accountProvider).name;
    final accounts =
        prefs?.getStringList(SetupKeys.accounts) ??
        const ['Cash', 'Bank account'];
    final labels = [
      for (final c in _accountChoices)
        if (accounts.contains(c.account)) c.label,
    ];
    final budget = prefs?.getInt(SetupKeys.budgetTotal) ?? 0;
    final split = (ref.watch(budgetsProvider).value ?? const [])
        .where((b) => _defaultSplit.containsKey(b.category))
        .length;
    final sms = ref.watch(smsTrackingProvider);
    final notif = ref.watch(notificationPrefsProvider);

    final smsLine = !smsSupported
        ? null
        : sms == SmsAccess.allowed
        ? 'SMS tracking on'
        : 'SMS tracking off';
    final reminderLine = notif.dailyReminder
        ? 'Reminder at ${notif.reminderTime.format(context)}'
        : 'No daily reminder';

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(
                          PhosphorIconsBold.check,
                          color: scheme.onPrimary,
                          size: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        name == null
                            ? 'You\'re all set'
                            : 'You\'re all set,\n$name',
                        style: _headingStyle(context).copyWith(fontSize: 32),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Here\'s what we set up. You can change any of it '
                      'in Settings.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _Panel(
                      child: Column(
                        children: [
                          _SummaryRow(
                            icon: PhosphorIconsRegular.wallet,
                            title: labels.length == 1
                                ? '1 account'
                                : '${labels.length} accounts',
                            subtitle: labels.isEmpty
                                ? 'Add one any time'
                                : labels.join(', '),
                          ),
                          _divider(scheme),
                          _SummaryRow(
                            icon: PhosphorIconsRegular.chartBar,
                            title: budget > 0
                                ? '${Money.format(budget)} budget'
                                : 'No budget yet',
                            subtitle: budget > 0
                                ? 'Split across $split '
                                      '${split == 1 ? 'category' : 'categories'}'
                                : 'Set one any time in Budgets',
                          ),
                          _divider(scheme),
                          _SummaryRow(
                            icon: PhosphorIconsRegular.chatCircleText,
                            title: smsLine ?? reminderLine,
                            subtitle: smsLine == null ? null : reminderLine,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (sms == SmsAccess.allowed)
                      FutureBuilder<int>(
                        future: _smsCount,
                        builder: (context, snap) {
                          final n = snap.data ?? 0;
                          if (n == 0) return const SizedBox.shrink();
                          return _SmsFoundCard(
                            count: n,
                            onTap: () => Navigator.of(
                              context,
                            ).push(appPageRoute<void>(const SmsScanScreen())),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SetupButton(
                label: 'Go to my calendar',
                busy: _busy,
                onPressed: () async {
                  setState(() => _busy = true);
                  try {
                    await widget.onDone();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider(ColorScheme scheme) => Padding(
    padding: const EdgeInsets.only(left: 54),
    child: Divider(
      height: 1,
      color: scheme.outlineVariant.withValues(alpha: 0.4),
    ),
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.icon, required this.title, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: MergeSemantics(
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: scheme.primary, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmsFoundCard extends StatelessWidget {
  const _SmsFoundCard({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title =
        'We found $count ${count == 1 ? 'payment' : 'payments'} this month';
    return Semantics(
      button: true,
      label: '$title, from your bank SMS. Review',
      excludeSemantics: true,
      child: _Panel(
        selected: true,
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                PhosphorIconsRegular.chatCircleText,
                color: scheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'From your bank SMS',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Review',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
