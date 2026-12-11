import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../database/database_helper.dart';
import '../../../database/tables/account_table.dart';
import '../../../database/tables/category_budget_table.dart';
import '../../../database/tables/entry_table.dart';
import '../../../database/tables/user_category_table.dart';
import '../../transactions/data/entry_repository.dart';

/// One row of a shared table as stored in the cloud.
@immutable
class SyncRecord {
  const SyncRecord({
    required this.table,
    required this.id,
    required this.row,
    required this.updatedAt,
    required this.updatedBy,
    required this.deleted,
  });

  final String table;
  final String id;

  /// The SQLite row, without `sync_status` (that's per phone).
  final Map<String, Object?> row;

  /// When the row was last changed on the phone that changed it.
  final DateTime updatedAt;
  final String updatedBy;
  final bool deleted;
}

/// Where shared records live: Firestore in the app, memory in tests.
abstract class RecordStore {
  Future<void> put(List<SyncRecord> records);

  /// Records written at or after [cursor] (a server time in ms; null for
  /// everything), and the cursor to pass next time.
  Future<(List<SyncRecord>, int?)> changesSince(int? cursor);
}

/// What one sync did.
@immutable
class SyncReport {
  const SyncReport({required this.pushed, required this.pulled});
  final int pushed;
  final int pulled;
  bool get changedLocal => pulled > 0;
}

/// Keeps this phone's SQLite and the shared workspace in step.
///
/// Every change is a whole row. The newer change wins, by the time it was
/// made on its phone; an edit and a delete compare the same way, so an
/// edit made after a delete brings the row back. Deletes stay as
/// tombstones (`is_deleted = 1`) so they reach the other phone.
class SyncEngine {
  SyncEngine({
    required this.helper,
    required this.store,
    required this.uid,
    required this.readCursor,
    required this.writeCursor,
    this.shareFrom,
  });

  /// Entries dated before this day stay on this phone ("Share from
  /// today"). Null shares everything.
  final DateTime? shareFrom;

  final DatabaseHelper helper;
  final RecordStore store;
  final String uid;
  final int? Function() readCursor;
  final Future<void> Function(int? cursor) writeCursor;

  /// The shared tables. Backups cover the same ones.
  static const tables = [
    EntryTable.tableName,
    AccountTable.tableName,
    CategoryBudgetTable.tableName,
    UserCategoryTable.tableName,
  ];

  static const _status = 'sync_status';
  static const _uuid = Uuid();

  var _reupload = 0;

  Future<SyncReport> sync() async {
    var pushed = await push();
    _reupload = 0;
    final pulled = await pull();
    if (_reupload > 0) pushed += await push();
    return SyncReport(pushed: pushed, pulled: pulled);
  }

  /// Uploads rows changed on this phone ([all]: every row, for the first
  /// upload of a new workspace). Returns how many.
  Future<int> push({bool all = false}) async {
    final db = await helper.database;
    final out = <SyncRecord>[];
    for (final t in tables) {
      final from = t == EntryTable.tableName && shareFrom != null
          ? _day(shareFrom!)
          : null;
      final rows = await db.query(
        t,
        where: [
          if (!all) "$_status != 'synced'",
          if (from != null) '${EntryTable.colEntryDate} >= ?',
        ].join(' AND ').ifEmptyNull,
        whereArgs: from == null ? null : [from],
      );
      for (final r in rows) {
        final row = Map<String, Object?>.of(r)..remove(_status);
        if (t == EntryTable.tableName) {
          row[EntryTable.colCreatedBy] ??= uid;
          row[EntryTable.colUpdatedBy] = uid;
        }
        out.add(
          SyncRecord(
            table: t,
            id: row['id'] as String,
            row: row,
            updatedAt: _time(row['updated_at']),
            updatedBy: uid,
            deleted: row['is_deleted'] == 1,
          ),
        );
      }
    }
    if (out.isEmpty) return 0;
    await store.put(out);
    // Marked synced only if nothing changed the row while uploading.
    await db.transaction((txn) async {
      for (final rec in out) {
        await txn.update(
          rec.table,
          {
            _status: 'synced',
            if (rec.table == EntryTable.tableName) ...{
              EntryTable.colCreatedBy: rec.row[EntryTable.colCreatedBy],
              EntryTable.colUpdatedBy: rec.row[EntryTable.colUpdatedBy],
            },
          },
          where: 'id = ? AND updated_at = ?',
          whereArgs: [rec.id, rec.row['updated_at']],
        );
      }
    });
    return out.length;
  }

  /// Applies changes from the workspace ([fromStart]: all of them).
  /// Returns how many rows changed here.
  Future<int> pull({bool fromStart = false}) async {
    final (records, next) = await store.changesSince(
      fromStart ? null : readCursor(),
    );
    final db = await helper.database;
    var changed = 0;
    await db.transaction((txn) async {
      final columns = <String, Set<String>>{};
      for (final rec in records) {
        if (!tables.contains(rec.table)) continue;
        final cols = columns[rec.table] ??= {
          for (final c in await txn.rawQuery('PRAGMA table_info(${rec.table})'))
            c['name'] as String,
        };
        final local = (await txn.query(
          rec.table,
          where: 'id = ?',
          whereArgs: [rec.id],
        )).firstOrNull;
        if (local != null) {
          final localTime = _time(local['updated_at']);
          final pending = local[_status] != 'synced';
          if (rec.updatedAt.isBefore(localTime)) {
            // Ours is newer. If it was already uploaded, an older change
            // from the other phone overwrote it in the cloud: upload ours
            // again so both phones end with the newer one.
            if (!pending) {
              await txn.update(
                rec.table,
                {_status: 'pending_update'},
                where: 'id = ?',
                whereArgs: [rec.id],
              );
              _reupload++;
            }
            continue;
          }
          if (rec.updatedAt == localTime &&
              (pending || _same(local, rec.row))) {
            continue;
          }
        }
        // Only columns this version of the app has; unknown ones are
        // dropped, missing ones keep their defaults.
        final row = {
          for (final e in rec.row.entries)
            if (cols.contains(e.key)) e.key: e.value,
          _status: 'synced',
        };
        // REPLACE also clears a different row with the same budget month
        // and category, so both phones end up with the newer one.
        await txn.insert(
          rec.table,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        changed++;
      }
    });
    if (next != null) await writeCursor(next);
    return changed;
  }

  /// Joining and choosing "start fresh": this phone's shared tables are
  /// emptied and filled from the workspace. Make a backup first.
  Future<int> startFresh() async {
    final db = await helper.database;
    await db.transaction((txn) async {
      for (final t in tables) {
        await txn.delete(t);
      }
    });
    await writeCursor(null);
    return pull(fromStart: true);
  }

  /// Joining and choosing "merge": all your entries are added to the
  /// workspace.
  /// - Your accounts stay yours (owner = you). One with the same name as an
  ///   account already in the workspace (every phone starts with "Bank
  ///   account", "Cash"...) is renamed, e.g. "Bank account ([suffix])", and
  ///   its entries follow, so two people's money is never combined.
  /// - Budgets and categories the workspace already has under the same name
  ///   are taken from the workspace, so nothing is doubled.
  Future<SyncReport> merge({required String suffix}) async {
    await _keepAccountsApart(suffix);
    final pulledFirst = await _dropCollisions();
    final pushed = await push(all: true);
    final pulled = await pull(fromStart: true);
    return SyncReport(pushed: pushed, pulled: pulledFirst + pulled);
  }

  Future<int> _dropCollisions() async {
    final (records, _) = await store.changesSince(null);
    final remoteIds = {for (final r in records) '${r.table}|${r.id}'};
    final remoteKeys = {
      for (final r in records)
        if (!r.deleted && _naturalKey(r.table, r.row) != null)
          '${r.table}|${_naturalKey(r.table, r.row)}',
    };
    final db = await helper.database;
    var dropped = 0;
    await db.transaction((txn) async {
      for (final t in tables) {
        // Accounts are kept apart (above), never merged by name.
        if (t == EntryTable.tableName || t == AccountTable.tableName) continue;
        for (final row in await txn.query(t)) {
          final key = _naturalKey(t, row);
          if (key == null || remoteIds.contains('$t|${row['id']}')) continue;
          if (remoteKeys.contains('$t|$key')) {
            await txn.delete(t, where: 'id = ?', whereArgs: [row['id']]);
            dropped++;
          }
        }
      }
    });
    return dropped;
  }

  Future<void> _keepAccountsApart(String suffix) async {
    final (records, _) = await store.changesSince(null);
    final remote = [
      for (final r in records)
        if (r.table == AccountTable.tableName && !r.deleted) r,
    ];
    final remoteIds = {for (final r in remote) r.id};
    final taken = {
      for (final r in remote)
        (r.row[AccountTable.colName] as String).trim().toLowerCase(),
    };
    final db = await helper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final entries = SqliteEntryRepository(helper);
    for (final row in await db.query(
      AccountTable.tableName,
      where: '${AccountTable.colIsDeleted} = 0',
    )) {
      final id = row[AccountTable.colId] as String;
      final name = row[AccountTable.colName] as String;
      final clash =
          remoteIds.contains(id) || taken.contains(name.trim().toLowerCase());
      if (!clash) {
        // Not in the workspace yet: it's simply yours.
        if (row[AccountTable.colOwner] == null) {
          await db.update(
            AccountTable.tableName,
            {
              AccountTable.colOwner: uid,
              AccountTable.colUpdatedAt: now,
              _status: 'pending_update',
            },
            where: 'id = ?',
            whereArgs: [id],
          );
        }
        continue;
      }
      final base = name.trim();
      var next = '$base ($suffix)';
      for (var n = 2; taken.contains(next.toLowerCase()); n++) {
        next = '$base ($suffix $n)';
      }
      taken.add(next.toLowerCase());
      await entries.renameAccount(name, next);
      await db.transaction((txn) async {
        await txn.delete(
          AccountTable.tableName,
          where: 'id = ?',
          whereArgs: [id],
        );
        await txn.insert(AccountTable.tableName, {
          ...row,
          AccountTable.colId: _uuid.v4(),
          AccountTable.colName: next,
          AccountTable.colOwner: uid,
          AccountTable.colCreatedAt: now,
          AccountTable.colUpdatedAt: now,
          _status: 'pending_create',
        });
      });
    }
  }

  /// What makes two rows "the same thing" in settings tables.
  static String? _naturalKey(
    String table,
    Map<String, Object?> r,
  ) => switch (table) {
    AccountTable.tableName =>
      (r[AccountTable.colName] as String?)?.trim().toLowerCase(),
    CategoryBudgetTable.tableName =>
      '${r[CategoryBudgetTable.colMonthKey]}|${r[CategoryBudgetTable.colCategory]}',
    UserCategoryTable.tableName =>
      '${r[UserCategoryTable.colKind]}|'
          '${(r[UserCategoryTable.colName] as String?)?.trim().toLowerCase()}',
    _ => null,
  };

  static bool _same(Map<String, Object?> local, Map<String, Object?> remote) =>
      remote.entries.every((e) => local[e.key] == e.value);

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// To the millisecond, which is what the cloud keeps.
  static DateTime _time(Object? iso) => DateTime.fromMillisecondsSinceEpoch(
    (iso is String ? DateTime.tryParse(iso) : null)?.millisecondsSinceEpoch ??
        0,
    isUtc: true,
  );
}

/// A workspace kept in memory: shares records between engines in tests,
/// the way Firestore does between phones.
class InMemoryRecordStore implements RecordStore {
  final _records = <String, (SyncRecord, int)>{};
  var _clock = 0;

  List<SyncRecord> get all => [for (final r in _records.values) r.$1];

  @override
  Future<void> put(List<SyncRecord> records) async {
    _clock++;
    for (final r in records) {
      _records['${r.table}|${r.id}'] = (r, _clock);
    }
  }

  @override
  Future<(List<SyncRecord>, int?)> changesSince(int? cursor) async {
    final out = [
      for (final r in _records.values)
        if (cursor == null || r.$2 >= cursor) r.$1,
    ];
    return (out, _clock);
  }
}

extension on String {
  String? get ifEmptyNull => isEmpty ? null : this;
}
