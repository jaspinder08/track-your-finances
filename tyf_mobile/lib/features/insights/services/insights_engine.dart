import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../../../core/features.dart';
import '../../../core/utils/money.dart';
import '../../analytics/services/financial_calculations.dart';
import '../../analytics/services/forecast_engine.dart';
import '../../analytics/services/historical_comparison_engine.dart';
import '../../budgets/data/budget_repository.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';

enum InsightSeverity { urgent, warning, observation, positive }

enum InsightKind {
  budget,
  forecast,
  pace,
  recurring,
  spike,
  comparison,
  savings,
  streak,
  starter,
}

enum InsightActionTarget {
  none,
  analytics,
  analyticsComparison,
  forecast,
  budgets,
  historyCategory,
}

@immutable
class SmartInsight {
  const SmartInsight({
    required this.id,
    required this.kind,
    required this.title,
    required this.detail,
    required this.severity,
    required this.priority,
    this.actionLabel,
    this.actionTarget = InsightActionTarget.none,
    this.category,
    this.startDate,
    this.endDate,
  });

  final String id;
  final InsightKind kind;
  final String title;
  final String detail;
  final InsightSeverity severity;
  final int priority;
  final String? actionLabel;
  final InsightActionTarget actionTarget;
  final String? category;
  final DateTime? startDate;
  final DateTime? endDate;
}

/// Generates prioritized, deduplicated, offline personal finance insights
/// across current-month budgets, forecast/pace, historical comparisons,
/// anomalies, and positive savings habits.
class InsightsEngine {
  const InsightsEngine._();

  static List<SmartInsight> generate({
    required List<Entry> entries,
    required List<CategoryBudget> budgets,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final currentMonth = DateTime(t.year, t.month, 1);
    final today = DateTime(t.year, t.month, t.day);

    final actualEntries = [
      for (final e in entries)
        if (FinancialCalculations.isActualCashflow(e, now: t)) e,
    ];

    if (actualEntries.isEmpty) {
      return const [
        SmartInsight(
          id: 'empty_start',
          kind: InsightKind.starter,
          title: 'Start logging to unlock insights',
          detail:
              'Record your expenses and income for a few days and TYF will highlight trends, pacing, and savings opportunities.',
          severity: InsightSeverity.observation,
          priority: 10,
        ),
      ];
    }

    final results = <String, SmartInsight>{};
    void add(SmartInsight item) {
      final existing = results[item.id];
      if (existing == null || item.priority > existing.priority) {
        results[item.id] = item;
      }
    }

    var monthIncome = 0;
    var monthExpense = 0;
    final monthCatExpense = <String, int>{};
    Entry? topMonthExpense;

    for (final e in actualEntries) {
      if (e.date.year == currentMonth.year &&
          e.date.month == currentMonth.month) {
        if (e.type == EntryType.income) {
          monthIncome += e.amountPaise;
        } else if (e.type == EntryType.expense) {
          monthExpense += e.amountPaise;
          final cat = e.data.category ?? 'Other';
          monthCatExpense[cat] = (monthCatExpense[cat] ?? 0) + e.amountPaise;
          if (topMonthExpense == null ||
              e.amountPaise > topMonthExpense.amountPaise) {
            topMonthExpense = e;
          }
        }
      }
    }

    final history = HistoricalComparisonEngine.buildMonthlyHistory(
      actualEntries,
      budgets,
      now: t,
    );
    final forecast = ForecastEngine.compute(
      entries: actualEntries,
      budgets: budgets,
      history: history,
      now: t,
    );

    // 1. Monthly budget checks (overall + category)
    final resolved = resolveMonthBudgets(budgets, currentMonth, now: t);
    if (resolved.overall != null && resolved.overall!.limitPaise > 0) {
      final limit = resolved.overall!.limitPaise;
      if (monthExpense > limit) {
        add(
          SmartInsight(
            id: 'budget_overall_over',
            kind: InsightKind.budget,
            title: 'Monthly budget exceeded',
            detail:
                'You have spent ${Money.format(monthExpense)} against a ${Money.format(limit)} monthly budget (${Money.format(monthExpense - limit)} over).',
            severity: InsightSeverity.urgent,
            priority: 98,
            actionLabel: 'Check budgets',
            actionTarget: InsightActionTarget.budgets,
          ),
        );
      } else if (monthExpense / limit >= 0.85) {
        add(
          SmartInsight(
            id: 'budget_overall_near',
            kind: InsightKind.budget,
            title: 'Approaching monthly budget',
            detail:
                '${((monthExpense / limit) * 100).round()}% of your ${Money.format(limit)} monthly budget is used with ${forecast.remainingDays} days left.',
            severity: InsightSeverity.warning,
            priority: 86,
            actionLabel: 'Check budgets',
            actionTarget: InsightActionTarget.budgets,
          ),
        );
      }
    }

    final overCats = <CategoryBudget>[];
    final nearCats = <CategoryBudget>[];
    for (final b in resolved.categories) {
      if (b.limitPaise <= 0) continue;
      final spent = monthCatExpense[b.category] ?? 0;
      if (spent > b.limitPaise) {
        overCats.add(b);
      } else if (spent / b.limitPaise >= 0.85) {
        nearCats.add(b);
      }
    }

    if (overCats.isNotEmpty) {
      final top = overCats.first;
      final spent = monthCatExpense[top.category] ?? 0;
      add(
        SmartInsight(
          id: 'budget_cat_over',
          kind: InsightKind.budget,
          title: '${top.category} is over budget',
          detail: overCats.length == 1
              ? 'Spent ${Money.format(spent)} vs ${Money.format(top.limitPaise)} limit.'
              : '${overCats.length} categories exceeded their limits, led by ${top.category} (${Money.format(spent)} / ${Money.format(top.limitPaise)}).',
          severity: InsightSeverity.urgent,
          priority: 94,
          actionLabel: 'Check budgets',
          actionTarget: InsightActionTarget.budgets,
        ),
      );
    } else if (nearCats.isNotEmpty) {
      final top = nearCats.first;
      final spent = monthCatExpense[top.category] ?? 0;
      add(
        SmartInsight(
          id: 'budget_cat_near',
          kind: InsightKind.budget,
          title: '${top.category} is nearing its limit',
          detail:
              '${((spent / top.limitPaise) * 100).round()}% used (${Money.format(spent)} of ${Money.format(top.limitPaise)}).',
          severity: InsightSeverity.warning,
          priority: 82,
          actionLabel: 'Check budgets',
          actionTarget: InsightActionTarget.budgets,
        ),
      );
    }

    // 2. Forecast & spending pace
    if (forecast.sufficiency != ForecastSufficiency.insufficient &&
        forecast.projectedBudgetDeltaPaise != null &&
        forecast.projectedBudgetDeltaPaise! < 0) {
      add(
        SmartInsight(
          id: 'forecast_over_budget',
          kind: InsightKind.forecast,
          title: 'Projected to exceed monthly budget',
          detail:
              'At your current pace, month-end spending is projected at ${Money.format(forecast.projectedMonthEndPaise)} (${Money.format(-forecast.projectedBudgetDeltaPaise!)} over budget).',
          severity: InsightSeverity.warning,
          priority: 89,
          actionLabel: _forecastLabel,
          actionTarget: InsightActionTarget.forecast,
        ),
      );
    } else if (forecast.paceStatus == SpendingPaceStatus.faster) {
      final pct = ((forecast.budgetConsumedShare ?? 0) * 100).round();
      final mPct = (forecast.monthCompletedShare * 100).round();
      add(
        SmartInsight(
          id: 'pace_faster',
          kind: InsightKind.pace,
          title: 'Spending faster than month pace',
          detail:
              'You have used $pct% of your monthly budget with $mPct% of the month elapsed.',
          severity: InsightSeverity.warning,
          priority: 80,
          actionLabel: _forecastLabel,
          actionTarget: InsightActionTarget.forecast,
        ),
      );
    }

    if (forecast.unpaidUpcomingRecurringPaise > 0) {
      add(
        SmartInsight(
          id: 'upcoming_recurring',
          kind: InsightKind.recurring,
          title:
              '${Money.format(forecast.unpaidUpcomingRecurringPaise)} in upcoming recurring bills',
          detail:
              '${forecast.upcomingCommitments.length} scheduled ${forecast.upcomingCommitments.length == 1 ? 'bill remains' : 'bills remain'} this month.',
          severity: InsightSeverity.observation,
          priority: 72,
          actionLabel: _forecastLabel,
          actionTarget: InsightActionTarget.forecast,
        ),
      );
    }

    // 3. Unusual one-time spike
    if (forecast.unusualOneTimePaise > 0 && topMonthExpense != null) {
      final cat = topMonthExpense.data.category ?? 'Other';
      add(
        SmartInsight(
          id: 'unusual_spike',
          kind: InsightKind.spike,
          title: 'Unusual expense spike in $cat',
          detail:
              'A ${Money.format(topMonthExpense.amountPaise)} transaction on ${DateFormat('d MMM').format(topMonthExpense.date)} stands out from your typical spending.',
          severity: InsightSeverity.observation,
          priority: 75,
          actionLabel: 'Inspect $cat',
          actionTarget: InsightActionTarget.historyCategory,
          category: cat,
          startDate: currentMonth,
          endDate: today,
        ),
      );
    }

    // 4. Historical comparison + category attribution
    final prevComparison = HistoricalComparisonEngine.compareMonth(
      entries: actualEntries,
      allHistory: history,
      primaryMonth: currentMonth,
      benchmark: ComparisonBenchmark.previousMonth,
      now: t,
    );
    if (prevComparison != null && prevComparison.comparisonExpensePaise > 0) {
      final delta = prevComparison.expenseDeltaPaise;
      final pct = prevComparison.expensePercentChange;
      final isNotable = pct != null && pct.abs() >= 0.10;
      if (isNotable) {
        final up = delta > 0;
        add(
          SmartInsight(
            id: 'compare_prev_month',
            kind: InsightKind.comparison,
            title: up
                ? 'Spending is ${(pct * 100).abs().round()}% higher than last month'
                : 'Spending is ${(pct * 100).abs().round()}% lower than last month',
            detail:
                prevComparison.attributionInsight ??
                prevComparison.headlineInsight,
            severity: up
                ? InsightSeverity.observation
                : InsightSeverity.positive,
            priority: up ? 76 : 70,
            actionLabel: 'See comparison',
            actionTarget: InsightActionTarget.analyticsComparison,
          ),
        );
      }
    }

    // 5. Net savings & streak (gate positive achievement on >= 10 elapsed days)
    final net = FinancialCalculations.netSavings(monthIncome, monthExpense);
    final rate = FinancialCalculations.savingsRate(monthIncome, net);
    if (monthExpense > 0 && net < 0 && monthIncome > 0) {
      add(
        SmartInsight(
          id: 'negative_net_savings',
          kind: InsightKind.savings,
          title: 'Expenses exceed income this month',
          detail:
              'Spending is ${Money.format(-net)} higher than recorded income so far in ${DateFormat('MMMM').format(currentMonth)}.',
          severity: InsightSeverity.warning,
          priority: 84,
          actionLabel: 'View analytics',
          actionTarget: InsightActionTarget.analytics,
        ),
      );
    } else if (rate != null && rate >= 0.20) {
      if (t.day >= 10) {
        add(
          SmartInsight(
            id: 'strong_savings_rate',
            kind: InsightKind.savings,
            title: 'Saving ${(rate * 100).round()}% of income',
            detail:
                'You have a net surplus of ${Money.format(net)} so far in ${DateFormat('MMMM').format(currentMonth)}.',
            severity: InsightSeverity.positive,
            priority: 62,
            actionLabel: 'View analytics',
            actionTarget: InsightActionTarget.analytics,
          ),
        );
      } else {
        add(
          SmartInsight(
            id: 'early_month_surplus',
            kind: InsightKind.savings,
            title: 'Early-month surplus',
            detail:
                'You are ${Money.format(net)} ahead after ${t.day} ${t.day == 1 ? 'day' : 'days'} in ${DateFormat('MMMM').format(currentMonth)} (early in the month).',
            severity: InsightSeverity.observation,
            priority: 45,
            actionLabel: 'View analytics',
            actionTarget: InsightActionTarget.analytics,
          ),
        );
      }
    }

    final streak = HistoricalComparisonEngine.consecutiveSavingsIncreaseMonths(
      history,
    );
    if (streak >= 2) {
      add(
        SmartInsight(
          id: 'savings_streak',
          kind: InsightKind.streak,
          title: 'Savings improved $streak months in a row',
          detail:
              'Your net monthly savings has climbed across the last $streak completed months.',
          severity: InsightSeverity.positive,
          priority: 68,
          actionLabel: 'View history',
          actionTarget: InsightActionTarget.analyticsComparison,
        ),
      );
    }

    final sorted = results.values.toList()
      ..sort((a, b) => b.priority.compareTo(a.priority));
    return sorted;
  }
}

/// Where a pace or budget insight leads: the Forecast when it's on,
/// otherwise this month's spending in Analytics.
const _forecastLabel = kForecastEnabled ? 'View forecast' : 'See spending';
