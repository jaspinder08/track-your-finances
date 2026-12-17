import 'package:flutter/foundation.dart';

import 'transaction_options.dart';

/// What the add sheet hands back when the user taps Add.
class EntryDraft {
  EntryDraft({
    required this.type,
    required this.amountPaise,
    required this.date,
    this.name,
    this.description,
    this.category,
    this.subcategory,
    this.paymentMethod,
    this.fromAccount,
    this.toAccount,
    this.savedSoFarPaise,
    this.repeat,
    this.account,
    this.goalAccount,
  });

  final EntryType type;
  final int amountPaise;
  final DateTime date;
  final String? name;
  final String? description;
  final String? category;
  final String? subcategory;
  final String? paymentMethod;
  final String? fromAccount;
  final String? toAccount;
  final int? savedSoFarPaise;

  /// Set when the entry repeats, e.g. rent every 1 month.
  final Repeat? repeat;

  /// Income or expense: the account the money goes into or comes out of.
  /// Null on entries saved before v8, which use [paymentMethod] instead
  /// (see `accountOf`).
  final String? account;

  /// Goal: the account holding the money saved so far. That money stays in
  /// the account but is shown as reserved, not available to spend.
  final String? goalAccount;

  /// Same draft with some fields changed. Every copy goes through here so a
  /// new field can't be dropped by one of them.
  EntryDraft copyWith({
    DateTime? date,
    String? category,
    String? fromAccount,
    String? toAccount,
    String? account,
    String? goalAccount,
    int? savedSoFarPaise,
    bool clearRepeat = false,
  }) => EntryDraft(
    type: type,
    amountPaise: amountPaise,
    date: date ?? this.date,
    name: name,
    description: description,
    category: category ?? this.category,
    subcategory: subcategory,
    paymentMethod: paymentMethod,
    fromAccount: fromAccount ?? this.fromAccount,
    toAccount: toAccount ?? this.toAccount,
    savedSoFarPaise: savedSoFarPaise ?? this.savedSoFarPaise,
    repeat: clearRepeat ? null : repeat,
    account: account ?? this.account,
    goalAccount: goalAccount ?? this.goalAccount,
  );

  /// A one-off copy for [day] (used by "Duplicate"): same details, no
  /// repeat, so copying rent doesn't start a second series.
  EntryDraft copyFor(DateTime day) => copyWith(date: day, clearRepeat: true);

  /// Same draft with a new saved amount (used by goal contributions).
  EntryDraft withSaved(int savedPaise) => copyWith(savedSoFarPaise: savedPaise);
}

enum RepeatUnit {
  day('Day', 'Days'),
  week('Week', 'Weeks'),
  month('Month', 'Months'),
  year('Year', 'Years');

  const RepeatUnit(this.one, this.many);
  final String one;
  final String many;
}

@immutable
class Repeat {
  const Repeat({required this.every, required this.unit, this.times});
  final int every;
  final RepeatUnit unit;

  /// How many times in all, counting the first (e.g. 24 for a two-year EMI).
  /// Null repeats forever.
  final int? times;
}

/// An entry saved in SQLite: the draft plus its id and timestamps.
@immutable
class Entry {
  const Entry({
    required this.id,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
    this.seriesId,
    this.isDeleted = false,
    this.createdBy,
    this.updatedBy,
  });

  /// Couple Mode: the member who added it, and who last changed (or
  /// deleted) it. Null until it's been shared.
  final String? createdBy;
  final String? updatedBy;

  final String id;
  final EntryDraft data;

  /// For an auto-created copy of a recurring entry: the original's id.
  final String? seriesId;
  final bool isDeleted;

  /// The original of a recurring series (copies don't repeat themselves).
  bool get isSeriesRoot => data.repeat != null && seriesId == null;
  final DateTime createdAt;
  final DateTime updatedAt;

  EntryType get type => data.type;
  int get amountPaise => data.amountPaise;
  DateTime get date => data.date;

  /// Signed effect on the balance: income +, expense −, others 0.
  int get balanceEffect => switch (type) {
    EntryType.income => amountPaise,
    EntryType.expense => -amountPaise,
    EntryType.transfer || EntryType.goal => 0,
  };

  /// Money put aside under [savingsCategory]: out of an account, but saved
  /// rather than spent.
  bool get isSaving =>
      type == EntryType.expense && isSavingsCategory(data.category);

  /// An expense that's real spending (not saving).
  bool get isSpending => type == EntryType.expense && !isSaving;

  /// Income or expense: the account the money moved in or out of. Entries
  /// from before v8 fall back to their payment method's default account.
  String? get accountName => switch (type) {
    EntryType.income || EntryType.expense =>
      data.account ?? accountForPaymentMethod(data.paymentMethod),
    _ => null,
  };

  /// Line shown in lists: name, else category, else transfer route.
  String get title =>
      data.name ??
      data.category ??
      (type == EntryType.transfer
          ? '${data.fromAccount} → ${data.toAccount}'
          : type.label);
}
