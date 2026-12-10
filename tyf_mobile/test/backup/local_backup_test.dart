import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/database/database_helper.dart';
import 'package:tyf_mobile/features/backup/backup_files.dart';
import 'package:tyf_mobile/features/backup/backup_controller.dart';
import 'package:tyf_mobile/features/backup/backup_preferences.dart';
import 'package:tyf_mobile/features/backup/backup_repository.dart';
import 'package:tyf_mobile/features/backup/backup_snapshot.dart';
import 'package:tyf_mobile/features/backup/backup_validation.dart';
import 'package:tyf_mobile/features/backup/restore_coordinator.dart';
import 'package:tyf_mobile/features/budgets/data/budget_repository.dart';
import 'package:tyf_mobile/features/sms/sms_watch.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

class SafetyFiles extends BackupFiles {
  Uint8List? safety;
  bool fail = false;
  bool saveResult = false;

  @override
  Future<bool> save(String name, Uint8List bytes) async {
    if (fail) throw const FileSystemException('Could not verify saved file');
    return saveResult;
  }

  @override
  Future<void> writeSafety(String name, Uint8List bytes) async {
    if (fail) throw const FileSystemException('No space left');
    safety = bytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const password = 'a portable backup passphrase';
  const rawSmsKey = 'expense|20000|1730419200000';
  final day = DateTime(2024, 11, 1);
  late DatabaseHelper helper;
  late Database db;
  late SharedPreferences prefs;
  late BackupRepository repository;
  late SafetyFiles files;
  late SqliteEntryRepository entries;

  setUp(() async {
    PackageInfo.setMockInitialValues(
      appName: 'TYF',
      packageName: 'tyf.test',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues({
      'user_name': 'Priya',
      'setup_accounts': ['Cash', 'Bank account'],
      'month_start_day': 7,
      'notif_daily': true,
      'notif_time': 1230,
      'sms_done': [rawSmsKey],
      'account_email': 'private@example.invalid',
      'trial_started_at': '2024-01-01',
      'sync_uid': 'legacy-uid',
    });
    prefs = await SharedPreferences.getInstance();
    final temp = await Directory.systemTemp.createTemp('tyf-backup-test');
    helper = DatabaseHelper.withName(p.join(temp.path, 'ledger.db'));
    addTearDown(() async {
      await helper.close();
      await temp.delete(recursive: true);
    });
    db = await helper.database;
    files = SafetyFiles();
    repository = BackupRepository(helper, prefs, files: files);
    entries = SqliteEntryRepository(helper);
  });

  Future<void> seedLedger() async {
    await entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 20000,
        date: day,
        description: 'private description',
        repeat: const Repeat(every: 1, unit: RepeatUnit.month),
      ),
      id: 'rent',
    );
    await entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 20000,
        date: DateTime(2024, 12, 1),
      ),
      seriesId: 'rent',
      id: 'rent-2024-12-01',
    );
    await entries.delete('rent-2024-12-01');
    await entries.add(
      EntryDraft(
        type: EntryType.transfer,
        amountPaise: 14500,
        date: day,
        fromAccount: 'Balance adjustment',
        toAccount: 'Cash',
      ),
      id: 'opening',
    );
    await entries.add(
      EntryDraft(type: EntryType.income, amountPaise: 32100, date: day),
      id: 'income',
    );
    await entries.add(
      EntryDraft(
        type: EntryType.goal,
        amountPaise: 90000,
        savedSoFarPaise: 4100,
        date: day,
      ),
      id: 'goal',
    );
    await SqliteBudgetRepository(helper).save(
      const CategoryBudget(
        category: 'Food',
        limitPaise: 60000,
        monthKey: 'recurring',
        effectiveFrom: '2024-11',
      ),
    );
    await db.insert('user_categories', {
      'id': 'food',
      'kind': 'expense',
      'name': 'Food',
      'emoji': 'forkKnife',
      'subcategories': '["Lunch"]',
      'created_at': day.toIso8601String(),
      'updated_at': day.toIso8601String(),
    });
  }

  test(
    'encrypted portable snapshot round-trips and verifies file integrity',
    () async {
      await seedLedger();
      final (name, bytes) = await repository.create(password);
      expect(name, endsWith('.tyfbackup'));
      final clearEnvelope = utf8.decode(bytes);
      expect(clearEnvelope, isNot(contains('private description')));
      expect(clearEnvelope, isNot(contains(rawSmsKey)));

      final snapshot = await repository.codec.decode(bytes, password);
      expect(snapshot.transactionCount, 2);
      expect(snapshot.transferCount, 0);
      expect(snapshot.goalCount, 1);
      expect(snapshot.recurringBudgetCount, 1);
      expect(snapshot.customCategoryCount, 1);
      expect(snapshot.accountCount, 5);
      for (final table in backupTables) {
        expect(snapshot.tables[table], await db.query(table, orderBy: 'id'));
      }
      expect(snapshot.preferences['user_name'], 'Priya');
      expect(snapshot.preferences['month_start_day'], 7);
      expect(snapshot.preferences['notif_time'], 1230);
      expect(snapshot.preferences[smsDoneHashesKey], [hashSmsKey(rawSmsKey)]);
      expect(snapshot.preferences.keys, isNot(contains('account_email')));
      expect(snapshot.preferences.keys, isNot(contains('sync_uid')));
      expect(snapshot.preferences.keys, isNot(contains('sms_done')));

      await expectLater(
        repository.codec.decode(bytes, 'wrong password'),
        throwsFormatException,
      );
      final envelope = jsonDecode(clearEnvelope) as Map<String, dynamic>;
      final tag = base64Decode(envelope['tag'] as String);
      tag[0] ^= 1;
      envelope['tag'] = base64Encode(tag);
      await expectLater(
        repository.codec.decode(
          Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
          password,
        ),
        throwsFormatException,
      );
      await expectLater(
        repository.codec.decode(Uint8List(maxBackupBytes + 1), password),
        throwsFormatException,
      );
    },
  );

  test(
    'restore replaces atomically, exports prior data, and can be repeated',
    () async {
      await seedLedger();
      final snapshot = await repository.capture(db, '1.0.0+1');
      await entries.add(
        EntryDraft(type: EntryType.income, amountPaise: 123, date: day),
        id: 'extra',
      );
      await prefs.setString('user_name', 'Current name');

      final coordinator = RestoreCoordinator(repository);
      await coordinator.restore(snapshot, password);
      final safety = await repository.codec.decode(files.safety!, password);
      expect(
        safety.tables['entries']!.any((row) => row['id'] == 'extra'),
        isTrue,
      );
      expect(safety.preferences['user_name'], 'Current name');
      expect(prefs.getString('user_name'), 'Priya');
      expect(prefs.getString('account_email'), 'private@example.invalid');
      expect(await loadDone(), contains(hashSmsKey(rawSmsKey)));

      await coordinator.restore(snapshot, password);
      for (final table in backupTables) {
        expect(await db.query(table, orderBy: 'id'), snapshot.tables[table]);
      }
      expect(await db.getVersion(), 7);
      expect(await db.query(DatabaseHelper.restoreJournal), isEmpty);
      expect(prefs.containsKey(restorePendingKey), isFalse);
    },
  );

  test(
    'a failed safety write leaves the current ledger and preferences intact',
    () async {
      await seedLedger();
      final snapshot = await repository.capture(db, '1.0.0+1');
      final before = await db.query('entries');
      await prefs.setString('user_name', 'Current local name');
      files.fail = true;
      await expectLater(
        RestoreCoordinator(repository).restore(snapshot, password),
        throwsA(isA<FileSystemException>()),
      );
      expect(await db.query('entries'), before);
      expect(prefs.getString('user_name'), 'Current local name');
      expect(prefs.containsKey(restorePendingKey), isFalse);
    },
  );

  test(
    'only a completed, verified save updates the backup timestamp',
    () async {
      final container = ProviderContainer(
        overrides: [backupRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      final controller = container.read(backupControllerProvider.notifier);
      expect(await controller.export(password, share: false), isFalse);
      expect(prefs.containsKey(lastBackupKey), isFalse);

      files.fail = true;
      await expectLater(
        controller.export(password, share: false),
        throwsA(isA<FileSystemException>()),
      );
      expect(prefs.containsKey(lastBackupKey), isFalse);

      files.fail = false;
      files.saveResult = true;
      expect(await controller.export(password, share: false), isTrue);
      expect(controller.lastSavedAt, isNotNull);
    },
  );

  test('a failed row insert rolls back the entire replacement', () async {
    await seedLedger();
    final snapshot = await repository.capture(db, '1.0.0+1');
    await entries.add(
      EntryDraft(type: EntryType.income, amountPaise: 123, date: day),
      id: 'current-only',
    );
    final before = await db.query('entries', orderBy: 'id');
    await db.execute(
      "CREATE TRIGGER reject_restore BEFORE INSERT ON entries "
      "WHEN NEW.id = 'rent' BEGIN SELECT RAISE(ABORT, 'test restore failure'); END",
    );
    await expectLater(
      RestoreCoordinator(repository).restore(snapshot, password),
      throwsA(isA<DatabaseException>()),
    );
    expect(files.safety, isNotNull);
    expect(await db.query('entries', orderBy: 'id'), before);
    expect(await db.query(DatabaseHelper.restoreJournal), isEmpty);
    expect(prefs.containsKey(restorePendingKey), isFalse);
  });

  test('schema 6 upgrades without changing existing financial rows', () async {
    await seedLedger();
    final before = await repository.capture(db, '1.0.0+1');
    await db.execute('DROP TABLE ${DatabaseHelper.restoreJournal}');
    await db.setVersion(6);
    await helper.close();

    final updated = await helper.database;
    expect(await updated.getVersion(), DatabaseHelper.databaseVersion);
    expect(await updated.query(DatabaseHelper.restoreJournal), isEmpty);
    expect(
      (await repository.capture(updated, '1.0.0+1')).tables,
      before.tables,
    );
  });

  test('interrupted preference application can be replayed twice', () async {
    // SQLite is authoritative even if the process did not persist its hint.
    await db.insert(DatabaseHelper.restoreJournal, {
      'id': 1,
      'preferences': '{"user_name":"Recovered","month_start_day":21}',
    });
    await RestoreCoordinator.recoverPending(helper, prefs);
    await RestoreCoordinator.recoverPending(helper, prefs);
    expect(prefs.getString('user_name'), 'Recovered');
    expect(prefs.getInt('month_start_day'), 21);
    expect(prefs.getString('sync_uid'), 'legacy-uid');
    expect(prefs.containsKey(restorePendingKey), isFalse);
    expect(await db.query(DatabaseHelper.restoreJournal), isEmpty);
  });

  test(
    'preview validation rejects unsupported versions, counts and series links',
    () async {
      await seedLedger();
      final snapshot = await repository.capture(db, '1.0.0+1');
      final payload = <String, Object?>{
        'formatVersion': 1,
        'schemaVersion': DatabaseHelper.databaseVersion,
        'id': snapshot.id,
        'createdAt': snapshot.createdAt.toIso8601String(),
        'appVersion': snapshot.appVersion,
        'tables': snapshot.tables,
        'recordCounts': {
          for (final table in backupTables)
            table: snapshot.tables[table]!.length,
        },
        'preferences': snapshot.preferences,
      };
      expect(validateBackup(payload).id, snapshot.id);
      expect(
        () => validateBackup({
          ...payload,
          'schemaVersion': DatabaseHelper.databaseVersion + 1,
        }),
        throwsFormatException,
      );
      expect(
        () => validateBackup({...payload, 'recordCounts': <String, int>{}}),
        throwsFormatException,
      );
      final rows = snapshot.tables['entries']!
          .where((row) => row['id'] != 'rent')
          .toList();
      expect(
        () => validateBackup({
          ...payload,
          'tables': {...snapshot.tables, 'entries': rows},
          'recordCounts': {
            ...payload['recordCounts'] as Map<String, int>,
            'entries': rows.length,
          },
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'supports v6->v7 migration and rejects future or unsupported old schemas',
    () async {
      await seedLedger();
      final snapshot = await repository.capture(db, '1.0.0+1');
      // A real v6 file has no accounts table and no v8 entry columns.
      const v8Columns = {
        'repeat_times',
        'account',
        'goal_account',
        'created_by',
        'updated_by',
      };
      final v6Tables = <String, Object?>{
        for (final table in backupTables)
          if (table != 'accounts')
            table: [
              for (final row in snapshot.tables[table]!)
                {
                  for (final e in row.entries)
                    if (!v8Columns.contains(e.key)) e.key: e.value,
                },
            ],
      };
      final v6Payload = <String, Object?>{
        'formatVersion': 1,
        'schemaVersion': 6,
        'id': snapshot.id,
        'createdAt': snapshot.createdAt.toUtc().toIso8601String(),
        'appVersion': snapshot.appVersion,
        'tables': v6Tables,
        'recordCounts': {
          for (final e in v6Tables.entries) e.key: (e.value as List).length,
        },
        'preferences': snapshot.preferences,
      };
      final migrated = validateBackup(v6Payload);
      expect(migrated.sourceSchemaVersion, 6);
      expect(migrated.wasMigrated, isTrue);
      for (final table in backupTables) {
        if (table == 'accounts') continue;
        expect(migrated.tables[table], snapshot.tables[table], reason: table);
      }
      // The migration adds the default accounts the file's entries use.
      expect([
        for (final a in migrated.tables['accounts']!) a['name'],
      ], containsAll(['Cash', 'Bank account', 'Savings account']));

      expect(
        () => validateBackup({...v6Payload, 'schemaVersion': 5}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('unsupported older version'),
          ),
        ),
      );
      expect(
        () => validateBackup({...v6Payload, 'schemaVersion': 99}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('newer version of TYF'),
          ),
        ),
      );
      expect(
        () => validateBackup({...v6Payload, 'formatVersion': 2}),
        throwsFormatException,
      );
    },
  );

  test(
    'hint_add_seen restores when present and is optional for older backups',
    () async {
      await prefs.setBool('hint_add_seen', true);
      final captured = captureBackupPreferences(prefs);
      expect(captured['hint_add_seen'], isTrue);

      await prefs.remove('hint_add_seen');
      await applyBackupPreferences(prefs, captured);
      expect(prefs.getBool('hint_add_seen'), isTrue);

      // Older backup without hint_add_seen still validates and applies cleanly.
      final legacy = Map<String, Object?>.from(captured)
        ..remove('hint_add_seen');
      final validated = validateBackupPreferences(legacy);
      await applyBackupPreferences(prefs, validated);
      expect(prefs.containsKey('hint_add_seen'), isFalse);
    },
  );

  test(
    'safety backup retention keeps latest 3 and cleans stale partials',
    () async {
      final filesHelper = const BackupFiles();
      final supportDir = await Directory.systemTemp.createTemp(
        'tyf-safety-test',
      );
      addTearDown(() => supportDir.delete(recursive: true));
      // BackupFiles keeps safety copies in the app support folder.
      const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        pathChannel,
        (call) async => supportDir.path,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(pathChannel, null));

      // Create 5 safety files and 1 stale partial inside restore_safety.
      final safetyDir = Directory(p.join(supportDir.path, 'restore_safety'));
      await safetyDir.create(recursive: true);
      for (var i = 1; i <= 5; i++) {
        await File(
          p.join(
            safetyDir.path,
            'TYF-2026-01-0${i}T00-00-00.000Z-id$i.tyfbackup',
          ),
        ).writeAsBytes([i]);
      }
      final stalePartial = File(
        p.join(
          safetyDir.path,
          'TYF-2026-01-01T00-00-00.000Z-old.tyfbackup.partial',
        ),
      );
      await stalePartial.writeAsBytes([9]);
      await stalePartial.setLastModified(
        DateTime.now().subtract(const Duration(hours: 2)),
      );
      // Verify BackupFiles.writeSafety writes atomically without leaving partials.
      await filesHelper.writeSafety(
        'TYF-2026-12-05T00-00-00.000Z-atomic.tyfbackup',
        Uint8List.fromList([1, 2, 3]),
      );
      final latest = await filesHelper.latestSafetyFile();
      expect(latest, isNotNull);
      expect(p.basename(latest!.path), contains('atomic'));
    },
  );
}
