import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import 'sms_tracking.dart';

/// Google Play's "prominent disclosure": shown before Android's SMS
/// permission prompt, every time TYF is about to ask for it. Returns true
/// only if the person taps Allow.
Future<bool> showSmsDisclosure(BuildContext context) async {
  final theme = Theme.of(context);
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (d) => AlertDialog(
      title: const Text('Let TYF read bank SMS?'),
      content: SingleChildScrollView(
        child: Text(
          'TYF reads the SMS messages on this phone to find payment and '
          'bank messages (amount, date, account and merchant) and turn them '
          'into entries you can review. It also checks new messages as they '
          'arrive so it can tell you about a new transaction.\n\n'
          'Messages are read on this phone only. Their text is never '
          'uploaded or shared, and personal messages are ignored. Only '
          'entries you choose to add are saved; in Couple Mode those '
          'entries are shared with your partner.\n\n'
          'You can turn this off any time in Settings › Bank SMS.',
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Allow'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Turns "Read bank SMS" on, showing [showSmsDisclosure] first unless
/// Android access was already granted.
Future<void> enableSmsWithDisclosure(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!await Permission.sms.isGranted) {
    if (!context.mounted || !await showSmsDisclosure(context)) return;
  }
  await ref.read(smsTrackingProvider.notifier).enable();
}
