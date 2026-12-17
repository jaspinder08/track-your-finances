import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/design.dart';
import '../../notifications/notifications.dart';
import '../../sms/sms_disclosure.dart';
import '../../sms/sms_tracking.dart';
import 'setup_primitives.dart';

class SetupTrackingStep extends ConsumerWidget {
  const SetupTrackingStep({
    super.key,
    required this.reminderOn,
    required this.reminderError,
    required this.onReminder,
  });

  final bool reminderOn;
  final String? reminderError;
  final ValueChanged<bool> onReminder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sms = ref.watch(smsTrackingProvider);
    final smsCtl = ref.read(smsTrackingProvider.notifier);
    final time = ref.watch(notificationPrefsProvider).reminderTime;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (smsSupported) ...[
          SetupToggleCard(
            icon: PhosphorIconsRegular.chatCircleText,
            title: 'Read bank SMS',
            body:
                'Turns payment messages into entries. Messages are read on '
                'your phone and never uploaded; only entries you add are '
                'saved (and shared with your partner in Couple Mode).',
            value: sms != SmsAccess.off,
            onChanged: (v) => v
                ? enableSmsWithDisclosure(context, ref)
                : smsCtl.disable(),
            footer: switch (sms) {
              SmsAccess.off => null,
              SmsAccess.allowed => Text(
                'Allowed',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: FinanceColors.incomeOf(context),
                  fontWeight: FontWeight.w700,
                ),
              ),
              SmsAccess.notAllowed || SmsAccess.blocked => Row(
                children: [
                  Text(
                    'Not allowed',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: FinanceColors.expenseOf(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () => enableSmsWithDisclosure(context, ref),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(
                      sms == SmsAccess.blocked ? 'Open settings' : 'Try again',
                    ),
                  ),
                ],
              ),
            },
          ),
          const SizedBox(height: 12),
        ],
        SetupToggleCard(
          icon: PhosphorIconsRegular.bell,
          title: 'Daily reminder',
          body: 'A nudge to log today\'s spending.',
          value: reminderOn,
          onChanged: onReminder,
          footer: reminderError != null
              ? Text(
                  reminderError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FinanceColors.expenseOf(context),
                  ),
                )
              : reminderOn
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    button: true,
                    label: 'Reminder time, ${time.format(context)}. Change',
                    excludeSemantics: true,
                    child: Material(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        onTap: () async {
                          final t = await showWheelTimePickerSheet(
                            context,
                            initialTime: time,
                          );
                          if (t != null) {
                            await ref
                                .read(notificationPrefsProvider.notifier)
                                .setReminderTime(t);
                          }
                        },
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(PhosphorIconsRegular.clock, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                time.format(context),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                PhosphorIconsRegular.caretDown,
                                size: 14,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

class SetupToggleCard extends StatelessWidget {
  const SetupToggleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.value,
    required this.onChanged,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SetupPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Icon(icon, color: scheme.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(value: value, onChanged: onChanged),
                    ],
                  ),
                ),
                if (footer != null) ...[const SizedBox(height: 8), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
