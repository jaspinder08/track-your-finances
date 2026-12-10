import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account.dart';
import 'package:tyf_mobile/features/analytics/widgets/analytics_money_cards.dart';
import 'package:tyf_mobile/features/calendar/data/calendar_month_provider.dart';
import 'package:tyf_mobile/features/couple/data/members.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

Entry _e(String id, EntryDraft d, {String? by}) => Entry(
  id: id,
  data: d,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  createdBy: by,
);

void main() {
  final day = DateTime(2026, 12, 5);
  final accounts = [
    ...Account.defaults,
    const Account(id: 'mf', name: 'Mutual funds', type: AccountType.investment),
  ];
  EntryDraft spend(int paise) =>
      EntryDraft(type: EntryType.expense, amountPaise: paise, date: day);
  final entries = [
    _e('a', spend(300), by: 'a'),
    _e('b', spend(700), by: 'b'),
    _e('c', spend(100)), // added here, not uploaded yet: mine
    _e(
      'sip',
      EntryDraft(
        type: EntryType.transfer,
        amountPaise: 2000,
        date: day,
        fromAccount: 'Bank account',
        toAccount: 'Mutual funds',
      ),
    ),
    _e(
      'move',
      EntryDraft(
        type: EntryType.transfer,
        amountPaise: 500,
        date: day,
        fromAccount: 'Bank account',
        toAccount: 'Cash',
      ),
    ),
  ];
  const members = Members(me: 'a', names: {'a': 'Aman', 'b': 'Bani'});
  final start = DateTime(2026, 12);
  final end = DateTime(2026, 12, 31);

  test('invested counts only transfers into investment accounts', () {
    expect(investedBetween(entries, accounts, start, end), 2000);
    expect(
      investedBetween(entries, accounts, DateTime(2027), DateTime(2027, 1, 31)),
      0,
    );
  });

  test('who spent splits expenses by who recorded them', () {
    expect(spendingByMember(entries, members, start, end), (400, 700));
  });

  test('the calendar filter keeps one member’s entries per day', () {
    final byDay = {day: entries};
    expect(
      entriesOfMember(byDay, members, 'b')[day]!.map((e) => e.id),
      ['b'],
    );
    expect(entriesOfMember(byDay, members, null)[day], hasLength(5));
    expect(entriesOfMember(byDay, const Members(), 'b')[day], hasLength(5));
  });
}
