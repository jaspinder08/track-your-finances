import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/app/theme/theme_controller.dart';
import 'package:tyf_mobile/database/database_helper.dart';
import 'package:tyf_mobile/features/backup/auto_backup_service.dart';
import 'package:tyf_mobile/features/backup/backup_controller.dart';
import 'package:tyf_mobile/features/backup/backup_discovery_screen.dart';
import 'package:tyf_mobile/features/backup/backup_discovery_service.dart';
import 'package:tyf_mobile/features/backup/backup_found_screen.dart';
import 'package:tyf_mobile/features/backup/backup_key_manager.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/onboarding/data/setup_prefs.dart';
import 'package:tyf_mobile/features/onboarding/onboarding_screen.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

class _FakeBackupDiscoveryService implements BackupDiscoveryService {
  _FakeBackupDiscoveryService(this.result);
  final BackupDiscoveryResult result;

  @override
  Future<BackupDiscoveryResult> discover({
    bool forceRefresh = false,
    Duration timeout = const Duration(seconds: 12),
  }) async => result;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

  test('AutoBackupService saves silently to internal dir', () async {
    SharedPreferences.setMockInitialValues({SetupKeys.complete: true});
    final prefs = await SharedPreferences.getInstance();
    final tempDir = await Directory.systemTemp.createTemp('tyf_ext_auto_');
    addTearDown(() => tempDir.delete(recursive: true));
    final db = DatabaseHelper.withName(p.join(tempDir.path, 'ledger.db'));

    final keyManager = BackupKeyManager(InMemorySecureKeyStore());
    await keyManager.setupRecoveryPassphrase('external-test-passphrase');
    final entryRepo = SqliteEntryRepository(db);
    await entryRepo.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 50000,
        category: 'Bills',
        date: DateTime(2026, 12, 5),
      ),
      id: 'tx-ext-1',
    );

    final auto = AutoBackupService(
      BackupRepository(db, prefs),
      keyManager,
      prefs,
      autoDirOverride: () async => tempDir,
    );
    await auto.setSchedule(enabled: true, retention: 3);

    expect(await auto.runIfDue(force: true), isTrue);
    expect((await auto.listBackups()).length, 1);

    await entryRepo.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 25000,
        category: 'Food',
        date: DateTime(2026, 12, 5),
      ),
      id: 'tx-ext-2',
    );
    expect(await auto.runIfDue(force: true), isTrue);
    expect((await auto.listBackups()).length, 2);

    await db.close();
  });

  test(
    'BackupDiscoveryService handles empty, internal, unsupported & live data states',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tempDir = await Directory.systemTemp.createTemp('tyf_disc_');
      addTearDown(() => tempDir.delete(recursive: true));
      final db = DatabaseHelper.withName(p.join(tempDir.path, 'ledger.db'));

      final keyManager = BackupKeyManager(InMemorySecureKeyStore());
      final auto = AutoBackupService(
        BackupRepository(db, prefs),
        keyManager,
        prefs,
        autoDirOverride: () async => tempDir,
      );
      final discovery = BackupDiscoveryService(
        preferences: prefs,
        autoBackup: auto,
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

      // 3. Valid internal TYFBackup/3 header:
      final goodFile = File(p.join(tempDir.path, 'TYF-2026-12-05.tyfbackup'));
      await goodFile.writeAsString('{"format":"TYFBackup/3"}');
      final found = await discovery.discover();
      expect(found.status, BackupDiscoveryStatus.backupFound);
      expect(found.latestCandidate?.formatVersion, 3);
      await goodFile.delete();

      // 4. Existing live SQLite data is detected without overwriting:
      await SqliteEntryRepository(db).add(
        EntryDraft(
          type: EntryType.expense,
          amountPaise: 9900,
          category: 'Food',
          date: DateTime(2026, 12, 5),
        ),
        id: 'tx-live-1',
      );
      final liveCheck = await discovery.discover();
      expect(liveCheck.hasExistingLiveData, isTrue);
      expect(liveCheck.existingLiveEntryCount, 1);

      await db.close();
    },
  );

  testWidgets(
    'OnboardingScreen removes restore links while preserving Get Started',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: OnboardingScreen(onGetStarted: () {})),
      );
      expect(find.textContaining('Used TYF before?'), findsNothing);
      expect(find.textContaining('Restore a backup'), findsNothing);
    },
  );

  testWidgets(
    'BackupDiscoveryScreen transitions to onboarding when no backup is found',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final discovery = _FakeBackupDiscoveryService(
        const BackupDiscoveryResult(
          status: BackupDiscoveryStatus.noBackupFound,
        ),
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(continuedAsNew, isTrue);
    },
  );

  testWidgets('BackupFoundScreen renders unverified metadata & actions', (
    tester,
  ) async {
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
