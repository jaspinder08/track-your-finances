import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../analytics/services/forecast_engine.dart';
import '../analytics/services/historical_comparison_engine.dart';
import '../budgets/data/budget_repository.dart';
import '../history/history_screen.dart';
import '../transactions/data/entry.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/data/transaction_options.dart';
import 'services/insights_engine.dart';
import '../../core/design/palette.dart';

/// Top-bar shortcut: personalized observations and actionable insights.
Future<void> showInsightsSheet(
  BuildContext context, {
  required VoidCallback onOpenReports,
  VoidCallback? onOpenForecast,
  VoidCallback? onOpenBudgets,
}) => showAppSheet<void>(
  context: context,
  builder: (_) => InsightsSheet(
    onOpenReports: onOpenReports,
    onOpenForecast: onOpenForecast,
    onOpenBudgets: onOpenBudgets,
  ),
);

class InsightsSheet extends ConsumerStatefulWidget {
  const InsightsSheet({
    super.key,
    required this.onOpenReports,
    this.onOpenForecast,
    this.onOpenBudgets,
  });

  final VoidCallback onOpenReports;
  final VoidCallback? onOpenForecast;
  final VoidCallback? onOpenBudgets;

  @override
  ConsumerState<InsightsSheet> createState() => _InsightsSheetState();
}

class _InsightsSheetState extends ConsumerState<InsightsSheet> {
  bool _expanded = false;

  void _handleAction(BuildContext context, SmartInsight insight) {
    Navigator.pop(context);
    switch (insight.actionTarget) {
      case InsightActionTarget.none:
        return;
      case InsightActionTarget.analytics:
      case InsightActionTarget.analyticsComparison:
        widget.onOpenReports();
      case InsightActionTarget.forecast:
        if (widget.onOpenForecast != null) {
          widget.onOpenForecast!();
        } else {
          widget.onOpenReports();
        }
      case InsightActionTarget.budgets:
        if (widget.onOpenBudgets != null) {
          widget.onOpenBudgets!();
        } else {
          widget.onOpenReports();
        }
      case InsightActionTarget.historyCategory:
        Navigator.of(context).push(
          appPageRoute<void>(
            HistoryScreen(
              category: insight.category,
              type: EntryType.expense,
              startDate: insight.startDate,
              endDate: insight.endDate,
            ),
          ),
        );
    }
  }

  IconData _iconFor(InsightKind kind) => switch (kind) {
    InsightKind.budget => AppIcons.trackChangesRounded,
    InsightKind.forecast => AppIcons.showChartRounded,
    InsightKind.pace => AppIcons.scheduleRounded,
    InsightKind.recurring => AppIcons.eventRounded,
    InsightKind.spike => AppIcons.infoOutlineRounded,
    InsightKind.comparison => AppIcons.barChartRounded,
    InsightKind.savings => AppIcons.accountBalanceWalletOutlined,
    InsightKind.streak => AppIcons.trendingUpRounded,
    InsightKind.starter => AppIcons.lightbulbOutlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
    final budgets =
        ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];

    final allInsights = InsightsEngine.generate(
      entries: entries,
      budgets: budgets,
      now: now,
    );
    final history = HistoricalComparisonEngine.buildMonthlyHistory(
      entries,
      budgets,
      now: now,
    );
    final forecast = ForecastEngine.compute(
      entries: entries,
      budgets: budgets,
      history: history,
      now: now,
    );

    const defaultCount = 4;
    final visible = _expanded
        ? allInsights
        : allInsights.take(defaultCount).toList();
    final hiddenCount = allInsights.length - visible.length;
    final showToggle =
        hiddenCount > 0 || (_expanded && allInsights.length > defaultCount);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
              child: Text(
                'Your insights',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                '${DateFormat('MMMM yyyy').format(now)} · Month-to-date',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (forecast.dailyFlexibleAllowancePaise != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: AppCard(
                  radius: AppTheme.radius,
                  showShadow: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: widget.onOpenForecast != null
                      ? () {
                          Navigator.pop(context);
                          widget.onOpenForecast!();
                        }
                      : null,
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Icon(
                          AppIcons.accountBalanceWalletOutlined,
                          size: 18,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Daily budget allowance',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              '${Money.format(forecast.dailyFlexibleAllowancePaise!)} / day',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.onOpenForecast != null)
                        Icon(
                          AppIcons.chevronRightRounded,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ],
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: visible.length + (showToggle ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  if (i == visible.length) {
                    return TextButton(
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded
                            ? 'Show fewer insights'
                            : 'Show $hiddenCount more ${hiddenCount == 1 ? 'insight' : 'insights'}',
                      ),
                    );
                  }
                  final item = visible[i];
                  return _NeutralInsightRow(
                    icon: _iconFor(item.kind),
                    insight: item,
                    onAction: item.actionTarget == InsightActionTarget.none
                        ? null
                        : () => _handleAction(context, item),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpenReports();
                },
                icon: const Icon(AppIcons.insightsRounded),
                label: const Text('See analytics'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NeutralInsightRow extends StatelessWidget {
  const _NeutralInsightRow({
    required this.icon,
    required this.insight,
    this.onAction,
  });

  final IconData icon;
  final SmartInsight insight;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final warningColor = theme.brightness == Brightness.light
        ? AppPalette.warningOnLight
        : AppPalette.warning;

    final Color accent = switch (insight.severity) {
      InsightSeverity.urgent => FinanceColors.expenseOf(context),
      InsightSeverity.warning => warningColor,
      InsightSeverity.positive => FinanceColors.incomeOf(context),
      InsightSeverity.observation => scheme.primary,
    };

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(14),
      onTap: onAction,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  insight.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  insight.detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (insight.actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${insight.actionLabel!} →',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
