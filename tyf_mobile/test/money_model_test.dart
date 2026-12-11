import 'package:flutter_test/flutter_test.dart';
import 'package:tyf_mobile/features/accounts/data/account.dart';
import 'package:tyf_mobile/features/accounts/data/account_balances.dart';
import 'package:tyf_mobile/features/accounts/data/reclassify.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/recurrence.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

/// Rupees to paise.
int r(int rupees) => rupees * 100;

Entry _e(String id, EntryDraft d, {bool deleted = false}) => Entry(
  id: id,
  data: d,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  isDeleted: deleted,
);

void main() {
  group('repeats that end', () {
    const emi = Repeat(every: 1, unit: RepeatUnit.month, times: 3);
    final start = DateTime(2026, 1, 5);

    test('a 3-payment series makes only 2 copies after the original', () {
      final dates = dueDates(
        start: start,
        repeat: emi,
        after: start,
        today: DateTime(2027, 1, 1),
      );
      expect(dates, [DateTime(2026, 2, 5), DateTime(2026, 3, 5)]);
      expect(lastOccurrence(start, emi), DateTime(2026, 3, 5));
    });

    test('a series with no end keeps going', () {
      const rent = Repeat(every: 1, unit: RepeatUnit.month);
      expect(
        dueDates(
          start: start,
          repeat: rent,
          after: start,
          today: DateTime(2026, 12, 31),
        ),
        hasLength(11),
      );
      expect(lastOccurrence(start, rent), isNull);
    });

    test('recurring transfer copies keep their accounts', () async {
      final repo = InMemoryEntryRepository();
      await repo.add(
        EntryDraft(
          type: EntryType.transfer,
          amountPaise: r(20000),
          date: DateTime(2026, 1, 1),
          name: 'SIP',
          fromAccount: 'Bank account',
          toAccount: 'Mutual funds',
          repeat: const Repeat(every: 1, unit: RepeatUnit.month, times: 2),
        ),
        id: 'sip',
      );
      final created = await createDueRecurring(repo, DateTime(2026, 6, 1));
      expect(created, 1);
      final copy = (await repo.all()).firstWhere((e) => e.id != 'sip');
      expect(copy.data.fromAccount, 'Bank account');
      expect(copy.data.toAccount, 'Mutual funds');
      expect(copy.data.repeat, isNull);
    });
  });

  group('example household (one month)', () {
    // Two salaries, rent, groceries, an EMI, card spending and its bill,
    // a ₹20,000 SIP and ₹15,000 kept for a PS5.
    final list = [
      ...Account.defaults,
      const Account(
        id: 'mf',
        name: 'Mutual funds',
        type: AccountType.investment,
        openingBalancePaise: 50000000, // ₹5,00,000 already invested
        sortOrder: 5,
      ),
      const Account(
        id: 'car',
        name: 'Car loan',
        type: AccountType.loan,
        openingBalancePaise: -40000000, // ₹4,00,000 left to repay
        sortOrder: 6,
      ),
    ];
    final d = DateTime(2026, 3, 10);
    EntryDraft money(EntryType t, int rupees, {String? pay, String? acc}) =>
        EntryDraft(
          type: t,
          amountPaise: r(rupees),
          date: d,
          paymentMethod: pay,
          account: acc,
        );
    EntryDraft move(int rupees, String from, String to) => EntryDraft(
      type: EntryType.transfer,
      amountPaise: r(rupees),
      date: d,
      fromAccount: from,
      toAccount: to,
    );
    final entries = [
      _e('sal1', money(EntryType.income, 41000, pay: 'Net banking')),
      _e('sal2', money(EntryType.income, 52000, acc: 'Savings account')),
      _e('rent', money(EntryType.expense, 18000, pay: 'UPI')),
      _e('grocery', money(EntryType.expense, 8000, pay: 'Credit card')),
      _e('emi', move(12000, 'Bank account', 'Car loan')),
      _e('card-bill', move(8000, 'Bank account', 'Credit card')),
      _e('sip', move(20000, 'Bank account', 'Mutual funds')),
      _e(
        'ps5',
        EntryDraft(
          type: EntryType.goal,
          amountPaise: r(50000),
          date: DateTime(2026, 12, 1),
          name: 'PS5',
          savedSoFarPaise: r(15000),
          goalAccount: 'Savings account',
        ),
      ),
      _e('gone', money(EntryType.expense, 999, pay: 'Cash'), deleted: true),
    ];
    final balances = accountBalances(entries, d, list: list);
    final m = summarizeMoney(balances, list, entries);

    test('balances by account', () {
      expect(balances['Bank account'], r(41000 - 18000 - 12000 - 8000 - 20000));
      expect(balances['Savings account'], r(52000));
      expect(balances['Credit card'], 0); // spent 8,000, paid 8,000
      expect(balances['Cash'], 0); // the deleted entry doesn't count
      expect(balances['Mutual funds'], r(500000 + 20000));
      expect(balances['Car loan'], r(-400000 + 12000));
    });

    test('spending counts once: card bill and SIP are not expenses', () {
      final spent = entries
          .where((e) => !e.isDeleted && e.type == EntryType.expense)
          .fold(0, (s, e) => s + e.amountPaise);
      expect(spent, r(18000 + 8000));
    });

    test('summary splits spendable, reserved, invested and owed', () {
      expect(m.spendable, r(52000 - 17000));
      expect(m.reserved, r(15000));
      expect(m.cardDue, 0);
      expect(m.invested, r(520000));
      expect(m.loansOwed, r(388000));
      expect(m.available, r(35000 - 15000));
      expect(m.netWorth, r(35000 + 520000 - 388000));
    });
  });

  test('old entries without an account follow their payment method', () {
    final e = _e(
      'old',
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 100,
        date: DateTime(2025),
        paymentMethod: 'Wallet',
      ),
    );
    expect(e.accountName, 'Wallet');
    expect(accountBalances([e], DateTime(2026))['Wallet'], -100);
  });

  test('renaming an account updates transfers and old entries', () async {
    final repo = InMemoryEntryRepository();
    await repo.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 100,
        date: DateTime(2026),
        paymentMethod: 'UPI',
      ),
      id: 'a',
    );
    await repo.add(
      EntryDraft(
        type: EntryType.transfer,
        amountPaise: 100,
        date: DateTime(2026),
        fromAccount: 'Bank account',
        toAccount: 'Cash',
      ),
      id: 'b',
    );
    await repo.renameAccount('Bank account', 'HDFC');
    final all = {for (final e in await repo.all()) e.id: e};
    expect(all['a']!.accountName, 'HDFC');
    expect(all['b']!.data.fromAccount, 'HDFC');
    expect(all['b']!.data.toAccount, 'Cash');
  });

  group('review of old entries', () {
    final d = DateTime(2025, 6, 1);
    EntryDraft bill(
      String? sub, {
      String? name,
      String method = 'Net banking',
    }) => EntryDraft(
      type: EntryType.expense,
      amountPaise: r(9000),
      date: d,
      category: 'Bills',
      subcategory: sub,
      name: name,
      paymentMethod: method,
    );
    final entries = [
      _e('bill', bill('Credit Card')),
      // Filed under Bills › EMI but named as a card bill (as in the sheet).
      _e('named', bill('EMI', name: 'Credit card bill')),
      _e('emi', bill('EMI', name: 'Car EMI')),
      _e('fromCard', bill('Credit Card', method: 'Credit card')),
      _e(
        'sip',
        EntryDraft(
          type: EntryType.expense,
          amountPaise: r(5000),
          date: d,
          category: 'Investment',
          subcategory: 'SIP',
          paymentMethod: 'UPI',
        ),
      ),
    ];

    test('suggests card bills as transfers onto the card, nothing else', () {
      final found = findReclassifications(entries, Account.defaults);
      expect(found.map((r) => r.entry.id), unorderedEquals(['bill', 'named']));
      final b = found.firstWhere((r) => r.entry.id == 'bill');
      expect(b.reason, ReclassifyReason.cardBill);
      expect(b.draft.type, EntryType.transfer);
      expect(b.draft.fromAccount, 'Bank account');
      expect(b.draft.toAccount, 'Credit card');
      expect(b.draft.amountPaise, r(9000));
    });

    test('no card account, nothing to suggest', () {
      final noCard = [
        for (final a in Account.defaults)
          if (a.type != AccountType.creditCard) a,
      ];
      expect(findReclassifications(entries, noCard), isEmpty);
    });
  });

  test('savings category is saving, not spending', () {
    Entry saved(String cat) => _e(
      cat,
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 100,
        date: DateTime(2026),
        category: cat,
      ),
    );
    expect(saved(savingsCategory).isSaving, isTrue);
    expect(saved('Investment').isSaving, isTrue); // older installs' name
    expect(saved('Food').isSaving, isFalse);
    expect(saved('Food').isSpending, isTrue);
    expect(saved(savingsCategory).isSpending, isFalse);
  });

  test('balances from a start date skip older entries', () {
    final old = Entry(
      id: 'old',
      data: EntryDraft(
        type: EntryType.expense,
        amountPaise: 500,
        date: DateTime(2026, 11, 1),
        paymentMethod: 'Cash',
      ),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    final opened = [Account.defaults.first.copyWith(openingBalancePaise: 1000)];
    final now = DateTime(2026, 12, 10);
    expect(accountBalances([old], now, list: opened)['Cash'], 500);
    expect(
      accountBalances(
        [old],
        now,
        list: opened,
        from: DateTime(2026, 12, 10),
      )['Cash'],
      1000,
    );
  });

  test('Couple Mode: a payment method uses my own account of that kind', () {
    const list = [
      Account(id: '1', name: 'Bank account', type: AccountType.bank, owner: 'a'),
      Account(
        id: '2',
        name: 'Bank account (Bani)',
        type: AccountType.bank,
        owner: 'b',
      ),
      Account(id: '3', name: 'Joint cash', type: AccountType.cash),
    ];
    expect(accountForMethod('UPI', list, 'b'), 'Bank account (Bani)');
    expect(accountForMethod('UPI', list, 'a'), 'Bank account');
    expect(accountForMethod('Cash', list, 'b'), 'Joint cash'); // joint
    expect(accountForMethod('Wallet', list, 'b'), isNull); // none: default
    expect(accountForMethod('UPI', list, null), isNull); // Personal Mode
    expect(
      mineFirst(list, 'b').map((x) => x.id),
      ['2', '3', '1'],
    );
  });
}
