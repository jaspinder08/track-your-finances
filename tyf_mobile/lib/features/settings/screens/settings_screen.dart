import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/top_bar.dart' show hideBalanceProvider;
import '../../../app/theme/theme_controller.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../../core/widgets/option_row.dart';
import '../../help/help_support_screen.dart';
import '../../notifications/notifications.dart';
import '../../sms/sms_scan_screen.dart';
import '../../sms/sms_tracking.dart';
import '../../support/support.dart';
import 'about_screen.dart';
import 'appearance_screen.dart';

/// Settings: appearance, financial preferences, notifications, SMS, privacy, help, about.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  String _modeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final settings = ref.watch(themeControllerProvider);
    final notif = ref.watch(notificationPrefsProvider);
    final notifCtl = ref.read(notificationPrefsProvider.notifier);
    final hideBalance = ref.watch(hideBalanceProvider);
    final pkgAsync = ref.watch(appPackageInfoProvider);

    void toast(String text) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(text)),
    );
    const denied =
        'Notifications are off for TYF. Allow them in the phone\'s settings.';

    void push(Widget page) =>
        Navigator.of(context).push(appPageRoute<void>(page));

    final versionSummary = pkgAsync.whenOrNull(
      data: (info) => 'Version ${info.version} (${info.buildNumber})',
    );

    return Scaffold(
      appBar: const InnerAppBar(title: Text('Settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.xs,
          AppSpace.lg,
          AppSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // ── 1. Appearance ─────────────────────────────────────────
          const OptionSection(AppIcons.paletteOutlined, 'Appearance'),
          OptionRow(
            icon: AppIcons.paletteOutlined,
            color: scheme.primary,
            title: 'Theme & accent colour',
            subtitle:
                '${_modeLabel(settings.mode)} · ${settings.accent.label}',
            onTap: () => push(const AppearanceScreen()),
          ),

          // ── 2. Financial Preferences ──────────────────────────────
          const OptionSection(
            AppIcons.currencyRupeeRounded,
            'Financial Preferences',
          ),
          const OptionRow(
            icon: AppIcons.currencyRupeeRounded,
            color: Color(0xFF2EC4C4),
            title: 'Currency',
            subtitle: 'Indian Rupee (₹ INR)',
            showChevron: false,
          ),

          // ── 3. Notifications ──────────────────────────────────────
          const OptionSection(
            AppIcons.notificationsActiveOutlined,
            'Notifications',
          ),
          OptionRow(
            icon: AppIcons.bellRinging,
            color: const Color(0xFF8B7CF6),
            title: 'Daily reminder',
            subtitle: notif.dailyReminder
                ? 'Every day at ${notif.reminderTime.format(context)}'
                : 'A nudge to note the day\'s spending',
            trailing: Switch(
              value: notif.dailyReminder,
              onChanged: (v) async {
                if (!await notifCtl.setDailyReminder(v)) toast(denied);
              },
            ),
            onTap: () async {
              final t = await showWheelTimePickerSheet(
                context,
                initialTime: notif.reminderTime,
              );
              if (t == null) return;
              await notifCtl.setReminderTime(t);
              if (!notif.dailyReminder &&
                  !await notifCtl.setDailyReminder(true)) {
                toast(denied);
              }
            },
          ),
          OptionRow(
            icon: AppIcons.pieChartRounded,
            color: const Color(0xFFE8A93A),
            title: 'Budget alerts',
            subtitle: 'When a budget reaches 80% or goes over',
            trailing: Switch(
              value: notif.budgetAlerts,
              onChanged: (v) async {
                if (!await notifCtl.setBudgetAlerts(v)) toast(denied);
              },
            ),
            onTap: () async {
              if (!await notifCtl.setBudgetAlerts(!notif.budgetAlerts)) {
                toast(denied);
              }
            },
          ),

          // ── 4. SMS Tracking (Android only) ────────────────────────
          if (smsSupported) ...[
            const OptionSection(AppIcons.chatText, 'SMS Tracking'),
            Consumer(
              builder: (context, ref, _) {
                final sms = ref.watch(smsTrackingProvider);
                final ctl = ref.read(smsTrackingProvider.notifier);
                return OptionRow(
                  icon: AppIcons.chatText,
                  color: const Color(0xFF2496C4),
                  title: 'Read bank SMS',
                  subtitle: switch (sms) {
                    SmsAccess.off =>
                      'Detects financial transactions from payment SMS',
                    SmsAccess.allowed => 'Allowed · read on this device only',
                    SmsAccess.notAllowed =>
                      'Permission denied · Tap to allow SMS access',
                    SmsAccess.blocked =>
                      'Permission blocked · Tap to open phone settings',
                  },
                  trailing: Switch(
                    value: sms != SmsAccess.off,
                    onChanged: (v) => v ? ctl.enable() : ctl.disable(),
                  ),
                  onTap: () =>
                      sms == SmsAccess.allowed ? ctl.disable() : ctl.enable(),
                );
              },
            ),
            OptionRow(
              icon: AppIcons.searchRounded,
              color: scheme.primary,
              title: 'Scan SMS',
              subtitle: 'Review and import transactions from bank messages',
              onTap: () => push(const SmsScanScreen()),
            ),
          ],

          // ── 5. Privacy & Security ─────────────────────────────────
          const OptionSection(
            AppIcons.visibilityOffOutlined,
            'Privacy & Security',
          ),
          OptionRow(
            icon: AppIcons.visibilityOffOutlined,
            color: const Color(0xFF2EC4C4),
            title: 'Hide balance',
            subtitle: 'Show ₹ • • • • • instead of amounts',
            trailing: Switch(
              value: hideBalance,
              onChanged: (_) => ref.read(hideBalanceProvider.notifier).toggle(),
            ),
            onTap: () => ref.read(hideBalanceProvider.notifier).toggle(),
          ),

          // ── 6. Help & Support ─────────────────────────────────────
          const OptionSection(AppIcons.schoolOutlined, 'Help & Support'),
          OptionRow(
            icon: AppIcons.schoolOutlined,
            color: const Color(0xFF34C77B),
            title: 'Help & Support',
            subtitle: 'Guide, store rating, and sharing',
            onTap: () => push(const HelpSupportScreen()),
          ),

          // ── 7. About TYF ──────────────────────────────────────────
          const OptionSection(AppIcons.infoOutlineRounded, 'About TYF'),
          OptionRow(
            icon: AppIcons.infoOutlineRounded,
            color: scheme.primary,
            title: 'About TYF',
            subtitle: versionSummary ?? 'Track Your Finances',
            onTap: () => push(const AboutScreen()),
          ),
        ],
      ),
    );
  }
}
