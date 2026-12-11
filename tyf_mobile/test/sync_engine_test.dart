import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tyf_mobile/database/database.dart';
import 'package:tyf_mobile/features/accounts/data/account.dart';
import 'package:tyf_mobile/features/accounts/data/account_repository.dart';
import 'package:tyf_mobile/features/couple/data/sync_engine.dart';
import 'package:tyf_mobile/features/transactions/data/entry.dart';
import 'package:tyf_mobile/features/transactions/data/entry_repository.dart';
import 'package:tyf_mobile/features/transactions/data/transaction_options.dart';

/// One phone: its own database and an engine on the shared [store].
class Phone {
  Phone(this.helper, this.store, this.uid);
  final DatabaseHelper helper;
  final RecordStore store;
  final String uid;
  int? cursor;
  late final engine = SyncEngine(
    helper: helper,
    store: store,
    uid: uid,
    readCursor: () => cursor,
    writeCursor: (c) async => cursor = c,
  );
  late final entries = SqliteEntryRepository(helper);
  late final accounts = SqliteAccountRepository(helper);

  Future<Entry> spend(int paise, {String? name}) => entries.add(
    EntryDraft(
      type: EntryType.expense,
      amountPaise: paise,
      date: DateTime(2026, 12, 1),
      name: name,
      paymentMethod: 'UPI',
    ),
  );

  Future<Map<String, Entry>> live() async => {
    for (final e in await entries.all()) e.id: e,
  };
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  late InMemoryRecordStore store;
  late Phone a, b;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tyf_sync');
    store = InMemoryRecordStore();
    a = Phone(DatabaseHelper.withName(p.join(dir.path, 'a.db')), store, 'a');
    b = Phone(DatabaseHelper.withName(p.join(dir.path, 'b.db')), store, 'b');
  });
  tearDown(() async {
    await a.helper.close();
    await b.helper.close();
    await dir.delete(recursive: true);
  });

  test(
    'an entry added on one phone reaches the other, with who added it',
    () async {
      final e = await a.spend(25000, name: 'Groceries');
      await a.engine.push(all: true);
      final report = await b.engine.startFresh();
      expect(report, greaterThan(0));
      final got = (await b.live())[e.id]!;
      expect(got.amountPaise, 25000);
      final row = (await (await b.helper.database).query(
        EntryTable.tableName,
        where: 'id = ?',
        whereArgs: [e.id],
      )).single;
      expect(row[EntryTable.colCreatedBy], 'a');
      expect(row['sync_status'], 'synced');
    },
  );

  test('offline edits on both phones: the later change wins on both', () async {
    final e = await a.spend(100);
    await a.engine.push(all: true);
    await b.engine.startFresh();

    // Both edit while offline; B edits later.
    await a.entries.update(e, e.data.copyWith(category: 'Food'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final bCopy = (await b.live())[e.id]!;
    await b.entries.update(bCopy, bCopy.data.copyWith(category: 'Travel'));

    // B syncs first, then A (A's older edit lands in the cloud last).
    await b.engine.sync();
    await a.engine.sync();
    await b.engine.sync();
    await a.engine.sync();

    expect((await a.live())[e.id]!.data.category, 'Travel');
    expect((await b.live())[e.id]!.data.category, 'Travel');
  });

  test('a delete reaches the other phone and can be restored', () async {
    final e = await a.spend(100);
    await a.engine.push(all: true);
    await b.engine.startFresh();

    await b.entries.delete(e.id);
    await b.engine.sync();
    await a.engine.sync();
    expect((await a.live()).containsKey(e.id), isFalse);

    await a.entries.restore(e.id);
    await a.engine.sync();
    await b.engine.sync();
    expect((await b.live()).containsKey(e.id), isTrue);
  });

  test('merge keeps both phones\' entries and both people\'s accounts apart', () async {
    final mine = await a.spend(100, name: 'Mine');
    await a.accounts.add(
      const Account(id: 'a-hdfc', name: 'HDFC', type: AccountType.bank),
    );
    await a.engine.push(all: true);

    // B paid by UPI: an old entry that only knew the default "Bank account".
    final theirs = await b.spend(200, name: 'Theirs');
    await b.accounts.add(
      const Account(id: 'b-hdfc', name: 'hdfc ', type: AccountType.bank),
    );
    await b.engine.merge(suffix: 'Bani');
    await a.engine.sync();

    for (final phone in [a, b]) {
      final live = await phone.live();
      expect(live.keys, containsAll([mine.id, theirs.id]));
      // B's entry now points at B's own, renamed bank account.
      expect(live[theirs.id]!.accountName, 'Bank account (Bani)');
      expect(live[mine.id]!.accountName, 'Bank account');
      final accounts = await phone.accounts.load();
      final names = [for (final acc in accounts) acc.name];
      expect(names, containsAll(['HDFC', 'hdfc (Bani)', 'Bank account (Bani)']));
      expect(names.where((n) => n == 'Bank account'), hasLength(1));
      final bani = accounts.firstWhere((x) => x.name == 'Bank account (Bani)');
      expect(bani.owner, 'b');
    }
  });

  test('nothing to do means nothing is uploaded twice', () async {
    await a.spend(100);
    // The new entry and the five starting accounts.
    expect(await a.engine.push(), 6);
    final report = await a.engine.sync();
    expect(report.pushed, 0);
  });

  test('share from today keeps older entries on this phone', () async {
    final old = await a.entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 100,
        date: DateTime(2026, 1, 1),
      ),
    );
    final recent = await a.entries.add(
      EntryDraft(
        type: EntryType.expense,
        amountPaise: 200,
        date: DateTime(2026, 12, 10),
      ),
    );
    final engine = SyncEngine(
      helper: a.helper,
      store: store,
      uid: 'a',
      readCursor: () => null,
      writeCursor: (_) async {},
      shareFrom: DateTime(2026, 12, 10),
    );
    await engine.push(all: true);
    final ids = {for (final r in store.all) r.id};
    expect(ids, contains(recent.id));
    expect(ids, isNot(contains(old.id)));
    // Later edits to the old entry stay private too.
    await a.entries.update(old, old.data.copyWith(category: 'Food'));
    await engine.push();
    expect({for (final r in store.all) r.id}, isNot(contains(old.id)));
  });
}
