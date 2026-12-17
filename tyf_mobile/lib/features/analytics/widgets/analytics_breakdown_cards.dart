
import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../budgets/data/budget_repository.dart';
import '../../budgets/widgets/budget_progress_bar.dart';
import '../../history/history_screen.dart';
import '../../reports/widgets/charts.dart';
import '../../transactions/data/transaction_options.dart';
import '../data/analytics_data.dart';
import 'analytics_panel.dart';

const _methodColors = [
  AppPalette.blue,
  AppPalette.deepViolet,
  AppPalette.orange,
  AppPalette.teal,
  AppPalette.pink,
  AppPalette.green,
];

class AnalyticsSpendingByCategory extends StatelessWidget {
  const AnalyticsSpendingByCategory({
    super.key,
    required this.data,
    required this.showAll,
    required this.onToggleAll,
  });

  final AnalyticsData data;
  final bool showAll;
  final VoidCallback onToggleAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final slices = data.categories;
    final colors = [for (final s in slices) categoryColor(s.name)];
    final shown = showAll ? slices : slices.take(4).toList();

    return AnalyticsPanel(
      icon: AppIcons.pieChartRounded,
      title: 'Spending by Category',
      trailing: slices.length > 4
          ? AppButton(
              label: showAll ? 'Show less' : 'View All',
              variant: AppButtonVariant.text,
              fullWidth: false,
              height: 32,
              onPressed: onToggleAll,
            )
          : null,
      child: slices.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
              child: Text(
                'No spending in this period yet.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : slices.length == 1
          ? InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => Navigator.of(context).push(
                appPageRoute<void>(
                  HistoryScreen(
                    category: slices.first.name,
                    type: EntryType.expense,
                    startDate: data.rangeStart,
                    endDate: data.effectiveEndInclusive,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.first,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          slices.first.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${Money.format(slices.first.paise)} · 100%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        AppIcons.chevronRightRounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: 1,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation(colors.first),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'All recorded expenses in this period are under ${slices.first.name}. Tap to review.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DonutChart(
                  slices: slices,
                  colors: colors,
                  size: 124,
                  center: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        child: Text(
                          Money.compact(data.expense),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        'Spent',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, s) in shown.indexed)
                        Tooltip(
                          message: 'See ${s.name} entries',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            onTap: () => Navigator.of(context).push(
                              appPageRoute<void>(
                                HistoryScreen(
                                  category: s.name,
                                  type: EntryType.expense,
                                  startDate: data.rangeStart,
                                  endDate: data.effectiveEndInclusive,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: colors[i],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${Money.format(s.paise)} · ${(s.share * 100).round()}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class AnalyticsBudgetVsActual extends StatelessWidget {
  const AnalyticsBudgetVsActual({
    super.key,
    required this.budgets,
    this.overallLimitPaise,
    this.actualExpensePaise = 0,
    this.onConfigureBudget,
    this.onEditBudget,
  });

  final List<BudgetProgress> budgets;
  final int? overallLimitPaise;
  final int actualExpensePaise;
  final VoidCallback? onConfigureBudget;

  /// Opens one category's budget to change or remove it.
  final ValueChanged<String>? onEditBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasOverall = overallLimitPaise != null && overallLimitPaise! > 0;
    final hasAny = hasOverall || budgets.isNotEmpty;
    final approaching = budgets
        .where((b) => b.ratio >= 0.85 && !b.isOver)
        .length;
    final exceeding = budgets.where((b) => b.isOver).length;

    return AnalyticsPanel(
      icon: AppIcons.trackChangesRounded,
      title: 'Budgets',
      trailing: onConfigureBudget != null
          ? TextButton(
              onPressed: onConfigureBudget,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Set budgets'),
            )
          : null,
      child: !hasAny
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Text(
                'No budgets yet. Set a monthly limit to see how spending is going.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasOverall) ...[
                  _OverallBudgetSummaryRow(
                    limitPaise: overallLimitPaise!,
                    spentPaise: actualExpensePaise,
                  ),
                  if (budgets.isNotEmpty) const SizedBox(height: 14),
                ],
                if (exceeding > 0 || approaching > 0) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (exceeding > 0)
                        _StatusPill(
                          label:
                              '$exceeding ${exceeding == 1 ? 'category' : 'categories'} over limit',
                          color: FinanceColors.expenseOf(context),
                        ),
                      if (approaching > 0)
                        _StatusPill(
                          label:
                              '$approaching ${approaching == 1 ? 'category' : 'categories'} near limit',
                          color: theme.brightness == Brightness.light
                              ? AppPalette.warningOnLight
                              : AppPalette.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                for (var i = 0; i < budgets.length; i++) ...[
                  if (i > 0) const SizedBox(height: 4),
                  _BudgetRow(
                    item: budgets[i],
                    onTap: onEditBudget == null
                        ? null
                        : () => onEditBudget!(budgets[i].budget.category),
                  ),
                ],
              ],
            ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _OverallBudgetSummaryRow extends StatelessWidget {
  const _OverallBudgetSummaryRow({
    required this.limitPaise,
    required this.spentPaise,
  });

  final int limitPaise;
  final int spentPaise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = limitPaise > 0 ? spentPaise / limitPaise : 0.0;
    final over = spentPaise > limitPaise;
    final remaining = limitPaise - spentPaise;
    final overColor = FinanceColors.expenseOf(context);
    final pct = (ratio * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Monthly budget',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '${Money.format(spentPaise)} / ${Money.format(limitPaise)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: over ? overColor : scheme.onSurfaceVariant,
                fontWeight: over ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 36,
              child: Text(
                '$pct%',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: over ? overColor : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        BudgetProgressBar(
          ratio: ratio,
          color: over ? overColor : scheme.primary,
        ),
        const SizedBox(height: 4),
        Text(
          over
              ? '${Money.format(-remaining)} over monthly budget'
              : '${Money.format(remaining)} remaining in monthly budget',
          style: theme.textTheme.labelSmall?.copyWith(
            color: over ? overColor : scheme.onSurfaceVariant,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.item, this.onTap});
  final BudgetProgress item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overColor = FinanceColors.expenseOf(context);
    final pct = (item.ratio * 100).round();

    final row = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.budget.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${Money.compact(item.spentPaise)} / ${Money.compact(item.budget.limitPaise)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$pct%',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: item.isOver ? overColor : scheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        BudgetProgressBar(
          ratio: item.ratio,
          color: budgetColor(context, item.ratio),
          height: 7,
        ),
        if (item.isOver) ...[
          const SizedBox(height: 4),
          Text(
            'Over by ${Money.compact(-item.leftPaise)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: overColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Semantics(
            button: onTap != null,
            label: onTap != null ? 'Edit ${item.budget.category} budget' : null,
            child: row,
          ),
        ),
      ),
    );
  }
}

class AnalyticsPaymentMethods extends StatelessWidget {
  const AnalyticsPaymentMethods({super.key, required this.data});
  final AnalyticsData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final slices = data.paymentMethods;
    return AnalyticsPanel(
      icon: AppIcons.creditCardRounded,
      title: 'Payment Methods',
      child: slices.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Text(
                'No spending recorded for this period.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : slices.length == 1
          ? InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => Navigator.of(context).push(
                appPageRoute<void>(
                  HistoryScreen(
                    paymentMethod: slices.first.name,
                    type: EntryType.expense,
                    startDate: data.rangeStart,
                    endDate: data.effectiveEndInclusive,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _methodColors.first,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${slices.first.name} (${data.paymentMethodCounts[slices.first.name] ?? 0})',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${Money.format(slices.first.paise)} · 100%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        AppIcons.chevronRightRounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: 1,
                      minHeight: 8,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation(_methodColors.first),
                    ),
                  ),
                ],
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DonutChart(
                  slices: slices,
                  colors: _methodColors,
                  size: 108,
                  center: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${slices.length}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        slices.length == 1 ? 'method' : 'methods',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, s) in slices.take(5).indexed)
                        Tooltip(
                          message: 'See ${s.name} expenses',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            onTap: () => Navigator.of(context).push(
                              appPageRoute<void>(
                                HistoryScreen(
                                  paymentMethod: s.name,
                                  type: EntryType.expense,
                                  startDate: data.rangeStart,
                                  endDate: data.effectiveEndInclusive,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          _methodColors[i %
                                              _methodColors.length],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${s.name} (${data.paymentMethodCounts[s.name] ?? 0})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${Money.format(s.paise)} · ${(s.share * 100).round()}%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
