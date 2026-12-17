import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../database/database_helper.dart';
import 'backup_codec.dart';
import 'backup_files.dart';
import 'backup_key_manager.dart';
import 'backup_preferences.dart';
import 'backup_snapshot.dart';
import 'backup_validation.dart';

class BackupRepository {
  const BackupRepository(
    this.database,
    this.preferences, {
    this.files = const BackupFiles(),
  });

  final DatabaseHelper database;
  final SharedPreferences preferences;
  final BackupFiles files;
  final codec = const BackupCodec();

  Future<String> appVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  }

  Future<BackupSnapshot> capture(DatabaseExecutor db, String version) async {
    final tables = <String, List<BackupRow>>{};
    var remaining = maxBackupRows;
    for (final table in backupTables) {
      final rows = await db.query(table, orderBy: 'id', limit: remaining + 1);
      remaining -= rows.length;
      if (remaining < 0) {
        throw const FormatException(
          'The ledger exceeds the supported record count.',
        );
      }
      tables[table] = rows;
    }
    return BackupSnapshot(
      id: const Uuid().v4(),
      createdAt: DateTime.now().toUtc(),
      appVersion: version,
      tables: tables,
      preferences: captureBackupPreferences(preferences),
    );
  }

  Future<(String, Uint8List)> createUnencrypted() async {
    final db = await database.database;
    final version = await appVersion();
    final snapshot = await db.transaction((txn) => capture(txn, version));
    return (fileName(snapshot), await encodeAndVerifyUnencrypted(snapshot));
  }

  Future<Uint8List> encodeAndVerifyUnencrypted(BackupSnapshot snapshot) async {
    final bytes = await codec.encodeV3(snapshot);
    final verified = await codec.decodeUnencrypted(bytes);
    if (verified.id != snapshot.id) {
      throw StateError('The generated backup did not pass verification.');
    }
    return bytes;
  }

  /// Creates an encrypted `TYFBackup/2` file with this phone's backup key.
  Future<(String, Uint8List)> createEncrypted(BackupKeys keys) async {
    final db = await database.database;
    final version = await appVersion();
    final snapshot = await db.transaction((txn) => capture(txn, version));
    return (fileName(snapshot), await encodeAndVerifyEncrypted(snapshot, keys));
  }

  Future<Uint8List> encodeAndVerifyEncrypted(
    BackupSnapshot snapshot,
    BackupKeys keys,
  ) async {
    final bytes = await codec.encodeV2(
      snapshot,
      masterKey: keys.masterKey,
      recoveryWrap: keys.recoveryWrap,
    );
    final verified = await codec.decode(bytes, '', masterKey: keys.masterKey);
    if (verified.id != snapshot.id) {
      throw StateError('The generated backup did not pass verification.');
    }
    return bytes;
  }

  Future<(String, Uint8List)> create(String password) async {
    final db = await database.database;
    final version = await appVersion();
    final snapshot = await db.transaction((txn) => capture(txn, version));
    return (fileName(snapshot), await encodeAndVerify(snapshot, password));
  }

  Future<Uint8List> encodeAndVerify(
    BackupSnapshot snapshot,
    String password,
  ) async {
    final bytes = await codec.encode(snapshot, password);
    final verified = await codec.decode(bytes, password);
    if (verified.id != snapshot.id) {
      throw StateError('The generated backup did not pass verification.');
    }
    return bytes;
  }

  String fileName(BackupSnapshot snapshot) =>
      'TYF-${snapshot.createdAt.toIso8601String().replaceAll(':', '-')}-${snapshot.id}.tyfbackup';
}
