import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import 'account.dart';

/// Why an old entry should change under the v8 money model.
enum ReclassifyReason {
  /// A credit card bill payment filed as spending: paying the bill moves
  /// money onto the card. The purchases were already counted as spending.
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

/// Category and subcategory that old builds used for card bill payments.
const _billsCategory = 'Bills';
const _cardBillSubcategory = 'Credit Card';
final _cardBillWords = RegExp(
  r'credit\s*card\s*(bill|payment)',
  caseSensitive: false,
);

/// A card bill paid as an expense: under Bills › Credit Card, or any Bills
/// entry named like one (e.g. Bills › EMI "Credit card bill").
bool isOldCardBill(EntryDraft d) =>
    d.type == EntryType.expense &&
    d.category == _billsCategory &&
    (d.subcategory == _cardBillSubcategory ||
        [
          d.name,
          d.description,
        ].any((t) => t != null && _cardBillWords.hasMatch(t)));

/// Suggested changes for [entries], given the household's [accounts]:
/// card bills paid as spending become transfers onto the first credit card
/// account. Skipped when there's no card account, or when the bill was paid
/// from the card itself.
List<Reclassification> findReclassifications(
  List<Entry> entries,
  List<Account> accounts,
) {
  final card = accounts
      .where((a) => a.type == AccountType.creditCard)
      .firstOrNull
      ?.name;
  if (card == null) return const [];
  final out = <Reclassification>[];
  for (final e in entries) {
    if (e.isDeleted) continue;
    final from = e.accountName;
    if (from == null || from == card || !isOldCardBill(e.data)) continue;
    out.add(
      Reclassification(
        entry: e,
        reason: ReclassifyReason.cardBill,
        draft: _asTransfer(e.data, from: from, to: card),
      ),
    );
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
