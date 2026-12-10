import 'dart:convert';

import '../../database/database_helper.dart';
import '../../database/tables/account_table.dart';
import 'backup_migration.dart';
import 'backup_preferences.dart';
import 'backup_snapshot.dart';

const backupFormatVersion = 1;
const maxBackupBytes = 16 * 1024 * 1024;
const maxBackupRows = 100000;

const _syncStatuses = {
  'synced',
  'pending_create',
  'pending_update',
  'pending_delete',
};

final _month = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');
final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _uuid = RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');

bool _date(Object? value) =>
    value is String && DateTime.tryParse(value) != null;

bool _calendarDay(Object? value) =>
    value is String &&
    _day.hasMatch(value) &&
    DateTime.tryParse(value)?.toIso8601String().startsWith('${value}T') == true;

const _common = {'id', 'is_deleted', 'sync_status', 'created_at', 'updated_at'};

const _requiredText = {
  'entries': ['type', 'entry_date'],
  'category_budgets': ['month_key', 'category'],
  'user_categories': ['kind', 'name', 'emoji', 'subcategories'],
  'accounts': ['name', 'type'],
};

const _optionalText = {
  'entries': [
    'name',
    'description',
    'category',
    'subcategory',
    'payment_method',
    'from_account',
    'to_account',
    'repeat_unit',
    'series_id',
    'account',
    'goal_account',
    'created_by',
    'updated_by',
  ],
  'category_budgets': ['effective_from'],
  'user_categories': <String>[],
  'accounts': ['owner'],
};

const _integer = {
  'entries': [
    'amount_paise',
    'saved_so_far_paise',
    'repeat_every',
    'repeat_times',
  ],
  'category_budgets': ['limit_paise', 'alert_at_80'],
  'user_categories': ['sort_order'],
  'accounts': ['opening_balance_paise', 'sort_order'],
};

Never _invalid() =>
    throw const FormatException('Invalid backup records or metadata.');

BackupSnapshot validateBackup(Map<String, Object?> rawPayload) {
  final migrated = migrateBackupPayload(rawPayload);
  final payload = migrated.payload;
  final id = payload['id'];
  final timestamp = payload['createdAt'];
  final appVersion = payload['appVersion'];
  final rawTables = payload['tables'];
  final counts = payload['recordCounts'];
  final preferences = payload['preferences'];
  if (payload['formatVersion'] != backupFormatVersion ||
      payload['schemaVersion'] != DatabaseHelper.databaseVersion) {
    throw const FormatException(
      'This backup format or database version is unsupported.',
    );
  }
  if (id is! String ||
      !_uuid.hasMatch(id) ||
      timestamp is! String ||
      !timestamp.endsWith('Z') ||
      !_date(timestamp) ||
      appVersion is! String ||
      appVersion.isEmpty ||
      appVersion.length > 100 ||
      rawTables is! Map<String, Object?> ||
      counts is! Map<String, Object?> ||
      preferences is! Map<String, Object?> ||
      rawTables.length != backupTables.length ||
      counts.length != backupTables.length) {
    _invalid();
  }

  var total = 0;
  final tables = <String, List<BackupRow>>{};
  for (final name in backupTables) {
    final rawRows = rawTables[name];
    if (rawRows is! List || counts[name] != rawRows.length) _invalid();
    total += rawRows.length;
    if (total > maxBackupRows) _invalid();
    final ids = <String>{};
    final rows = <BackupRow>[];
    final fields = {
      ..._common,
      ..._requiredText[name]!,
      ..._optionalText[name]!,
      ..._integer[name]!,
    };
    for (final raw in rawRows) {
      if (raw is! BackupRow ||
          raw.length != fields.length ||
          !fields.every(raw.containsKey)) {
        _invalid();
      }
      final rowId = raw['id'];
      if (rowId is! String ||
          rowId.trim().isEmpty ||
          rowId.length > 256 ||
          !ids.add(rowId) ||
          !{0, 1}.contains(raw['is_deleted']) ||
          raw['is_deleted'] is! int ||
          !_syncStatuses.contains(raw['sync_status']) ||
          !_date(raw['created_at']) ||
          !_date(raw['updated_at']) ||
          !_requiredText[name]!.every((key) => raw[key] is String) ||
          !_optionalText[name]!.every(
            (key) => raw[key] == null || raw[key] is String,
          ) ||
          !_integer[name]!.every(
            (key) => raw[key] == null || raw[key] is int,
          )) {
        _invalid();
      }
      rows.add(Map.unmodifiable(raw));
    }
    tables[name] = List.unmodifiable(rows);
  }
  _validateEntries(tables['entries']!);
  _validateBudgets(tables['category_budgets']!);
  for (final row in tables['user_categories']!) {
    if (!{'income', 'expense'}.contains(row['kind']) ||
        row['sort_order'] is! int ||
        !_validSubcategories(row['subcategories'] as String)) {
      _invalid();
    }
  }
  _validateAccounts(tables['accounts']!);
  return BackupSnapshot(
    id: id,
    createdAt: DateTime.parse(timestamp),
    appVersion: appVersion,
    tables: Map.unmodifiable(tables),
    preferences: Map.unmodifiable(validateBackupPreferences(preferences)),
    sourceSchemaVersion: migrated.sourceSchemaVersion,
  );
}

void _validateEntries(List<BackupRow> rows) {
  final roots = {
    for (final row in rows)
      if (row['series_id'] == null) row['id'],
  };
  for (final row in rows) {
    final amount = row['amount_paise'];
    final every = row['repeat_every'] as int?;
    final times = row['repeat_times'] as int?;
    final unit = row['repeat_unit'];
    final series = row['series_id'];
    if (!{'income', 'expense', 'transfer', 'goal'}.contains(row['type']) ||
        amount is! int ||
        amount <= 0 ||
        !_calendarDay(row['entry_date']) ||
        (every == null
            ? unit != null
            : every < 1 || !{'day', 'week', 'month', 'year'}.contains(unit)) ||
        (times != null && (every == null || times < 2)) ||
        (series != null && !roots.contains(series))) {
      _invalid();
    }
  }
}

void _validateAccounts(List<BackupRow> rows) {
  final names = <String>{};
  for (final row in rows) {
    final name = (row['name'] as String).trim();
    if (name.isEmpty ||
        name.length > 100 ||
        !AccountTable.types.contains(row['type']) ||
        row['opening_balance_paise'] is! int ||
        row['sort_order'] is! int ||
        // Two live accounts can't share a name: entries point at names.
        (row['is_deleted'] == 0 && !names.add(name.toLowerCase()))) {
      _invalid();
    }
  }
}

void _validateBudgets(List<BackupRow> rows) {
  final keys = <(Object?, Object?)>{};
  for (final row in rows) {
    final month = row['month_key'] as String;
    final effective = row['effective_from'] as String?;
    final limit = row['limit_paise'];
    final alert = row['alert_at_80'];
    if ((month != 'recurring' && !_month.hasMatch(month)) ||
        (effective != null && !_month.hasMatch(effective)) ||
        limit is! int ||
        limit <= 0 ||
        alert is! int ||
        !{0, 1}.contains(alert) ||
        !keys.add((month, row['category']))) {
      _invalid();
    }
  }
}

bool _validSubcategories(String raw) {
  final decoded = jsonDecode(raw);
  return decoded is List && decoded.every((value) => value is String);
}
