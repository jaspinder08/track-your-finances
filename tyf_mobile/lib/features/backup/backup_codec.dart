import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../database/database_helper.dart';
import 'backup_encryption.dart';
import 'backup_snapshot.dart';
import 'backup_validation.dart';

/// Authenticated, destination-independent backup envelope.
class BackupCodec {
  const BackupCodec();

  Future<Uint8List> encode(BackupSnapshot snapshot, String password) =>
      compute(_encode, (snapshot, password));

  Future<BackupSnapshot> decode(Uint8List bytes, String password) =>
      compute(_decode, (bytes, password));
}

Map<String, Object?> backupPayload(BackupSnapshot snapshot) => {
  'formatVersion': backupFormatVersion,
  'schemaVersion': DatabaseHelper.databaseVersion,
  'id': snapshot.id,
  'createdAt': snapshot.createdAt.toUtc().toIso8601String(),
  'appVersion': snapshot.appVersion,
  'recordCounts': {
    for (final table in snapshot.tables.entries) table.key: table.value.length,
  },
  'tables': snapshot.tables,
  'preferences': snapshot.preferences,
};

Future<Uint8List> _encode((BackupSnapshot, String) input) async {
  final (snapshot, password) = input;
  final payload = backupPayload(snapshot);
  validateBackup(payload);
  final json = utf8.encode(jsonEncode(payload));
  return encryptBackup(json, password);
}

Future<BackupSnapshot> _decode((Uint8List, String) input) async {
  final (bytes, password) = input;
  final clear = await decryptBackup(bytes, password);
  final payload = jsonDecode(utf8.decode(clear));
  if (payload is! Map<String, Object?>) {
    throw const FormatException('Invalid backup contents.');
  }
  return validateBackup(payload);
}
