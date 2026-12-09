import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../transactions/data/entry.dart';
import '../../transactions/data/entry_repository.dart';
import '../sms_parser.dart';
import '../sms_tracking.dart';
import '../sms_watch.dart';

/// Matches the scan page: previously handled messages and matching local
/// transactions are already added, regardless of whether they were seen.
bool smsAlreadyAdded(SmsTxn sms, List<Entry> entries, Set<String> doneHashes) =>
    doneHashes.contains(hashSmsKey(smsKey(sms))) ||
    entries.any(
      (entry) =>
          !entry.isDeleted &&
          entry.type == sms.type &&
          entry.amountPaise == sms.amountPaise &&
          entry.date.year == sms.date.year &&
          entry.date.month == sms.date.month &&
          entry.date.day == sms.date.day,
    );

final pendingSmsCountProvider = FutureProvider<int>((ref) async {
  ref.watch(smsTrackingProvider);
  final subscription = smsChanges.listen((_) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
  if (!smsSupported) return 0;
  final entriesFuture = ref.watch(entriesProvider.future);
  if (!await Permission.sms.isGranted) return 0;
  final entries = await entriesFuture;
  final done = await loadDone();
  final messages = await SmsQuery().querySms(
    kinds: [SmsQueryKind.inbox],
    count: 600,
  );
  final since = DateTime.now().subtract(const Duration(days: 30));
  final pending = <SmsTxn>[];
  for (final message in messages) {
    final date = message.date;
    if (date == null || date.isBefore(since) || message.body == null) continue;
    final sms = parseBankSms(
      message.body!,
      date,
      sender: message.address,
    );
    if (sms != null &&
        !smsAlreadyAdded(sms, entries, done) &&
        !pending.any((p) => sameSmsTxn(p, sms))) {
      pending.add(sms);
    }
  }
  return pending.length;
});
