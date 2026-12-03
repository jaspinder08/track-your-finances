import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    FilledButton continueButton() =>
        tester.widget<FilledButton>(find.byType(FilledButton));
    expect(continueButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Priya');
    await tester.pump();
    expect(continueButton().onPressed, isNotNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Digital wallet'), findsOneWidget);
    await tester.tap(find.text('Set up later'));
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 4'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    final saved = await budgets.all();
    final monthKey = budgetMonthKey(DateTime.now());
    expect(saved, hasLength(2));
    expect(saved.every((b) => b.isOverall && b.limitPaise == 2500000), isTrue);
    expect(saved.singleWhere((b) => !b.isRecurring).monthKey, monthKey);
    expect(saved.singleWhere((b) => b.isRecurring).effectiveFrom, monthKey);
  });
}
