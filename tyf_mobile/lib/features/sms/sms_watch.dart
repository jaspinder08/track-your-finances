import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:another_telephony/telephony.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/money.dart';
import '../notifications/notifications.dart';
import '../transactions/data/transaction_options.dart';
import 'sms_parser.dart';

final _smsChanges = StreamController<void>.broadcast();
Stream<void> get smsChanges => _smsChanges.stream;

/// Identifies a detected transaction across scans and notifications.
String smsKey(SmsTxn t) =>
    '${t.type.name}|${t.amountPaise}|${t.date.millisecondsSinceEpoch}';

/// Keys of transactions the user has already seen on the Scan SMS screen
/// (so others can be labelled "New").
const _kSeen = 'sms_seen';

/// Keys already added to TYF or dismissed, so they're never offered again.
const _kDone = 'sms_done';

Future<Set<String>> loadSeen() async => {
  ...?(await SharedPreferences.getInstance()).getStringList(_kSeen),
};

Future<void> markSeen(Iterable<String> keys) async {
  final p = await SharedPreferences.getInstance();
  final fresh = keys.toSet();
  // Oldest first, newest last, in a stable order; keep only the newest 800.
  final all = [
    ...?p.getStringList(_kSeen)?.where((k) => !fresh.contains(k)),
    ...fresh,
  ];
  final keep = all.length > 800 ? all.sublist(all.length - 800) : all;
  await p.setStringList(_kSeen, keep);
}

const smsDoneHashesKey = 'sms_done_hashes';

String hashSmsKey(String key) => sha256.convert(utf8.encode(key)).toString();

Future<Set<String>> loadDone() async {
  final prefs = await SharedPreferences.getInstance();
  return {
    ...?prefs.getStringList(smsDoneHashesKey),
    ...?prefs.getStringList(_kDone)?.map(hashSmsKey),
  };
}

Future<void> markDone(Iterable<String> keys) async {
  final prefs = await SharedPreferences.getInstance();
  final updated = {...keys.map(hashSmsKey), ...await loadDone()}.take(800);
  if (await prefs.setStringList(smsDoneHashesKey, updated.toList())) {
    await prefs.remove(_kDone);
    _smsChanges.add(null);
  }
}

/// Notification id for SMS alerts (one per transaction).
int _notifId(SmsTxn t) => smsKey(t).hashCode & 0x3fffffff | 0x40000000;

/// Payload on SMS notifications; tapping one opens Scan SMS.
const smsNotificationPayload = 'sms';

/// Recently notified transactions ("type|paise|ms|tail"), so a bank SMS and a
/// UPI-app SMS for the same payment give one notification.
const _kRecentNotified = 'sms_recent_notified';

Future<bool> _alreadyNotified(SmsTxn t) async {
  final prefs = await SharedPreferences.getInstance();
  final cutoff = DateTime.now().subtract(const Duration(days: 1));
  final recent = <String>[];
  var duplicate = false;
  for (final raw in prefs.getStringList(_kRecentNotified) ?? const <String>[]) {
    final parts = raw.split('|');
    if (parts.length != 4) continue;
    final ms = int.tryParse(parts[2]);
    if (ms == null) continue;
    final when = DateTime.fromMillisecondsSinceEpoch(ms);
    if (when.isBefore(cutoff)) continue;
    recent.add(raw);
    final other = SmsTxn(
      type: EntryType.values.firstWhere(
        (e) => e.name == parts[0],
        orElse: () => t.type,
      ),
      amountPaise: int.tryParse(parts[1]) ?? -1,
      date: when,
      paymentMethod: '',
      body: '',
      accountTail: parts[3].isEmpty ? null : parts[3],
    );
    if (sameSmsTxn(other, t)) duplicate = true;
  }
  if (!duplicate) {
    recent.add(
      '${t.type.name}|${t.amountPaise}|${t.date.millisecondsSinceEpoch}|'
      '${t.accountTail ?? ''}',
    );
  }
  await prefs.setStringList(_kRecentNotified, recent);
  return duplicate;
}

/// Handles one incoming message: if it's a bank debit/credit, notify.
Future<void> handleIncomingSms(
  String? body,
  int? dateMs, {
  String? sender,
}) async {
  if (body == null) return;
  // Switched off in setup or Settings.
  if ((await SharedPreferences.getInstance()).getBool('sms_tracking') ==
      false) {
    return;
  }
  final date = dateMs == null
      ? DateTime.now()
      : DateTime.fromMillisecondsSinceEpoch(dateMs);
  // Messages without a known sender (shouldn't happen for real SMS) are
  // treated as not from a bank.
  final t = parseBankSms(body, date, sender: sender ?? '');
  if (t == null) return;
  _smsChanges.add(null);
  if ((await loadDone()).contains(hashSmsKey(smsKey(t)))) return;
  if (await _alreadyNotified(t)) return;
  final isIncome = t.type == EntryType.income;
  final amount = '${isIncome ? '+' : '−'}${Money.format(t.amountPaise)}';
  final who = t.party == null
      ? ''
      : isIncome
      ? ' from ${t.party}'
      : ' to ${t.party}';
  await Notifications.instance.show(
    _notifId(t),
    isIncome ? 'Money received · $amount' : 'New expense · $amount',
    '${t.paymentMethod}$who · Tap to add it to TYF',
    payload: smsNotificationPayload,
  );
}

/// Runs when an SMS arrives while TYF is closed or in the background.
@pragma('vm:entry-point')
Future<void> smsBackgroundHandler(SmsMessage m) async {
  WidgetsFlutterBinding.ensureInitialized();
  await handleIncomingSms(m.body, m.date, sender: m.address);
}

bool _listening = false;

/// Starts listening for new SMS if TYF already has SMS access.
/// Call at launch and after the user grants access.
Future<void> startSmsWatch() async {
  if (_listening) return;
  if (!await Permission.sms.isGranted) return;
  if ((await SharedPreferences.getInstance()).getBool('sms_tracking') ==
      false) {
    return;
  }
  _listening = true;
  Telephony.instance.listenIncomingSms(
    onNewMessage: (m) =>
        unawaited(handleIncomingSms(m.body, m.date, sender: m.address)),
    onBackgroundMessage: smsBackgroundHandler,
  );
}
