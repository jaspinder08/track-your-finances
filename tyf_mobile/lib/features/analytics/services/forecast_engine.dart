import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/utils/money.dart';
import '../../budgets/data/budget_repository.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import 'financial_calculations.dart';
import 'historical_comparison_engine.dart';

enum ForecastSufficiency { insufficient, preliminary, sufficient }

enum SpendingPaceStatus { onTrack, faster, slower, noBudget }

@immutable
class UpcomingCommitment {
  const UpcomingCommitment({
    required this.seriesRootId,
    required this.name,
    required this.category,
    required this.amountPaise,
    required this.dueDate,
  });

  final String seriesRootId;
  final String name;
  final String category;
  final int amountPaise;
  final DateTime dueDate;
}

@immutable
class MonthForecast {
  const MonthForecast({
    required this.month,
    required this.sufficiency,
    required this.insufficientReason,
    required this.elapsedDays,
    required this.daysInMonth,
    required this.remainingDays,
    required this.actualTotalPaise,
    required this.actualRecurringPaise,
    required this.actualVariablePaise,
    required this.unusualOneTimePaise,
    required this.estimatedRemainingVariablePaise,
    required this.unpaidUpcomingRecurringPaise,
    required this.upcomingCommitments,
    required this.projectedMonthEndPaise,
    required this.budgetLimitPaise,
    required this.paceStatus,
    required this.paceExplanation,
    required this.dailyFlexibleAllowancePaise,
    required this.actualCumulativeByDay,
    required this.projectedCumulativeByDay,
    required this.assumptions,
  });

  final DateTime month;
  final ForecastSufficiency sufficiency;
  final String? insufficientReason;
  final int elapsedDays;
  final int daysInMonth;
  final int remainingDays;

  final int actualTotalPaise;
  final int actualRecurringPaise;
  final int actualVariablePaise;
  final int unusualOneTimePaise;

  final int estimatedRemainingVariablePaise;
  final int unpaidUpcomingRecurringPaise;
  final List<UpcomingCommitment> upcomingCommitments;
  final int projectedMonthEndPaise;

  final int? budgetLimitPaise;
  final SpendingPaceStatus paceStatus;
  final String paceExplanation;

  /// Null when no monthly budget is configured.
  final int? dailyFlexibleAllowancePaise;
  final List<int> actualCumulativeByDay;
  final List<int> projectedCumulativeByDay;
  final List<String> assumptions;

  double get monthCompletedShare =>
      daysInMonth == 0 ? 0 : (elapsedDays / daysInMonth).clamp(0, 1);

  double? get budgetConsumedShare =>
      budgetLimitPaise == null || budgetLimitPaise! <= 0
      ? null
      : actualTotalPaise / budgetLimitPaise!;

  int? get remainingBudgetPaise =>
      budgetLimitPaise == null ? null : budgetLimitPaise! - actualTotalPaise;

  int? get projectedBudgetDeltaPaise =>
      budgetLimitPaise == null ? null : budgetLimitPaise! - projectedMonthEndPaise;
}

class ForecastEngine {
  const ForecastEngine._();

  static const int minElapsedDaysWithoutHistory = 7;
  static const int minActiveDaysWithoutHistory = 4;
  static const int minElapsedDaysWithHistory = 5;

  static MonthForecast compute({
    required List<Entry> entries,
    required List<CategoryBudget> budgets,
    required List<MonthlyHistoryPoint> history,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final month = DateTime(t.year, t.month);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final elapsedDays = t.day.clamp(1, daysInMonth);
    final remainingDays = math.max(0, daysInMonth - elapsedDays);
    final todayDate = DateUtils.dateOnly(t);
    final monthEndDate = DateTime(month.year, month.month, daysInMonth);

    final actualMonthExpenses = entries
        .where(
          (e) =>
              FinancialCalculations.isActualExpense(e, now: t) &&
              e.date.year == month.year &&
              e.date.month == month.month,
        )
        .toList();

    var actualRecurring = 0;
    final variableEntries = <Entry>[];
    final activeDays = <int>{};
    final recordedSeriesIdsThisMonth = <String>{};

    for (final e in actualMonthExpenses) {
      activeDays.add(e.date.day);
      if (e.seriesId != null || e.isSeriesRoot) {
        actualRecurring += e.amountPaise;
        recordedSeriesIdsThisMonth.add(e.seriesId ?? e.id);
      } else {
        variableEntries.add(e);
      }
    }

    // Separate unusual one-time spikes from typical variable spending.
    var unusualOneTime = 0;
    var actualVariable = 0;
    if (variableEntries.length >= 4) {
      final amounts = variableEntries.map((e) => e.amountPaise).toList()
        ..sort();
      final median = amounts[amounts.length ~/ 2];
      final spikeThreshold = math.max(median * 3, 1);
      for (final e in variableEntries) {
        if (e.amountPaise > spikeThreshold &&
            e.amountPaise > (actualMonthExpenses.fold(0, (s, x) => s + x.amountPaise) * 0.35)) {
          unusualOneTime += e.amountPaise;
        } else {
          actualVariable += e.amountPaise;
        }
      }
    } else {
      for (final e in variableEntries) {
        actualVariable += e.amountPaise;
      }
    }

    final actualTotal = actualRecurring + actualVariable + unusualOneTime;

    // Collect unpaid upcoming recurring commitments for the rest of this month,
    // excluding series already recorded for the upcoming occurrence window.
    final upcoming = <UpcomingCommitment>[];
    for (final e in entries) {
      if (e.isDeleted || !e.isSeriesRoot || e.type != EntryType.expense) {
        continue;
      }
      final nextDate = _nextOccurrenceInMonth(
        root: e,
        afterDate: todayDate,
        monthEnd: monthEndDate,
        recordedSeriesIds: recordedSeriesIdsThisMonth,
      );
      if (nextDate != null) {
        upcoming.add(
          UpcomingCommitment(
            seriesRootId: e.id,
            name: e.data.name ?? e.data.category ?? 'Recurring expense',
            category: e.data.category ?? 'Other',
            amountPaise: e.amountPaise,
            dueDate: nextDate,
          ),
        );
      }
    }
    upcoming.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final unpaidUpcoming = upcoming.fold(0, (s, c) => s + c.amountPaise);

    // Budget & pace
    final resolvedBudget = resolveMonthBudgets(budgets, month);
    final budgetLimit = resolvedBudget.overall?.limitPaise;

    // Data sufficiency rules (never treat 3–5 days alone as sufficient).
    final eligibleHistory = HistoricalComparisonEngine.eligibleCompletedMonths(
      history,
    );
    final ForecastSufficiency sufficiency;
    String? insufficientReason;
    if (elapsedDays < minElapsedDaysWithHistory ||
        (eligibleHistory.isEmpty &&
            (elapsedDays < minElapsedDaysWithoutHistory ||
                activeDays.length < minActiveDaysWithoutHistory))) {
      sufficiency = ForecastSufficiency.insufficient;
      insufficientReason = eligibleHistory.isEmpty
          ? 'Record at least $minElapsedDaysWithoutHistory days across $minActiveDaysWithoutHistory+ active days to unlock spending forecasts.'
          : 'At least $minElapsedDaysWithHistory days of current-month activity are needed for a reliable estimate.';
    } else if (elapsedDays < 10 || eligibleHistory.isEmpty) {
      sufficiency = ForecastSufficiency.preliminary;
    } else {
      sufficiency = ForecastSufficiency.sufficient;
    }

    // Estimate remaining variable daily spend blending current pace with
    // typical historical *variable* daily average (excluding recurring & spikes).
    final currentDailyVar = actualVariable / elapsedDays;
    double blendedDailyVar = currentDailyVar;
    final histDailyVar = _historicalTypicalVariableDailyPaise(
      entries: entries,
      eligibleHistory: eligibleHistory,
      now: t,
    );
    if (histDailyVar != null) {
      final weight = (elapsedDays / daysInMonth).clamp(0.45, 0.85);
      blendedDailyVar =
          currentDailyVar * weight + histDailyVar * (1 - weight);
    }

    final estRemainingVar = sufficiency == ForecastSufficiency.insufficient
        ? 0
        : (blendedDailyVar * remainingDays).round();
    final projectedTotal = actualTotal + estRemainingVar + unpaidUpcoming;

    // Spending pace (adjusted for recurring payments already settled).
    final SpendingPaceStatus paceStatus;
    final String paceExplanation;
    if (budgetLimit == null || budgetLimit <= 0) {
      paceStatus = SpendingPaceStatus.noBudget;
      paceExplanation =
          'Set a monthly budget to track whether your spending pace is on track.';
    } else {
      final nonRecurringBudget = math.max(
        1,
        budgetLimit - actualRecurring - unpaidUpcoming,
      );
      final variableConsumedRatio =
          (actualVariable + unusualOneTime) / nonRecurringBudget;
      final monthRatio = elapsedDays / daysInMonth;
      final projectedOver = projectedTotal > budgetLimit;
      if (variableConsumedRatio > monthRatio + 0.12) {
        paceStatus = SpendingPaceStatus.faster;
        paceExplanation =
            'Daily spending is running ahead of the month’s elapsed pace.';
      } else if (variableConsumedRatio < monthRatio - 0.12) {
        paceStatus = SpendingPaceStatus.slower;
        paceExplanation = projectedOver
            ? 'Variable spending so far is slower than pace, though upcoming bills or typical monthly run-rate push the month-end estimate over budget.'
            : 'Variable spending so far is slower than the month’s elapsed pace.';
      } else {
        paceStatus = SpendingPaceStatus.onTrack;
        paceExplanation = projectedOver
            ? 'Variable spending so far is on pace, though scheduled bills or historical run-rate push projected month-end total over budget.'
            : 'Your variable spending matches the elapsed days in the month.';
      }
    }

    // Build day-by-day cumulative curves for visual Forecast chart.
    final dailyActual = List<int>.filled(elapsedDays, 0);
    for (final e in actualMonthExpenses) {
      final idx = (e.date.day - 1).clamp(0, elapsedDays - 1);
      dailyActual[idx] += e.amountPaise;
    }
    final actualCum = <int>[];
    var running = 0;
    for (final d in dailyActual) {
      running += d;
      actualCum.add(running);
    }

    final projectedCum = <int>[running];
    if (sufficiency != ForecastSufficiency.insufficient && remainingDays > 0) {
      final dailyStep = (estRemainingVar + unpaidUpcoming) / remainingDays;
      for (var i = 1; i <= remainingDays; i++) {
        projectedCum.add((running + dailyStep * i).round());
      }
    }

    // Estimated daily flexible allowance (only when a monthly budget exists).
    final int? dailyAllowance;
    if (budgetLimit == null || budgetLimit <= 0) {
      dailyAllowance = null;
    } else if (remainingDays <= 0) {
      dailyAllowance = 0;
    } else {
      final flexibleRemaining =
          (budgetLimit - actualTotal) - unpaidUpcoming;
      dailyAllowance = flexibleRemaining <= 0
          ? 0
          : flexibleRemaining ~/ remainingDays;
    }

    final assumptions = <String>[
      'Actuals exclude transfers, deleted rows, and future-dated entries.',
      'Recurring payments and unusual one-time spikes are separated from daily variable spend.',
      if (histDailyVar != null)
        'Remaining variable spend blends your current-month pace with typical historical variable spending (excluding recurring bills and spikes).',
      if (unpaidUpcoming > 0)
        'Includes ${Money.format(unpaidUpcoming)} in upcoming recurring commitments this month.',
      if (dailyAllowance != null)
        'Daily allowance is a budget estimate, not a guarantee of overall financial safety.',
    ];

    return MonthForecast(
      month: month,
      sufficiency: sufficiency,
      insufficientReason: insufficientReason,
      elapsedDays: elapsedDays,
      daysInMonth: daysInMonth,
      remainingDays: remainingDays,
      actualTotalPaise: actualTotal,
      actualRecurringPaise: actualRecurring,
      actualVariablePaise: actualVariable,
      unusualOneTimePaise: unusualOneTime,
      estimatedRemainingVariablePaise: estRemainingVar,
      unpaidUpcomingRecurringPaise: unpaidUpcoming,
      upcomingCommitments: upcoming,
      projectedMonthEndPaise: projectedTotal,
      budgetLimitPaise: budgetLimit,
      paceStatus: paceStatus,
      paceExplanation: paceExplanation,
      dailyFlexibleAllowancePaise: dailyAllowance,
      actualCumulativeByDay: actualCum,
      projectedCumulativeByDay: projectedCum,
      assumptions: assumptions,
    );
  }

  static double? _historicalTypicalVariableDailyPaise({
    required List<Entry> entries,
    required List<MonthlyHistoryPoint> eligibleHistory,
    required DateTime now,
  }) {
    if (eligibleHistory.isEmpty) return null;
    final eligibleKeys = {
      for (final p in eligibleHistory) (p.month.year, p.month.month),
    };
    final perMonthVar = <(int, int), List<int>>{};
    for (final e in entries) {
      if (!FinancialCalculations.isActualExpense(e, now: now)) continue;
      if (e.seriesId != null || e.isSeriesRoot) continue;
      final key = (e.date.year, e.date.month);
      if (!eligibleKeys.contains(key)) continue;
      perMonthVar.putIfAbsent(key, () => []).add(e.amountPaise);
    }
    if (perMonthVar.isEmpty) return null;

    var totalDaily = 0.0;
    var count = 0;
    for (final entry in perMonthVar.entries) {
      final amounts = entry.value..sort();
      final totalMonth = amounts.fold(0, (s, v) => s + v);
      var cleaned = totalMonth;
      if (amounts.length >= 4) {
        final median = amounts[amounts.length ~/ 2];
        final spikeThreshold = math.max(median * 3, 1);
        for (final a in amounts) {
          if (a > spikeThreshold && a > totalMonth * 0.35) {
            cleaned -= a;
          }
        }
      }
      final days = DateUtils.getDaysInMonth(entry.key.$1, entry.key.$2);
      totalDaily += cleaned / days;
      count++;
    }
    return count == 0 ? null : totalDaily / count;
  }

  static DateTime? _nextOccurrenceInMonth({
    required Entry root,
    required DateTime afterDate,
    required DateTime monthEnd,
    required Set<String> recordedSeriesIds,
  }) {
    final repeat = root.data.repeat;
    if (repeat == null) return null;
    var cursor = DateUtils.dateOnly(root.date);
    // Advance until strictly after [afterDate] or past [monthEnd].
    var guard = 0;
    while (!cursor.isAfter(afterDate) && !cursor.isAfter(monthEnd) && guard < 400) {
      guard++;
      cursor = switch (repeat.unit) {
        RepeatUnit.day => cursor.add(Duration(days: repeat.every)),
        RepeatUnit.week => cursor.add(Duration(days: 7 * repeat.every)),
        RepeatUnit.month => DateTime(
          cursor.year,
          cursor.month + repeat.every,
          math.min(
            root.date.day,
            DateUtils.getDaysInMonth(
              cursor.year,
              cursor.month + repeat.every,
            ),
          ),
        ),
        RepeatUnit.year => DateTime(
          cursor.year + repeat.every,
          cursor.month,
          math.min(
            root.date.day,
            DateUtils.getDaysInMonth(
              cursor.year + repeat.every,
              cursor.month,
            ),
          ),
        ),
      };
    }
    if (cursor.isAfter(monthEnd) || !cursor.isAfter(afterDate)) return null;
    // Prevent double-counting monthly series already recorded this month.
    if (repeat.unit == RepeatUnit.month &&
        recordedSeriesIds.contains(root.id)) {
      return null;
    }
    return cursor;
  }
}
