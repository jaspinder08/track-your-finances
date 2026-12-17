import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../reports/data/month_report.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import '../services/financial_calculations.dart';

/// The span the Analytics tab looks at.
enum AnalyticsPeriod {
  monthly('Monthly'),
  sixMonths('6 Months'),
  yearly('Yearly'),
  custom('Custom');

  const AnalyticsPeriod(this.label);
  final String label;
}

/// One time bucket (day, week, or month) for the bar & trend charts.
@immutable
class ChartBucket {
  const ChartBucket({
    required this.label,
    required this.tooltipLabel,
    required this.income,
    required this.expense,
    required this.hasData,
    this.isFuture = false,
  });

  final String label;
  final String tooltipLabel;
  final int income;
  final int expense;

  /// True when at least one non-deleted entry falls inside this bucket,
  /// distinguishing unrecorded periods from an actual ₹0 net total.
  final bool hasData;
  final bool isFuture;

  int get net => income - expense;
}

/// Everything the Analytics tab shows, worked out from entries.
class AnalyticsData {
  const AnalyticsData({
    required this.period,
    required this.rangeStart,
    required this.rangeEndInclusive,
    required this.effectiveEndInclusive,
    required this.isPartialPeriod,
    required this.income,
    required this.expense,
    required this.previousIncome,
    required this.previousExpense,
    required this.previousSaved,
    required this.previousHasData,
    this.previousFullPeriodHasData = false,
    required this.categories,
    required this.previousCategoryTotals,
    required this.paymentMethods,
    required this.paymentMethodCounts,
    required this.months,
    required this.buckets,
  });

  final AnalyticsPeriod period;
  final DateTime rangeStart;
  final DateTime rangeEndInclusive;
  final DateTime effectiveEndInclusive;
  final bool isPartialPeriod;
  final int income;
  final int expense;

  /// Previous equivalent period totals for accurate deltas.
  final int previousIncome;
  final int previousExpense;
  final int previousSaved;
  final bool previousHasData;
  final bool previousFullPeriodHasData;
  final List<Slice> categories;
  final Map<String, int> previousCategoryTotals;
  final List<Slice> paymentMethods;
  final Map<String, int> paymentMethodCounts;

  /// Income and expense per month, oldest first.
  final List<MonthTotals> months;

  /// Period-adaptive buckets (daily/weekly/monthly) for bar & trend charts.
  final List<ChartBucket> buckets;

  int get saved => FinancialCalculations.netSavings(income, expense);

  int get incomeDelta => income - previousIncome;
  int get expenseDelta => expense - previousExpense;
  int get savedDelta => saved - previousSaved;

  double? get incomeChange =>
      FinancialCalculations.percentChange(income, previousIncome);
  double? get expenseChange =>
      FinancialCalculations.percentChange(expense, previousExpense);

  /// Change in savings vs the previous equivalent period, or null on zero baseline.
  double? get savedChange =>
      FinancialCalculations.percentChange(saved, previousSaved);

  /// Unclamped share of income kept (e.g. -0.20 = -20%, 0.35 = 35%), null if income <= 0.
  double? get savingsRate => FinancialCalculations.savingsRate(income, saved);

  int get savingsRatePercent => ((savingsRate ?? 0) * 100).round();

  String? get mostFrequentPaymentMethod {
    if (paymentMethodCounts.isEmpty) return null;
    return (paymentMethodCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  ({String category, int deltaPaise})? get highestIncreasingCategory {
    String? best;
    var bestDelta = 0;
    for (final c in categories) {
      final prev = previousCategoryTotals[c.name] ?? 0;
      final d = c.paise - prev;
      if (d > bestDelta) {
        bestDelta = d;
        best = c.name;
      }
    }
    return best == null ? null : (category: best, deltaPaise: bestDelta);
  }

  ({String category, int deltaPaise})? get highestDecreasingCategory {
    String? best;
    var bestDrop = 0;
    final allCats = <String>{
      for (final c in categories) c.name,
      ...previousCategoryTotals.keys,
    };
    final currentMap = {for (final c in categories) c.name: c.paise};
    for (final name in allCats) {
      final curr = currentMap[name] ?? 0;
      final prev = previousCategoryTotals[name] ?? 0;
      final drop = prev - curr;
      if (drop > bestDrop) {
        bestDrop = drop;
        best = name;
      }
    }
    return best == null ? null : (category: best, deltaPaise: -bestDrop);
  }

  String get previousPeriodLabel => switch (period) {
    AnalyticsPeriod.monthly => 'prior month',
    AnalyticsPeriod.sixMonths => 'prior 6 months',
    AnalyticsPeriod.yearly => 'prior year',
    AnalyticsPeriod.custom => 'prior period',
  };

  /// Formatted span string for display beneath the tabs.
  String get rangeLabel => switch (period) {
    AnalyticsPeriod.monthly => DateFormat('MMMM y').format(rangeStart),
    AnalyticsPeriod.sixMonths =>
      '${DateFormat('MMM y').format(rangeStart)} – ${DateFormat('MMM y').format(rangeEndInclusive)}',
    AnalyticsPeriod.yearly => '${rangeStart.year}',
    AnalyticsPeriod.custom =>
      rangeStart.year == rangeEndInclusive.year
          ? '${DateFormat('d MMM').format(rangeStart)} – ${DateFormat('d MMM y').format(rangeEndInclusive)}'
          : '${DateFormat('d MMM y').format(rangeStart)} – ${DateFormat('d MMM y').format(rangeEndInclusive)}',
  };

  bool get isEmpty => income == 0 && expense == 0;

  /// Distinct years present in non-deleted entries (plus [now.year]), newest first.
  static List<int> availableYears(List<Entry> entries, {DateTime? now}) {
    final currentYear = (now ?? DateTime.now()).year;
    final years = <int>{currentYear};
    for (final e in entries) {
      if (!e.isDeleted && e.date.year <= currentYear) {
        years.add(e.date.year);
      }
    }
    return years.toList()..sort((a, b) => b.compareTo(a));
  }

  /// Rounds a max rupee value up to a clean axis ceiling.
  static double niceAxisMax(double v) {
    if (v <= 0) return 1;
    final mag = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (m * mag >= v) return m * mag;
    }
    return 10 * mag;
  }

  /// Compact axis tick label in rupees (e.g. `12k`, `1.5L`).
  static String formatAxisRupees(double rupees) => rupees >= 100000
      ? '${(rupees / 100000).toStringAsFixed(rupees % 100000 == 0 ? 0 : 1)}L'
      : rupees >= 1000
      ? '${(rupees / 1000).toStringAsFixed(rupees % 1000 == 0 ? 0 : 1)}k'
      : rupees.toStringAsFixed(0);

  factory AnalyticsData.compute(
    List<Entry> entries,
    AnalyticsPeriod period, {
    DateTime? now,
    DateTime? selectedMonth,
    int? selectedYear,
    DateTimeRange? customRange,
    String? Function(String name)? emojiFor,
  }) {
    final t = now ?? DateTime.now();
    final currentMonth = DateTime(t.year, t.month);

    final pickedMonth = selectedMonth == null
        ? currentMonth
        : DateTime(selectedMonth.year, selectedMonth.month);
    final safeMonth = pickedMonth.isAfter(currentMonth)
        ? currentMonth
        : pickedMonth;
    final safeYear = (selectedYear ?? t.year).clamp(2000, t.year);

    final DateTime start;
    final DateTime end; // exclusive
    final DateTime prevStart;
    final DateTime rangeEndInclusive;

    switch (period) {
      case AnalyticsPeriod.monthly:
        start = safeMonth;
        end = DateTime(safeMonth.year, safeMonth.month + 1);
        prevStart = DateTime(safeMonth.year, safeMonth.month - 1);
        rangeEndInclusive = DateTime(
          safeMonth.year,
          safeMonth.month,
          DateUtils.getDaysInMonth(safeMonth.year, safeMonth.month),
        );
      case AnalyticsPeriod.sixMonths:
        start = DateTime(t.year, t.month - 5);
        end = DateTime(t.year, t.month + 1);
        prevStart = DateTime(t.year, t.month - 11);
        rangeEndInclusive = DateTime(
          t.year,
          t.month,
          DateUtils.getDaysInMonth(t.year, t.month),
        );
      case AnalyticsPeriod.yearly:
        start = DateTime(safeYear, 1, 1);
        final lastMonthInYear = safeYear == t.year ? t.month : 12;
        end = DateTime(safeYear, lastMonthInYear + 1, 1);
        prevStart = DateTime(safeYear - 1, 1, 1);
        rangeEndInclusive = DateTime(
          safeYear,
          lastMonthInYear,
          DateUtils.getDaysInMonth(safeYear, lastMonthInYear),
        );
      case AnalyticsPeriod.custom:
        final today = DateUtils.dateOnly(t);
        final rawStart = DateUtils.dateOnly(
          customRange?.start ?? DateTime(t.year, t.month, 1),
        );
        final rawEnd = DateUtils.dateOnly(customRange?.end ?? today);
        start = rawStart.isAfter(rawEnd) ? rawEnd : rawStart;
        rangeEndInclusive = rawEnd.isBefore(rawStart) ? rawStart : rawEnd;
        end = DateTime(
          rangeEndInclusive.year,
          rangeEndInclusive.month,
          rangeEndInclusive.day + 1,
        );
        final spanDays = end.difference(start).inDays;
        prevStart = start.subtract(Duration(days: spanDays));
    }

    final bounds = FinancialCalculations.equivalentElapsedBounds(
      start: start,
      endExclusive: end,
      prevStart: prevStart,
      now: t,
    );

    bool within(Entry e, DateTime a, DateTime b) =>
        FinancialCalculations.isActualCashflow(e, now: t) &&
        !e.date.isBefore(a) &&
        e.date.isBefore(b);
    int sum(Iterable<Entry> es, EntryType type) =>
        es.where((e) => e.type == type).fold(0, (s, e) => s + e.amountPaise);

    final inPeriod = entries
        .where((e) => within(e, start, bounds.currentEnd))
        .toList();
    final before = entries
        .where((e) => within(e, prevStart, bounds.prevEnd))
        .toList();
    final income = sum(inPeriod, EntryType.income);
    final expense = sum(inPeriod, EntryType.expense);
    final prevIncome = sum(before, EntryType.income);
    final prevExpense = sum(before, EntryType.expense);

    final previousCategoryTotals = <String, int>{};
    for (final e in before.where((e) => e.type == EntryType.expense)) {
      final c = e.data.category ?? 'Other';
      previousCategoryTotals[c] =
          (previousCategoryTotals[c] ?? 0) + e.amountPaise;
    }

    final paymentMethodCounts = <String, int>{};
    for (final e in inPeriod.where((e) => e.type == EntryType.expense)) {
      final pm = e.data.paymentMethod ?? 'Other';
      paymentMethodCounts[pm] = (paymentMethodCounts[pm] ?? 0) + 1;
    }

    List<Slice> group(String Function(Entry) key, {bool withEmoji = false}) {
      final totals = <String, int>{};
      for (final e in inPeriod.where((e) => e.type == EntryType.expense)) {
        totals[key(e)] = (totals[key(e)] ?? 0) + e.amountPaise;
      }
      return [
        for (final x in totals.entries)
          Slice(
            x.key,
            x.value,
            expense == 0 ? 0 : x.value / expense,
            emoji: withEmoji ? emojiFor?.call(x.key) : null,
          ),
      ]..sort((a, b) => b.paise.compareTo(a.paise));
    }

    final firstMonth = switch (period) {
      AnalyticsPeriod.monthly => DateTime(safeMonth.year, safeMonth.month - 5),
      AnalyticsPeriod.sixMonths => start,
      AnalyticsPeriod.yearly => start,
      AnalyticsPeriod.custom => DateTime(start.year, start.month),
    };
    final lastMonth = switch (period) {
      AnalyticsPeriod.monthly => safeMonth,
      AnalyticsPeriod.sixMonths => currentMonth,
      AnalyticsPeriod.yearly => DateTime(
        safeYear,
        safeYear == t.year ? t.month : 12,
      ),
      AnalyticsPeriod.custom => DateTime(
        rangeEndInclusive.year,
        rangeEndInclusive.month,
      ),
    };

    final months = <MonthTotals>[];
    final monthlyBuckets = <ChartBucket>[];
    for (
      var m = firstMonth;
      !m.isAfter(lastMonth);
      m = DateTime(m.year, m.month + 1)
    ) {
      final mStart = m.isBefore(start) ? start : m;
      final mNext = DateTime(m.year, m.month + 1);
      final mEnd = period == AnalyticsPeriod.custom && mNext.isAfter(end)
          ? end
          : mNext;
      final es = entries.where((e) => within(e, mStart, mEnd)).toList();
      final mInc = sum(es, EntryType.income);
      final mExp = sum(es, EntryType.expense);
      months.add(MonthTotals(m, mInc, mExp));
      monthlyBuckets.add(
        ChartBucket(
          label: DateFormat.MMM().format(m),
          tooltipLabel: DateFormat('MMM y').format(m),
          income: mInc,
          expense: mExp,
          hasData: es.isNotEmpty,
        ),
      );
    }

    final List<ChartBucket> buckets;
    switch (period) {
      case AnalyticsPeriod.monthly:
        buckets = _weeklyBucketsForMonth(
          inPeriod,
          safeMonth.year,
          safeMonth.month,
          today: DateUtils.dateOnly(t),
        );
      case AnalyticsPeriod.sixMonths:
      case AnalyticsPeriod.yearly:
        buckets = monthlyBuckets;
      case AnalyticsPeriod.custom:
        final spanDays = end.difference(start).inDays;
        if (spanDays <= 14) {
          buckets = _dailyBuckets(
            inPeriod,
            start,
            end,
            today: DateUtils.dateOnly(t),
          );
        } else if (spanDays <= 60) {
          buckets = _weeklySpanBuckets(
            inPeriod,
            start,
            end,
            today: DateUtils.dateOnly(t),
          );
        } else {
          buckets = monthlyBuckets;
        }
    }

    final effectiveEndInclusive = bounds.currentEnd.subtract(
      const Duration(days: 1),
    );
    final prevFullHasData =
        before.isNotEmpty || entries.any((e) => within(e, prevStart, start));

    return AnalyticsData(
      period: period,
      rangeStart: start,
      rangeEndInclusive: rangeEndInclusive,
      effectiveEndInclusive: effectiveEndInclusive.isBefore(start)
          ? start
          : effectiveEndInclusive,
      isPartialPeriod: bounds.isPartial,
      income: income,
      expense: expense,
      previousIncome: prevIncome,
      previousExpense: prevExpense,
      previousSaved: prevIncome - prevExpense,
      previousHasData: before.isNotEmpty,
      previousFullPeriodHasData: prevFullHasData,
      categories: group((e) => e.data.category ?? 'Other', withEmoji: true),
      previousCategoryTotals: previousCategoryTotals,
      paymentMethods: group((e) => e.data.paymentMethod ?? 'Other'),
      paymentMethodCounts: paymentMethodCounts,
      months: months,
      buckets: buckets,
    );
  }

  static List<ChartBucket> _weeklyBucketsForMonth(
    List<Entry> inMonth,
    int year,
    int month, {
    required DateTime today,
  }) {
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    final monthAbbr = DateFormat.MMM().format(DateTime(year, month));
    final buckets = <ChartBucket>[];
    var weekIndex = 1;
    for (var startDay = 1; startDay <= daysInMonth; startDay += 7) {
      final endDay = math.min(startDay + 6, daysInMonth);
      final start = DateTime(year, month, startDay);
      final end = DateTime(year, month, endDay + 1);
      buckets.add(
        _bucketFromSpan(
          inMonth,
          start,
          end,
          label: 'W$weekIndex',
          tooltipLabel: '$monthAbbr $startDay–$endDay',
          isFuture: start.isAfter(today),
        ),
      );
      weekIndex++;
    }
    return buckets;
  }

  static List<ChartBucket> _dailyBuckets(
    List<Entry> inRange,
    DateTime start,
    DateTime end, {
    required DateTime today,
  }) {
    final buckets = <ChartBucket>[];
    for (
      var d = start;
      d.isBefore(end);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      final next = DateTime(d.year, d.month, d.day + 1);
      buckets.add(
        _bucketFromSpan(
          inRange,
          d,
          next,
          label: '${d.day}',
          tooltipLabel: DateFormat('d MMM').format(d),
          isFuture: d.isAfter(today),
        ),
      );
    }
    return buckets;
  }

  static List<ChartBucket> _weeklySpanBuckets(
    List<Entry> inRange,
    DateTime start,
    DateTime end, {
    required DateTime today,
  }) {
    final buckets = <ChartBucket>[];
    var idx = 1;
    for (
      var cur = start;
      cur.isBefore(end);
      cur = DateTime(cur.year, cur.month, cur.day + 7)
    ) {
      final candidate = DateTime(cur.year, cur.month, cur.day + 7);
      final next = candidate.isAfter(end) ? end : candidate;
      final endInc = next.subtract(const Duration(days: 1));
      buckets.add(
        _bucketFromSpan(
          inRange,
          cur,
          next,
          label: 'W$idx',
          tooltipLabel:
              '${DateFormat('d MMM').format(cur)}–${DateFormat('d MMM').format(endInc)}',
          isFuture: cur.isAfter(today),
        ),
      );
      idx++;
    }
    return buckets;
  }

  static ChartBucket _bucketFromSpan(
    List<Entry> entries,
    DateTime start,
    DateTime end, {
    required String label,
    required String tooltipLabel,
    bool isFuture = false,
  }) {
    final es = entries
        .where((e) => !e.date.isBefore(start) && e.date.isBefore(end))
        .toList();
    final inc = es
        .where((e) => e.type == EntryType.income)
        .fold(0, (s, e) => s + e.amountPaise);
    final exp = es
        .where((e) => e.type == EntryType.expense)
        .fold(0, (s, e) => s + e.amountPaise);
    return ChartBucket(
      label: label,
      tooltipLabel: tooltipLabel,
      income: inc,
      expense: exp,
      hasData: es.isNotEmpty,
      isFuture: isFuture,
    );
  }
}
