import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../../categories/data/category_repository.dart';
import '../data/setup_prefs.dart';
import 'setup_primitives.dart';

/// The suggested budget split, as shares of the monthly total.
const setupDefaultSplit = {
  'Food': 0.32,
  'Bills': 0.28,
  'Travel': 0.20,
  'Shopping': 0.20,
};

const setupQuickBudgets = [15000, 25000, 40000]; // rupees

final _inr = NumberFormat.decimalPattern('en_IN');

class SetupBudgetStep extends ConsumerStatefulWidget {
  const SetupBudgetStep({
    super.key,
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

  Future<void> _edit(BuildContext context, String name, String? glyph) async {
    final current = (widget.totalRupees * widget.split[name]!).round();
    final result = await showAppSheet<int>(
      context: context,
      builder: (_) => SetupSplitEditor(
        name: name,
        glyph: glyph,
        rupees: current,
      ),
    );
    if (result == null) return;
    final next = Map.of(widget.split);
    if (result <= 0 || widget.totalRupees == 0) {
      next.remove(name);
    } else {
      next[name] = result / widget.totalRupees;
    }
    widget.onSplit(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cats = ref.watch(categorySetProvider).expense;
    final monthStart = ref.watch(monthStartDayProvider);
    final entries = widget.split.entries.toList();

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
                  inputFormatters: const [IndianDigitsFormatter(max: 9999999)],
                  style: _amountStyle(context),
                  cursorColor: scheme.primary,
                  onTap: () {
                    if (_keyboardAllowed) return;
                    setState(() => _keyboardAllowed = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted) return;
                      _budgetFocus.requestFocus();
                      SystemChannels.textInput.invokeMethod('TextInput.show');
                    });
                  },
                  onChanged: (s) => widget.onTotal(parseRupees(s)),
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
        Row(
          children: [
            const Expanded(child: SetupFieldLabel('Suggested split')),
            if (widget.split.length < setupDefaultSplit.length)
              TextButton(
                onPressed: () => widget.onSplit(Map.of(setupDefaultSplit)),
                child: const Text('Reset'),
              ),
          ],
        ),
        SetupPanel(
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
                      Builder(
                        builder: (_) {
                          final glyph = cats
                              .where((c) => c.name == entries[i].key)
                              .firstOrNull
                              ?.emoji;
                          return SetupSplitRow(
                            name: entries[i].key,
                            glyph: glyph,
                            rupees:
                                (widget.totalRupees * entries[i].value).round(),
                            onTap: () => _edit(context, entries[i].key, glyph),
                          );
                        },
                      ),
                    ],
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

class SetupSplitRow extends StatelessWidget {
  const SetupSplitRow({
    super.key,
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

/// Bottom sheet: change one category's amount.
class SetupSplitEditor extends StatefulWidget {
  const SetupSplitEditor({
    super.key,
    required this.name,
    required this.glyph,
    required this.rupees,
  });
  final String name;
  final String? glyph;
  final int rupees;

  @override
  State<SetupSplitEditor> createState() => _SetupSplitEditorState();
}

class _SetupSplitEditorState extends State<SetupSplitEditor> {
  late final _c = TextEditingController(text: _inr.format(widget.rupees));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
          Row(
            children: [
              CategoryTile(
                name: widget.name,
                glyph: widget.glyph ?? '💸',
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.name} budget',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Monthly limit',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: const [IndianDigitsFormatter(max: 9999999)],
            label: 'Amount per month',
            prefixText: '₹ ',
            onFieldSubmitted: (s) => Navigator.pop(context, parseRupees(s)),
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Save',
            height: 48,
            onPressed: () => Navigator.pop(context, parseRupees(_c.text)),
          ),
        ],
      ),
    );
  }
}
