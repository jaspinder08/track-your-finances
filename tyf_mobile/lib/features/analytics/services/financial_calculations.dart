import 'dart:math' as math;

import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';

/// Shared, single-source-of-truth financial calculation helpers used across
/// AnalyticsData, MonthReport, HistoricalComparisonEngine, ForecastEngine,
/// and InsightsEngine.
class FinancialCalculations {
  const FinancialCalculations._();

  static DateTime endOfDay(DateTime t) =>
      DateTime(t.year, t.month, t.day, 23, 59, 59, 999);

  /// True if [e] is a real, non-deleted income or expense occurring on or
  /// before [now] (excluding transfers, savings goals, and future-dated rows).
  static bool isActualCashflow(Entry e, {DateTime? now}) {
    if (e.isDeleted) return false;
    if (e.type != EntryType.income && e.type != EntryType.expense) return false;
    // Saving isn't spending: like a transfer, it's left out of cash flow.
    if (e.isSaving) return false;
    final cutoff = endOfDay(now ?? DateTime.now());
    return !e.date.isAfter(cutoff);
  }

  /// True if [e] is a non-deleted expense on or before [now].
  static bool isActualExpense(Entry e, {DateTime? now}) =>
      isActualCashflow(e, now: now) && e.type == EntryType.expense;

  /// True if [e] is a non-deleted income on or before [now].
  static bool isActualIncome(Entry e, {DateTime? now}) =>
      isActualCashflow(e, now: now) && e.type == EntryType.income;

  static int netSavings(int incomePaise, int expensePaise) =>
      incomePaise - expensePaise;

  /// Unclamped savings rate (e.g. -0.25 for -25%, 0.30 for 30%).
  /// Returns null when [incomePaise] <= 0.
  static double? savingsRate(int incomePaise, int savedPaise) =>
      incomePaise <= 0 ? null : savedPaise / incomePaise;

  /// Relative change `(current - previous) / previous.abs()`, or null when
  /// [previous] == 0 so zero baselines never produce misleading percentages.
  static double? percentChange(int current, int previous) =>
      previous == 0 ? null : (current - previous) / previous.abs();

  /// Computes equivalent elapsed comparison bounds for `[start, endExclusive)`.
  /// If [now] is inside `[start, endExclusive)`, the current period is
  /// partial (`[start, todayEnd]`) and the comparison window `[prevStart, prevEnd)`
  /// covers the exact same elapsed day count (clamped to [start]).
  static ({
    DateTime currentEnd,
    DateTime prevEnd,
    bool isPartial,
    int elapsedDays,
  })
  equivalentElapsedBounds({
    required DateTime start,
    required DateTime endExclusive,
    required DateTime prevStart,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final todayEnd = DateTime(t.year, t.month, t.day + 1);
    final isPartial =
        !todayEnd.isAfter(endExclusive) && todayEnd.isAfter(start);
    if (isPartial && todayEnd.isBefore(endExclusive)) {
      final elapsedDays = math.max(1, todayEnd.difference(start).inDays);
      final candidatePrevEnd = prevStart.add(Duration(days: elapsedDays));
      final prevEnd = candidatePrevEnd.isAfter(start)
          ? start
          : candidatePrevEnd;
      return (
        currentEnd: todayEnd,
        prevEnd: prevEnd,
        isPartial: true,
        elapsedDays: elapsedDays,
      );
    }
    return (
      currentEnd: endExclusive,
      prevEnd: start,
      isPartial: false,
      elapsedDays: math.max(1, endExclusive.difference(start).inDays),
    );
  }
}
