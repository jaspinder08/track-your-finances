import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/database/tables/category_budget_table.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';

void main() {
  group('Month-specific & recurring budget logic', () {
    final dec2026 = DateTime(2026, 12);
    final nowDec = DateTime(2026, 12, 10);

    test('December 2026 budget does not appear in Aug-Nov 2026', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: CategoryBudgetTable.recurringMonthKey,
          effectiveFrom: '2026-12',
        ),
      ];

      for (final m in [8, 9, 10, 11]) {
        final overview = computeBudgetOverview(
          month: DateTime(2026, m),
          allRows: rows,
          spend: const {},
          now: nowDec,
        );
        expect(overview.hasBudget, isFalse, reason: 'Month $m should be empty');
        expect(overview.limitPaise, 0);
        expect(overview.isCompletedMonth, isTrue);
        expect(overview.daysLeft, 0);
        expect(overview.perDayPaise, 0);
      }

      final decOverview = computeBudgetOverview(
        month: dec2026,
        allRows: rows,
        spend: const {},
        now: nowDec,
      );
      expect(decOverview.hasBudget, isTrue);
      expect(decOverview.limitPaise, 4000000);
      expect(decOverview.isCurrentMonth, isTrue);
      expect(decOverview.isPlanned, isFalse);
      expect(decOverview.isRecurring, isTrue);
    });

    test('Future month inherits recurring budget as planned', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: CategoryBudgetTable.recurringMonthKey,
          effectiveFrom: '2026-12',
        ),
      ];

      final jan2027 = computeBudgetOverview(
        month: DateTime(2027, 1),
        allRows: rows,
        spend: const {},
        now: nowDec,
      );
      expect(jan2027.hasBudget, isTrue);
      expect(jan2027.isPlanned, isTrue);
      expect(jan2027.isFutureMonth, isTrue);
      expect(jan2027.limitPaise, 4000000);
    });

    test('Non-recurring December budget does not carry into January 2027', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
      ];

      final jan2027 = computeBudgetOverview(
        month: DateTime(2027, 1),
        allRows: rows,
        spend: const {},
        now: nowDec,
      );
      expect(jan2027.hasBudget, isFalse);
      expect(jan2027.isPlanned, isFalse);
      expect(jan2027.limitPaise, 0);
    });

    test('This-month-only edit leaves future months on recurring amount', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: CategoryBudgetTable.recurringMonthKey,
          effectiveFrom: '2026-12',
        ),
        // User edited Jan 2027 only to 55,000.
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 5500000,
          monthKey: '2027-01',
        ),
      ];

      final jan = computeBudgetOverview(
        month: DateTime(2027, 1),
        allRows: rows,
        spend: const {},
        now: nowDec,
      );
      final feb = computeBudgetOverview(
        month: DateTime(2027, 2),
        allRows: rows,
        spend: const {},
        now: nowDec,
      );
      expect(jan.limitPaise, 5500000);
      expect(jan.isPlanned, isFalse);
      expect(feb.limitPaise, 4000000);
      expect(feb.isPlanned, isTrue);
    });

    test('No auto category split: overall budget leaves categories empty', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
      ];

      final resolved = resolveMonthBudgets(rows, dec2026, now: nowDec);
      expect(resolved.overall?.limitPaise, 4000000);
      expect(resolved.categories, isEmpty);

      final overview = computeBudgetOverview(
        month: dec2026,
        allRows: rows,
        spend: const {'Other': 1061900},
        now: nowDec,
      );
      expect(overview.allocatedPaise, 0);
      expect(overview.unallocatedPaise, 4000000);
      expect(overview.spentPaise, 1061900);
      expect(overview.unbudgetedPaise, 1061900);
      expect(overview.leftPaise, 2938100);
    });

    test('Partial allocation math tracks allocated vs unallocated', () {
      final rows = [
        const CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: 4000000,
          monthKey: '2026-12',
        ),
        const CategoryBudget(
          category: 'Food',
          limitPaise: 1500000,
          monthKey: '2026-12',
        ),
        const CategoryBudget(
          category: 'Travel',
          limitPaise: 1000000,
          monthKey: '2026-12',
        ),
      ];

      final overview = computeBudgetOverview(
        month: dec2026,
        allRows: rows,
        spend: const {'Food': 500000, 'Other': 200000},
        now: nowDec,
      );
      expect(overview.limitPaise, 4000000);
      expect(overview.allocatedPaise, 2500000);
      expect(overview.unallocatedPaise, 1500000);
      expect(overview.spentPaise, 700000);
      expect(overview.unbudgetedPaise, 200000);
      expect(overview.leftPaise, 3300000);
    });

    test(
      'InMemoryBudgetRepository is idempotent and tracks deleted records',
      () async {
        final repo = InMemoryBudgetRepository();
        await repo.save(
          const CategoryBudget(
            category: CategoryBudgetTable.overallCategory,
            limitPaise: 4000000,
            monthKey: '2026-12',
          ),
        );
        await repo.save(
          const CategoryBudget(
            category: CategoryBudgetTable.overallCategory,
            limitPaise: 4500000,
            monthKey: '2026-12',
          ),
        );
        final all = await repo.all();
        expect(all, hasLength(1));
        expect(all.single.limitPaise, 4500000);

        await repo.remove(
          CategoryBudgetTable.overallCategory,
          monthKey: '2026-12',
        );
        expect(await repo.all(), isEmpty);
        expect(
          await repo.hasAnyRecordFor(
            '2026-12',
            CategoryBudgetTable.overallCategory,
          ),
          isTrue,
        );
      },
    );
  });
}
