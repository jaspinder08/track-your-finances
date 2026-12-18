import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'tables/account_table.dart';
import 'tables/entry_table.dart';
import 'tables/category_budget_table.dart';
import 'tables/user_category_table.dart';

/// Manages the SQLite database lifecycle: initialization, opening,
/// schema migrations, pragmas, and connection caching.
///
/// **Crucial Production Details:**
/// 1. Foreign keys are DISABLED by default in SQLite! We explicitly enable them
///    in [onConfigure] using `PRAGMA foreign_keys = ON;`.
/// 2. We enable Write-Ahead Logging (`PRAGMA journal_mode = WAL;`) for high concurrency,
///    allowing reading while a background sync write is in progress.
/// 3. Supports an in-memory override for lightning-fast unit tests.
class DatabaseHelper {
  static const String _defaultDatabaseName = 'tyf_database.db';
  static const int databaseVersion = 9;
  static const restoreJournal = 'backup_restore_journal';
  static const _createRestoreJournal =
      '''
    CREATE TABLE $restoreJournal (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      preferences TEXT NOT NULL
    )
  ''';

  Database? _database;
  Future<Database>? _initFuture;
  final String databaseName;

  /// Private constructor for singleton instance.
  DatabaseHelper._internal({this.databaseName = _defaultDatabaseName});

  /// The standard singleton instance for production use.
  static final DatabaseHelper instance = DatabaseHelper._internal();

  /// Factory constructor to support custom database names or test databases.
  factory DatabaseHelper.withName(String customDbName) {
    return DatabaseHelper._internal(databaseName: customDbName);
  }

  /// Accessor for the active SQLite database instance. Opens lazily if needed.
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _initFuture ??= _initDatabase().whenComplete(() => _initFuture = null);
    _database = await _initFuture;
    return _database!;
  }

  /// Allows unit tests to inject a pre-opened in-memory database.
  void setDatabaseForTesting(Database db) {
    _database = db;
  }

  /// Initializes the SQLite connection and configures callbacks.
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, databaseName);
    await _copyBeforeUpgrade(fullPath);

    return await openDatabase(
      fullPath,
      version: databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Before a schema upgrade, keeps a copy of the database file (and its WAL
  /// files) as `<name>.v<old>.bak`, so a failed migration can be recovered
  /// by hand. Only the latest copy for each old version is kept.
  Future<void> _copyBeforeUpgrade(String fullPath) async {
    if (databaseName == inMemoryDatabasePath) return;
    if (!await File(fullPath).exists()) return;
    final int oldVersion;
    final probe = await openDatabase(
      fullPath,
      readOnly: true,
      singleInstance: false,
    );
    try {
      oldVersion = await probe.getVersion();
    } finally {
      await probe.close();
    }
    if (oldVersion == 0 || oldVersion >= databaseVersion) return;
    for (final suffix in ['', '-wal', '-shm']) {
      final src = File('$fullPath$suffix');
      if (await src.exists()) {
        await src.copy('$fullPath.v$oldVersion.bak$suffix');
      }
    }
  }

  /// Invoked first when the database is created or opened.
  /// Enforces foreign key constraints and enables WAL mode.
  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
    // In-memory databases do not support WAL mode, so we apply WAL conditionally
    if (databaseName != inMemoryDatabasePath) {
      // journal_mode returns a row, so Android requires rawQuery, not execute.
      await db.rawQuery('PRAGMA journal_mode = WAL;');
    }
  }

  /// Runs when the database file is first created.
  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // The ledger (entries), budgets and categories. Older builds also
    // created unused legacy tables; on existing installs those stay, empty.
    batch.execute(EntryTable.createTableQuery);
    batch.execute(EntryTable.createIndexDate);
    batch.execute(CategoryBudgetTable.createTableQuery);
    batch.execute(UserCategoryTable.createTableQuery);

    batch.execute(_createRestoreJournal);
    await batch.commit(noResult: true);
    await AccountTable.createWithDefaults(db);
  }

  /// Handles schema migrations as the app evolves across releases.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // v2: add the `entries` table used by the add sheet.
    if (oldVersion < 2) {
      await db.execute(EntryTable.createTableQuery);
      await db.execute(EntryTable.createIndexDate);
    } else if (oldVersion < 3) {
      // v3: series_id (a fresh v2 create above already includes it).
      await db.execute(EntryTable.addSeriesIdColumn);
    }
    // v4: per-category monthly budgets. Created here with the current (v6)
    // schema, so the v6 rebuild below is only for tables made by v4/v5.
    if (oldVersion < 4) {
      await db.execute(CategoryBudgetTable.createTableQuery);
    }
    // v5: user-editable categories.
    if (oldVersion < 5) {
      await db.execute(UserCategoryTable.createTableQuery);
    }
    // v6: month-specific & recurring budgets.
    if (oldVersion >= 4 && oldVersion < 6) {
      await CategoryBudgetTable.upgradeToV6(db);
    }
    if (oldVersion < 7) await db.execute(_createRestoreJournal);
    // v8: accounts table, series that end, explicit and goal accounts,
    // who added/changed an entry. v9 runs the same checks again: test
    // builds marked v8 before every v8 column existed, so those phones
    // get the missing columns now. Each step skips what's already there.
    if (oldVersion < 9) {
      // Each step checks first, so a half-finished upgrade can run again.
      final have = {
        for (final c in await db.rawQuery(
          'PRAGMA table_info(${EntryTable.tableName})',
        ))
          c['name'] as String,
      };
      for (final (column, sql) in EntryTable.v8Columns) {
        if (!have.contains(column)) await db.execute(sql);
      }
      await AccountTable.createWithDefaults(db);
    }
  }

  /// Closes the database connection.
  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }
}
