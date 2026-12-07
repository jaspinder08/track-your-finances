import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/analytics/data/analytics_data.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

var _id = 0;
Entry e(EntryType t, int rupees, DateTime d, {String? cat, String? pay}) =>
    Entry(
      id: '${_id++}',
      data: EntryDraft(
        type: t,
        amountPaise: rupees * 100,
        date: d,
        category: cat,
        paymentMethod: pay,
      ),
      createdAt: d,
      updatedAt: d,
    );

void main() {
  final now = DateTime(2026, 11, 26);
  final entries = [
    e(EntryType.income, 17000, DateTime(2026, 11, 1)),
    e(EntryType.expense, 8000, DateTime(2026, 11, 3), cat: 'Home', pay: 'UPI'),
    e(
      EntryType.expense,
      4000,
      DateTime(2026, 11, 9),
      cat: 'Shopping',
      pay: 'Cash',
    ),
    // October: saved 3,000.
    e(EntryType.income, 10000, DateTime(2026, 10, 1)),
    e(EntryType.expense, 7000, DateTime(2026, 10, 5), cat: 'Food', pay: 'UPI'),
    // Earlier this year.
    e(EntryType.expense, 1000, DateTime(2026, 2, 2), cat: 'Food', pay: 'UPI'),
  ];

  test('monthly: totals, categories, savings vs last month', () {
    final d = AnalyticsData.compute(
      entries,
      AnalyticsPeriod.monthly,
      now: now,
    );
    expect(d.income, 1700000);
    expect(d.expense, 1200000);
    expect(d.saved, 500000);
    expect(d.categories.map((s) => s.name), ['Home', 'Shopping']);
    expect(d.categories.first.share, closeTo(0.667, 0.01));
    expect(d.paymentMethods.first.name, 'UPI');
    expect(d.savedChange, closeTo(2 / 3, 0.01)); // 5,000 vs 3,000
    expect(d.months, hasLength(6));
    expect(d.months.last.expense, 1200000);
    expect(d.buckets, hasLength(5)); // W1..W5 in Nov
  });

  test('6 months and yearly cover the right spans', () {
    final six = AnalyticsData.compute(
      entries,
      AnalyticsPeriod.sixMonths,
      now: now,
    );
    expect(six.expense, 1900000); // Oct + Nov, not Feb
    final year = AnalyticsData.compute(
      entries,
      AnalyticsPeriod.yearly,
      now: now,
    );
    expect(year.expense, 2000000);
    expect(year.months, hasLength(11)); // Jan–Nov
  });

  test('custom range and selected month filter accurately', () {
    final oct = AnalyticsData.compute(
      entries,
      AnalyticsPeriod.monthly,
      now: now,
      selectedMonth: DateTime(2026, 10),
    );
    expect(oct.income, 1000000);
    expect(oct.expense, 700000);

    final custom = AnalyticsData.compute(
      entries,
      AnalyticsPeriod.custom,
      now: now,
      customRange: DateTimeRange(
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 5),
      ),
    );
    expect(custom.income, 1700000);
    expect(custom.expense, 800000);
    expect(custom.buckets, hasLength(5)); // daily buckets for 5-day span
  });
}
