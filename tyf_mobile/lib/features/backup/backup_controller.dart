import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/shell/top_bar.dart';
import '../../app/theme/theme_controller.dart';
import '../../database/database_helper.dart';
import '../account/data/account.dart';
import '../budgets/data/budget_repository.dart';
import '../categories/data/category_repository.dart';
import '../notifications/notifications.dart';
import '../onboarding/data/setup_prefs.dart';
import '../onboarding/home_hints.dart';
import '../sms/sms_tracking.dart';
import '../sms/sms_watch.dart';
import '../sync/sync_controller.dart';
import '../transactions/data/entry_repository.dart';
import 'auto_backup_service.dart';
import 'backup_discovery_service.dart';
import 'backup_key_manager.dart';
import 'backup_preferences.dart';
import 'backup_repository.dart';
import 'backup_snapshot.dart';
import 'drive_backup_service.dart';
import 'external_backup_storage.dart';
import 'restore_coordinator.dart';

final backupKeyManagerProvider = Provider<BackupKeyManager>(
  (ref) => BackupKeyManager(FlutterSecureKeyStore()),
);

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(
    DatabaseHelper.instance,
    ref.watch(sharedPreferencesProvider)!,
  );
});

final externalBackupStorageProvider = Provider<ExternalBackupStorage>((ref) {
  return ExternalBackupStorage(ref.watch(sharedPreferencesProvider)!);
});

final autoBackupServiceProvider = Provider<AutoBackupService>((ref) {
  return AutoBackupService(
    ref.watch(backupRepositoryProvider),
    ref.watch(backupKeyManagerProvider),
    ref.watch(sharedPreferencesProvider)!,
    externalStorage: ref.watch(externalBackupStorageProvider),
  );
});

final backupDiscoveryServiceProvider = Provider<BackupDiscoveryService>((ref) {
  return BackupDiscoveryService(
    preferences: ref.watch(sharedPreferencesProvider)!,
    autoBackup: ref.watch(autoBackupServiceProvider),
    externalStorage: ref.watch(externalBackupStorageProvider),
  );
});

final driveBackupServiceProvider = Provider<DriveBackupService>((ref) {
  return DriveBackupService(
    ref.watch(backupRepositoryProvider),
    ref.watch(backupKeyManagerProvider),
    ref.watch(sharedPreferencesProvider)!,
  );
});

final backupControllerProvider = NotifierProvider<BackupController, bool>(
  BackupController.new,
);

class BackupController extends Notifier<bool> {
  @override
  bool build() => false;

  BackupRepository get repository => ref.read(backupRepositoryProvider);

  DateTime? get lastCreatedAt => DateTime.tryParse(
    repository.preferences.getString(lastCreatedBackupKey) ?? '',
  );

  DateTime? get lastSavedAt =>
      DateTime.tryParse(repository.preferences.getString(lastBackupKey) ?? '');

  DateTime? get lastSharedAt => DateTime.tryParse(
    repository.preferences.getString(lastSharedBackupKey) ?? '',
  );

  DateTime? get lastRestoredAt => DateTime.tryParse(
    repository.preferences.getString(lastRestoredAtKey) ?? '',
  );

  bool get recoveryPending =>
      repository.preferences.getBool(restorePendingKey) == true;

  Future<void> run(Future<void> Function() operation) async {
    if (state) return;
    state = true;
    try {
      await operation();
    } finally {
      state = false;
    }
  }

  Future<bool> export(
    String? password, {
    required bool share,
    Rect? origin,
  }) async {
    final (name, bytes) = (password != null && password.isNotEmpty)
        ? await repository.create(password)
        : await repository.createUnencrypted();
    await repository.preferences.setString(
      lastCreatedBackupKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    if (share) {
      final shared = await repository.files.share(name, bytes, origin);
      if (shared) {
        await repository.preferences.setString(
          lastSharedBackupKey,
          DateTime.now().toUtc().toIso8601String(),
        );
      }
      return shared;
    }
    if (!await repository.files.save(name, bytes)) return false;
    final saved = await repository.preferences.setString(
      lastBackupKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    if (!saved) {
      throw StateError(
        'The file was verified, but its timestamp could not be saved.',
      );
    }
    return true;
  }

  Future<void> restore(BackupSnapshot snapshot, [String? password]) async {
    // These providers can write generated occurrences, budgets or defaults
    // while loading. Let any existing loads finish before replacing rows.
    try {
      await Future.wait([
        if (ref.exists(entriesProvider)) ref.read(entriesProvider.future),
        if (ref.exists(budgetsProvider)) ref.read(budgetsProvider.future),
        if (ref.exists(categoriesProvider)) ref.read(categoriesProvider.future),
      ]);
    } catch (_) {
      // A read failure in the old ledger must not disable a valid restore.
    }
    // Pause cloud sync before restoring so old records never auto-upload or
    // get immediately overwritten by incoming remote changes.
    if (repository.preferences.getBool(kSyncEnabled) == true) {
      await ref.read(syncControllerProvider.notifier).pauseForRestore();
    }
    await RestoreCoordinator(repository).restore(snapshot, password);
    await repository.preferences.setString(
      lastRestoredAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );
    await _refresh();
  }

  Future<void> recover() async {
    await RestoreCoordinator.recoverPending(
      repository.database,
      repository.preferences,
    );
    await _refresh();
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    ref.invalidate(budgetsProvider);
    ref.invalidate(entriesProvider);
    ref.invalidate(localProfileNameProvider);
    ref.invalidate(monthStartDayProvider);
    ref.invalidate(themeControllerProvider);
    ref.invalidate(hideBalanceProvider);
    ref.invalidate(addHintProvider);
    ref.invalidate(smsTrackingProvider);
    ref.invalidate(notificationPrefsProvider);
    ref.invalidate(syncControllerProvider);
    await reconcileRestoredNotifications(repository.preferences);
    if (smsSupported) {
      try {
        await startSmsWatch();
      } catch (_) {
        debugPrint('Could not restart SMS tracking after restore.');
      }
    }
  }
}

/// Applies the restored reminder choice using existing device permissions.
Future<void> reconcileRestoredNotifications(SharedPreferences prefs) async {
  if (prefs.getBool(restoreReminderKey) != true) return;
  try {
    if (prefs.getBool('notif_daily') == true) {
      final minutes = prefs.getInt('notif_time') ?? 21 * 60;
      await Notifications.instance.scheduleDailyReminder(
        TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      );
    } else {
      await Notifications.instance.cancelDailyReminder();
    }
    await prefs.remove(restoreReminderKey);
  } catch (_) {
    debugPrint('Could not update the device reminder after restore.');
  }
}
