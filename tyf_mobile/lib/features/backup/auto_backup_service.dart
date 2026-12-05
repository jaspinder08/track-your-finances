import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../database/database_helper.dart';
import '../notifications/notifications.dart';
import 'backup_key_manager.dart';
import 'backup_preferences.dart';
import 'backup_repository.dart';
import 'backup_snapshot.dart';
import 'external_backup_storage.dart';

enum AutoBackupFrequency {
  daily('Daily', Duration(days: 1)),
  weekly('Weekly', Duration(days: 7)),
  monthly('Monthly', Duration(days: 30));

  const AutoBackupFrequency(this.label, this.interval);
  final String label;
  final Duration interval;
}

const autoBackupTaskName = 'tyf_auto_backup';
const autoBackupUniqueName = 'tyf_auto_backup_periodic';

const kAutoBackupEnabled = 'auto_backup_enabled';
const kAutoBackupFrequency = 'auto_backup_frequency';
const kAutoBackupRetention = 'auto_backup_retention';
const kLastAutoBackupAt = 'last_auto_backup_at';
const kLastAutoBackupSize = 'last_auto_backup_size';
const kLastAutoBackupHash = 'last_auto_backup_hash';
const kLastAutoBackupError = 'last_auto_backup_error';
const kBackupReminderEnabled = 'backup_reminder_enabled';
const kLastBackupReminderAt = 'last_backup_reminder_at';

const autoBackupRetentionOptions = [3, 5, 10];

/// Computes a deterministic SHA-256 hash over financial tables and portable
/// preferences (ignoring volatile snapshot IDs and timestamps) for deduplication.
String computeSnapshotContentHash(BackupSnapshot snapshot) {
  final canonical = {
    'tables': {
      for (final table in backupTables)
        table: [...snapshot.tables[table]!]
          ..sort(
            (a, b) => (a['id'] as String).compareTo(b['id'] as String),
          ),
    },
    'preferences': Map.fromEntries(
      snapshot.preferences.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key)),
    ),
  };
  return sha256.convert(utf8.encode(jsonEncode(canonical))).toString();
}

@pragma('vm:entry-point')
void backupWorkmanagerDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != autoBackupTaskName) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final service = AutoBackupService(
        BackupRepository(DatabaseHelper.instance, prefs),
        BackupKeyManager(FlutterSecureKeyStore()),
        prefs,
      );
      await service.runIfDue();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Manages unattended TYFBackup/2 encrypted local backups, deduplication,
/// retention pruning, Workmanager scheduling, and overdue external reminders.
class AutoBackupService {
  AutoBackupService(
    this.repository,
    this.keyManager,
    this.preferences, {
    ExternalBackupStorage? externalStorage,
    Future<Directory> Function()? autoDirOverride,
  }) : externalStorage = externalStorage ?? ExternalBackupStorage(preferences),
       _autoDirOverride = autoDirOverride;

  final BackupRepository repository;
  final BackupKeyManager keyManager;
  final SharedPreferences preferences;
  final ExternalBackupStorage externalStorage;
  final Future<Directory> Function()? _autoDirOverride;

  static bool _running = false;
  static bool _schedulerInitialized = false;

  bool get enabled => preferences.getBool(kAutoBackupEnabled) == true;

  AutoBackupFrequency get frequency {
    final name = preferences.getString(kAutoBackupFrequency);
    return AutoBackupFrequency.values
            .where((f) => f.name == name)
            .firstOrNull ??
        AutoBackupFrequency.weekly;
  }

  int get retention {
    final v = preferences.getInt(kAutoBackupRetention) ?? 5;
    return autoBackupRetentionOptions.contains(v) ? v : 5;
  }

  DateTime? get lastAutoBackupAt =>
      DateTime.tryParse(preferences.getString(kLastAutoBackupAt) ?? '');

  int? get lastAutoBackupSizeBytes => preferences.getInt(kLastAutoBackupSize);

  String? get lastError => preferences.getString(kLastAutoBackupError);

  bool get reminderEnabled =>
      preferences.getBool(kBackupReminderEnabled) == true;

  DateTime? get nextEligibleAt {
    if (!enabled) return null;
    final last = lastAutoBackupAt;
    if (last == null) return DateTime.now().toUtc();
    return last.add(frequency.interval);
  }

  Future<Directory> autoBackupDirectory() async {
    if (_autoDirOverride != null) {
      return (await _autoDirOverride()).create(recursive: true);
    }
    final support = await getApplicationSupportDirectory();
    return Directory(
      p.join(support.path, 'auto_backups'),
    ).create(recursive: true);
  }

  Future<List<File>> listBackups() async {
    final dir = await autoBackupDirectory();
    if (!await dir.exists()) return const [];
    final files = (await dir.list().toList())
        .whereType<File>()
        .where(
          (f) =>
              p.basename(f.path).startsWith('TYF-') &&
              f.path.endsWith('.tyfbackup'),
        )
        .toList()
      ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return files;
  }

  Future<void> setSchedule({
    required bool enabled,
    AutoBackupFrequency? frequency,
    int? retention,
  }) async {
    if (frequency != null) {
      await preferences.setString(kAutoBackupFrequency, frequency.name);
    }
    if (retention != null && autoBackupRetentionOptions.contains(retention)) {
      await preferences.setInt(kAutoBackupRetention, retention);
    }
    await preferences.setBool(kAutoBackupEnabled, enabled);
    await syncPlatformSchedule();
  }

  Future<void> syncPlatformSchedule() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      if (!_schedulerInitialized) {
        await Workmanager().initialize(backupWorkmanagerDispatcher);
        _schedulerInitialized = true;
      }
      if (!enabled) {
        await Workmanager().cancelByUniqueName(autoBackupUniqueName);
        return;
      }
      await Workmanager().registerPeriodicTask(
        autoBackupUniqueName,
        autoBackupTaskName,
        frequency: frequency.interval,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        constraints: Constraints(requiresBatteryNotLow: true),
      );
    } catch (_) {
      // Best-effort scheduling: app launch/resume fallback still runs.
    }
  }

  /// Runs an automatic backup if enabled, configured, and due. Returns true if
  /// a new backup file was written (false if skipped/not due/deduplicated).
  Future<bool> runIfDue({bool force = false}) async {
    if (!enabled && !force) return false;
    if (!await keyManager.isConfigured()) return false;
    if (!force) {
      final next = nextEligibleAt;
      if (next != null && DateTime.now().toUtc().isBefore(next)) {
        return false;
      }
    }
    if (_running) return false;
    _running = true;
    try {
      final db = await repository.database.database;
      final version = await repository.appVersion();
      final snapshot = await db.transaction(
        (txn) => repository.capture(txn, version),
      );
      final hash = computeSnapshotContentHash(snapshot);
      if (!force && preferences.getString(kLastAutoBackupHash) == hash) {
        await preferences.setString(
          kLastAutoBackupAt,
          DateTime.now().toUtc().toIso8601String(),
        );
        await preferences.remove(kLastAutoBackupError);
        return false;
      }

      final material = await keyManager.loadMaterial();
      final bytes = await repository.codec.encodeV2(
        snapshot,
        masterKey: material.masterKey,
        recoveryWrap: material.recoveryWrap,
      );
      // Verify immediately using the Device Master Key.
      final verified = await repository.codec.decode(
        bytes,
        '',
        masterKey: material.masterKey,
      );
      if (verified.id != snapshot.id) {
        throw StateError('Automatic backup failed verification.');
      }

      final name = repository.fileName(snapshot);
      final dir = await autoBackupDirectory();
      final partial = File(p.join(dir.path, '$name.partial'));
      try {
        await partial.writeAsBytes(bytes, flush: true);
        final target = File(p.join(dir.path, name));
        await partial.rename(target.path);
      } finally {
        if (await partial.exists()) await partial.delete();
      }

      await preferences.setString(
        kLastAutoBackupAt,
        DateTime.now().toUtc().toIso8601String(),
      );
      await preferences.setInt(kLastAutoBackupSize, bytes.length);
      await preferences.setString(kLastAutoBackupHash, hash);
      await preferences.remove(kLastAutoBackupError);
      await _prune(protectedName: name);

      final externalName = name.startsWith('TYF-')
          ? 'TYF-Auto-${name.substring(4)}'
          : 'TYF-Auto-$name';
      await externalStorage.saveManagedAutoBackup(
        name: externalName,
        bytes: bytes,
        retention: retention,
      );
      return true;
    } catch (error) {
      await preferences.setString(kLastAutoBackupError, error.toString());
      return false;
    } finally {
      _running = false;
    }
  }

  Future<void> _prune({String? protectedName}) async {
    final files = await listBackups();
    if (files.length <= retention) return;
    for (var i = retention; i < files.length; i++) {
      final f = files[i];
      if (protectedName != null && p.basename(f.path) == protectedName) {
        continue;
      }
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  Future<void> deleteBackup(File file) async {
    final dir = await autoBackupDirectory();
    if (p.dirname(file.path) != dir.path) {
      throw ArgumentError('Can only delete managed auto backups.');
    }
    if (await file.exists()) await file.delete();
  }

  /// Checks if the user's last off-device backup is overdue (>7 days) and shows
  /// a non-spammy local notification when reminders are enabled.
  Future<void> checkOverdueExternalBackupReminder() async {
    if (!reminderEnabled) return;
    final now = DateTime.now().toUtc();
    final lastReminder = DateTime.tryParse(
      preferences.getString(kLastBackupReminderAt) ?? '',
    );
    if (lastReminder != null &&
        now.difference(lastReminder) < const Duration(days: 7)) {
      return;
    }
    final lastSaved = DateTime.tryParse(
      preferences.getString(lastBackupKey) ?? '',
    );
    final overdue =
        lastSaved == null || now.difference(lastSaved) >= const Duration(days: 7);
    if (!overdue) return;
    try {
      await Notifications.instance.show(
        9201,
        'Backup reminder',
        lastSaved == null
            ? 'Save an encrypted TYF backup outside your device.'
            : 'Your last backup saved outside TYF was more than 7 days ago.',
      );
      await preferences.setString(kLastBackupReminderAt, now.toIso8601String());
    } catch (_) {}
  }
}
