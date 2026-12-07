import '../../database/database_helper.dart';
import '../../database/tables/category_budget_table.dart';
import '../../database/tables/entry_table.dart';
import '../../database/tables/user_category_table.dart';
import '../accounts/data/account_balances.dart' show adjustmentAccount;
import '../transactions/data/transaction_options.dart';

typedef BackupRow = Map<String, Object?>;

const backupTables = [
  EntryTable.tableName,
  CategoryBudgetTable.tableName,
  UserCategoryTable.tableName,
];

class BackupSnapshot {
  const BackupSnapshot({
    required this.id,
    required this.createdAt,
    required this.appVersion,
    required this.tables,
    required this.preferences,
    this.sourceSchemaVersion = DatabaseHelper.databaseVersion,
  });

  final String id;
  final DateTime createdAt;
  final String appVersion;
  final Map<String, List<BackupRow>> tables;
  final Map<String, Object?> preferences;
  final int sourceSchemaVersion;

  bool get wasMigrated =>
      sourceSchemaVersion < DatabaseHelper.databaseVersion;

  Iterable<BackupRow> liveRows(String table) =>
      tables[table]!.where((row) => row['is_deleted'] == 0);

  /// Active income and expense transactions (excludes transfers, adjustments, and goals).
  int get transactionCount => liveRows('entries')
      .where((row) => row['type'] == 'income' || row['type'] == 'expense')
      .length;

  /// Active account-to-account transfers (excludes internal balance adjustments).
  int get transferCount => liveRows('entries')
      .where(
        (row) =>
            row['type'] == 'transfer' &&
            row['from_account'] != adjustmentAccount,
      )
      .length;

  int get goalCount =>
      liveRows('entries').where((row) => row['type'] == 'goal').length;

  int get overallMonthlyBudgetCount => liveRows('category_budgets')
      .where(
        (row) =>
            row['month_key'] != CategoryBudgetTable.recurringMonthKey &&
            row['category'] == CategoryBudgetTable.overallCategory,
      )
      .length;

  int get categoryBudgetCount => liveRows('category_budgets')
      .where(
        (row) =>
            row['month_key'] != CategoryBudgetTable.recurringMonthKey &&
            row['category'] != CategoryBudgetTable.overallCategory,
      )
      .length;

  int get recurringBudgetCount => liveRows('category_budgets')
      .where((row) => row['month_key'] == CategoryBudgetTable.recurringMonthKey)
      .length;

  int get customCategoryCount => liveRows('user_categories').length;

  int get accountCount => {
    ...accounts,
    ...?((preferences['setup_accounts'] as List?)?.cast<String>()),
    for (final row in liveRows('entries'))
      for (final key in ['from_account', 'to_account'])
        if (row[key] case final String account)
          if (account != adjustmentAccount) account,
  }.length;
}
