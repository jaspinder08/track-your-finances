import '../../database/database_helper.dart';
import '../../database/tables/account_table.dart';
import 'backup_snapshot.dart';
import 'backup_validation.dart';

/// Oldest SQLite schema version supported for backward-compatible restore.
///
/// v6 introduced `month_key` and `effective_from` on `category_budgets`.
/// v7 added only the transient `restore_journal` table (never backed up), so v6
/// snapshots share the exact same backed-up table columns as v7.
const minSupportedBackupSchemaVersion = 6;

/// Migrates a decoded backup payload from a supported older [schemaVersion]
/// to [DatabaseHelper.databaseVersion] without modifying the source file.
({Map<String, Object?> payload, int sourceSchemaVersion}) migrateBackupPayload(
  Map<String, Object?> payload,
) {
  if (payload['formatVersion'] != backupFormatVersion) {
    throw const FormatException('This backup format is not supported.');
  }
  final rawSchema = payload['schemaVersion'];
  if (rawSchema is! int) {
    throw const FormatException(
      'This backup format or database version is unsupported.',
    );
  }
  if (rawSchema > DatabaseHelper.databaseVersion) {
    throw const FormatException(
      'This backup was created using a newer version of TYF. '
      'Update the application before restoring it.',
    );
  }
  if (rawSchema < minSupportedBackupSchemaVersion) {
    throw const FormatException(
      'This backup was created using an unsupported older version of TYF.',
    );
  }

  var current = Map<String, Object?>.from(payload);
  var version = rawSchema;

  while (version < DatabaseHelper.databaseVersion) {
    current = switch (version) {
      6 => _migrateV6ToV7(current),
      7 => _migrateV7ToV8(current),
      8 => _migrateV8ToV9(current),
      _ => throw const FormatException(
        'This backup was created using an unsupported older version of TYF.',
      ),
    };
    version++;
  }

  return (payload: current, sourceSchemaVersion: rawSchema);
}

Map<String, Object?> _migrateV6ToV7(Map<String, Object?> payload) {
  // v7 only added `restore_journal` (excluded from backups); table schemas for
  // `entries`, `category_budgets`, and `user_categories` are identical to v6.
  final rawTables = payload['tables'];
  if (rawTables is! Map<String, Object?>) {
    throw const FormatException('Invalid backup records or metadata.');
  }
  return {
    ...payload,
    'schemaVersion': 7,
    'recordCounts': {
      for (final table in backupTables)
        if (rawTables[table] is List) table: (rawTables[table] as List).length,
    },
  };
}

/// v8 added the `accounts` table and three nullable `entries` columns. A v7
/// backup gets the default accounts plus one for every other account name
/// its transfers used, so nothing it refers to goes missing.
Map<String, Object?> _migrateV7ToV8(Map<String, Object?> payload) {
  final rawTables = payload['tables'];
  if (rawTables is! Map<String, Object?> || rawTables['entries'] is! List) {
    throw const FormatException('Invalid backup records or metadata.');
  }
  final entries = [
    for (final row in rawTables['entries'] as List)
      if (row is Map<String, Object?>)
        {
          ...row,
          'repeat_times': null,
          'account': null,
          'goal_account': null,
          'created_by': null,
          'updated_by': null,
        }
      else
        row,
  ];
  final created = payload['createdAt'] is String
      ? payload['createdAt'] as String
      : DateTime.now().toUtc().toIso8601String();
  final accounts = AccountTable.defaultRows(created);
  final known = {for (final a in accounts) a[AccountTable.colName] as String};
  for (final row in entries) {
    if (row is! Map<String, Object?>) continue;
    for (final key in ['from_account', 'to_account']) {
      final name = row[key];
      if (name is! String || name == 'Balance adjustment') continue;
      if (!known.add(name)) continue;
      accounts.add({
        ...accounts.first,
        AccountTable.colId: name,
        AccountTable.colName: name,
        AccountTable.colType: 'bank',
        AccountTable.colSortOrder: accounts.length,
      });
    }
  }
  final tables = {...rawTables, 'entries': entries, 'accounts': accounts};
  return {
    ...payload,
    'schemaVersion': 8,
    'tables': tables,
    'recordCounts': {
      for (final table in backupTables)
        if (tables[table] is List) table: (tables[table] as List).length,
    },
  };
}

/// v9 changed no tables. Early v8 test builds lacked the two "who" columns
/// on entries; backups from them get those columns, empty.
Map<String, Object?> _migrateV8ToV9(Map<String, Object?> payload) {
  final rawTables = payload['tables'];
  if (rawTables is! Map<String, Object?> || rawTables['entries'] is! List) {
    throw const FormatException('Invalid backup records or metadata.');
  }
  return {
    ...payload,
    'schemaVersion': 9,
    'tables': {
      ...rawTables,
      'entries': [
        for (final row in rawTables['entries'] as List)
          if (row is Map<String, Object?>)
            {'created_by': null, 'updated_by': null, ...row}
          else
            row,
      ],
    },
  };
}
