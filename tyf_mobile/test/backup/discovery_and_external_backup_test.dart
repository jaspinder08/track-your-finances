import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/database/database_helper.dart';
import 'package:tyf_mobile/features/backup/auto_backup_service.dart';
import 'package:tyf_mobile/features/backup/backup_controller.dart';
import 'package:tyf_mobile/features/backup/backup_discovery_screen.dart';
import 'package:tyf_mobile/features/backup/backup_discovery_service.dart';
import 'package:tyf_mobile/features/backup/backup_found_screen.dart';
import 'package:tyf_mobile/features/backup/backup_key_manager.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/external_backup_storage.dart';
import 'package:tyf_mobile/features/onboarding/data/setup_prefs.dart';
import 'package:tyf_mobile/features/onboarding/onboarding_screen.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';

class _FakeExternalDriver implements ExternalBackupDriver {
  @override
  bool isSupported = true;

  bool hasAccess = true;
  ({String uri, String displayName})? nextPicked = (
    uri: 'content://com.android.externalstorage/tree/primary%3ADocuments%2FTYF%2FBackups',
    displayName: 'Documents/TYF/Backups',
  );

  final Map<String, Uint8List> storedBytes = {};
  final List<ExternalBackupEntry> entries = [];

  @override
  Future<({String uri, String displayName})?> pickDirectory() async => nextPicked;

  @override
  Future<bool> hasDirectoryAccess(String uri) async => hasAccess;

  @override
  Future<List<ExternalBackupEntry>> listDirectoryBackups(String treeUri) async {
    if (!hasAccess) throw StateError('Permission revoked');
    return List<ExternalBackupEntry>.from(entries)
      ..sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
  }

  @override
  Future<String> saveToDirectory(
    String treeUri,
    String name,
    Uint8List bytes,
  ) async {
    if (!hasAccess) throw StateError('Permission revoked');
    final uri = '$treeUri/document/$name';
    storedBytes[uri] = bytes;
    entries.add(
      ExternalBackupEntry(
        uri: uri,
        name: name,
        sizeBytes: bytes.length,
        modifiedAt: DateTime.now(),
      ),
    );
    return uri;
  }

  @override
  Future<Uint8List> readDocumentUri(String uri, int maxBytes) async {
    if (!hasAccess) throw StateError('Permission revoked');
    return storedBytes[uri]!;
  }

  @override
  Future<bool> deleteDocumentUri(String uri) async {
    storedBytes.remove(uri);
    entries.removeWhere((e) => e.uri == uri);
    return true;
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

  test('ExternalBackupStorage prunes only TYF-Auto-* files & preserves manual exports', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final driver = _FakeExternalDriver();
    final storage = ExternalBackupStorage(prefs, driver: driver);

    final folder = await storage.pickAndSaveFolder();
    expect(folder, isNotNull);
    expect(folder!.displayName, 'Documents/TYF/Backups');

    // Manual export in the same folder:
    await driver.saveToDirectory(
      folder.uri,
      'TYF-2026-12-01-manual.tyfbackup',
      Uint8List.fromList([1, 2, 3]),
    );

    // 4 managed auto backups with retention = 3:
    for (var i = 1; i <= 4; i++) {
      final ok = await storage.saveManagedAutoBackup(
        name: 'TYF-Auto-2026-12-0$i.tyfbackup',
        bytes: Uint8List.fromList([i, i + 1, i + 2]),
        retention: 3,
      );
      expect(ok, isTrue);
    }

    final remaining = await storage.listBackupsInFolder(folder.uri);
    expect(remaining.length, 4); // 1 manual + 3 latest managed auto
    expect(
      remaining.any((e) => e.name == 'TYF-2026-12-01-manual.tyfbackup'),
      isTrue,
    );
    expect(
      remaining.any((e) => e.name == 'TYF-Auto-2026-12-01.tyfbackup'),
      isFalse,
    );
  });

  test('AutoBackupService saves to both internal dir and external SAF folder', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    final tempDir = await Directory.systemTemp.createTemp('tyf_ext_auto_');
    addTearDown(() => tempDir.delete(recursive: true));

    final driver = _FakeExternalDriver();
    final externalStorage = ExternalBackupStorage(prefs, driver: driver);
    await externalStorage.pickAndSaveFolder();

    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    await keyManager.setupRecoveryPassphrase('strong-recovery-pass');

    final entryRepo = EntryRepository(db);
    await entryRepo.add(
      Entry(
        id: 'tx-ext-1',
        amount: 500,
        type: EntryType.expense,
        category: 'Bills',
        date: DateTime(2026, 12, 5),
      ),
    );

    final auto = AutoBackupService(
      BackupRepository(db, prefs),
      keyManager,
      prefs,
      externalStorage: externalStorage,
      autoDirOverride: () async => tempDir,
    );
    await auto.setSchedule(enabled: true, retention: 3);

    expect(await auto.runIfDue(force: true), isTrue);
    expect((await auto.listBackups()).length, 1);
    expect(driver.entries.length, 1);
    expect(externalStorage.lastBackupAt, isNotNull);
    expect(externalStorage.lastBackupSizeBytes, greaterThan(0));

    // Revoking external permission records error without breaking internal backup:
    driver.hasAccess = false;
    await entryRepo.add(
      Entry(
        id: 'tx-ext-2',
        amount: 250,
        type: EntryType.expense,
        category: 'Food',
        date: DateTime(2026, 12, 5),
      ),
    );
    expect(await auto.runIfDue(force: true), isTrue);
    expect((await auto.listBackups()).length, 2);
    expect(externalStorage.lastError, isNotNull);

    await db.close();
  });

  test('BackupDiscoveryService handles empty, internal, external, revoked & unsupported states', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    final tempDir = await Directory.systemTemp.createTemp('tyf_disc_');
    addTearDown(() => tempDir.delete(recursive: true));

    final driver = _FakeExternalDriver();
    final externalStorage = ExternalBackupStorage(prefs, driver: driver);
    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    final auto = AutoBackupService(
      BackupRepository(db, prefs),
      keyManager,
      prefs,
      externalStorage: externalStorage,
      autoDirOverride: () async => tempDir,
    );
    final discovery = BackupDiscoveryService(
      preferences: prefs,
      autoBackup: auto,
      externalStorage: externalStorage,
    );

    // 1. No backups anywhere:
    final empty = await discovery.discover();
    expect(empty.status, BackupDiscoveryStatus.noBackupFound);

    // 2. Unsupported header file in internal dir:
    final badFile = File(p.join(tempDir.path, 'TYF-Bad.tyfbackup'));
    await badFile.writeAsString('NOT_A_TYF_HEADER');
    final unsupported = await discovery.discover();
    expect(unsupported.status, BackupDiscoveryStatus.unsupportedBackup);
    await badFile.delete();

    // 3. Valid internal TYFBackup/2 header:
    final goodFile = File(p.join(tempDir.path, 'TYF-2026-12-05.tyfbackup'));
    await goodFile.writeAsString('TYFBackup/2\n{}');
    final found = await discovery.discover();
    expect(found.status, BackupDiscoveryStatus.backupFound);
    expect(found.latestCandidate?.formatVersion, 2);
    await goodFile.delete();

    // 4. Configured external folder with revoked permission:
    await externalStorage.pickAndSaveFolder();
    driver.hasAccess = false;
    final permRequired = await discovery.discover();
    expect(permRequired.status, BackupDiscoveryStatus.permissionRequired);
    expect(permRequired.permissionMissing, isTrue);

    // 5. Existing live SQLite data is detected without overwriting:
    await EntryRepository(db).add(
      Entry(
        id: 'tx-live-1',
        amount: 99,
        type: EntryType.expense,
        category: 'Food',
        date: DateTime(2026, 12, 5),
      ),
    );
    final liveCheck = await discovery.discover();
    expect(liveCheck.hasExistingLiveData, isTrue);
    expect(liveCheck.existingLiveEntryCount, 1);

    await db.close();
  });

  testWidgets('OnboardingScreen removes restore links while preserving Get Started', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(onGetStarted: () {}),
      ),
    );
    expect(find.textContaining('Used TYF before?'), findsNothing);
    expect(find.textContaining('Restore a backup'), findsNothing);
  });

  testWidgets('BackupDiscoveryScreen transitions to onboarding when no backup is found', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = DatabaseHelper.forTesting();
    final tempDir = await Directory.systemTemp.createTemp('tyf_disc_widget_');
    addTearDown(() => tempDir.delete(recursive: true));

    final driver = _FakeExternalDriver();
    final externalStorage = ExternalBackupStorage(prefs, driver: driver);
    final auto = AutoBackupService(
      BackupRepository(db, prefs),
      BackupKeyManager(InMemorySecureKeyStore()),
      prefs,
      externalStorage: externalStorage,
      autoDirOverride: () async => tempDir,
    );
    final discovery = BackupDiscoveryService(
      preferences: prefs,
      autoBackup: auto,
      externalStorage: externalStorage,
    );

    var continuedAsNew = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          backupDiscoveryServiceProvider.overrideWithValue(discovery),
        ],
        child: MaterialApp(
          home: BackupDiscoveryScreen(
            onBackupFound: (_) {},
            onContinueAsNew: () => continuedAsNew = true,
            onMoreOptions: () {},
            onResumeExistingData: () {},
            onFinishRecovery: () {},
          ),
        ),
      ),
    );

    expect(find.text('Getting things ready'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(continuedAsNew, isTrue);

    await db.close();
  });

  testWidgets('BackupFoundScreen renders unverified metadata & actions', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var choseAnother = false;
    var skipped = false;

    final candidate = DiscoveredBackupCandidate(
      source: BackupSourceKind.externalFolder,
      locationLabel: 'Documents/TYF/Backups',
      name: 'TYF-Auto-2026-12-05.tyfbackup',
      pathOrUri: 'content://fake/backup.tyfbackup',
      sizeBytes: 4096,
      modifiedAt: DateTime(2026, 12, 5, 10, 30),
      formatVersion: 2,
      encryptionLabel: 'TYFBackup/2 • Argon2id + AES-256-GCM',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          home: BackupFoundScreen(
            candidate: candidate,
            onRestored: () {},
            onChooseAnother: () => choseAnother = true,
            onSkip: () => skipped = true,
          ),
        ),
      ),
    );

    expect(find.text('Welcome back!'), findsOneWidget);
    expect(find.text('Documents/TYF/Backups'), findsOneWidget);
    expect(find.text('4.0 KB'), findsOneWidget);
    expect(find.text('Restore my data'), findsOneWidget);

    await tester.tap(find.text('Choose another backup'));
    expect(choseAnother, isTrue);

    await tester.tap(find.text('Skip and continue'));
    expect(skipped, isTrue);
  });
}
