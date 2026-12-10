import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../transactions/data/entry.dart';
import '../../transactions/data/entry_repository.dart';
import '../../transactions/data/transaction_options.dart';
import 'account.dart';
import 'account_repository.dart';

/// The hidden "account" that balance corrections come from, so setting an
/// account's balance doesn't count as income or spending.
const adjustmentAccount = 'Balance adjustment';

/// Which default account a payment method draws from (or pays into).
String accountFor(String? paymentMethod) =>
    accountForPaymentMethod(paymentMethod);

/// Each account's balance from entries dated up to [now]: its opening
/// balance, plus income, minus spending, with transfers moving money across.
/// [list] defaults to the five default accounts.
Map<String, int> accountBalances(
  List<Entry> entries,
  DateTime now, {
  List<Account>? list,
}) {
  final end = DateTime(now.year, now.month, now.day + 1);
  final out = {
    for (final a in list ?? Account.defaults) a.name: a.openingBalancePaise,
  };
  void move(String? account, int paise) {
    if (account == null || account == adjustmentAccount) return;
    out[account] = (out[account] ?? 0) + paise;
  }

  for (final e in entries) {
    if (e.isDeleted || !e.date.isBefore(end)) continue;
    final d = e.data;
    switch (e.type) {
      case EntryType.income:
        move(e.accountName, d.amountPaise);
      case EntryType.expense:
        move(e.accountName, -d.amountPaise);
      case EntryType.transfer:
        move(d.fromAccount, -d.amountPaise);
        move(d.toAccount, d.amountPaise);
      case EntryType.goal:
        break;
    }
  }
  return out;
}

/// True if [e] touches [account] (for "See transactions").
bool entryTouches(Entry e, String account) => switch (e.type) {
  EntryType.income || EntryType.expense => e.accountName == account,
  EntryType.transfer =>
    e.data.fromAccount == account || e.data.toAccount == account,
  EntryType.goal => e.data.goalAccount == account,
};

final accountBalancesProvider = Provider<Map<String, int>>(
  (ref) => accountBalances(
    ref.watch(entriesProvider).value ?? const [],
    DateTime.now(),
    list: ref.watch(accountsProvider),
  ),
);

/// Where the household's money stands, split the way the vision's
/// dashboard needs it. All amounts in paise; owed amounts are positive.
class MoneySummary {
  const MoneySummary({
    required this.spendable,
    required this.reserved,
    required this.cardDue,
    required this.invested,
    required this.loansOwed,
    required this.netWorth,
  });

  /// Cash, bank, savings and wallet balances added up.
  final int spendable;

  /// Money in those accounts set aside for goals.
  final int reserved;

  /// Credit card spending not yet paid back.
  final int cardDue;

  /// Balances of investment accounts (SIPs, funds, PPF...).
  final int invested;

  /// What's left to repay on loans.
  final int loansOwed;

  /// Everything you have minus everything you owe.
  final int netWorth;

  /// What you can spend without touching goal money: spendable minus
  /// reserved, minus the card bill still to pay.
  int get available => spendable - reserved - cardDue;
}

/// Splits [balances] by account type. Accounts missing from [list] (an old
/// name nothing renamed) count as spendable bank money.
MoneySummary summarizeMoney(
  Map<String, int> balances,
  List<Account> list,
  List<Entry> entries,
) {
  final types = {for (final a in list) a.name: a.type};
  var spendable = 0, cardDue = 0, invested = 0, loans = 0, net = 0;
  balances.forEach((name, paise) {
    net += paise;
    switch (types[name] ?? AccountType.bank) {
      case AccountType.creditCard:
        if (paise < 0) cardDue -= paise;
      case AccountType.loan:
        if (paise < 0) loans -= paise;
      case AccountType.investment:
        invested += paise;
      case AccountType.cash ||
          AccountType.bank ||
          AccountType.savings ||
          AccountType.wallet:
        spendable += paise;
    }
  });
  var reserved = 0;
  for (final e in entries) {
    if (e.isDeleted || e.type != EntryType.goal) continue;
    final at = e.data.goalAccount;
    if (at == null || !(types[at] ?? AccountType.bank).isLiquid) continue;
    reserved += e.data.savedSoFarPaise ?? 0;
  }
  return MoneySummary(
    spendable: spendable,
    reserved: reserved,
    cardDue: cardDue,
    invested: invested,
    loansOwed: loans,
    netWorth: net,
  );
}

final moneySummaryProvider = Provider<MoneySummary>(
  (ref) => summarizeMoney(
    ref.watch(accountBalancesProvider),
    ref.watch(accountsProvider),
    ref.watch(entriesProvider).value ?? const [],
  ),
);

/// The header's balance pill and the Accounts page total: spending money
/// (cash, bank, savings, wallet and card balances), minus goal money. With
/// only the default accounts and no linked goals this is the plain sum of
/// all balances, as before v8.
final totalBalanceProvider = Provider<int>((ref) {
  final m = ref.watch(moneySummaryProvider);
  return m.spendable - m.cardDue - m.reserved;
});

/// A transfer from/to [adjustmentAccount] that makes [account] read
/// [target]. Null if it already does.
EntryDraft? adjustmentFor(
  String account,
  int current,
  int target,
  DateTime now,
) {
  final diff = target - current;
  if (diff == 0) return null;
  return EntryDraft(
    type: EntryType.transfer,
    amountPaise: diff.abs(),
    date: DateTime(now.year, now.month, now.day),
    name:
        'Balance set to ₹${(target / 100).toStringAsFixed(target % 100 == 0 ? 0 : 2)}',
    fromAccount: diff > 0 ? adjustmentAccount : account,
    toAccount: diff > 0 ? account : adjustmentAccount,
  );
}
