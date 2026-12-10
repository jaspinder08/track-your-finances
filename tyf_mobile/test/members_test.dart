import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/couple/data/members.dart';
import 'package:tyf_mobile/features/history/history_screen.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

Entry _e(String id, String? by) => Entry(
  id: id,
  data: EntryDraft(
    type: EntryType.expense,
    amountPaise: 100,
    date: DateTime(2026, 12, 1),
  ),
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  createdBy: by,
);

void main() {
  const members = Members(me: 'a', names: {'a': 'Aman', 'b': 'Bani'});

  test('labels say You or the partner’s name, only when shared', () {
    expect(members.label('a'), 'You');
    expect(members.label(null), 'You'); // added here, not uploaded yet
    expect(members.label('b'), 'Bani');
    expect(const Members().label('b'), isNull);
    expect(const Members(me: 'a', names: {'a': 'Aman'}).label('a'), isNull);
  });

  test('the member filter keeps only that person’s entries', () {
    final all = [_e('1', 'a'), _e('2', 'b'), _e('3', null)];
    List<String> ids(String? m) => [
      for (final e in all)
        if (HistoryFilter(member: m, members: members).matches(e)) e.id,
    ];
    expect(ids(null), ['1', '2', '3']);
    expect(ids('a'), ['1', '3']);
    expect(ids('b'), ['2']);
  });

  test('Mine means money from my accounts; joint counts for the recorder', () {
    const m = Members(
      me: 'a',
      names: {'a': 'Aman', 'b': 'Bani'},
      owners: {'HDFC': 'a', 'SBI': 'b', 'Joint': null},
    );
    Entry paid(String account, String by) => Entry(
      id: '$account-$by',
      data: EntryDraft(
        type: EntryType.expense,
        amountPaise: 100,
        date: DateTime(2026, 12, 1),
        account: account,
      ),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      createdBy: by,
    );
    // Bani recorded it, but it came out of my account: mine.
    expect(m.belongs(paid('HDFC', 'b'), 'a'), isTrue);
    expect(m.belongs(paid('SBI', 'a'), 'a'), isFalse);
    expect(m.belongs(paid('Joint', 'a'), 'a'), isTrue);
    expect(m.belongs(paid('Joint', 'b'), 'a'), isFalse);
  });
}
