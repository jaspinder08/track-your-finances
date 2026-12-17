import '../../../core/utils/money.dart';
import 'entry.dart';
import 'transaction_options.dart';

/// Pure validation and draft-building rules for the Add/Edit Transaction form,
/// kept separate from UI presentation widgets.
abstract final class TransactionFormLogic {
  static String? validateAmount(String raw) =>
      parsePaise(raw) == null ? 'Enter an amount, e.g. 250 or 99.50' : null;

  static String? validateCategory(CategoryOption? selected) =>
      selected == null ? 'Pick a category' : null;

  static String? validateName({
    required EntryType type,
    required String rawName,
  }) {
    if (type == EntryType.goal && rawName.trim().isEmpty) {
      return 'Name your goal';
    }
    return null;
  }

  static EntryDraft buildDraft({
    required EntryType type,
    required String amountText,
    required DateTime date,
    required String nameText,
    required String descriptionText,
    required String savedSoFarText,
    required CategoryOption? category,
    required String? subcategory,
    required String paymentMethod,
    required String? fromAccount,
    required String? toAccount,
    required bool recurring,
    required int repeatEvery,
    required RepeatUnit repeatUnit,
    int? repeatTimes,
    String? goalAccount,
    String? account,
  }) {
    String? clean(String s) => s.trim().isEmpty ? null : s.trim();
    final isMoneyFlow = type == EntryType.expense || type == EntryType.income;
    return EntryDraft(
      type: type,
      amountPaise: parsePaise(amountText)!,
      date: date,
      name: clean(nameText),
      description: clean(descriptionText),
      category: isMoneyFlow ? category?.name : null,
      subcategory: isMoneyFlow ? subcategory : null,
      paymentMethod: isMoneyFlow ? paymentMethod : null,
      fromAccount: type == EntryType.transfer ? fromAccount : null,
      toAccount: type == EntryType.transfer ? toAccount : null,
      // Income, spending and transfers can repeat (a monthly SIP is a
      // recurring transfer into an investment account).
      repeat: (isMoneyFlow || type == EntryType.transfer) && recurring
          ? Repeat(
              every: repeatEvery,
              unit: repeatUnit,
              times: repeatTimes != null && repeatTimes >= 2
                  ? repeatTimes
                  : null,
            )
          : null,
      goalAccount: type == EntryType.goal ? goalAccount : null,
      account: isMoneyFlow ? account : null,
      savedSoFarPaise: type == EntryType.goal
          ? parsePaise(savedSoFarText)
          : null,
    );
  }
}
