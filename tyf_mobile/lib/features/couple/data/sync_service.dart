import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';
import '../../../core/utils/errors.dart';
import '../../../database/database_helper.dart';
import '../../accounts/data/account_balances.dart';
import '../../accounts/data/account_repository.dart';
import '../../budgets/data/budget_repository.dart';
import '../../categories/data/category_repository.dart';
import '../../transactions/data/entry_repository.dart';
import 'couple_controller.dart';
import 'firestore_record_store.dart';
import 'sync_engine.dart';

const _cursorPrefix = 'sync_cursor_';
const kLastSyncedAt = 'sync_last_at';

/// The shared records for the current workspace (null in Personal Mode).
final recordStoreProvider = Provider<RecordStore?>((ref) {
  final s = ref.watch(coupleProvider);
  // Firebase may have failed to start (rare); then sync just waits.
  if (!s.isCouple || Firebase.apps.isEmpty) return null;
  return FirestoreRecordStore(s.workspaceId!);
});

final syncEngineProvider = Provider<SyncEngine?>((ref) {
  final s = ref.watch(coupleProvider);
  final store = ref.watch(recordStoreProvider);
  if (!s.isCouple || store == null) return null;
  final prefs = ref.watch(sharedPreferencesProvider);
  final key = '$_cursorPrefix${s.workspaceId}';
  return SyncEngine(
    helper: DatabaseHelper.instance,
    store: store,
    uid: s.uid!,
    shareFrom: balancesFrom(prefs),
    readCursor: () => prefs?.getInt(key),
    writeCursor: (c) async {
      if (c == null) {
        await prefs?.remove(key);
      } else {
        await prefs?.setInt(key, c);
      }
    },
  );
});

@immutable
class SyncStatus {
  const SyncStatus({this.syncing = false, this.lastSyncedAt, this.error});
  final bool syncing;
  final DateTime? lastSyncedAt;
  final String? error;
}

final syncProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);

/// Runs syncs one at a time. Asked to sync while one is running, it runs
/// once more afterwards, so no change is left behind.
class SyncController extends Notifier<SyncStatus> {
  Future<void>? _running;
  bool _again = false;
  Timer? _debounce;
  StreamSubscription<void>? _remote;

  @override
  SyncStatus build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final engine = ref.watch(syncEngineProvider);
    final store = ref.watch(recordStoreProvider);
    ref.onDispose(() {
      _debounce?.cancel();
      _remote?.cancel();
    });
    if (engine != null && store is FirestoreRecordStore) {
      // The partner's changes arrive within seconds while the app is open.
      _remote = store.changes().listen((_) => requestSync());
      // Local changes go up shortly after they're made.
      for (final p in [
        entriesProvider,
        budgetsProvider,
        categoriesProvider,
        accountsNotifierProvider,
      ]) {
        ref.listen(p, (_, _) => requestSync());
      }
    }
    final last = prefs?.getString(kLastSyncedAt);
    return SyncStatus(lastSyncedAt: last == null ? null : DateTime.parse(last));
  }

  /// Syncs in a couple of seconds, gathering quick edits into one upload.
  void requestSync() {
    if (ref.read(syncEngineProvider) == null) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), syncNow);
  }

  Future<void> syncNow() async {
    final engine = ref.read(syncEngineProvider);
    if (engine == null) return;
    if (_running != null) {
      _again = true;
      return _running;
    }
    _running = _run(engine);
    try {
      await _running;
    } finally {
      _running = null;
    }
    if (_again) {
      _again = false;
      await syncNow();
    }
  }

  Future<void> _run(SyncEngine engine) async {
    state = SyncStatus(syncing: true, lastSyncedAt: state.lastSyncedAt);
    try {
      final report = await engine.sync();
      if (report.changedLocal) refreshLocal();
      final now = DateTime.now();
      await ref
          .read(sharedPreferencesProvider)
          ?.setString(kLastSyncedAt, now.toIso8601String());
      state = SyncStatus(lastSyncedAt: now);
    } catch (e) {
      // Offline or the cloud refused: keep everything local and try again
      // on the next change or when the app comes back.
      state = SyncStatus(
        lastSyncedAt: state.lastSyncedAt,
        error: friendlyError(e),
      );
    }
  }

  /// Re-reads the shared tables after the cloud changed them.
  void refreshLocal() {
    ref.invalidate(entriesProvider);
    ref.invalidate(accountsNotifierProvider);
    ref.invalidate(budgetsProvider);
    ref.invalidate(categoriesProvider);
  }
}
