import 'package:sqflite/sqflite.dart';

/// Defines the `accounts` table (v8): where money sits. Replaces the five
/// fixed account names that older builds kept in code.
///
/// Entries point at an account by its [colName], like they do for
/// categories, so renaming an account updates the entries that use it.
/// The five defaults use their name as their id too, which keeps every
/// entry saved before v8 pointing at the right account with no rewrite.
class AccountTable {
  AccountTable._();

  static const String tableName = 'accounts';

  static const String colId = 'id';
  static const String colName = 'name';
  static const String colType = 'type';
  static const String colOwner = 'owner';
  static const String colOpeningBalancePaise = 'opening_balance_paise';
  static const String colSortOrder = 'sort_order';
  static const String colIsDeleted = 'is_deleted';
  static const String colSyncStatus = 'sync_status';
  static const String colCreatedAt = 'created_at';
  static const String colUpdatedAt = 'updated_at';

  /// Allowed values of [colType]; matches `AccountType` names.
  static const types = [
    'cash',
    'bank',
    'savings',
    'credit_card',
    'wallet',
    'investment',
    'loan',
  ];

  static const String createTableQuery =
      '''
    CREATE TABLE $tableName (
      $colId TEXT PRIMARY KEY NOT NULL,
      $colName TEXT NOT NULL,
      $colType TEXT NOT NULL CHECK($colType IN ('cash', 'bank', 'savings', 'credit_card', 'wallet', 'investment', 'loan')),
      $colOwner TEXT,
      $colOpeningBalancePaise INTEGER NOT NULL DEFAULT 0,
      $colSortOrder INTEGER NOT NULL DEFAULT 0,
      $colIsDeleted INTEGER NOT NULL DEFAULT 0 CHECK($colIsDeleted IN (0, 1)),
      $colSyncStatus TEXT NOT NULL DEFAULT 'pending_create' CHECK($colSyncStatus IN ('synced', 'pending_create', 'pending_update', 'pending_delete')),
      $colCreatedAt TEXT NOT NULL,
      $colUpdatedAt TEXT NOT NULL
    );
  ''';

  /// The accounts every install starts with: (name, type).
  static const defaults = [
    ('Cash', 'cash'),
    ('Bank account', 'bank'),
    ('Savings account', 'savings'),
    ('Credit card', 'credit_card'),
    ('Wallet', 'wallet'),
  ];

  /// Rows for [defaults], stamped with [now] (UTC ISO-8601).
  static List<Map<String, Object?>> defaultRows(String now) => [
    for (final (i, (name, type)) in defaults.indexed)
      {
        colId: name,
        colName: name,
        colType: type,
        colOwner: null,
        colOpeningBalancePaise: 0,
        colSortOrder: i,
        colIsDeleted: 0,
        colSyncStatus: 'pending_create',
        colCreatedAt: now,
        colUpdatedAt: now,
      },
  ];

  /// Creates the table and adds the defaults (used by create and v8
  /// upgrade). Does nothing if the table is already there.
  static Future<void> createWithDefaults(DatabaseExecutor db) async {
    final exists = await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?",
      [tableName],
    );
    if (exists.isNotEmpty) return;
    await db.execute(createTableQuery);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in defaultRows(now)) {
      await db.insert(tableName, row);
    }
  }
}
