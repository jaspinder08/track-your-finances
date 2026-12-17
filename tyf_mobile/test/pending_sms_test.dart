import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/app/shell/top_bar.dart';
import 'package:tyf_mobile/features/sms/data/pending_sms.dart';
import 'package:tyf_mobile/features/sms/sms_parser.dart';
import 'package:tyf_mobile/features/sms/sms_watch.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

void main() {
  final date = DateTime(2026, 12, 7, 12);
  SmsTxn sms(EntryType type) => SmsTxn(
    type: type,
    amountPaise: 10000,
    date: date,
    paymentMethod: 'UPI',
    body: 'test',
  );

  test('Both income and expenses remain pending until handled or matched', () {
    for (final type in [EntryType.income, EntryType.expense]) {
      final message = sms(type);
      expect(smsAlreadyAdded(message, [], {}), isFalse);
      expect(
        smsAlreadyAdded(message, [], {hashSmsKey(smsKey(message))}),
        isTrue,
      );
      final entry = Entry(
        id: 'test',
        createdAt: date,
        updatedAt: date,
        data: EntryDraft(
          type: type,
          amountPaise: 10000,
          date: DateTime(2026, 12, 7),
        ),
      );
      expect(smsAlreadyAdded(message, [entry], {}), isTrue);
    }
  });

  testWidgets('SMS dot stays for partial imports and disappears at zero', (
    tester,
  ) async {
    var pending = 2;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pendingSmsCountProvider.overrideWith((ref) async => pending),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TopBar(
                  balancePaise: 0,
                  onProfile: () {},
                  onReports: () {},
                  onScanSms: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Badge), findsOneWidget);
    expect(
      tester.widget<Badge>(find.byType(Badge)).backgroundColor,
      Theme.of(tester.element(find.byType(Badge))).colorScheme.error,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TopBar)),
    );
    pending = 1;
    container.invalidate(pendingSmsCountProvider);
    await tester.pumpAndSettle();
    expect(find.byType(Badge), findsOneWidget);
    pending = 0;
    container.invalidate(pendingSmsCountProvider);
    await tester.pumpAndSettle();
    expect(find.byType(Badge), findsNothing);
  });
}
