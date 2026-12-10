import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/database/database.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

/// The v7 `entries` table: today's, without the three v8 columns.
String get _v7Entries => EntryTable.createTableQuery
    .split('\n')
    .where(
      (line) =>
          !line.contains(EntryTable.colRepeatTimes) &&
          !RegExp(r'^\s*account TEXT').hasMatch(line) &&
          !line.contains(EntryTable.colGoalAccount) &&
          !line.contains(EntryTable.colCreatedBy) &&
          !line.contains(EntryTable.colUpdatedBy),
    )
    .join('\n');

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('tyf_v8'));
  tearDown(() => dir.delete(recursive: true));

  test(
    'v7 database upgrades to v8 with a safety copy, keeping every row',
    () async {
      final path = p.join(dir.path, 'tyf.db');
      final old = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (db, _) async {
            await db.execute(_v7Entries);
            await db.execute(CategoryBudgetTable.createTableQuery);
            await db.execute(UserCategoryTable.createTableQuery);
          },
        ),
      );
      expect(_v7Entries, isNot(contains('goal_account')));
      await old.insert(EntryTable.tableName, {
        'id': 'rent',
        'type': 'expense',
        'amount_paise': 1800000,
        'entry_date': '2026-03-01',
        'payment_method': 'UPI',
        'repeat_every': 1,
        'repeat_unit': 'month',
        'created_at': '2026-03-01T00:00:00Z',
        'updated_at': '2026-03-01T00:00:00Z',
      });
      await old.close();

      final helper = DatabaseHelper.withName(path);
      final db = await helper.database;
      expect(await db.getVersion(), DatabaseHelper.databaseVersion);
      expect(File('$path.v7.bak').existsSync(), isTrue);

      final entries = await SqliteEntryRepository(helper).all();
      expect(entries.single.amountPaise, 1800000);
      expect(entries.single.data.repeat?.times, isNull);
      expect(entries.single.accountName, 'Bank account');

      final accounts = await SqliteAccountRepository(helper).load();
      expect(accounts.map((a) => a.name), [
        'Cash',
        'Bank account',
        'Savings account',
        'Credit card',
        'Wallet',
      ]);
      await helper.close();
    },
  );

  test('a new database starts with the default accounts', () async {
    final helper = DatabaseHelper.withName(p.join(dir.path, 'new.db'));
    final accounts = await SqliteAccountRepository(helper).load();
    expect(accounts, hasLength(5));
    expect(File(p.join(dir.path, 'new.db.v0.bak')).existsSync(), isFalse);
    await helper.close();
  });

  test('an early v8 test build gets its missing columns at v9', () async {
    final path = p.join(dir.path, 'early.db');
    final early = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 8,
        onCreate: (db, _) async {
          // v8 as first shipped to test phones: no "who" columns yet.
          await db.execute(
            EntryTable.createTableQuery
                .split('\n')
                .where(
                  (l) =>
                      !l.contains(EntryTable.colCreatedBy) &&
                      !l.contains(EntryTable.colUpdatedBy),
                )
                .join('\n'),
          );
          await db.execute(CategoryBudgetTable.createTableQuery);
          await db.execute(UserCategoryTable.createTableQuery);
          await AccountTable.createWithDefaults(db);
        },
      ),
    );
    await early.close();

    final helper = DatabaseHelper.withName(path);
    final db = await helper.database;
    final cols = {
      for (final c in await db.rawQuery('PRAGMA table_info(entries)'))
        c['name'],
    };
    expect(cols, containsAll(['created_by', 'updated_by', 'account']));
    // Saving an entry works again.
    await SqliteEntryRepository(helper).add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 8000,
        date: DateTime(2026, 12, 3),
      ),
    );
    expect(await SqliteAccountRepository(helper).load(), hasLength(5));
    await helper.close();
  });
}
