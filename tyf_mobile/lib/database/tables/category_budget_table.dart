import 'package:sqflite/sqflite.dart';

/// Defines the `category_budgets` table: month-scoped overall and per-category
/// budgets (`month_key = 'YYYY-MM'`), plus recurring templates
/// (`month_key = 'recurring'` with `effective_from = 'YYYY-MM'`).
class CategoryBudgetTable {
  CategoryBudgetTable._();

  static const String tableName = 'category_budgets';

  static const String overallCategory = '__overall__';
  static const String recurringMonthKey = 'recurring';

  static const String colId = 'id';
  static const String colMonthKey = 'month_key';
  static const String colCategory = 'category';
  static const String colLimitPaise = 'limit_paise';
  static const String colAlert = 'alert_at_80';
  static const String colEffectiveFrom = 'effective_from';
  static const String colIsDeleted = 'is_deleted';
  static const String colSyncStatus = 'sync_status';
  static const String colCreatedAt = 'created_at';
  static const String colUpdatedAt = 'updated_at';

  static const String createTableQuery =
      '''
    CREATE TABLE $tableName (
      $colId TEXT PRIMARY KEY NOT NULL,
      $colMonthKey TEXT NOT NULL,
      $colCategory TEXT NOT NULL,
      $colLimitPaise INTEGER NOT NULL CHECK($colLimitPaise > 0),
      $colAlert INTEGER NOT NULL DEFAULT 1 CHECK($colAlert IN (0, 1)),
      $colEffectiveFrom TEXT,
      $colIsDeleted INTEGER NOT NULL DEFAULT 0 CHECK($colIsDeleted IN (0, 1)),
      $colSyncStatus TEXT NOT NULL DEFAULT 'pending_create' CHECK($colSyncStatus IN ('synced', 'pending_create', 'pending_update', 'pending_delete')),
      $colCreatedAt TEXT NOT NULL,
      $colUpdatedAt TEXT NOT NULL,
      UNIQUE($colMonthKey, $colCategory)
    );
  ''';

  /// Migrates v5 `category_budgets` (global `UNIQUE(category)`) to v6
  /// (`UNIQUE(month_key, category)`), preserving each row's creation month
  /// from `created_at` without fabricating historical months.
  static Future<void> upgradeToV6(Database db) async {
    final now = DateTime.now();
    final fallbackMonth =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';

    await db.execute('''
      CREATE TABLE ${tableName}_v6 (
        $colId TEXT PRIMARY KEY NOT NULL,
        $colMonthKey TEXT NOT NULL,
        $colCategory TEXT NOT NULL,
        $colLimitPaise INTEGER NOT NULL CHECK($colLimitPaise > 0),
        $colAlert INTEGER NOT NULL DEFAULT 1 CHECK($colAlert IN (0, 1)),
        $colEffectiveFrom TEXT,
        $colIsDeleted INTEGER NOT NULL DEFAULT 0 CHECK($colIsDeleted IN (0, 1)),
        $colSyncStatus TEXT NOT NULL DEFAULT 'pending_create' CHECK($colSyncStatus IN ('synced', 'pending_create', 'pending_update', 'pending_delete')),
        $colCreatedAt TEXT NOT NULL,
        $colUpdatedAt TEXT NOT NULL,
        UNIQUE($colMonthKey, $colCategory)
      );
    ''');

    await db.execute('''
      INSERT INTO ${tableName}_v6 (
        $colId, $colMonthKey, $colCategory, $colLimitPaise, $colAlert,
        $colEffectiveFrom, $colIsDeleted, $colSyncStatus, $colCreatedAt, $colUpdatedAt
      )
      SELECT
        $colId,
        CASE
          WHEN length($colCreatedAt) >= 7 THEN substr($colCreatedAt, 1, 7)
          ELSE '$fallbackMonth'
        END,
        $colCategory,
        $colLimitPaise,
        $colAlert,
        NULL,
        $colIsDeleted,
        'pending_update',
        $colCreatedAt,
        $colUpdatedAt
      FROM $tableName;
    ''');

    await db.execute('DROP TABLE $tableName;');
    await db.execute('ALTER TABLE ${tableName}_v6 RENAME TO $tableName;');
  }
}
