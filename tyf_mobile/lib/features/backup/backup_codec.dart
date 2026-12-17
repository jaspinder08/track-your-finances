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

  Future<Uint8List> encodeV3(BackupSnapshot snapshot) =>
      compute(_encodeV3, snapshot);

  Future<Uint8List> encodeV2(
    BackupSnapshot snapshot, {
    required Uint8List masterKey,
    required Map<String, Object?> recoveryWrap,
  }) => compute(_encodeV2, (snapshot, masterKey, recoveryWrap));

  Future<BackupSnapshot> decode(
    Uint8List bytes,
    String password, {
    Uint8List? masterKey,
  }) => compute(_decode, (bytes, password, masterKey));

  Future<BackupSnapshot> decodeUnencrypted(Uint8List bytes) =>
      decode(bytes, '');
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

Future<Uint8List> _encodeV2(
  (BackupSnapshot, Uint8List, Map<String, Object?>) input,
) async {
  final (snapshot, masterKey, recoveryWrap) = input;
  final payload = backupPayload(snapshot);
  validateBackup(payload);
  final json = utf8.encode(jsonEncode(payload));
  return encryptBackupV2(
    json,
    masterKey: masterKey,
    recoveryWrap: recoveryWrap,
  );
}

Future<Uint8List> _encodeV3(BackupSnapshot snapshot) async {
  final payload = backupPayload(snapshot);
  validateBackup(payload);
  final json = utf8.encode(jsonEncode(payload));
  return encodeUnencryptedBackup(json);
}

Future<BackupSnapshot> _decode((Uint8List, String, Uint8List?) input) async {
  final (bytes, password, masterKey) = input;
  final clear = await decryptBackup(bytes, password, masterKey: masterKey);
  final payload = jsonDecode(utf8.decode(clear));
  if (payload is! Map<String, Object?>) {
    throw const FormatException('Invalid backup contents.');
  }
  return validateBackup(payload);
}
