import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/theme_controller.dart';
import '../../database/database_helper.dart';
import '../account/data/google_account_service.dart';
import '../budgets/data/budget_repository.dart';
import '../categories/data/category_repository.dart';
import '../onboarding/data/setup_prefs.dart';
import '../transactions/data/entry_repository.dart';
import 'firestore_remote_store.dart';
import 'sync_engine.dart';

const kSyncEnabled = 'cloud_sync_enabled';
const kSyncWifiOnly = 'cloud_sync_wifi_only';
const kSyncPaused = 'cloud_sync_paused';
const kSyncPausedAfterRestore = 'cloud_sync_paused_after_restore';
const kLastSyncAt = 'cloud_sync_last_at';
const kLastSyncError = 'cloud_sync_last_error';

enum SyncStatus {
  notConnected('Not connected'),
  disabled('Disabled'),
  waitingForFirstSync('Waiting for first synchronization'),
  synchronizing('Synchronizing'),
  upToDate('Up to date'),
  pendingChanges('Pending changes'),
  offline('Offline'),
  paused('Paused'),
  authRequired('Authentication required'),
  conflictDetected('Conflict detected'),
  failed('Synchronization failed');

  const SyncStatus(this.label);
  final String label;
}

enum FirstSyncResolution { merge, keepLocalReplaceCloud, restoreCloudToLocal }

@immutable
class SyncDatasetComparison {
  const SyncDatasetComparison({
    required this.localEntries,
    required this.remoteEntries,
    required this.localBudgets,
    required this.remoteBudgets,
    required this.localCategories,
    required this.remoteCategories,
  });

  final int localEntries;
  final int remoteEntries;
  final int localBudgets;
  final int remoteBudgets;
  final int localCategories;
  final int remoteCategories;

  bool get localEmpty =>
      localEntries == 0 && localBudgets == 0 && localCategories == 0;
  bool get remoteEmpty =>
      remoteEntries == 0 && remoteBudgets == 0 && remoteCategories == 0;
}

@immutable
class SyncControllerState {
  const SyncControllerState({
    this.status = SyncStatus.notConnected,
    this.enabled = false,
    this.paused = false,
    this.pausedAfterRestore = false,
    this.wifiOnly = true,
    this.pendingCount = 0,
    this.lastSyncAt,
    this.lastError,
  });

  final SyncStatus status;
  final bool enabled;
  final bool paused;
  final bool pausedAfterRestore;
  final bool wifiOnly;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final String? lastError;

  SyncControllerState copyWith({
    SyncStatus? status,
    bool? enabled,
    bool? paused,
    bool? pausedAfterRestore,
    bool? wifiOnly,
    int? pendingCount,
    DateTime? lastSyncAt,
    String? lastError,
    bool clearError = false,
  }) => SyncControllerState(
    status: status ?? this.status,
    enabled: enabled ?? this.enabled,
    paused: paused ?? this.paused,
    pausedAfterRestore: pausedAfterRestore ?? this.pausedAfterRestore,
    wifiOnly: wifiOnly ?? this.wifiOnly,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    lastError: clearError ? null : (lastError ?? this.lastError),
  );
}

class SharedPrefsSyncPrefs implements SyncPrefs {
  const SharedPrefsSyncPrefs(this._prefs);
  final SharedPreferences _prefs;

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  int? getInt(String key) => _prefs.getInt(key);

  @override
  Future<void> setInt(String key, int value) => _prefs.setInt(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

abstract class FinancialPrefsSync {
  Future<void> sync(String uid, SharedPreferences prefs);
  Future<void> deleteRemoteCollections(String uid);
}

class FirestoreFinancialPrefsSync implements FinancialPrefsSync {
  @override
  Future<void> sync(String uid, SharedPreferences prefs) async {
    final doc = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('meta')
        .doc('preferences');
    final snap = await doc.get(const GetOptions(source: Source.server));
    final localUpdated = prefs.getString('financial_prefs_updated_at') ?? '';
    final remoteData = snap.data();
    final remoteUpdated = (remoteData?['updated_at'] as String?) ?? '';

    if (remoteData != null && remoteUpdated.compareTo(localUpdated) > 0) {
      final accs = remoteData['setup_accounts'];
      if (accs is List) {
        await prefs.setStringList(
          SetupKeys.accounts,
          accs.whereType<String>().toList(),
        );
      }
      final budget = remoteData['setup_budget_total'];
      if (budget is int) await prefs.setInt(SetupKeys.budgetTotal, budget);
      final monthStart = remoteData['month_start_day'];
      if (monthStart is int) await prefs.setInt('month_start_day', monthStart);
      await prefs.setString('financial_prefs_updated_at', remoteUpdated);
    } else {
      final now = DateTime.now().toUtc().toIso8601String();
      await doc.set({
        'setup_accounts': prefs.getStringList(SetupKeys.accounts) ?? const [],
        'setup_budget_total': prefs.getInt(SetupKeys.budgetTotal),
        'month_start_day': prefs.getInt('month_start_day'),
        'updated_at': localUpdated.isEmpty ? now : localUpdated,
      });
    }
  }

  @override
  Future<void> deleteRemoteCollections(String uid) async {
    final db = FirebaseFirestore.instance;
    for (final col in const ['entries', 'budgets', 'categories']) {
      final snap = await db.collection('users').doc(uid).collection(col).get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    }
  }
}

final financialPrefsSyncProvider = Provider<FinancialPrefsSync>(
  (ref) => FirestoreFinancialPrefsSync(),
);

final remoteStoreProvider = Provider<RemoteStore>((ref) => FirestoreRemoteStore());

final syncControllerProvider =
    NotifierProvider<SyncController, SyncControllerState>(SyncController.new);

class SyncController extends Notifier<SyncControllerState> {
  static bool _syncing = false;

  @override
  SyncControllerState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final google = ref.watch(googleAccountProvider);
    final enabled = prefs?.getBool(kSyncEnabled) == true;
    final paused = prefs?.getBool(kSyncPaused) == true;
    final pausedAfterRestore =
        prefs?.getBool(kSyncPausedAfterRestore) == true;
    final wifiOnly = prefs?.getBool(kSyncWifiOnly) ?? true;
    final lastSyncAt = DateTime.tryParse(prefs?.getString(kLastSyncAt) ?? '');
    final lastError = prefs?.getString(kLastSyncError);

    final initialStatus = !google.isConnected
        ? SyncStatus.notConnected
        : !enabled
        ? SyncStatus.disabled
        : (paused || pausedAfterRestore)
        ? SyncStatus.paused
        : lastSyncAt == null
        ? SyncStatus.waitingForFirstSync
        : SyncStatus.upToDate;

    Future.microtask(refreshPendingCount);
    return SyncControllerState(
      status: initialStatus,
      enabled: enabled,
      paused: paused,
      pausedAfterRestore: pausedAfterRestore,
      wifiOnly: wifiOnly,
      lastSyncAt: lastSyncAt,
      lastError: lastError,
    );
  }

  SharedPreferences? get _prefs => ref.read(sharedPreferencesProvider);

  Future<void> refreshPendingCount() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      final remote = ref.read(remoteStoreProvider);
      final engine = SyncEngine(
        DatabaseHelper.instance,
        remote,
        SharedPrefsSyncPrefs(prefs),
      );
      final count = await engine.pendingCount();
      final nextStatus = state.status == SyncStatus.synchronizing
          ? state.status
          : !ref.read(googleAccountProvider).isConnected
          ? SyncStatus.notConnected
          : !state.enabled
          ? SyncStatus.disabled
          : (state.paused || state.pausedAfterRestore)
          ? SyncStatus.paused
          : count > 0
          ? SyncStatus.pendingChanges
          : state.lastSyncAt == null
          ? SyncStatus.waitingForFirstSync
          : SyncStatus.upToDate;
      state = state.copyWith(pendingCount: count, status: nextStatus);
    } catch (_) {}
  }

  Future<void> setWifiOnly(bool value) async {
    await _prefs?.setBool(kSyncWifiOnly, value);
    state = state.copyWith(wifiOnly: value);
  }

  Future<void> pause() async {
    await _prefs?.setBool(kSyncPaused, true);
    state = state.copyWith(paused: true, status: SyncStatus.paused);
  }

  Future<void> resume() async {
    await _prefs?.setBool(kSyncPaused, false);
    state = state.copyWith(paused: false);
    await syncNow();
  }

  Future<void> pauseForRestore() async {
    if (!state.enabled) return;
    await _prefs?.setBool(kSyncPausedAfterRestore, true);
    await _prefs?.setBool(kSyncPaused, true);
    state = state.copyWith(
      paused: true,
      pausedAfterRestore: true,
      status: SyncStatus.paused,
    );
  }

  /// Inspects local SQLite counts vs. Firestore counts for the authenticated
  /// [uid] before enabling first-time sync (never auto-uploads blindly).
  Future<SyncDatasetComparison> inspectDatasets() async {
    final uid = await ref
        .read(googleAccountProvider.notifier)
        .ensureFirebaseUid();
    if (uid == null) throw StateError('Authentication required.');
    final db = await DatabaseHelper.instance.database;
    Future<int> localLive(String table) async {
      final rows = await db.query(table, where: 'is_deleted = 0');
      return rows.length;
    }

    final remote = FirestoreRemoteStore();
    final remoteEntries = await remote.pull('entries', null);
    final remoteBudgets = await remote.pull('budgets', null);
    final remoteCategories = await remote.pull('categories', null);

    return SyncDatasetComparison(
      localEntries: await localLive('entries'),
      remoteEntries: remoteEntries
          .where((r) => r.data['is_deleted'] == 0)
          .length,
      localBudgets: await localLive('category_budgets'),
      remoteBudgets: remoteBudgets
          .where((r) => r.data['is_deleted'] == 0)
          .length,
      localCategories: await localLive('user_categories'),
      remoteCategories: remoteCategories
          .where((r) => r.data['is_deleted'] == 0)
          .length,
    );
  }

  /// Applies the user's explicit first-time or post-restore reconciliation
  /// choice and then enables & runs synchronization.
  Future<void> applyReconciliationAndEnable(
    FirstSyncResolution resolution,
  ) async {
    final prefs = _prefs!;
    final uid = await ref
        .read(googleAccountProvider.notifier)
        .ensureFirebaseUid();
    if (uid == null) throw StateError('Authentication required.');
    final db = await DatabaseHelper.instance.database;

    if (resolution == FirstSyncResolution.keepLocalReplaceCloud) {
      await ref.read(financialPrefsSyncProvider).deleteRemoteCollections(uid);
      for (final s in syncSpecs) {
        await prefs.remove('sync_cursor_${uid}_${s.collection}');
        await db.update(s.table, {'sync_status': 'pending_update'});
      }
      await prefs.setString('sync_uid', uid);
    } else if (resolution == FirstSyncResolution.restoreCloudToLocal) {
      await db.transaction((txn) async {
        for (final s in syncSpecs) {
          await txn.delete(s.table);
        }
      });
      for (final s in syncSpecs) {
        await prefs.remove('sync_cursor_${uid}_${s.collection}');
      }
      await prefs.setString('sync_uid', uid);
    } else {
      // Merge: SyncEngine will pull remote rows and push local rows using
      // updated_at + naturalKey resolution.
      await prefs.remove('sync_uid');
    }

    await prefs.setBool(kSyncEnabled, true);
    await prefs.setBool(kSyncPaused, false);
    await prefs.setBool(kSyncPausedAfterRestore, false);
    state = state.copyWith(
      enabled: true,
      paused: false,
      pausedAfterRestore: false,
    );
    await syncNow();
  }

  Future<void> disable() async {
    await _prefs?.setBool(kSyncEnabled, false);
    state = state.copyWith(enabled: false, status: SyncStatus.disabled);
  }

  Future<void> syncNow() async {
    final prefs = _prefs;
    if (prefs == null || _syncing) return;
    if (!ref.read(googleAccountProvider).isConnected) {
      state = state.copyWith(status: SyncStatus.notConnected);
      return;
    }
    if (!state.enabled) {
      state = state.copyWith(status: SyncStatus.disabled);
      return;
    }
    if (state.paused || state.pausedAfterRestore) {
      state = state.copyWith(status: SyncStatus.paused);
      return;
    }

    _syncing = true;
    state = state.copyWith(status: SyncStatus.synchronizing, clearError: true);
    try {
      final uid = await ref
          .read(googleAccountProvider.notifier)
          .ensureFirebaseUid();
      if (uid == null) {
        state = state.copyWith(status: SyncStatus.authRequired);
        return;
      }
      final engine = SyncEngine(
        DatabaseHelper.instance,
        ref.read(remoteStoreProvider),
        SharedPrefsSyncPrefs(prefs),
      );
      final result = await engine.sync();
      await ref.read(financialPrefsSyncProvider).sync(uid, prefs);
      final now = DateTime.now().toUtc();
      await prefs.setString(kLastSyncAt, now.toIso8601String());
      await prefs.remove(kLastSyncError);
      if (result.changed > 0) {
        ref.invalidate(entriesProvider);
        ref.invalidate(budgetsProvider);
        ref.invalidate(categoriesProvider);
      }
      final pending = await engine.pendingCount();
      state = state.copyWith(
        status: pending > 0 ? SyncStatus.pendingChanges : SyncStatus.upToDate,
        pendingCount: pending,
        lastSyncAt: now,
      );
    } on SocketException {
      state = state.copyWith(status: SyncStatus.offline);
    } on TimeoutException {
      state = state.copyWith(status: SyncStatus.offline);
    } on FirebaseException catch (e) {
      final msg = e.message ?? e.code;
      await prefs.setString(kLastSyncError, msg);
      state = state.copyWith(status: SyncStatus.failed, lastError: msg);
    } catch (e) {
      final msg = e.toString();
      await prefs.setString(kLastSyncError, msg);
      state = state.copyWith(status: SyncStatus.failed, lastError: msg);
    } finally {
      _syncing = false;
    }
  }

  /// Synchronizes portable financial preferences (`setup_accounts`,
  /// `setup_budget_total`, `month_start_day`) separately from device-local prefs.
  Future<void> _syncFinancialPreferences(String uid) async {
    final prefs = _prefs!;
    final doc = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('meta')
        .doc('preferences');
    final snap = await doc.get(const GetOptions(source: Source.server));
    final localUpdated = prefs.getString('financial_prefs_updated_at') ?? '';
    final remoteData = snap.data();
    final remoteUpdated = (remoteData?['updated_at'] as String?) ?? '';

    if (remoteData != null && remoteUpdated.compareTo(localUpdated) > 0) {
      final accs = remoteData['setup_accounts'];
      if (accs is List) {
        await prefs.setStringList(
          SetupKeys.accounts,
          accs.whereType<String>().toList(),
        );
      }
      final budget = remoteData['setup_budget_total'];
      if (budget is int) await prefs.setInt(SetupKeys.budgetTotal, budget);
      final monthStart = remoteData['month_start_day'];
      if (monthStart is int) await prefs.setInt('month_start_day', monthStart);
      await prefs.setString('financial_prefs_updated_at', remoteUpdated);
    } else {
      final ts = DateTime.now().toUtc().toIso8601String();
      await doc.set({
        'setup_accounts': prefs.getStringList(SetupKeys.accounts) ?? const [],
        'setup_budget_total': prefs.getInt(SetupKeys.budgetTotal) ?? 0,
        'month_start_day': prefs.getInt('month_start_day') ?? 1,
        'updated_at': ts,
      });
      await prefs.setString('financial_prefs_updated_at', ts);
    }
  }

  /// Explicitly deletes cloud financial data for the signed-in account and
  /// disables sync so pending local rows do not re-upload immediately.
  Future<void> deleteCloudData() async {
    final uid = await ref
        .read(googleAccountProvider.notifier)
        .ensureFirebaseUid();
    if (uid == null) throw StateError('Authentication required.');
    await _deleteRemoteCollections(uid);
    final prefs = _prefs!;
    await prefs.setBool(kSyncEnabled, false);
    await prefs.remove('sync_uid');
    await prefs.remove(kLastSyncAt);
    for (final s in syncSpecs) {
      await prefs.remove('sync_cursor_${uid}_${s.collection}');
    }
    state = state.copyWith(
      enabled: false,
      status: SyncStatus.disabled,
      lastSyncAt: null,
    );
  }

  Future<void> _deleteRemoteCollections(String uid) async {
    final fs = FirebaseFirestore.instance;
    for (final col in ['entries', 'budgets', 'categories', 'meta']) {
      final snap = await fs
          .collection('users')
          .doc(uid)
          .collection(col)
          .get(const GetOptions(source: Source.server));
      for (var i = 0; i < snap.docs.length; i += 400) {
        final batch = fs.batch();
        for (final doc in snap.docs.skip(i).take(400)) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
  }

  @override
  Future<void> deleteRemoteCollections(String uid) async {
    final db = FirebaseFirestore.instance;
    for (final col in const ['entries', 'budgets', 'categories']) {
      final snap = await db.collection('users').doc(uid).collection(col).get();
      for (final d in snap.docs) {
        await d.reference.delete();
      }
    }
  }
}
