import 'package:shared_preferences/shared_preferences.dart';

import '../onboarding/data/setup_prefs.dart';
import '../sms/sms_watch.dart';

const restorePendingKey = 'backup_restore_pending';
const restoreReminderKey = 'backup_restore_reminder';
const lastBackupKey = 'last_verified_backup_at';
const lastCreatedBackupKey = 'last_verified_backup_created_at';
const lastSharedBackupKey = 'last_backup_shared_at';
const lastRestoredAtKey = 'last_restored_at';

final _checks = <String, bool Function(Object)>{
  'user_name': (v) => v is String && v.trim().isNotEmpty,
  SetupKeys.accounts: (v) => v is List && v.every((e) => e is String),
  SetupKeys.budgetTotal: (v) => v is int && v >= 0,
  SetupKeys.addHintSeen: (v) => v is bool,
  'month_start_day': (v) => v is int && v >= 1 && v <= 28,
  'notif_daily': (v) => v is bool,
  'notif_budget': (v) => v is bool,
  'notif_time': (v) => v is int && v >= 0 && v < 1440,
  'sms_tracking': (v) => v is bool,
  smsDoneHashesKey: (v) =>
      v is List &&
      v.length <= 800 &&
      v.every((e) => e is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(e)),
  'theme_accent': (v) => v is String,
  'theme_mode': (v) => v is String,
  'hide_balance': (v) => v is bool,
};

Map<String, Object?> captureBackupPreferences(SharedPreferences prefs) => {
  for (final key in _checks.keys)
    if (key != smsDoneHashesKey)
      if (prefs.get(key) case final Object value) key: value,
  smsDoneHashesKey: {
    ...?prefs.getStringList(smsDoneHashesKey),
    ...?prefs.getStringList('sms_done')?.map(hashSmsKey),
  }.take(800).toList(),
};

Map<String, Object?> validateBackupPreferences(Map<String, Object?> values) {
  return values.map((key, value) {
    if (value == null || _checks[key]?.call(value) != true) {
      throw const FormatException('Invalid portable preference.');
    }
    return MapEntry(key, value is List ? List<String>.from(value) : value);
  });
}

Future<void> applyBackupPreferences(
  SharedPreferences prefs,
  Map<String, Object?> values,
) async {
  for (final key in _checks.keys) {
    final ok = await switch (values[key]) {
      final bool value => prefs.setBool(key, value),
      final int value => prefs.setInt(key, value),
      final String value => prefs.setString(key, value),
      final List<String> value => prefs.setStringList(key, value),
      _ => prefs.remove(key),
    };
    if (!ok) throw StateError('Could not save restored preferences.');
  }
  for (final key in ['sms_done', 'sms_seen', 'notif_budget_sent']) {
    if (!await prefs.remove(key)) {
      throw StateError('Could not reset device tracking state.');
    }
  }
}
