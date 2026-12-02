import 'dart:math' as math;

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
import '../analytics_data.dart';
import 'analytics_panel.dart';

const _methodColors = [
  Color(0xFF5B8DEF),
  Color(0xFF8B5CF6),
  Color(0xFFEF8A3C),
  Color(0xFF2EC4C4),
  Color(0xFFF2557E),
  Color(0xFF34C77B),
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
                          fontSize: 10,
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
                                HistoryScreen(category: s.name),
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
                                    '${Money.compact(s.paise)} · ${(s.share * 100).round()}%',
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
  const AnalyticsBudgetVsActual({super.key, required this.budgets});
  final List<BudgetProgress> budgets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnalyticsPanel(
      icon: AppIcons.trackChangesRounded,
      title: 'Budget vs Actual',
      child: budgets.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Text(
                'No budgets set yet. Add a monthly limit on the Budgets tab to track progress.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < math.min(5, budgets.length); i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _BudgetRow(item: budgets[i]),
                ],
              ],
            ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.item});
  final BudgetProgress item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overColor = FinanceColors.expenseOf(context);
    final pct = (item.ratio * 100).round();

    return Column(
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
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DonutChart(
                  slices: slices,
                  colors: _methodColors,
                  size: 108,
                  center: Text(
                    '${slices.length}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.lg),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, s) in slices.take(5).indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:
                                      _methodColors[i % _methodColors.length],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${Money.compact(s.paise)} · ${(s.share * 100).round()}%',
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
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
