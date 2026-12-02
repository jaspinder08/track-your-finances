import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/budget_repository.dart';
import 'budget_progress_bar.dart';

class BudgetSummaryCard extends StatelessWidget {
  const BudgetSummaryCard({
    super.key,
    required this.overview,
    this.onEditBudget,
  });

  final BudgetOverview overview;
  final VoidCallback? onEditBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final dim = scheme.onSurfaceVariant;
    final limit = overview.limitPaise;
    final spent = overview.spentPaise;
    final left = overview.leftPaise;
    final ratio = overview.ratio;
    final pctText = limit == 0
        ? '0%'
        : '${(ratio * 100).toStringAsFixed(ratio * 100 >= 10 ? 1 : 0)}%';

    final showStatus =
        spent > 0 || overview.isCompletedMonth || overview.isFutureMonth;

    final (statusLabel, statusColor) = switch ((
      overview.isPlanned,
      overview.isCompletedMonth,
      overview.isFutureMonth,
      overview.pace,
    )) {
      (_, _, _, BudgetPace.overBudget) => (
        'Over budget',
        FinanceColors.expenseOf(context),
      ),
      (true, _, _, _) => ('Planned', scheme.primary),
      (_, true, _, _) => ('Completed', scheme.primary),
      (_, _, true, _) => ('Upcoming', scheme.onSurfaceVariant),
      (_, _, _, BudgetPace.spendingFast) => ('Spending fast', budgetWarning),
      (_, _, _, BudgetPace.onTrack) => (
        'On track',
        FinanceColors.incomeOf(context),
      ),
    };

    final barColor = budgetColor(context, ratio);

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                left >= 0 ? 'Remaining budget' : 'Over budget by',
                style: theme.textTheme.labelMedium?.copyWith(color: dim),
              ),
              const Spacer(),
              if (showStatus)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    statusLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (onEditBudget != null) ...[
                if (showStatus) const SizedBox(width: 6),
                IconButton(
                  onPressed: onEditBudget,
                  tooltip: 'Edit budget',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(AppIcons.editOutlined, size: 17, color: dim),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              left.abs(),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: left >= 0
                    ? scheme.onSurface
                    : FinanceColors.expenseOf(context),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${Money.format(spent)} of ${Money.format(limit)} spent',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: dim,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                pctText,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: ratio > 1
                      ? FinanceColors.expenseOf(context)
                      : scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          BudgetProgressBar(ratio: ratio, color: barColor, height: 6),
          if (!overview.isCompletedMonth) ...[
            const SizedBox(height: 10),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily allowance',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: dim,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          overview.daysLeft > 0 && overview.isCurrentMonth
                              ? Money.format(overview.perDayPaise)
                              : '—',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  VerticalDivider(
                    width: 24,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Days remaining',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: dim,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${overview.daysLeft} ${overview.daysLeft == 1 ? 'day' : 'days'}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
