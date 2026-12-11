import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/theme_controller.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../account/data/account.dart';
import '../../budgets/data/budget_repository.dart';
import '../../notifications/notifications.dart';
import '../../sms/sms_scan_screen.dart';
import '../../sms/sms_tracking.dart';
import '../data/setup_prefs.dart';
import 'setup_accounts_step.dart';
import 'setup_primitives.dart';
import '../../../core/design/tokens.dart';

class SetupAllSetStep extends ConsumerStatefulWidget {
  const SetupAllSetStep({
    super.key,
    required this.reminderOn,
    required this.onDone,
  });
  final bool reminderOn;
  final Future<void> Function() onDone;

  @override
  ConsumerState<SetupAllSetStep> createState() => _SetupAllSetStepState();
}

class _SetupAllSetStepState extends ConsumerState<SetupAllSetStep> {
  late final Future<int> _smsCount = countSmsPaymentsThisMonth();
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prefs = ref.watch(sharedPreferencesProvider);
    final name = ref.watch(localProfileNameProvider);
    final accounts =
        prefs?.getStringList(SetupKeys.accounts) ??
        const ['Cash', 'Bank account'];
    final labels = [
      for (final c in setupAccountChoices)
        if (accounts.contains(c.account)) c.label,
    ];
    final budget = prefs?.getInt(SetupKeys.budgetTotal) ?? 0;
    final hasRecurring = (ref.watch(budgetsProvider).value ?? const []).any(
      (b) => b.isRecurring && b.isOverall,
    );
    final sms = ref.watch(smsTrackingProvider);
    final notif = ref.watch(notificationPrefsProvider);

    final smsLine = !smsSupported
        ? null
        : sms == SmsAccess.allowed
        ? 'SMS tracking on'
        : 'SMS tracking off';
    final reminderLine = notif.dailyReminder
        ? 'Reminder at ${notif.reminderTime.format(context)}'
        : 'No daily reminder';

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(
                            AppRadius.cardLarge,
                          ),
                        ),
                        child: Icon(
                          PhosphorIconsBold.check,
                          color: scheme.onPrimary,
                          size: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        name == null
                            ? 'You\'re all set'
                            : 'You\'re all set,\n$name',
                        style: setupHeadingStyle(
                          context,
                        ).copyWith(fontSize: 32),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Here\'s what we set up. You can change any of it '
                      'in Settings.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SetupPanel(
                      child: Column(
                        children: [
                          SetupSummaryRow(
                            icon: PhosphorIconsRegular.wallet,
                            title: labels.length == 1
                                ? '1 account'
                                : '${labels.length} accounts',
                            subtitle: labels.isEmpty
                                ? 'Add one any time'
                                : labels.join(', '),
                          ),
                          _divider(scheme),
                          SetupSummaryRow(
                            icon: PhosphorIconsRegular.chartBar,
                            title: budget > 0
                                ? '${Money.format(budget)} budget'
                                : 'No budget yet',
                            subtitle: budget > 0
                                ? (hasRecurring
                                      ? 'Repeats monthly · Set categories anytime'
                                      : 'This month only · Set categories anytime')
                                : 'Set one any time in Analytics',
                          ),
                          _divider(scheme),
                          SetupSummaryRow(
                            icon: PhosphorIconsRegular.chatCircleText,
                            title: smsLine ?? reminderLine,
                            subtitle: smsLine == null ? null : reminderLine,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (sms == SmsAccess.allowed)
                      FutureBuilder<int>(
                        future: _smsCount,
                        builder: (context, snap) {
                          final n = snap.data ?? 0;
                          if (n == 0) return const SizedBox.shrink();
                          return SetupSmsFoundCard(
                            count: n,
                            onTap: () => Navigator.of(
                              context,
                            ).push(appPageRoute<void>(const SmsScanScreen())),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SetupButton(
                label: 'Go to my calendar',
                busy: _busy,
                onPressed: () async {
                  setState(() => _busy = true);
                  try {
                    await widget.onDone();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider(ColorScheme scheme) => Padding(
    padding: const EdgeInsets.only(left: 54),
    child: Divider(
      height: 1,
      color: scheme.outlineVariant.withValues(alpha: 0.4),
    ),
  );
}

class SetupSummaryRow extends StatelessWidget {
  const SetupSummaryRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: MergeSemantics(
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Icon(icon, color: scheme.primary, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SetupSmsFoundCard extends StatelessWidget {
  const SetupSmsFoundCard({
    super.key,
    required this.count,
    required this.onTap,
  });
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title =
        'We found $count ${count == 1 ? 'payment' : 'payments'} this month';
    return Semantics(
      button: true,
      label: '$title, from your bank SMS. Review',
      excludeSemantics: true,
      child: SetupPanel(
        selected: true,
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Icon(
                PhosphorIconsRegular.chatCircleText,
                color: scheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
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
                  Text(
                    'From your bank SMS',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Review',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
