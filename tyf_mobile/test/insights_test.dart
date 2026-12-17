import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/insights/services/insights_engine.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

Entry e(EntryType t, int rupees, DateTime d, {String cat = 'Food'}) => Entry(
  id: '$t$rupees$d',
  data: EntryDraft(type: t, amountPaise: rupees * 100, date: d, category: cat),
  createdAt: d,
  updatedAt: d,
);

void main() {
  final now = DateTime(2026, 11, 21); // 10 days left

  test('daily allowance, over budget, biggest spend, savings', () {
    final entries = [
      e(EntryType.income, 50000, DateTime(2026, 11, 1), cat: 'Salary'),
      e(EntryType.expense, 3000, DateTime(2026, 11, 5)),
      e(EntryType.expense, 500, DateTime(2026, 11, 6), cat: 'Travel'),
    ];
    final budgets = [
      const CategoryBudget(
        category: 'Food',
        limitPaise: 200000,
        monthKey: '2026-11',
      ),
      const CategoryBudget(
        category: 'Travel',
        limitPaise: 1100000,
        monthKey: '2026-11',
      ),
    ];
    final titles = InsightsEngine.generate(
      entries: entries,
      budgets: budgets,
      now: now,
    ).map((i) => i.title).toList();
    expect(titles, contains('Saving 93% of income'));
    expect(titles, anyElement(contains('Food')));
  });

  test('nothing yet: asks for transactions', () {
    final list = InsightsEngine.generate(
      entries: const [],
      budgets: const [],
      now: now,
    );
    expect(
      list.map((i) => i.title),
      contains('Start logging to unlock insights'),
    );
  });

  test('over budget shows once, with the categories named', () {
    final list = InsightsEngine.generate(
      entries: [e(EntryType.expense, 3000, DateTime(2026, 11, 5))],
      budgets: const [
        CategoryBudget(
          category: 'Food',
          limitPaise: 200000,
          monthKey: '2026-11',
        ),
      ],
      now: now,
    );
    expect(list, isNotEmpty);
    expect(list.first.title, contains('Food'));
    expect(list.first.detail, contains('₹3,000'));
  });
}
