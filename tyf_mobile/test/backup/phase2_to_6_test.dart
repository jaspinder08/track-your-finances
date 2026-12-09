import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/database/database_helper.dart';
import 'package:tyf_mobile/features/account/data/google_account_service.dart';
import 'package:tyf_mobile/features/backup/auto_backup_service.dart';
import 'package:tyf_mobile/features/backup/backup_codec.dart';
import 'package:tyf_mobile/features/backup/backup_key_manager.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/drive_backup_service.dart';
import 'package:tyf_mobile/features/onboarding/data/setup_prefs.dart';
import 'package:tyf_mobile/features/sync/sync_controller.dart';
import 'package:tyf_mobile/features/sync/sync_engine.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

class _FakeGoogleAuthClient implements GoogleAuthClient {
  bool signedIn = false;
  bool failSignIn = false;

  @override
  Future<({String email, String? displayName, String? photoUrl, String? idToken})?>
  signIn() async {
    if (failSignIn) throw StateError('signIn failed');
    signedIn = true;
    return (
      email: 'user@example.com',
      displayName: 'Test User',
      photoUrl: null,
      idToken: 'fake-id-token',
    );
  }

  @override
  Future<String?> authorizeDriveAccessToken({bool promptIfNeeded = true}) async {
    return signedIn ? 'fake-drive-token' : null;
  }

  @override
  Future<String?> signInFirebaseWithGoogle({String? idToken}) async {
    return signedIn ? 'firebase-uid-123' : null;
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
  }
}

class _FakeDriveClient implements DriveAppDataClient {
  final List<(DriveBackupEntry entry, Uint8List bytes)> files = [];
  int _counter = 0;

  @override
  Future<List<DriveBackupEntry>> listFiles(String accessToken) async => [
    for (final (entry, _) in files.reversed) entry,
  ];

  @override
  Future<DriveBackupEntry> uploadFile(
    String accessToken, {
    required String name,
    required Uint8List bytes,
    required Map<String, String> appProperties,
  }) async {
    final entry = DriveBackupEntry(
      id: 'drive-${++_counter}',
      name: name,
      createdTime: DateTime.now().toUtc(),
      sizeBytes: bytes.length,
      isAutomatic: appProperties['tyfManaged'] == 'auto',
      formatVersion: appProperties['tyfFormat'] ?? 'TYFBackup/2',
      appVersion: appProperties['tyfAppVersion'] ?? '1.0.0',
    );
    files.add((entry, bytes));
    return entry;
  }

  @override
  Future<Uint8List> downloadFile(String accessToken, String fileId) async {
    return files.firstWhere((e) => e.$1.id == fileId).$2;
  }

  @override
  Future<void> deleteFile(String accessToken, String fileId) async {
    files.removeWhere((e) => e.$1.id == fileId);
  }
}

class _FakeFinancialPrefsSync implements FinancialPrefsSync {
  @override
  Future<bool> sync(String uid, SharedPreferences prefs) async => false;
}

class _FakeRemoteStore implements RemoteStore {
  final Map<String, Map<String, Map<String, Object?>>> collections = {};

  @override
  String? get uid => 'firebase-uid-123';

  @override
  Future<List<RemoteRow>> pull(String collection, DateTime? since) async {
    final docs = collections[collection]?.values.toList() ?? const [];
    return [
      for (final d in docs)
        RemoteRow(
          Map<String, Object?>.from(d),
          DateTime.tryParse(d['updated_at'] as String? ?? '') ??
              DateTime.now().toUtc(),
        ),
    ];
  }

  @override
  Future<void> push(String collection, List<Map<String, Object?>> rows) async {
    final col = collections[collection] ??= {};
    for (final row in rows) {
      col[row['id'] as String] = Map<String, Object?>.from(row);
    }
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

  int dbSeq = 0;
  Future<DatabaseHelper> isolatedDb() async {
    final dir = await Directory.systemTemp.createTemp('tyf_p2_6_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final db = DatabaseHelper.withName(p.join(dir.path, 'test_${++dbSeq}.db'));
    addTearDown(db.close);
    return db;
  }

  test('Phase 2: BackupKeyManager + TYFBackup/2 round-trip & cross-device unwrap', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = await isolatedDb();
    final entryRepo = SqliteEntryRepository(db);
    await entryRepo.add(
      EntryDraft(
        amountPaise: 25000,
        type: EntryType.expense,
        category: 'Food',
        date: DateTime(2026, 12, 1),
      ),
      id: 'tx-v2-1',
    );

    final store = InMemorySecureKeyStore();
    final keyManager = BackupKeyManager(store);
    await keyManager.setupRecoveryPassphrase('correct-horse-battery');

    final repo = BackupRepository(db, prefs);
    final rawDb = await db.database;
    final snap = await repo.capture(rawDb, '1.0.0');
    final keys = await keyManager.loadMaterial();

    const codec = BackupCodec();
    final encoded = await codec.encodeV2(
      snap,
      masterKey: keys.masterKey,
      recoveryWrap: keys.recoveryWrap,
    );

    // Same-device unattended restore using masterKey:
    final decodedSameDevice = await codec.decode(
      encoded,
      '',
      masterKey: keys.masterKey,
    );
    expect(decodedSameDevice.transactionCount, 1);

    // Cross-device restore using recovery passphrase only (no masterKey):
    final decodedCrossDevice = await codec.decode(
      encoded,
      'correct-horse-battery',
    );
    expect(decodedCrossDevice.transactionCount, 1);

    // Change passphrase & verify new passphrase works while old fails:
    await keyManager.changeRecoveryPassphrase(
      currentPassphrase: 'correct-horse-battery',
      newPassphrase: 'new-strong-passphrase',
    );
    final updatedKeys = await keyManager.loadMaterial();
    final encodedAfterChange = await codec.encodeV2(
      snap,
      masterKey: updatedKeys.masterKey,
      recoveryWrap: updatedKeys.recoveryWrap,
    );
    final decodedNew = await codec.decode(
      encodedAfterChange,
      'new-strong-passphrase',
    );
    expect(decodedNew.transactionCount, 1);
    await expectLater(
      () => codec.decode(encodedAfterChange, 'correct-horse-battery'),
      throwsA(isA<FormatException>()),
    );

    await db.close();
  });

  test('Phase 2: AutoBackupService deduplicates unchanged snapshots & enforces retention', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = await isolatedDb();
    final tempDir = await Directory.systemTemp.createTemp('tyf_auto_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    await keyManager.setupRecoveryPassphrase('my-recovery-passphrase');
    final repo = BackupRepository(db, prefs);

    final auto = AutoBackupService(
      repo,
      keyManager,
      prefs,
      autoDirOverride: () async => tempDir,
    );
    await auto.setSchedule(
      enabled: true,
      frequency: AutoBackupFrequency.daily,
      retention: 3,
    );

    final entryRepo = SqliteEntryRepository(db);
    await entryRepo.add(
      EntryDraft(
        amountPaise: 10000,
        type: EntryType.income,
        category: 'Salary',
        date: DateTime(2026, 12, 1),
      ),
      id: 'tx-auto-1',
    );

    // First run creates a backup:
    expect(await auto.runIfDue(force: true), isTrue);
    expect((await auto.listBackups()).length, 1);

    // Unchanged scheduled run deduplicates via content hash:
    expect(await auto.runIfDue(), isFalse);
    expect((await auto.listBackups()).length, 1);

    // Add 3 more changes -> total 4 backups requested -> pruned to retention 3:
    for (var i = 2; i <= 4; i++) {
      await entryRepo.add(
        EntryDraft(
          amountPaise: 5000 * i,
          type: EntryType.expense,
          category: 'Food',
          date: DateTime(2026, 12, i),
        ),
        id: 'tx-auto-$i',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(await auto.runIfDue(force: true), isTrue);
    }
    expect((await auto.listBackups()).length, 3);

    await db.close();
  });

  test('Phase 3: GoogleAccountNotifier connect & disconnect preserves local data', () async {
    SharedPreferences.setMockInitialValues({
      SetupKeys.complete: true,
      'local_profile_name': 'Jassi',
    });
    final prefs = await SharedPreferences.getInstance();
    final remote = _FakeRemoteStore();
    final fakeAuth = _FakeGoogleAuthClient();

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        remoteStoreProvider.overrideWithValue(remote),
        financialPrefsSyncProvider.overrideWithValue(_FakeFinancialPrefsSync()),
        googleAuthClientProvider.overrideWithValue(fakeAuth),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(googleAccountProvider.notifier);
    expect(await notifier.connect(), isTrue);
    expect(container.read(googleAccountProvider).isConnected, isTrue);
    expect(container.read(googleAccountProvider).email, 'user@example.com');

    await prefs.setBool(kSyncEnabled, true);
    await notifier.disconnect();
    expect(container.read(googleAccountProvider).isConnected, isFalse);
    // Disconnecting turns sync off so another account can't receive this
    // phone's data without the user choosing.
    expect(prefs.getBool(kSyncEnabled), isFalse);
    expect(prefs.getString('local_profile_name'), 'Jassi');
    expect(SetupKeys.isComplete(prefs), isTrue);
  });

  test('Phase 4: DriveBackupService uploads, lists, downloads, and prunes only auto backups', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = await isolatedDb();
    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    await keyManager.setupRecoveryPassphrase('drive-test-passphrase');

    final repo = BackupRepository(db, prefs);
    final fakeClient = _FakeDriveClient();
    final drive = DriveBackupService(repo, keyManager, prefs, client: fakeClient);
    await drive.setSchedule(enabled: true, retention: 3);

    // 1 manual backup:
    final manual = await drive.uploadBackup(
      'fake-drive-token',
      isAutomatic: false,
      skipIfUnchanged: false,
    );
    expect(manual, isNotNull);

    // 4 automatic backups:
    for (var i = 0; i < 4; i++) {
      await drive.uploadBackup(
        'fake-drive-token',
        isAutomatic: true,
        skipIfUnchanged: false,
      );
    }

    final listed = await drive.listBackups('fake-drive-token');
    // 1 manual + 3 latest automatic = 4 total
    expect(listed.length, 4);
    expect(listed.where((e) => !e.isAutomatic).length, 1);
    expect(listed.where((e) => e.isAutomatic).length, 3);

    final downloaded = await drive.downloadBackup('fake-drive-token', listed.first.id);
    final keys = await keyManager.loadMaterial();
    final snap = await repo.codec.decode(downloaded, '', masterKey: keys.masterKey);
    expect(snap.id, isNotEmpty);

    await db.close();
  });

  test('Phase 5: SyncController pauses after restore and reconciles datasets', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final db = await isolatedDb();
    final remote = _FakeRemoteStore();
    final fakeAuth = _FakeGoogleAuthClient();

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        remoteStoreProvider.overrideWithValue(remote),
        financialPrefsSyncProvider.overrideWithValue(_FakeFinancialPrefsSync()),
        googleAuthClientProvider.overrideWithValue(fakeAuth),
      ],
    );
    addTearDown(container.dispose);

    await container.read(googleAccountProvider.notifier).connect();
    final ctrl = container.read(syncControllerProvider.notifier);

    await ctrl.applyReconciliationAndEnable(FirstSyncResolution.merge);
    expect(container.read(syncControllerProvider).enabled, isTrue);
    expect(container.read(syncControllerProvider).status, SyncStatus.upToDate);

    // Simulate restore pausing sync:
    await ctrl.pauseForRestore();
    final pausedState = container.read(syncControllerProvider);
    expect(pausedState.paused, isTrue);
    expect(pausedState.pausedAfterRestore, isTrue);
    expect(pausedState.status, SyncStatus.paused);

    // Reconcile and resume:
    await ctrl.applyReconciliationAndEnable(
      FirstSyncResolution.keepLocalReplaceCloud,
    );
    expect(container.read(syncControllerProvider).paused, isFalse);
    expect(container.read(syncControllerProvider).pausedAfterRestore, isFalse);

    await db.close();
  });
}
