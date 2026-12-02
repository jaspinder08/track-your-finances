import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/budget_repository.dart';

/// Opens a bottom sheet to create or edit the overall monthly budget for
/// [overview.month], with scope ("This month only" vs "This & future months"),
/// "Repeat every month", and category allocation conflict checks.
Future<void> showMonthlyBudgetSheet(
  BuildContext context, {
  required BudgetOverview overview,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final msg = await showAppSheet<String>(
    context: context,
    builder: (_) => _MonthlyBudgetSheet(overview: overview),
  );
  if (msg != null) {
    messenger.showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(msg)),
    );
  }
}

class _MonthlyBudgetSheet extends ConsumerStatefulWidget {
  const _MonthlyBudgetSheet({required this.overview});
  final BudgetOverview overview;

  @override
  ConsumerState<_MonthlyBudgetSheet> createState() =>
      _MonthlyBudgetSheetState();
}

class _MonthlyBudgetSheetState extends ConsumerState<_MonthlyBudgetSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.overview.limitPaise > 0
        ? '${widget.overview.limitPaise ~/ 100}'
        : '',
  );
  late bool _repeatMonthly =
      widget.overview.hasBudget ? widget.overview.isRecurring : true;
  bool _applyToFuture = false;
  bool _saving = false;

  static const _quick = [1500000, 2500000, 4000000, 6000000];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _parsedPaise {
    final clean = _amount.text.replaceAll(RegExp(r'[^0-9]'), '');
    final rupees = int.tryParse(clean);
    if (rupees == null || rupees <= 0) return null;
    return rupees * 100;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final limit = _parsedPaise;
    if (limit == null) return;
    if (limit < widget.overview.allocatedPaise) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(budgetsProvider.notifier)
          .saveMonthlyBudget(
            month: widget.overview.month,
            limitPaise: limit,
            repeatMonthly: _repeatMonthly || _applyToFuture,
            updateExistingFuture: _applyToFuture,
          );
      if (mounted) {
        final label = DateFormat('MMMM y').format(widget.overview.month);
        Navigator.pop(
          context,
          '$label budget set to ${Money.format(limit)}',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn\'t save. Please try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthLabel = DateFormat('MMMM y').format(widget.overview.month);
    final currentPaise = _parsedPaise ?? 0;
    final allocated = widget.overview.allocatedPaise;
    final hasConflict =
        allocated > 0 && currentPaise > 0 && currentPaise < allocated;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.xl + MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.overview.hasBudget
                            ? 'Edit $monthLabel budget'
                            : 'Set $monthLabel budget',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Overall monthly spending limit',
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
            const SizedBox(height: AppSpace.md),
            AppTextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              label: 'Monthly budget',
              prefixText: '₹ ',
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (_parsedPaise == null) return 'Enter a valid amount';
                return null;
              },
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final p in _quick)
                  ActionChip(
                    label: Text(Money.compact(p)),
                    onPressed: () => setState(() {
                      _amount.text = '${p ~/ 100}';
                      _amount.selection = TextSelection.collapsed(
                        offset: _amount.text.length,
                      );
                    }),
                  ),
              ],
            ),
            if (hasConflict) ...[
              const SizedBox(height: AppSpace.md),
              AppCard(
                showShadow: false,
                borderColor: FinanceColors.expenseOf(context),
                padding: const EdgeInsets.all(AppSpace.md),
                child: Text(
                  'Category allocations total ${Money.format(allocated)}. '
                  'Increase this limit to at least ${Money.format(allocated)} or reduce category budgets first.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FinanceColors.expenseOf(context),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            if (widget.overview.hasBudget)
              AppCard(
                showShadow: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('This month only'),
                      value: false,
                      groupValue: _applyToFuture,
                      onChanged: (v) =>
                          setState(() => _applyToFuture = v ?? false),
                    ),
                    RadioListTile<bool>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('This and future months'),
                      value: true,
                      groupValue: _applyToFuture,
                      onChanged: (v) =>
                          setState(() => _applyToFuture = v ?? true),
                    ),
                  ],
                ),
              )
            else
              AppCard(
                showShadow: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: 6,
                ),
                child: SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Repeat every month'),
                  subtitle: Text('Starts from $monthLabel'),
                  value: _repeatMonthly,
                  onChanged: (v) => setState(() => _repeatMonthly = v),
                ),
              ),
            const SizedBox(height: AppSpace.lg),
            AppButton(
              label: 'Save budget',
              loading: _saving,
              onPressed: hasConflict ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
