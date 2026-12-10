import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account.dart';
import 'package:tyf_mobile/features/analytics/services/cash_flow_forecast.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

int r(int rupees) => rupees * 100;

var _n = 0;
Entry _e(EntryDraft d) => Entry(
  id: 'e${_n++}',
  data: d,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  final now = DateTime(2026, 12, 10);
  const monthly = Repeat(every: 1, unit: RepeatUnit.month);
  final accounts = [
    ...Account.defaults,
    const Account(id: 'mf', name: 'Mutual funds', type: AccountType.investment),
    const Account(id: 'car', name: 'Car loan', type: AccountType.loan),
  ];
  EntryDraft money(EntryType t, int rupees, DateTime d, {Repeat? repeat}) =>
      EntryDraft(
        type: t,
        amountPaise: r(rupees),
        date: d,
        paymentMethod: 'UPI',
        repeat: repeat,
      );
  EntryDraft move(int rupees, String to, {Repeat? repeat}) => EntryDraft(
    type: EntryType.transfer,
    amountPaise: r(rupees),
    date: DateTime(2026, 12, 1),
    fromAccount: 'Bank account',
    toAccount: to,
    repeat: repeat,
  );

  final entries = [
    _e(money(EntryType.income, 93000, DateTime(2026, 12, 1), repeat: monthly)),
    _e(money(EntryType.expense, 18000, DateTime(2026, 12, 1), repeat: monthly)),
    // Car EMI: 3 payments in all (Dec, Jan, Feb).
    _e(
      move(
        12000,
        'Car loan',
        repeat: const Repeat(every: 1, unit: RepeatUnit.month, times: 3),
      ),
    ),
    _e(move(20000, 'Mutual funds', repeat: monthly)),
    // A paid-off card bill repeating monthly is not spending again.
    _e(move(5000, 'Credit card', repeat: monthly)),
    for (final m in [9, 10, 11])
      _e(money(EntryType.expense, 8000, DateTime(2026, m, 15))),
  ];

  final f = CashFlowForecast.compute(
    entries: entries,
    accounts: accounts,
    now: now,
  );

  test('12 months, each built from the repeating entries', () {
    expect(f.months, hasLength(12));
    expect(f.historyMonths, 3);
    expect(f.everydayAverage, r(8000));
    final jan = f.months[1];
    expect(jan.month, DateTime(2027, 1));
    expect(jan.income, r(93000));
    expect(jan.fixed, r(18000 + 12000)); // rent + EMI, not the card bill
    expect(jan.invested, r(20000));
    expect(jan.everyday, r(8000));
  });

  test('an EMI stops after its last payment', () {
    expect(f.months[2].fixed, r(30000)); // Feb: last EMI
    expect(f.months[3].fixed, r(18000)); // Mar: rent only
    final ends = f.events.singleWhere((e) => e.label.endsWith('ends'));
    expect(ends.month, DateTime(2027, 3));
    expect(ends.paise, r(12000));
    expect(ends.monthly, isTrue);
  });

  test('each month carries on from the one before', () {
    var balance = f.startPaise;
    for (final m in f.months) {
      balance += m.net;
      expect(m.endPaise, balance);
    }
  });

  test('upcoming payments cover the next 30 days', () {
    expect(f.upcoming.every((p) => p.date.isAfter(now)), isTrue);
    expect(f.upcoming.map((p) => p.date), everyElement(DateTime(2027, 1, 1)));
    final emi = f.upcoming.singleWhere((p) => p.kind == PlannedKind.loan);
    expect(emi.left, 1);
  });

  test('can we afford it: yes with what is left, or the earliest month', () {
    final small = f.canAfford(r(1000), DateTime(2027, 6));
    expect(small.ok, isTrue);
    expect(small.leftPaise, f.months[6].endPaise - r(1000));

    // More than June's money: not then; a later month once enough builds up.
    final big = f.months[6].endPaise + r(1);
    final answer = f.canAfford(big, DateTime(2027, 6));
    expect(answer.ok, isFalse);
    expect(answer.leftPaise, -r(1));
    expect(answer.earliest, isNotNull);
    expect(answer.earliest!.isAfter(DateTime(2027, 6)), isTrue);

    expect(f.canAfford(r(1), DateTime(2030)).ok, isFalse); // out of range
  });
}
