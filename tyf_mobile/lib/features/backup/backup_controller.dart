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
import '../transactions/data/entry_repository.dart';
import 'backup_preferences.dart';
import 'backup_repository.dart';
import 'backup_snapshot.dart';
import 'restore_coordinator.dart';

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(
    DatabaseHelper.instance,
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

  DateTime? get lastSavedAt =>
      DateTime.tryParse(repository.preferences.getString(lastBackupKey) ?? '');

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
    String password, {
    required bool share,
    Rect? origin,
  }) async {
    final (name, bytes) = await repository.create(password);
    if (share) {
      await repository.files.share(name, bytes, origin);
      return false;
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

  Future<void> restore(BackupSnapshot snapshot, String password) async {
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
    await RestoreCoordinator(repository).restore(snapshot, password);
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
