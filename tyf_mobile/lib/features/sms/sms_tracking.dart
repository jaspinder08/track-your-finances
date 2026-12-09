import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/theme_controller.dart';
import '../transactions/data/transaction_options.dart';
import 'sms_parser.dart';
import 'sms_watch.dart';

/// Reading bank SMS is Android-only.
bool get smsSupported => !kIsWeb && Platform.isAndroid;

/// Pref: false when the user turned "Read bank SMS" off. Absent means
/// "follow the permission" (how the app behaved before this switch).
const kSmsTracking = 'sms_tracking';

Future<bool> smsTrackingWanted() async =>
    (await SharedPreferences.getInstance()).getBool(kSmsTracking) ?? true;

enum SmsAccess {
  /// Switched off by the user.
  off,

  /// On, and Android SMS permission is granted.
  allowed,

  /// On, but the permission was refused.
  notAllowed,

  /// Refused with "don't ask again": only the phone's settings can fix it.
  blocked,
}

final smsTrackingProvider = NotifierProvider<SmsTracking, SmsAccess>(
  SmsTracking.new,
);

class SmsTracking extends Notifier<SmsAccess> {
  @override
  SmsAccess build() {
    final wanted = ref.watch(sharedPreferencesProvider)?.getBool(kSmsTracking);
    if (wanted == false || !smsSupported) return SmsAccess.off;
    // Never chosen: on only if SMS access was already granted earlier.
    Future.microtask(() => _check(implicit: wanted == null));
    return wanted == null ? SmsAccess.off : SmsAccess.allowed;
  }

  Future<void> _check({bool implicit = false}) async {
    final s = await Permission.sms.status;
    if (implicit) {
      if (s.isGranted) state = SmsAccess.allowed;
      return;
    }
    state = s.isGranted
        ? SmsAccess.allowed
        : s.isPermanentlyDenied
        ? SmsAccess.blocked
        : SmsAccess.notAllowed;
  }

  /// Turns tracking on and asks Android for SMS access. With access
  /// blocked, opens the app's settings page instead.
  Future<SmsAccess> enable() async {
    await ref.read(sharedPreferencesProvider)?.setBool(kSmsTracking, true);
    if (state == SmsAccess.blocked) {
      await openAppSettings();
      await _check();
      return state;
    }
    final s = await Permission.sms.request();
    state = s.isGranted
        ? SmsAccess.allowed
        : s.isPermanentlyDenied
        ? SmsAccess.blocked
        : SmsAccess.notAllowed;
    if (s.isGranted) await startSmsWatch();
    return state;
  }

  Future<void> disable() async {
    await ref.read(sharedPreferencesProvider)?.setBool(kSmsTracking, false);
    state = SmsAccess.off;
  }
}

/// Bank payments (money out) found in this month's SMS that aren't
/// already added or dismissed. 0 without access.
Future<int> countSmsPaymentsThisMonth() async {
  if (!smsSupported || !await Permission.sms.isGranted) return 0;
  try {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month);
    final msgs = await SmsQuery().querySms(
      kinds: [SmsQueryKind.inbox],
      count: 600,
    );
    final done = await loadDone();
    final found = <SmsTxn>[];
    for (final m in msgs) {
      final date = m.date;
      if (date == null || date.isBefore(start) || m.body == null) continue;
      final t = parseBankSms(m.body!, date, sender: m.address);
      if (t == null || t.type != EntryType.expense) continue;
      if (done.contains(hashSmsKey(smsKey(t)))) continue;
      if (!found.any((f) => sameSmsTxn(f, t))) found.add(t);
    }
    return found.length;
  } catch (_) {
    return 0;
  }
}
