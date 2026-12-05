import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/database/database_helper.dart';
import 'package:tyf_mobile/features/backup/auto_backup_service.dart';
import 'package:tyf_mobile/features/backup/backup_codec.dart';
import 'package:tyf_mobile/features/backup/backup_discovery_service.dart';
import 'package:tyf_mobile/features/backup/backup_encryption.dart';
import 'package:tyf_mobile/features/backup/backup_key_manager.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/drive_backup_service.dart';
import 'package:tyf_mobile/features/backup/external_backup_storage.dart';
import 'package:tyf_mobile/features/backup/restore_coordinator.dart';
import 'package:tyf_mobile/features/onboarding/data/setup_prefs.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';

class _FakeDriveClient implements DriveAppDataClient {
  final List<(DriveBackupEntry, Uint8List)> stored = [];

  @override
  Future<List<DriveBackupEntry>> listFiles(String accessToken) async => [
    for (final (entry, _) in stored.reversed) entry,
  ];

  @override
  Future<DriveBackupEntry> uploadFile(
    String accessToken, {
    required String name,
    required Uint8List bytes,
    required Map<String, String> appProperties,
  }) async {
    final entry = DriveBackupEntry(
      id: 'drive-${stored.length + 1}',
      name: name,
      createdTime: DateTime.now().toUtc(),
      sizeBytes: bytes.length,
      isAutomatic: appProperties['tyfManaged'] == 'auto',
      formatVersion: int.tryParse(appProperties['tyfFormat'] ?? '3') ?? 3,
      appVersion: appProperties['tyfAppVersion'] ?? '1.0.0',
    );
    stored.add((entry, bytes));
    return entry;
  }

  @override
  Future<Uint8List> downloadFile(String accessToken, String fileId) async =>
      stored.firstWhere((e) => e.$1.id == fileId).$2;

  @override
  Future<void> deleteFile(String accessToken, String fileId) async {
    stored.removeWhere((e) => e.$1.id == fileId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'TYF',
      packageName: 'com.tyf.test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  test('TYFBackup/3 creates & restores without passwords and rejects corruption', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    await EntryRepository(db).add(
      Entry(
        id: 'tx-v3-1',
        amount: 320,
        type: EntryType.expense,
        category: 'Food',
        date: DateTime(2026, 12, 5),
      ),
    );

    final repo = BackupRepository(db, prefs);
    final (_, bytes) = await repo.createUnencrypted();

    final info = inspectBackupFormat(bytes);
    expect(info.formatVersion, 3);
    expect(info.requiresPassword, isFalse);

    final decoded = await repo.codec.decodeUnencrypted(bytes);
    expect(decoded.transactionCount, 1);

    // Tamper payload -> SHA-256 check rejects it:
    final tamperedMap = Map<String, Object?>.from(
      jsonDecode(utf8.decode(bytes)) as Map,
    );
    final payloadBytes = base64Decode(tamperedMap['payload'] as String);
    payloadBytes[0] = payloadBytes[0] ^ 0xFF;
    tamperedMap['payload'] = base64Encode(payloadBytes);
    final tamperedBytes = Uint8List.fromList(utf8.encode(jsonEncode(tamperedMap)));

    await expectLater(
      () => repo.codec.decodeUnencrypted(tamperedBytes),
      throwsA(isA<FormatException>()),
    );

    // Unsupported version rejected:
    final unsupported = Uint8List.fromList(
      utf8.encode(jsonEncode({'format': 'TYFBackup/99', 'payload': ''})),
    );
    expect(() => inspectBackupFormat(unsupported), throwsA(isA<FormatException>()));

    // Password-free restore via RestoreCoordinator:
    await EntryRepository(db).add(
      Entry(
        id: 'tx-v3-2',
        amount: 999,
        type: EntryType.expense,
        category: 'Bills',
        date: DateTime(2026, 12, 5),
      ),
    );
    await RestoreCoordinator(repo).restore(decoded);
    final entriesAfterRestore = await EntryRepository(db).getAll();
    expect(entriesAfterRestore.length, 1);
    expect(entriesAfterRestore.single.id, 'tx-v3-1');

    await db.close();
  });

  test('Legacy TYFBackup/1 encrypted backup still requires password & restores', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    await EntryRepository(db).add(
      Entry(
        id: 'tx-v1-legacy',
        amount: 150,
        type: EntryType.income,
        category: 'Salary',
        date: DateTime(2026, 12, 1),
      ),
    );

    final repo = BackupRepository(db, prefs);
    final (_, v1Bytes) = await repo.create('legacy-strong-password');
    final info = inspectBackupFormat(v1Bytes);
    expect(info.formatVersion, 1);
    expect(info.requiresPassword, isTrue);

    await expectLater(
      () => repo.codec.decode(v1Bytes, 'wrong-password'),
      throwsA(isA<FormatException>()),
    );
    final decoded = await repo.codec.decode(v1Bytes, 'legacy-strong-password');
    expect(decoded.transactionCount, 1);

    await db.close();
  });

  test('AutoBackupService & DriveBackupService run without BackupKeyManager setup', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    final tempDir = await Directory.systemTemp.createTemp('tyf_mvp_auto_');
    addTearDown(() => tempDir.delete(recursive: true));

    // Unconfigured BackupKeyManager (no passphrase ever set):
    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    expect(await keyManager.isConfigured(), isFalse);

    final repo = BackupRepository(db, prefs);
    final auto = AutoBackupService(
      repo,
      keyManager,
      prefs,
      autoDirOverride: () async => tempDir,
    );
    await auto.setSchedule(enabled: true);
    expect(await auto.runIfDue(force: true), isTrue);

    final files = await auto.listBackups();
    expect(files.length, 1);

    // Discovery reads JSON envelope header & identifies formatVersion == 3:
    final discovery = BackupDiscoveryService(
      preferences: prefs,
      autoBackup: auto,
      externalStorage: ExternalBackupStorage(prefs),
    );
    final discResult = await discovery.discover();
    expect(discResult.status, BackupDiscoveryStatus.backupFound);
    expect(discResult.latestCandidate?.formatVersion, 3);
    expect(
      discResult.latestCandidate?.encryptionLabel,
      'Unencrypted • SHA-256 verified',
    );

    // Drive upload succeeds without passphrase:
    final drive = DriveBackupService(
      repo,
      keyManager,
      prefs,
      client: _FakeDriveClient(),
    );
    final uploaded = await drive.uploadBackup('fake-token');
    expect(uploaded, isNotNull);
    expect(uploaded!.formatVersion, 3);

    await db.close();
  });
}
