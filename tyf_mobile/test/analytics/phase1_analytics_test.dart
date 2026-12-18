import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/analytics/data/analytics_data.dart';
import 'package:tyf_mobile/features/analytics/analytics_screen.dart';
import 'package:tyf_mobile/features/analytics/forecast_screen.dart';
import 'package:tyf_mobile/features/analytics/services/financial_calculations.dart';
import 'package:tyf_mobile/features/analytics/services/forecast_engine.dart';
import 'package:tyf_mobile/features/analytics/services/historical_comparison_engine.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/categories/data/category_repository.dart';
import 'package:tyf_mobile/features/insights/insights_sheet.dart';
import 'package:tyf_mobile/features/insights/services/insights_engine.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

Entry _entry({
  required String id,
  required EntryType type,
  required int rupees,
  required DateTime date,
  String? category,
  String? name,
  String? seriesId,
  Repeat? repeat,
}) {
  return Entry(
    id: id,
    data: EntryDraft(
      type: type,
      amountPaise: rupees * 100,
      date: date,
      category: category,
      name: name,
      repeat: repeat,
    ),
    createdAt: date,
    updatedAt: date,
    seriesId: seriesId,
  );
}

class _FakeEntriesNotifier extends EntriesNotifier {
  _FakeEntriesNotifier(this._entries);
  final List<Entry> _entries;

  @override
  Future<List<Entry>> build() async => _entries;
}

class _FakeBudgetsNotifier extends BudgetsNotifier {
  _FakeBudgetsNotifier(this._budgets);
  final List<CategoryBudget> _budgets;

  @override
  Future<List<CategoryBudget>> build() async => _budgets;
}

void main() {
  group('FinancialCalculations & AnalyticsData', () {
    test('allows negative savings rate and excludes future transactions', () {
      final now = DateTime(2026, 6, 15, 12, 0);
      final entries = [
        _entry(
          id: 'inc1',
          type: EntryType.income,
          rupees: 10000,
          date: DateTime(2026, 6, 5),
        ),
        _entry(
          id: 'exp1',
          type: EntryType.expense,
          rupees: 15000,
          date: DateTime(2026, 6, 10),
          category: 'Shopping',
        ),
        _entry(
          id: 'future_exp',
          type: EntryType.expense,
          rupees: 50000,
          date: DateTime(2026, 6, 25),
          category: 'Travel',
        ),
      ];

      expect(
        FinancialCalculations.isActualCashflow(entries[0], now: now),
        true,
      );
      expect(
        FinancialCalculations.isActualCashflow(entries[2], now: now),
        false,
      );

      final data = AnalyticsData.compute(
        entries,
        AnalyticsPeriod.monthly,
        selectedMonth: DateTime(2026, 6),
        now: now,
      );

      expect(data.income, 10000 * 100);
      expect(data.expense, 15000 * 100);
      expect(data.saved, -5000 * 100);
      expect(data.savingsRate, closeTo(-0.5, 1e-6));
    });

    test(
      'compares ongoing month against equivalent elapsed days & marks future weeks',
      () {
        final now = DateTime(2026, 6, 10, 12, 0);
        final entries = [
          _entry(
            id: 'may_late',
            type: EntryType.expense,
            rupees: 9000,
            date: DateTime(2026, 5, 25),
            category: 'Shopping',
          ),
          _entry(
            id: 'jun_early',
            type: EntryType.expense,
            rupees: 3000,
            date: DateTime(2026, 6, 8),
            category: 'Food',
          ),
        ];

        final data = AnalyticsData.compute(
          entries,
          AnalyticsPeriod.monthly,
          selectedMonth: DateTime(2026, 6),
          now: now,
        );

        expect(data.isPartialPeriod, true);
        expect(data.previousHasData, false);
        expect(data.previousFullPeriodHasData, true);
        expect(data.buckets.first.isFuture, false);
        expect(data.buckets.last.isFuture, true);
      },
    );
  });

  group('HistoricalComparisonEngine', () {
    test(
      'explains category drivers and omits redundant single-category attribution',
      () {
        final now = DateTime(2026, 6, 12, 12, 0);
        final entries = <Entry>[
          for (var d = 1; d <= 20; d += 2)
            _entry(
              id: 'may_food_$d',
              type: EntryType.expense,
              rupees: 500,
              date: DateTime(2026, 5, d),
              category: 'Food',
            ),
          _entry(
            id: 'may_shop',
            type: EntryType.expense,
            rupees: 1000,
            date: DateTime(2026, 5, 6),
            category: 'Shopping',
          ),
          _entry(
            id: 'jun_food',
            type: EntryType.expense,
            rupees: 2500,
            date: DateTime(2026, 6, 4),
            category: 'Food',
          ),
          _entry(
            id: 'jun_shop',
            type: EntryType.expense,
            rupees: 6000,
            date: DateTime(2026, 6, 7),
            category: 'Shopping',
          ),
        ];

        final history = HistoricalComparisonEngine.buildMonthlyHistory(
          entries,
          const [],
          now: now,
        );

        final comparison = HistoricalComparisonEngine.compareMonth(
          entries: entries,
          allHistory: history,
          primaryMonth: DateTime(2026, 6),
          benchmark: ComparisonBenchmark.previousMonth,
          now: now,
        );

        expect(comparison, isNotNull);
        expect(comparison!.primaryExpensePaise, 8500 * 100);
        expect(comparison.comparisonExpensePaise, 4000 * 100);
        expect(comparison.categoryDeltas.first.category, 'Shopping');
        expect(comparison.attributionInsight, contains('Shopping'));

        final cumulative = HistoricalComparisonEngine.buildCumulativeSeries(
          entries: entries,
          allHistory: history,
          primaryMonth: DateTime(2026, 6),
          benchmark: ComparisonBenchmark.previousMonth,
          now: now,
        );

        expect(cumulative.stoppedAtDay, 12);
        expect(cumulative.primaryCumulativePaise.length, 12);
      },
    );
  });

  group('ForecastEngine', () {
    test(
      'builds trajectory curves, prevents double-count, and excludes historical recurring from variable rate',
      () {
        final midNow = DateTime(2026, 6, 15, 10, 0);
        final recurringRoot = _entry(
          id: 'rent_root',
          type: EntryType.expense,
          rupees: 15000,
          date: DateTime(2026, 5, 20),
          category: 'Rent',
          name: 'Rent',
          repeat: const Repeat(every: 1, unit: RepeatUnit.month),
        );
        final midEntries = [
          recurringRoot,
          _entry(
            id: 'jun_food',
            type: EntryType.expense,
            rupees: 4000,
            date: DateTime(2026, 6, 8),
            category: 'Food',
          ),
        ];
        final history = HistoricalComparisonEngine.buildMonthlyHistory(
          midEntries,
          const [],
          now: midNow,
        );
        final budgets = [
          const CategoryBudget(
            category: '__overall__',
            limitPaise: 30000 * 100,
            monthKey: '2026-06',
          ),
        ];

        final midForecast = ForecastEngine.compute(
          entries: midEntries,
          budgets: budgets,
          history: history,
          now: midNow,
        );

        expect(midForecast.unpaidUpcomingRecurringPaise, 15000 * 100);
        expect(midForecast.upcomingCommitments.length, 1);
        expect(midForecast.actualCumulativeByDay.length, 15);
        expect(midForecast.projectedCumulativeByDay.length, 16);
        expect(midForecast.dailyFlexibleAllowancePaise, isNotNull);
        expect(midForecast.paceExplanation, isNotEmpty);
      },
    );
  });

  group('InsightsEngine', () {
    test('gates positive savings rate achievement on elapsed days >= 10', () {
      final earlyNow = DateTime(2026, 6, 5, 12, 0);
      final entries = [
        _entry(
          id: 'inc',
          type: EntryType.income,
          rupees: 50000,
          date: DateTime(2026, 6, 1),
        ),
        _entry(
          id: 'exp',
          type: EntryType.expense,
          rupees: 5000,
          date: DateTime(2026, 6, 2),
          category: 'Food',
        ),
      ];

      final earlyInsights = InsightsEngine.generate(
        entries: entries,
        budgets: const [],
        now: earlyNow,
      );
      expect(earlyInsights.any((i) => i.id == 'strong_savings_rate'), false);
      expect(earlyInsights.any((i) => i.id == 'early_month_surplus'), true);
    });
  });

  group('Widget tests', () {
    testWidgets(
      'AnalyticsScreen switches between Spending and Forecast',
      (tester) async {
        final now = DateTime.now();
        final entries = [
          _entry(
            id: 'w1',
            type: EntryType.income,
            rupees: 40000,
            date: DateTime(now.year, now.month, 1),
          ),
          _entry(
            id: 'w2',
            type: EntryType.expense,
            rupees: 5000,
            date: DateTime(now.year, now.month, 2),
            category: 'Food',
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              entriesProvider.overrideWith(() => _FakeEntriesNotifier(entries)),
              budgetsProvider.overrideWith(
                () => _FakeBudgetsNotifier(const []),
              ),
              categorySetProvider.overrideWith(
                (ref) => const CategorySet(expense: [], income: []),
              ),
            ],
            child: const MaterialApp(
              // Off in MVP 1 (kForecastEnabled); built for Pro.
              home: Scaffold(body: AnalyticsScreen(showForecast: true)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Analytics'), findsOneWidget);
        expect(find.text('Forecast'), findsOneWidget);
        expect(find.text('Net Savings'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Monthly History'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Monthly History'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Forecast'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Forecast'));
        await tester.pumpAndSettle();

        // Forecast: this month, the next 12 months, coming up, afford.
        expect(find.byType(ForecastView), findsOneWidget);
        expect(find.text('Net Savings'), findsNothing);
        expect(find.text('This month'), findsOneWidget);
        expect(find.text('Next 12 months'), findsOneWidget);
        final list = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Can we afford it?'),
          200,
          scrollable: list,
        );
        expect(find.text('Can we afford it?'), findsOneWidget);

        // And back to Spending.
        final spending = find.descendant(
          of: find.byType(SegmentedButton<bool>),
          matching: find.text('Spending'),
        );
        await tester.scrollUntilVisible(spending, -200, scrollable: list);
        await tester.tap(spending);
        await tester.pumpAndSettle();
        expect(find.text('Net Savings'), findsOneWidget);
        expect(find.byType(ForecastView), findsNothing);
      },
    );

    testWidgets('InsightsSheet displays neutral title and daily allowance', (
      tester,
    ) async {
      final now = DateTime.now();
      final entries = [
        _entry(
          id: 'i1',
          type: EntryType.income,
          rupees: 10000,
          date: DateTime(now.year, now.month, 1),
        ),
        _entry(
          id: 'i2',
          type: EntryType.expense,
          rupees: 5000,
          date: DateTime(now.year, now.month, 2),
          category: 'Food',
        ),
      ];
      final budgets = [
        CategoryBudget(
          category: '__overall__',
          limitPaise: 12000 * 100,
          monthKey: budgetMonthKey(now),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            entriesProvider.overrideWith(() => _FakeEntriesNotifier(entries)),
            budgetsProvider.overrideWith(() => _FakeBudgetsNotifier(budgets)),
          ],
          child: MaterialApp(
            home: Scaffold(body: InsightsSheet(onOpenReports: () {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your insights'), findsOneWidget);
      expect(find.text('Daily budget allowance'), findsOneWidget);
    });
  });
}
