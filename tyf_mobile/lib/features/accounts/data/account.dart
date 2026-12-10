import 'package:flutter/material.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/palette.dart';
import '../../../database/tables/account_table.dart';

/// What kind of place money sits in. The kind decides how a balance counts:
/// spendable, invested, or owed.
enum AccountType {
  cash(
    'cash',
    'Cash',
    'Physical cash',
    AppIcons.paymentsOutlined,
    AppPalette.brightBlue,
  ),
  bank(
    'bank',
    'Bank account',
    'UPI, debit card & net banking',
    AppIcons.accountBalanceOutlined,
    AppPalette.violet,
  ),
  savings(
    'savings',
    'Savings',
    'Money set aside',
    AppIcons.savingsOutlined,
    AppPalette.green,
  ),
  creditCard(
    'credit_card',
    'Credit card',
    'Card spending to pay back',
    AppIcons.creditCardRounded,
    AppPalette.orange,
  ),
  wallet(
    'wallet',
    'Wallet',
    'Paytm, PhonePe & other wallets',
    AppIcons.accountBalanceWalletOutlined,
    AppPalette.purple,
  ),
  investment(
    'investment',
    'Investment',
    'SIPs, mutual funds, stocks, PPF, FDs',
    AppIcons.trendingUpRounded,
    AppPalette.green,
  ),
  loan(
    'loan',
    'Loan',
    'Home, car or personal loan you repay',
    AppIcons.accountBalanceOutlined,
    AppPalette.orange,
  );

  const AccountType(
    this.dbName,
    this.label,
    this.description,
    this.icon,
    this.color,
  );

  /// The value stored in `accounts.type`.
  final String dbName;
  final String label;
  final String description;
  final IconData icon;
  final Color color;

  static AccountType fromDb(String value) =>
      values.firstWhere((t) => t.dbName == value);

  /// Money you can spend today (before goal reservations).
  bool get isLiquid =>
      this == cash || this == bank || this == savings || this == wallet;

  /// A balance below zero here is money owed, not money you have.
  bool get isLiability => this == creditCard || this == loan;
}

/// Passed to [Account.copyWith] to clear the owner (a joint account).
const jointOwner = '';

/// One account the household keeps money in, or owes money on.
@immutable
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    this.owner,
    this.openingBalancePaise = 0,
    this.sortOrder = 0,
  });

  final String id;

  /// Unique (case-insensitive). Entries refer to an account by this name.
  final String name;
  final AccountType type;

  /// Who it belongs to in Couple Mode; null means joint, or just you.
  final String? owner;

  /// The balance before the first entry TYF knows about.
  final int openingBalancePaise;
  final int sortOrder;

  /// [owner]: pass [jointOwner] to make it joint.
  Account copyWith({
    String? name,
    AccountType? type,
    String? owner,
    int? openingBalancePaise,
    int? sortOrder,
  }) => Account(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    owner: owner == jointOwner ? null : (owner ?? this.owner),
    openingBalancePaise: openingBalancePaise ?? this.openingBalancePaise,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  /// The accounts every install starts with.
  static final defaults = [
    for (final (i, (name, type)) in AccountTable.defaults.indexed)
      Account(
        id: name,
        name: name,
        type: AccountType.fromDb(type),
        sortOrder: i,
      ),
  ];

  @override
  bool operator ==(Object other) =>
      other is Account &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.owner == owner &&
      other.openingBalancePaise == openingBalancePaise &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode =>
      Object.hash(id, name, type, owner, openingBalancePaise, sortOrder);
}
