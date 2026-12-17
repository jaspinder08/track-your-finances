import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/categories/data/category_repository.dart';
import 'package:tyf_mobile/features/onboarding/setup_flow.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';

void main() {
  testWidgets('setup: name is required, then accounts and budget follow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final budgets = InMemoryBudgetRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoryRepositoryProvider.overrideWithValue(
            InMemoryCategoryRepository(),
          ),
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
          budgetRepositoryProvider.overrideWithValue(budgets),
        ],
        child: MaterialApp(
          home: SetupFlow(
            initialStep: 0,
            onExit: () {},
            onFinished: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 5'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    FilledButton continueButton() =>
        tester.widget<FilledButton>(find.byType(FilledButton));
    expect(continueButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Priya');
    await tester.pump();
    expect(continueButton().onPressed, isNotNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // How will you use TYF? Nothing is picked until you choose.
    expect(find.text('Step 2 of 5'), findsOneWidget);
    expect(continueButton().onPressed, isNull);
    await tester.tap(find.text('Just me'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 5'), findsOneWidget);
    expect(find.text('Digital wallet'), findsOneWidget);
    await tester.tap(find.text('Set up later'));
    await tester.pumpAndSettle();

    expect(find.text('Step 4 of 5'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Step 5 of 5'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    final saved = await budgets.all();
    final monthKey = budgetMonthKey(DateTime.now());
    expect(saved, hasLength(2));
    expect(saved.every((b) => b.isOverall && b.limitPaise == 2500000), isTrue);
    expect(saved.singleWhere((b) => !b.isRecurring).monthKey, monthKey);
    expect(saved.singleWhere((b) => b.isRecurring).effectiveFrom, monthKey);
  });

  testWidgets('joining a partner skips accounts and budget', (tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoryRepositoryProvider.overrideWithValue(
            InMemoryCategoryRepository(),
          ),
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          entryRepositoryProvider.overrideWithValue(InMemoryEntryRepository()),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
        ],
        child: MaterialApp(
          home: SetupFlow(
            initialStep: 0,
            onExit: () {},
            onFinished: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bani');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('With my partner'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    // Until you say whether you're starting or joining, the longer
    // (setting it up) path is counted.
    expect(find.text('Step 3 of 7'), findsOneWidget);

    await tester.tap(find.text('My partner invited me'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Name, mode, role, code, tracking.
    expect(find.text('Step 4 of 5'), findsOneWidget);
    expect(find.text('Invite code'), findsOneWidget);
    expect(find.text('Digital wallet'), findsNothing);
  });
}
