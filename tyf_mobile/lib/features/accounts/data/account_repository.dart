import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../database/database_helper.dart';
import '../../../database/tables/account_table.dart';
import '../../transactions/data/entry_repository.dart';
import 'account.dart';

/// Where accounts are stored. SQLite in the app; in memory in tests.
abstract class AccountRepository {
  /// Active accounts in display order.
  Future<List<Account>> load();
  Future<void> add(Account account);
  Future<void> update(Account account);

  /// Soft-deletes it (kept for backups and a future sync).
  Future<void> remove(String id);
}

class SqliteAccountRepository implements AccountRepository {
  SqliteAccountRepository(this._helper);
  final DatabaseHelper _helper;
  static const _t = AccountTable.tableName;

  static String _now() => DateTime.now().toUtc().toIso8601String();

  static Account fromRow(Map<String, Object?> r) => Account(
    id: r[AccountTable.colId] as String,
    name: r[AccountTable.colName] as String,
    type: AccountType.fromDb(r[AccountTable.colType] as String),
    owner: r[AccountTable.colOwner] as String?,
    openingBalancePaise: r[AccountTable.colOpeningBalancePaise] as int,
    sortOrder: r[AccountTable.colSortOrder] as int,
  );

  static Map<String, Object?> _fields(Account a) => {
    AccountTable.colName: a.name,
    AccountTable.colType: a.type.dbName,
    AccountTable.colOwner: a.owner,
    AccountTable.colOpeningBalancePaise: a.openingBalancePaise,
    AccountTable.colSortOrder: a.sortOrder,
  };

  @override
  Future<List<Account>> load() async {
    final db = await _helper.database;
    final rows = await db.query(
      _t,
      where: '${AccountTable.colIsDeleted} = 0',
      orderBy: '${AccountTable.colSortOrder}, ${AccountTable.colCreatedAt}',
    );
    return rows.map(fromRow).toList();
  }

  @override
  Future<void> add(Account account) async {
    final db = await _helper.database;
    final now = _now();
    await db.insert(_t, {
      AccountTable.colId: account.id,
      ..._fields(account),
      AccountTable.colIsDeleted: 0,
      AccountTable.colSyncStatus: 'pending_create',
      AccountTable.colCreatedAt: now,
      AccountTable.colUpdatedAt: now,
    });
  }

  @override
  Future<void> update(Account account) async {
    final db = await _helper.database;
    await db.update(
      _t,
      {
        ..._fields(account),
        AccountTable.colSyncStatus: 'pending_update',
        AccountTable.colUpdatedAt: _now(),
      },
      where: '${AccountTable.colId} = ?',
      whereArgs: [account.id],
    );
  }

  @override
  Future<void> remove(String id) async {
    final db = await _helper.database;
    await db.update(
      _t,
      {
        AccountTable.colIsDeleted: 1,
        AccountTable.colSyncStatus: 'pending_delete',
        AccountTable.colUpdatedAt: _now(),
      },
      where: '${AccountTable.colId} = ?',
      whereArgs: [id],
    );
  }
}

/// Non-persistent store for widget tests. Starts with the defaults.
class InMemoryAccountRepository implements AccountRepository {
  InMemoryAccountRepository([List<Account>? initial])
    : _items = List.of(initial ?? Account.defaults);
  final List<Account> _items;

  @override
  Future<List<Account>> load() async =>
      List.of(_items)..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  Future<void> add(Account account) async => _items.add(account);

  @override
  Future<void> update(Account account) async {
    final i = _items.indexWhere((a) => a.id == account.id);
    if (i >= 0) _items[i] = account;
  }

  @override
  Future<void> remove(String id) async => _items.removeWhere((a) => a.id == id);
}

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => SqliteAccountRepository(DatabaseHelper.instance),
);

final accountsNotifierProvider =
    AsyncNotifierProvider<AccountsNotifier, List<Account>>(
      AccountsNotifier.new,
    );

/// The household's accounts, or the defaults while loading (or if loading
/// fails), so screens and balances always have a list to show.
///
/// A selection of the notifier rather than a provider of its own: a
/// derived provider that first loads while a screen is covered gets
/// refreshed mid-frame when that screen comes back, which Riverpod reports
/// as an error.
final accountsProvider = accountsNotifierProvider.select(
  (s) => s.value ?? Account.defaults,
);

class AccountsNotifier extends AsyncNotifier<List<Account>> {
  static const _uuid = Uuid();
  AccountRepository get _repo => ref.read(accountRepositoryProvider);

  @override
  Future<List<Account>> build() => ref.watch(accountRepositoryProvider).load();

  List<Account> get _now => state.value ?? Account.defaults;

  Future<void> _reload() async => state = AsyncData(await _repo.load());

  /// Name already used by another account (case-insensitive)?
  bool nameTaken(String name, {String? exceptId}) => _now.any(
    (a) =>
        a.id != exceptId && a.name.toLowerCase() == name.trim().toLowerCase(),
  );

  /// Adds a new account at the end of the list and returns it.
  Future<Account> add({
    required String name,
    required AccountType type,
    String? owner,
    int openingBalancePaise = 0,
  }) async {
    final account = Account(
      id: _uuid.v4(),
      name: name.trim(),
      type: type,
      owner: owner,
      openingBalancePaise: openingBalancePaise,
      sortOrder: _now.fold(0, (m, a) => a.sortOrder >= m ? a.sortOrder + 1 : m),
    );
    await _repo.add(account);
    await _reload();
    return account;
  }

  /// Saves changes. A rename also renames it on every entry that uses it.
  Future<void> save(Account account) async {
    final before = _now.where((a) => a.id == account.id).firstOrNull;
    await _repo.update(account);
    if (before != null && before.name != account.name) {
      await ref
          .read(entryRepositoryProvider)
          .renameAccount(before.name, account.name);
      ref.invalidate(entriesProvider);
    }
    await _reload();
  }

  /// Removes it from the list. Only offered for accounts no entry uses.
  Future<void> remove(String id) async {
    await _repo.remove(id);
    await _reload();
  }
}
