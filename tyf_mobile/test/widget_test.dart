import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tyf_mobile/app/app.dart';
import 'package:tyf_mobile/core/utils/money.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/categories/data/category_repository.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';
import 'package:tyf_mobile/core/design/category_icons.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  testWidgets('shell shows balance, tabs switch, + opens add sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹0'), findsWidgets);
    expect(find.text('Mon'), findsOneWidget);

    // Calendar · Transactions · Analytics · More; budgets live in Analytics.
    expect(find.byTooltip('Budgets'), findsNothing);
    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();
    expect(find.text('Savings goals'), findsOneWidget);

    // + always adds an entry.
    await tester.tap(find.byTooltip('Calendar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Add a transaction'), findsOneWidget);
  });

  testWidgets('adding an expense shows it on the calendar and balance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '250');
    await tester.enterText(
      find.widgetWithText(TextField, 'Optional (e.g. Swiggy)'),
      'Chai',
    );
    await tester.tap(find.text('Category').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Add a transaction'), findsNothing); // page closed
    expect(find.text('−₹250'), findsNWidgets(2)); // balance, day cell

    await tester.tap(find.text('−₹250').last);
    await tester.pumpAndSettle();
    expect(find.text('Chai'), findsOneWidget);
    expect(find.text('Food'), findsNothing);

    // Tap the entry to edit it: the sheet opens pre-filled.
    await tester.tap(find.text('Chai'));
    await tester.pumpAndSettle();
    expect(find.text('Edit expense'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Save & add another'), findsNothing);
    expect(find.widgetWithText(TextField, '250'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '250'), '300');
    await tester.enterText(
      find.widgetWithText(TextField, 'Chai'),
      'Chai & samosa',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Chai & samosa'), findsOneWidget); // day list updated
    expect(find.text('−₹300'), findsWidgets); // list, net, cell
  });

  testWidgets('Analytics sets a budget and the card tracks spending', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final entries = InMemoryEntryRepository();
    await entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 450000,
        date: DateTime.now(),
        name: 'Groceries',
        category: 'Food',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(entries),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Analytics').first);
    await tester.pumpAndSettle();
    final budgets = find.text('Set budgets');
    await tester.scrollUntilVisible(
      budgets,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No budgets yet'), findsOneWidget);

    await tester.tap(budgets);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category budget'));
    await tester.pumpAndSettle();
    expect(find.text('New budget'), findsOneWidget);

    await tester.tap(find.text('Save')); // nothing picked yet
    await tester.pumpAndSettle();
    expect(find.text('Pick a category'), findsOneWidget);

    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount per month'),
      '5000',
    );
    await tester.pumpAndSettle();
    expect(find.text('This month so far'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('New budget'), findsNothing);
    // The Food row: ₹4,500 spent of ₹5,000.
    expect(find.text('90%'), findsOneWidget);

    // Tap the row to edit it.
    await tester.tap(find.text('90%'));
    await tester.pumpAndSettle();
    expect(find.text('Edit budget'), findsOneWidget);
    expect(find.text('Remove budget'), findsOneWidget);
  });

  testWidgets('Analytics shows savings, categories and drill-down', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final entries = InMemoryEntryRepository();
    final today = DateTime.now();
    await entries.add(
      EntryDraft(
        type: EntryType.income,
        amountPaise: 4000000,
        date: today,
        category: 'Salary',
      ),
    );
    await entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 1000000,
        date: today,
        name: 'Rent',
        category: 'Home',
        paymentMethod: 'UPI',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(entries),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Analytics').first);
    await tester.pumpAndSettle();

    expect(find.text('Net Savings'), findsWidgets);
    expect(find.text('₹30,000'), findsWidgets);
    // MVP 1: spending only, no Forecast switch.
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(find.text('Spending by Category'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Income vs Expense'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Income vs Expense'), findsOneWidget);

    // Back up to the category list (scrolled past it above).
    await tester.scrollUntilVisible(
      find.byTooltip('See Home entries'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('See Home entries'));
    await tester.pumpAndSettle();
    expect(find.text('Rent'), findsWidgets);
  });

  testWidgets('Goals: switch, add savings, reach the goal', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final entries = InMemoryEntryRepository();
    final now = DateTime.now();
    await entries.add(
      EntryDraft(
        type: EntryType.goal,
        amountPaise: 1000000,
        date: DateTime(now.year + 1, now.month),
        name: 'Trip to Goa',
        savedSoFarPaise: 400000,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(entries),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();
    // Goals live on their own page, opened from the More tab.
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Savings goals'));
    await tester.pumpAndSettle();

    expect(find.text('Trip to Goa'), findsOneWidget);
    expect(find.text('₹4,000 of ₹10,000'), findsOneWidget);
    expect(find.text('40%'), findsWidgets);

    // + on the Goals page starts a new goal.
    await tester.tap(find.byTooltip('New goal'));
    await tester.pumpAndSettle();
    expect(find.text('Target amount'), findsOneWidget);
    expect(find.text('Expense'), findsNothing);
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trip to Goa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add savings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All ₹6,000'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Goal reached'), findsOneWidget);
    // No snackbar (house rule): the goal moves to the Reached section.
    expect(find.text('Reached 🎉'), findsOneWidget);
  });

  testWidgets('Categories: add, rename (entries follow), use in add sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final entries = InMemoryEntryRepository();
    await entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 30000,
        date: DateTime.now(),
        name: 'Vet visit',
        category: 'Health',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(entries),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
          categoryRepositoryProvider.overrideWithValue(
            InMemoryCategoryRepository(),
          ),
        ],
        child: const TyfApp(),
      ),
    );
    await tester.pumpAndSettle();
    // Categories lives in the More tab.
    await tester.tap(find.byTooltip('Profile').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    final list = find.byType(Scrollable).last;

    // Rename Health -> Wellness: the existing entry moves with it.
    await tester.scrollUntilVisible(find.text('Health'), 200, scrollable: list);
    expect(find.textContaining('1 entry'), findsOneWidget);
    await tester.tap(find.text('Health')); // opens the card
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Health'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Health'),
      'Wellness',
    );
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect((await entries.all()).single.data.category, 'Wellness');
    expect(find.text('Wellness'), findsOneWidget);

    // "New" on Categories adds one; duplicates are refused.
    await tester.tap(find.byTooltip('New category'));
    await tester.pumpAndSettle();
    expect(find.text('Expense category'), findsOneWidget); // editor open
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Food');
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.text('You already have "Food"'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Pets');
    await tester.tap(find.byIcon(CategoryIcons.all['pawPrint']!).last);
    await tester.enterText(
      find.widgetWithText(TextField, 'Add a subcategory'),
      'Vet',
    );
    await tester.tap(find.byTooltip('Add subcategory'));
    await tester.pumpAndSettle();
    expect(find.text('Vet'), findsOneWidget);
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Expense category'), findsNothing); // saved and closed
    await tester.scrollUntilVisible(find.text('Pets'), 300, scrollable: list);
    expect(find.text('Pets'), findsOneWidget);

    // The add sheet now offers the new category. Categories opens from
    // Profile, so go back until the main screen's + is showing.
    while (find.byTooltip('Add transaction').evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pets'));
    expect(find.text('Pets'), findsOneWidget);
    expect(find.text('Wellness'), findsOneWidget);
  });

  test('Money formats paise as INR with Indian grouping', () {
    expect(Money.format(520000), '₹5,200');
    expect(Money.format(1000000000), '₹1,00,00,000');
    expect(Money.format(1250), '₹12.50');
  });
}
