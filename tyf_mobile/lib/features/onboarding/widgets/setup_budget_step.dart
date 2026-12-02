import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/setup_prefs.dart';
import 'setup_primitives.dart';

const setupQuickBudgets = [15000, 25000, 40000]; // rupees

class SetupBudgetStep extends ConsumerStatefulWidget {
  const SetupBudgetStep({
    super.key,
    required this.totalRupees,
    required this.repeatMonthly,
    required this.controller,
    required this.onTotal,
    required this.onQuick,
    required this.onRepeatChanged,
    required this.onSubmit,
  });

  final int totalRupees;
  final bool repeatMonthly;
  final TextEditingController controller;
  final ValueChanged<int> onTotal;
  final ValueChanged<int> onQuick;
  final ValueChanged<bool> onRepeatChanged;
  final VoidCallback onSubmit;

  @override
  ConsumerState<SetupBudgetStep> createState() => _SetupBudgetStepState();
}

class _SetupBudgetStepState extends ConsumerState<SetupBudgetStep> {
  final _budgetFocus = FocusNode();
  bool _keyboardAllowed = false;

  @override
  void dispose() {
    _budgetFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthStart = ref.watch(monthStartDayProvider);
    final now = DateTime.now();
    final startingMonth = DateFormat('MMMM y').format(now);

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
                  controller: widget.controller,
                  focusNode: _budgetFocus,
                  autofocus: true,
                  showCursor: true,
                  keyboardType: _keyboardAllowed
                      ? TextInputType.number
                      : TextInputType.none,
                  textInputAction: TextInputAction.done,
                  inputFormatters: const [IndianDigitsFormatter(max: 9999999)],
                  style: _amountStyle(context),
                  cursorColor: scheme.primary,
                  onTap: () {
                    if (_keyboardAllowed) return;
                    _budgetFocus.unfocus();
                    setState(() => _keyboardAllowed = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      _budgetFocus.requestFocus();
                      SystemChannels.textInput.invokeMethod('TextInput.show');
                    });
                  },
                  onChanged: (s) => widget.onTotal(parseRupees(s)),
                  onSubmitted: (_) => widget.onSubmit(),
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
            for (final r in setupQuickBudgets)
              SetupQuickChip(
                label: '₹${r ~/ 1000}k',
                semantic: Money.format(r * 100),
                selected: widget.totalRupees == r,
                onTap: () => widget.onQuick(r),
              ),
          ],
        ),
        const SizedBox(height: 24),
        SetupPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Repeat every month',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.repeatMonthly
                              ? 'Applies automatically from $startingMonth onward'
                              : 'Applies only to $startingMonth',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: widget.repeatMonthly,
                    onChanged: widget.onRepeatChanged,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    AppIcons.calendarMonthOutlined,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Starting month',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    startingMonth,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () async {
            final picked = await showMonthStartDaySheet(
              context,
              initialDay: monthStart,
              formatDay: ordinal,
            );
            if (picked != null) {
              ref.read(monthStartDayProvider.notifier).set(picked);
            }
          },
          child: SizedBox(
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
                Text(
                  ordinal(monthStart),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  AppIcons.expandMoreRounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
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

class SetupQuickChip extends StatelessWidget {
  const SetupQuickChip({
    super.key,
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
