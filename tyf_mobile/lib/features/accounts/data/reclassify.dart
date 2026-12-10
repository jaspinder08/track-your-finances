import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import 'account.dart';

/// Why an old entry should change under the v8 money model.
enum ReclassifyReason {
  /// Spending filed under Investment (a SIP, PPF, FD...): money moved into
  /// an investment, not spent.
  investment,

  /// Spending filed under Bills › Credit Card: paying the card bill moves
  /// money to the card. The purchases were already counted as spending.
  cardBill,
}

/// One suggested change, shown on the review screen to accept or skip.
class Reclassification {
  const Reclassification({
    required this.entry,
    required this.reason,
    required this.draft,
  });

  final Entry entry;
  final ReclassifyReason reason;

  /// What the entry becomes if accepted: a transfer.
  final EntryDraft draft;
}

/// Name of the investment account created when there isn't one yet.
const defaultInvestmentAccount = 'Investments';

/// Category and subcategory that old builds used for card bill payments.
const _billsCategory = 'Bills';
const _cardBillSubcategory = 'Credit Card';
const _investmentCategory = 'Investment';

bool isOldInvestment(EntryDraft d) =>
    d.type == EntryType.expense && d.category == _investmentCategory;

bool isOldCardBill(EntryDraft d) =>
    d.type == EntryType.expense &&
    d.category == _billsCategory &&
    d.subcategory == _cardBillSubcategory;

/// Suggested changes for [entries], given the household's [accounts].
/// Investment spending goes to the first investment account (or
/// [defaultInvestmentAccount], which the review creates on accept); card
/// bills go to the first credit card account. A card bill is skipped when
/// there's no card account, or when it was paid from the card itself.
List<Reclassification> findReclassifications(
  List<Entry> entries,
  List<Account> accounts,
) {
  final investment =
      accounts
          .where((a) => a.type == AccountType.investment)
          .firstOrNull
          ?.name ??
      defaultInvestmentAccount;
  final card = accounts
      .where((a) => a.type == AccountType.creditCard)
      .firstOrNull
      ?.name;

  final out = <Reclassification>[];
  for (final e in entries) {
    if (e.isDeleted) continue;
    final d = e.data;
    final from = e.accountName;
    if (from == null) continue;
    if (isOldInvestment(d)) {
      out.add(
        Reclassification(
          entry: e,
          reason: ReclassifyReason.investment,
          draft: _asTransfer(d, from: from, to: investment),
        ),
      );
    } else if (isOldCardBill(d) && card != null && from != card) {
      out.add(
        Reclassification(
          entry: e,
          reason: ReclassifyReason.cardBill,
          draft: _asTransfer(d, from: from, to: card),
        ),
      );
    }
  }
  out.sort((a, b) => b.entry.date.compareTo(a.entry.date));
  return out;
}

/// The same money, date, notes and repeat, as a transfer. The old
/// subcategory (e.g. "SIP") becomes the name if it had none.
EntryDraft _asTransfer(
  EntryDraft d, {
  required String from,
  required String to,
}) => EntryDraft(
  type: EntryType.transfer,
  amountPaise: d.amountPaise,
  date: d.date,
  name: d.name ?? d.subcategory ?? d.category,
  description: d.description,
  fromAccount: from,
  toAccount: to,
  repeat: d.repeat,
);
