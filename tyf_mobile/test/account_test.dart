import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tyf_mobile/app/app.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/features/account/data/account.dart';
import 'package:tyf_mobile/features/account/data/csv_export.dart';
import 'package:tyf_mobile/app/shell/app_shell.dart';
import 'package:tyf_mobile/features/onboarding/data/setup_prefs.dart';
import 'package:tyf_mobile/features/onboarding/setup_flow.dart';
import 'package:tyf_mobile/features/onboarding/splash_screen.dart';
import 'package:tyf_mobile/features/onboarding/onboarding_screen.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/categories/data/category_repository.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('profile rename preserves unrelated preferences', () async {
    SharedPreferences.setMockInitialValues({
      'user_name': 'Jassi',
      'month_start_day': 5,
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(container.read(localProfileNameProvider), 'Jassi');
    await container.read(localProfileNameProvider.notifier).rename(' Priya ');
    expect(container.read(localProfileNameProvider), 'Priya');
    expect(prefs.getString('user_name'), 'Priya');
    expect(prefs.getInt('month_start_day'), 5);
  });

  test('CSV export: header, sorted rows, quoting', () {
    Entry e(String id, DateTime d, String name) => Entry(
      id: id,
      createdAt: d,
      updatedAt: d,
      data: EntryDraft(
        type: EntryType.expense,
        amountPaise: 25050,
        date: d,
        name: name,
        category: 'Food',
      ),
    );
    final csv = entriesToCsv([
      e('2', DateTime(2026, 11, 5), 'Tea, "special"'),
      e('1', DateTime(2026, 11, 1), 'Lunch'),
    ]).split('\n');
    expect(csv[0], startsWith('Date,Type,Amount (INR),Name,Category'));
    expect(csv[1], startsWith('2026-11-01,Expense,250.50,Lunch,Food'));
    expect(csv[2], contains('"Tea, ""special"""'));
  });

  Future<void> pumpApp(
    WidgetTester tester,
    SharedPreferences prefs, {
    InMemoryEntryRepository? entries,
    InMemoryBudgetRepository? budgets,
    VoidCallback? onDashboardReady,
  }) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(
            entries ?? InMemoryEntryRepository(),
          ),
          budgetRepositoryProvider.overrideWithValue(
            budgets ?? InMemoryBudgetRepository(),
          ),
          categoryRepositoryProvider.overrideWithValue(
            InMemoryCategoryRepository(),
          ),
        ],
        child: TyfApp(onDashboardReady: onDashboardReady),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('fresh setup reaches the dashboard without a Firebase session', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var dashboardReady = false;
    await pumpApp(tester, prefs, onDashboardReady: () => dashboardReady = true);
    expect(dashboardReady, isFalse);
    // The splash waits briefly after its animation.
    if (find.byType(SplashScreen).evaluate().isNotEmpty) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(dashboardReady, isFalse);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    // Tests have no file storage, so the backup check can't finish and
    // offers to start fresh.
    if (find.text('Continue as new').evaluate().isNotEmpty) {
      await tester.tap(find.text('Continue as new'));
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField), 'Jassi');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Just me'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(dashboardReady, isFalse);
    await tester.tap(find.text('Go to my calendar'));
    await tester.pumpAndSettle();

    expect(find.byType(AppShell), findsOneWidget);
    expect(dashboardReady, isTrue);
    expect(prefs.getBool(SetupKeys.complete), isTrue);
    expect(prefs.getString('user_name'), 'Jassi');

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, prefs);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(SetupFlow), findsNothing);
  });

  for (final (label, legacy) in <(String, Map<String, Object>)>[
    (
      'authenticated',
      {'onboarded': true, 'account_email': 'owner@example.com'},
    ),
    ('guest', {'onboarded': true}),
    ('expired guest', {'onboarded': true, 'trial_started_at': '2000-01-01'}),
    ('setup-only completion', {'setup_done': true, 'setup_step': 4}),
  ]) {
    testWidgets('upgrades a completed $label installation in place', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        ...legacy,
        'user_name': 'Jassi',
        'setup_budget_total': 2500000,
        'setup_accounts': <String>['Cash'],
        'sms_tracking': false,
      });
      final prefs = await SharedPreferences.getInstance();
      final entries = InMemoryEntryRepository();
      final openingBalance = await entries.add(
        EntryDraft(
          type: EntryType.transfer,
          amountPaise: 12345,
          date: DateTime.now(),
          toAccount: 'Cash',
        ),
        id: 'opening-balance',
      );
      final budgets = InMemoryBudgetRepository();
      await budgets.save(
        const CategoryBudget(category: 'Food', limitPaise: 98765),
      );
      final existingBudgets = await budgets.all();

      await SetupKeys.migrateCompletion(prefs);
      await SetupKeys.migrateCompletion(prefs);
      await pumpApp(tester, prefs, entries: entries, budgets: budgets);

      expect(find.byType(AppShell), findsOneWidget);
      expect(find.byType(SetupFlow), findsNothing);
      expect(prefs.getBool(SetupKeys.complete), isTrue);
      expect(prefs.getString('user_name'), 'Jassi');
      expect(prefs.getInt('setup_budget_total'), 2500000);
      expect(prefs.getStringList('setup_accounts'), ['Cash']);
      expect(prefs.getBool('sms_tracking'), isFalse);
      expect(await entries.all(), [openingBalance]);
      expect(await budgets.all(), existingBudgets);
    });
  }

  testWidgets('interrupted setup resumes without restarting the stepper', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'setup_step': 3,
      'setup_mode': 'personal',
      'setup_accounts': <String>['Cash'],
      'user_name': 'Jassi',
    });
    final prefs = await SharedPreferences.getInstance();
    await SetupKeys.migrateCompletion(prefs);
    await pumpApp(tester, prefs);

    expect(find.byType(SetupFlow), findsOneWidget);
    // Name, mode, accounts, budget (resumed here), tracking.
    expect(find.text('Step 4 of 5'), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(prefs.getBool(SetupKeys.complete), isNull);
  });
}
