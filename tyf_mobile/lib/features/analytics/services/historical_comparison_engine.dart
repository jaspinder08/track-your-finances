import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/money.dart';
import '../../budgets/data/budget_repository.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import 'financial_calculations.dart';

enum HistoricalRange {
  last3Months('3M'),
  last6Months('6M'),
  last12Months('12M'),
  currentYear('YTD'),
  allHistory('All'),
  custom('Custom');

  const HistoricalRange(this.label);
  final String label;
}

enum HistoryMetric {
  expenses('Expenses'),
  income('Income'),
  netSavings('Net Savings'),
  savingsRate('Savings Rate'),
  budgetUtilization('Budget %'),
  transactionCount('Tx Count');

  const HistoryMetric(this.label);
  final String label;
}

enum ComparisonBenchmark {
  previousMonth('Previous month'),
  lowestExpense('Lowest expense month'),
  highestExpense('Highest expense month'),
  highestSavings('Highest savings month'),
  historicalAverage('Historical average'),
  historicalMedian('Historical median'),
  sameMonthLastYear('Same month last year'),
  customMonth('Custom month');

  const ComparisonBenchmark(this.label);
  final String label;
}

@immutable
class MonthlyHistoryPoint {
  const MonthlyHistoryPoint({
    required this.month,
    required this.incomePaise,
    required this.expensePaise,
    required this.budgetLimitPaise,
    required this.txCount,
    required this.activeDays,
    required this.isCompleted,
    required this.isLikelyComplete,
    required this.categoryTotals,
  });

  final DateTime month;
  final int incomePaise;
  final int expensePaise;
  final int? budgetLimitPaise;
  final int txCount;
  final int activeDays;
  final bool isCompleted;
  final bool isLikelyComplete;
  final Map<String, int> categoryTotals;

  int get netSavingsPaise =>
      FinancialCalculations.netSavings(incomePaise, expensePaise);

  double? get savingsRate =>
      FinancialCalculations.savingsRate(incomePaise, netSavingsPaise);

  double? get budgetUtilization =>
      budgetLimitPaise == null || budgetLimitPaise! <= 0
      ? null
      : (expensePaise / budgetLimitPaise!) * 100;

  double valueFor(HistoryMetric metric) => switch (metric) {
    HistoryMetric.expenses => expensePaise.toDouble(),
    HistoryMetric.income => incomePaise.toDouble(),
    HistoryMetric.netSavings => netSavingsPaise.toDouble(),
    HistoryMetric.savingsRate => (savingsRate ?? 0) * 100,
    HistoryMetric.budgetUtilization => budgetUtilization ?? 0,
    HistoryMetric.transactionCount => txCount.toDouble(),
  };

  bool hasValueFor(HistoryMetric metric) => switch (metric) {
    HistoryMetric.budgetUtilization => budgetUtilization != null,
    HistoryMetric.savingsRate => savingsRate != null,
    _ => txCount > 0,
  };
}

@immutable
class CategoryDelta {
  const CategoryDelta({
    required this.category,
    required this.primaryPaise,
    required this.comparisonPaise,
    required this.deltaPaise,
    required this.percentChange,
    required this.shareOfGrossIncreases,
  });

  final String category;
  final int primaryPaise;
  final int comparisonPaise;
  final int deltaPaise;
  final double? percentChange;

  /// Share (0..1) of total gross category increases when [deltaPaise] > 0.
  final double shareOfGrossIncreases;
}

@immutable
class SmartMonthComparison {
  const SmartMonthComparison({
    required this.primaryMonth,
    required this.benchmark,
    required this.comparisonLabel,
    required this.comparisonMonth,
    required this.isPartialNormalized,
    required this.elapsedDays,
    required this.primaryExpensePaise,
    required this.comparisonExpensePaise,
    required this.primaryIncomePaise,
    required this.comparisonIncomePaise,
    required this.categoryDeltas,
    required this.grossIncreasesPaise,
    required this.grossDecreasesPaise,
    required this.headlineInsight,
    required this.attributionInsight,
    required this.coverageNote,
  });

  final DateTime primaryMonth;
  final ComparisonBenchmark benchmark;
  final String comparisonLabel;
  final DateTime? comparisonMonth;
  final bool isPartialNormalized;
  final int elapsedDays;
  final int primaryExpensePaise;
  final int comparisonExpensePaise;
  final int primaryIncomePaise;
  final int comparisonIncomePaise;
  final List<CategoryDelta> categoryDeltas;
  final int grossIncreasesPaise;
  final int grossDecreasesPaise;
  final String headlineInsight;
  final String? attributionInsight;
  final String? coverageNote;

  int get expenseDeltaPaise => primaryExpensePaise - comparisonExpensePaise;
  double? get expensePercentChange => FinancialCalculations.percentChange(
    primaryExpensePaise,
    comparisonExpensePaise,
  );
}

@immutable
class CumulativeSpendSeries {
  const CumulativeSpendSeries({
    required this.primaryMonth,
    required this.comparisonLabel,
    required this.primaryCumulativePaise,
    required this.comparisonCumulativePaise,
    required this.stoppedAtDay,
    required this.daysInPrimaryMonth,
    required this.observation,
  });

  final DateTime primaryMonth;
  final String comparisonLabel;

  /// Index 0 = Day 1, length == [stoppedAtDay]. Never extends into future days.
  final List<int> primaryCumulativePaise;

  /// Length == [daysInPrimaryMonth] (or min length if comparing shorter month).
  final List<int> comparisonCumulativePaise;
  final int stoppedAtDay;
  final int daysInPrimaryMonth;
  final String? observation;
}

class HistoricalComparisonEngine {
  const HistoricalComparisonEngine._();

  static const int minCompletedMonthTxCount = 3;
  static const int minCompletedMonthActiveDays = 2;

  /// Builds monthly summaries across all active history up to [currentMonth],
  /// never treating future months or pre-tracking gaps as zero-expense records.
  static List<MonthlyHistoryPoint> buildMonthlyHistory(
    List<Entry> entries,
    List<CategoryBudget> budgets, {
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final currentMonth = DateTime(t.year, t.month);
    final actuals = entries
        .where((e) => FinancialCalculations.isActualCashflow(e, now: t))
        .toList();
    if (actuals.isEmpty) return const [];

    DateTime earliest = currentMonth;
    for (final e in actuals) {
      final m = DateTime(e.date.year, e.date.month);
      if (m.isBefore(earliest)) earliest = m;
    }

    final byMonth = <DateTime, List<Entry>>{};
    for (final e in actuals) {
      final m = DateTime(e.date.year, e.date.month);
      (byMonth[m] ??= []).add(e);
    }

    final points = <MonthlyHistoryPoint>[];
    for (
      var m = earliest;
      !m.isAfter(currentMonth);
      m = DateTime(m.year, m.month + 1)
    ) {
      final list = byMonth[m] ?? const <Entry>[];
      // Do not treat completely empty months between active months as ₹0 months.
      if (list.isEmpty && m.isBefore(currentMonth)) continue;

      var inc = 0;
      var exp = 0;
      final days = <int>{};
      final cats = <String, int>{};
      for (final e in list) {
        days.add(e.date.day);
        if (e.type == EntryType.income) {
          inc += e.amountPaise;
        } else if (e.type == EntryType.expense) {
          exp += e.amountPaise;
          final c = e.data.category ?? 'Other';
          cats[c] = (cats[c] ?? 0) + e.amountPaise;
        }
      }

      final resolved = resolveMonthBudgets(budgets, m);
      final isCompleted = m.isBefore(currentMonth);
      final isLikelyComplete =
          isCompleted &&
          (list.length >= minCompletedMonthTxCount ||
              days.length >= minCompletedMonthActiveDays);

      points.add(
        MonthlyHistoryPoint(
          month: m,
          incomePaise: inc,
          expensePaise: exp,
          budgetLimitPaise: resolved.overall?.limitPaise,
          txCount: list.length,
          activeDays: days.length,
          isCompleted: isCompleted,
          isLikelyComplete: isLikelyComplete,
          categoryTotals: cats,
        ),
      );
    }
    return points;
  }

  /// Eligible completed months for min/max/average/median benchmarks.
  static List<MonthlyHistoryPoint> eligibleCompletedMonths(
    List<MonthlyHistoryPoint> all,
  ) {
    final likely = all
        .where((p) => p.isCompleted && p.isLikelyComplete && p.expensePaise > 0)
        .toList();
    if (likely.isNotEmpty) return likely;
    return all.where((p) => p.isCompleted && p.txCount > 0).toList();
  }

  static List<MonthlyHistoryPoint> filterByRange(
    List<MonthlyHistoryPoint> all,
    HistoricalRange range, {
    DateTimeRange? customRange,
    DateTime? now,
  }) {
    if (all.isEmpty) return const [];
    final t = now ?? DateTime.now();
    final cur = DateTime(t.year, t.month);
    return switch (range) {
      HistoricalRange.last3Months =>
        all
            .where((p) => !p.month.isBefore(DateTime(cur.year, cur.month - 2)))
            .toList(),
      HistoricalRange.last6Months =>
        all
            .where((p) => !p.month.isBefore(DateTime(cur.year, cur.month - 5)))
            .toList(),
      HistoricalRange.last12Months =>
        all
            .where((p) => !p.month.isBefore(DateTime(cur.year, cur.month - 11)))
            .toList(),
      HistoricalRange.currentYear =>
        all.where((p) => p.month.year == cur.year).toList(),
      HistoricalRange.allHistory => all,
      HistoricalRange.custom => () {
        if (customRange == null) return all;
        final s = DateTime(customRange.start.year, customRange.start.month);
        final e = DateTime(customRange.end.year, customRange.end.month);
        return all
            .where((p) => !p.month.isBefore(s) && !p.month.isAfter(e))
            .toList();
      }(),
    };
  }

  static double averageForMetric(
    List<MonthlyHistoryPoint> points,
    HistoryMetric metric,
  ) {
    final valid = points.where((p) => p.hasValueFor(metric)).toList();
    if (valid.isEmpty) return 0;
    final sum = valid.fold<double>(0, (s, p) => s + p.valueFor(metric));
    return sum / valid.length;
  }

  static int medianExpense(List<MonthlyHistoryPoint> eligible) {
    if (eligible.isEmpty) return 0;
    final sorted = eligible.map((e) => e.expensePaise).toList()..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return ((sorted[mid - 1] + sorted[mid]) / 2).round();
  }

  static MonthlyHistoryPoint? benchmarkMonth(
    List<MonthlyHistoryPoint> eligible,
    ComparisonBenchmark benchmark, {
    required DateTime primaryMonth,
    DateTime? customMonth,
  }) {
    if (eligible.isEmpty &&
        benchmark != ComparisonBenchmark.previousMonth &&
        benchmark != ComparisonBenchmark.customMonth &&
        benchmark != ComparisonBenchmark.sameMonthLastYear) {
      return null;
    }
    return switch (benchmark) {
      ComparisonBenchmark.previousMonth =>
        eligible
            .where(
              (p) =>
                  p.month ==
                  DateTime(primaryMonth.year, primaryMonth.month - 1),
            )
            .firstOrNull,
      ComparisonBenchmark.lowestExpense =>
        (List.of(eligible)
              ..sort((a, b) => a.expensePaise.compareTo(b.expensePaise)))
            .firstOrNull,
      ComparisonBenchmark.highestExpense =>
        (List.of(eligible)
              ..sort((a, b) => b.expensePaise.compareTo(a.expensePaise)))
            .firstOrNull,
      ComparisonBenchmark.highestSavings =>
        (List.of(eligible)
              ..sort((a, b) => b.netSavingsPaise.compareTo(a.netSavingsPaise)))
            .firstOrNull,
      ComparisonBenchmark.sameMonthLastYear =>
        eligible
            .where(
              (p) =>
                  p.month ==
                  DateTime(primaryMonth.year - 1, primaryMonth.month),
            )
            .firstOrNull,
      ComparisonBenchmark.customMonth =>
        customMonth == null
            ? null
            : eligible
                  .where(
                    (p) =>
                        p.month ==
                        DateTime(customMonth.year, customMonth.month),
                  )
                  .firstOrNull,
      ComparisonBenchmark.historicalAverage ||
      ComparisonBenchmark.historicalMedian => null,
    };
  }

  /// Computes a smart month-to-month or month-to-benchmark comparison with
  /// equivalent-day normalization for ongoing months and category attribution.
  static SmartMonthComparison? compareMonth({
    required List<Entry> entries,
    required List<MonthlyHistoryPoint> allHistory,
    required DateTime primaryMonth,
    required ComparisonBenchmark benchmark,
    DateTime? customComparisonMonth,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final currentMonth = DateTime(t.year, t.month);
    final m = DateTime(primaryMonth.year, primaryMonth.month);
    final isOngoing = m == currentMonth;
    final daysInPrimary = DateUtils.getDaysInMonth(m.year, m.month);
    final elapsedDays = isOngoing ? t.day.clamp(1, daysInPrimary) : daysInPrimary;

    final actuals = entries
        .where((e) => FinancialCalculations.isActualCashflow(e, now: t))
        .toList();

    Map<String, int> catsInWindow(DateTime month, int maxDay) {
      final out = <String, int>{};
      for (final e in actuals) {
        if (e.type != EntryType.expense) continue;
        if (e.date.year != month.year || e.date.month != month.month) continue;
        if (e.date.day > maxDay) continue;
        final c = e.data.category ?? 'Other';
        out[c] = (out[c] ?? 0) + e.amountPaise;
      }
      return out;
    }

    (int inc, int exp) totalsInWindow(DateTime month, int maxDay) {
      var inc = 0;
      var exp = 0;
      for (final e in actuals) {
        if (e.date.year != month.year || e.date.month != month.month) continue;
        if (e.date.day > maxDay) continue;
        if (e.type == EntryType.income) inc += e.amountPaise;
        if (e.type == EntryType.expense) exp += e.amountPaise;
      }
      return (inc, exp);
    }

    final (primInc, primExp) = totalsInWindow(m, elapsedDays);
    final primCats = catsInWindow(m, elapsedDays);

    final eligible = eligibleCompletedMonths(allHistory);
    DateTime? compMonth;
    String compLabel;
    int compInc = 0;
    int compExp = 0;
    Map<String, int> compCats = {};

    if (benchmark == ComparisonBenchmark.historicalAverage ||
        benchmark == ComparisonBenchmark.historicalMedian) {
      if (eligible.isEmpty) return null;
      compLabel = benchmark.label;
      if (benchmark == ComparisonBenchmark.historicalAverage) {
        compExp = averageForMetric(eligible, HistoryMetric.expenses).round();
        compInc = averageForMetric(eligible, HistoryMetric.income).round();
      } else {
        compExp = medianExpense(eligible);
        compInc = (eligible.map((e) => e.incomePaise).reduce((a, b) => a + b) /
                eligible.length)
            .round();
      }
      final catSums = <String, int>{};
      for (final p in eligible) {
        for (final entry in p.categoryTotals.entries) {
          catSums[entry.key] = (catSums[entry.key] ?? 0) + entry.value;
        }
      }
      compCats = {
        for (final e in catSums.entries)
          e.key: (e.value / eligible.length).round(),
      };
    } else {
      final candidate = benchmarkMonth(
        allHistory.where((p) => p.txCount > 0 && p.month != m).toList(),
        benchmark,
        primaryMonth: m,
        customMonth: customComparisonMonth,
      );
      if (candidate == null) return null;
      compMonth = candidate.month;
      compLabel = DateFormat('MMMM y').format(compMonth);
      final maxCompDay = isOngoing
          ? math.min(
              elapsedDays,
              DateUtils.getDaysInMonth(compMonth.year, compMonth.month),
            )
          : DateUtils.getDaysInMonth(compMonth.year, compMonth.month);
      final (cInc, cExp) = totalsInWindow(compMonth, maxCompDay);
      compInc = cInc;
      compExp = cExp;
      compCats = catsInWindow(compMonth, maxCompDay);
    }

    final allCats = <String>{...primCats.keys, ...compCats.keys};
    var grossIncreases = 0;
    var grossDecreases = 0;
    final rawDeltas = <({String cat, int p, int c, int d})>[];
    for (final cat in allCats) {
      final pVal = primCats[cat] ?? 0;
      final cVal = compCats[cat] ?? 0;
      final d = pVal - cVal;
      if (d > 0) grossIncreases += d;
      if (d < 0) grossDecreases += -d;
      rawDeltas.add((cat: cat, p: pVal, c: cVal, d: d));
    }
    rawDeltas.sort((a, b) => b.d.abs().compareTo(a.d.abs()));

    final deltas = [
      for (final r in rawDeltas)
        CategoryDelta(
          category: r.cat,
          primaryPaise: r.p,
          comparisonPaise: r.c,
          deltaPaise: r.d,
          percentChange: FinancialCalculations.percentChange(r.p, r.c),
          shareOfGrossIncreases: r.d > 0 && grossIncreases > 0
              ? r.d / grossIncreases
              : 0,
        ),
    ];

    final netDiff = primExp - compExp;
    final topDrivers = deltas.where((d) => d.deltaPaise > 0).take(2).toList();
    String? attribution;
    if (deltas.length > 1) {
      if (netDiff > 0 && topDrivers.isNotEmpty) {
        final names = topDrivers.map((d) => d.category).join(' and ');
        final sumTop = topDrivers.fold(0, (s, d) => s + d.deltaPaise);
        attribution =
            '$names contributed ${Money.format(sumTop)} to your higher spending compared with $compLabel.';
      } else if (netDiff < 0) {
        final topDrop = deltas.where((d) => d.deltaPaise < 0).firstOrNull;
        if (topDrop != null) {
          attribution =
              '${topDrop.category} decreased the most (${Money.format(-topDrop.deltaPaise)} less) compared with $compLabel.';
        }
      }
    }

    final headline = netDiff == 0
        ? 'Your spending matched $compLabel.'
        : netDiff > 0
        ? 'You spent ${Money.format(netDiff)} more than $compLabel.'
        : 'You spent ${Money.format(-netDiff)} less than $compLabel.';

    final incompleteUsed = allHistory
        .where((p) => p.isCompleted && !p.isLikelyComplete)
        .isNotEmpty;
    final coverageNote = isOngoing
        ? 'Comparing days 1–$elapsedDays based on available recorded transactions.'
        : incompleteUsed
        ? 'Based on available recorded transactions.'
        : null;

    return SmartMonthComparison(
      primaryMonth: m,
      benchmark: benchmark,
      comparisonLabel: compLabel,
      comparisonMonth: compMonth,
      isPartialNormalized: isOngoing,
      elapsedDays: elapsedDays,
      primaryExpensePaise: primExp,
      comparisonExpensePaise: compExp,
      primaryIncomePaise: primInc,
      comparisonIncomePaise: compInc,
      categoryDeltas: deltas,
      grossIncreasesPaise: grossIncreases,
      grossDecreasesPaise: grossDecreases,
      headlineInsight: headline,
      attributionInsight: attribution,
      coverageNote: coverageNote,
    );
  }

  /// Builds cumulative daily spending curves (Day 1..N) stopping actuals at [now].
  static CumulativeSpendSeries buildCumulativeSeries({
    required List<Entry> entries,
    required List<MonthlyHistoryPoint> allHistory,
    required DateTime primaryMonth,
    required ComparisonBenchmark benchmark,
    DateTime? customComparisonMonth,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final currentMonth = DateTime(t.year, t.month);
    final m = DateTime(primaryMonth.year, primaryMonth.month);
    final daysInPrimary = DateUtils.getDaysInMonth(m.year, m.month);
    final stoppedAtDay = m == currentMonth
        ? t.day.clamp(1, daysInPrimary)
        : (m.isAfter(currentMonth) ? 0 : daysInPrimary);

    final actuals = entries
        .where((e) => FinancialCalculations.isActualExpense(e, now: t))
        .toList();

    List<int> dailyCumulativeForMonth(DateTime month, int maxDays) {
      final daysInM = DateUtils.getDaysInMonth(month.year, month.month);
      final byDay = List<int>.filled(maxDays, 0);
      for (final e in actuals) {
        if (e.date.year != month.year || e.date.month != month.month) continue;
        final idx = e.date.day - 1;
        if (idx >= 0 && idx < maxDays && e.date.day <= daysInM) {
          byDay[idx] += e.amountPaise;
        }
      }
      final cum = <int>[];
      var running = 0;
      for (var i = 0; i < maxDays; i++) {
        running += byDay[i];
        cum.add(running);
      }
      return cum;
    }

    final primarySeries = stoppedAtDay == 0
        ? const <int>[]
        : dailyCumulativeForMonth(m, stoppedAtDay);

    final eligible = eligibleCompletedMonths(allHistory);
    String compLabel = benchmark.label;
    List<int> compSeries = const [];

    if (benchmark == ComparisonBenchmark.historicalAverage) {
      if (eligible.isNotEmpty) {
        final avgDaily = List<int>.filled(daysInPrimary, 0);
        for (final p in eligible) {
          final s = dailyCumulativeForMonth(p.month, daysInPrimary);
          for (var i = 0; i < daysInPrimary; i++) {
            avgDaily[i] += s[i];
          }
        }
        compSeries = [
          for (final sum in avgDaily) (sum / eligible.length).round(),
        ];
      }
    } else {
      final candidate = benchmarkMonth(
        allHistory.where((p) => p.txCount > 0 && p.month != m).toList(),
        benchmark,
        primaryMonth: m,
        customMonth: customComparisonMonth,
      );
      if (candidate != null) {
        compLabel = DateFormat('MMM y').format(candidate.month);
        compSeries = dailyCumulativeForMonth(candidate.month, daysInPrimary);
      }
    }

    String? observation;
    if (primarySeries.isNotEmpty && compSeries.isNotEmpty) {
      final idx = primarySeries.length - 1;
      final diff = primarySeries[idx] - compSeries[idx];
      if (diff > 0) {
        observation =
            'By day ${idx + 1}, spending is ₹${(diff / 100).round()} above $compLabel.';
      } else if (diff < 0) {
        observation =
            'By day ${idx + 1}, spending is ₹${(-diff / 100).round()} below $compLabel.';
      }
    }

    return CumulativeSpendSeries(
      primaryMonth: m,
      comparisonLabel: compLabel,
      primaryCumulativePaise: primarySeries,
      comparisonCumulativePaise: compSeries,
      stoppedAtDay: stoppedAtDay,
      daysInPrimaryMonth: daysInPrimary,
      observation: observation,
    );
  }

  /// Counts how many consecutive completed months net savings increased.
  static int consecutiveSavingsIncreaseMonths(List<MonthlyHistoryPoint> all) {
    final completed = all.where((p) => p.isCompleted && p.txCount > 0).toList();
    if (completed.length < 2) return 0;
    var streak = 0;
    for (var i = completed.length - 1; i >= 1; i--) {
      if (completed[i].netSavingsPaise > completed[i - 1].netSavingsPaise) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }
}
