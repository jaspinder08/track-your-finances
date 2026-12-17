import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../database/database_helper.dart';
import '../onboarding/data/setup_prefs.dart';
import 'backup_codec.dart';
import 'backup_key_manager.dart';
import 'backup_preferences.dart';
import 'backup_repository.dart';
import 'backup_snapshot.dart';
import 'backup_validation.dart';

class RestoreCoordinator {
  const RestoreCoordinator(this.repository);

  final BackupRepository repository;

  /// [keys] (this phone's backup key) encrypts the safety copy of the data
  /// being replaced; without keys or a password it is kept unencrypted in
  /// app-private storage.
  Future<void> restore(
    BackupSnapshot snapshot, [
    String? password,
    BackupKeys? keys,
  ]) async {
    final verified = validateBackup(backupPayload(snapshot));
    final preferences = repository.preferences;
    await recoverPending(repository.database, preferences);
    final version = await repository.appVersion();
    final db = await repository.database.database;

    // This marker may survive a rollback. The SQLite journal is authoritative.
    if (!await preferences.setBool(restorePendingKey, true)) {
      throw StateError('Could not prepare restore recovery.');
    }

    String? safetyName;
    try {
      await db.transaction((txn) async {
        final previous = await repository.capture(txn, version);
        safetyName = repository.fileName(previous);
        final safety = (password != null && password.isNotEmpty)
            ? await repository.encodeAndVerify(previous, password)
            : keys != null
            ? await repository.encodeAndVerifyEncrypted(previous, keys)
            : await repository.encodeAndVerifyUnencrypted(previous);
        await repository.files.writeSafety(safetyName!, safety);

        for (final table in backupTables) {
          await txn.delete(table);
          final batch = txn.batch();
          for (final row in verified.tables[table]!) {
            batch.insert(table, row);
          }
          await batch.commit(noResult: true);
        }
        await txn.insert(DatabaseHelper.restoreJournal, {
          'id': 1,
          'preferences': jsonEncode(verified.preferences),
        });
      });
    } catch (_) {
      // A failed SQLite transaction leaves the original ledger and preferences.
      await recoverPending(repository.database, preferences);
      rethrow;
    }
    await recoverPending(repository.database, preferences);
    try {
      await repository.files.pruneSafetyBackups(protectedName: safetyName);
    } catch (_) {
      // Pruning errors must never invalidate a completed restore.
    }
  }

  static Future<void> recoverPending(
    DatabaseHelper database,
    SharedPreferences preferences,
  ) async {
    final db = await database.database;
    final pending = await db.query(DatabaseHelper.restoreJournal);
    if (pending.isNotEmpty) {
      final values = jsonDecode(pending.single['preferences'] as String);
      await applyBackupPreferences(
        preferences,
        validateBackupPreferences(Map<String, Object?>.from(values as Map)),
      );
      if (!await preferences.setBool(SetupKeys.complete, true) ||
          !await preferences.setBool(restoreReminderKey, true)) {
        throw StateError('Could not complete local setup after restore.');
      }
      await db.delete(DatabaseHelper.restoreJournal);
    }
    if (preferences.containsKey(restorePendingKey) &&
        !await preferences.remove(restorePendingKey)) {
      throw StateError('Could not complete restore recovery.');
    }
  }
}
