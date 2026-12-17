import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/top_bar.dart' show hideBalanceProvider;
import '../../../app/theme/theme_controller.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../../core/widgets/option_row.dart';
import '../../notifications/notifications.dart';
import '../../sms/sms_disclosure.dart';
import '../../sms/sms_scan_screen.dart';
import '../../sms/sms_tracking.dart';
import '../../support/support.dart';
import 'about_screen.dart';
import 'appearance_screen.dart';
import 'delete_account.dart';

/// Settings, grouped: appearance (theme, currency), reminders, bank SMS
/// (Android), privacy and about.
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
          OptionGroup(
            title: 'Appearance',
            children: [
              OptionRow(
                grouped: true,
                icon: AppIcons.paletteOutlined,
                color: scheme.primary,
                title: 'Theme & accent colour',
                subtitle:
                    '${_modeLabel(settings.mode)} · ${settings.accent.label}',
                onTap: () => push(const AppearanceScreen()),
              ),

              OptionRow(
                grouped: true,
                icon: AppIcons.currencyRupeeRounded,
                color: AppPalette.teal,
                title: 'Currency',
                subtitle: 'Indian Rupee (₹ INR)',
                showChevron: false,
              ),
            ],
          ),
          OptionGroup(
            title: 'Reminders',
            children: [
              OptionRow(
                grouped: true,
                icon: AppIcons.bellRinging,
                color: AppPalette.violet,
                title: 'Daily reminder',
                subtitle: notif.dailyReminder
                    ? 'Every day at ${notif.reminderTime.format(context)}'
                    : 'A nudge to note the day\'s spending',
                trailing: Switch(
                  value: notif.dailyReminder,
                  onChanged: (v) async {
                    await notifCtl.setDailyReminder(v);
                  },
                ),
                onTap: () async {
                  final t = await showWheelTimePickerSheet(
                    context,
                    initialTime: notif.reminderTime,
                  );
                  if (t == null) return;
                  await notifCtl.setReminderTime(t);
                  if (!notif.dailyReminder) {
                    await notifCtl.setDailyReminder(true);
                  }
                },
              ),
              OptionRow(
                grouped: true,
                icon: AppIcons.pieChartRounded,
                color: AppPalette.amber,
                title: 'Budget alerts',
                subtitle: 'When a budget reaches 80% or goes over',
                trailing: Switch(
                  value: notif.budgetAlerts,
                  onChanged: (v) async {
                    await notifCtl.setBudgetAlerts(v);
                  },
                ),
                onTap: () async {
                  await notifCtl.setBudgetAlerts(!notif.budgetAlerts);
                },
              ),
            ],
          ),
          if (smsSupported)
            OptionGroup(
              title: 'Bank SMS',
              children: [
                Consumer(
                  builder: (context, ref, _) {
                    final sms = ref.watch(smsTrackingProvider);
                    final ctl = ref.read(smsTrackingProvider.notifier);
                    return OptionRow(
                      grouped: true,
                      icon: AppIcons.chatText,
                      color: AppPalette.sky,
                      title: 'Read bank SMS',
                      subtitle: switch (sms) {
                        SmsAccess.off =>
                          'Detects financial transactions from payment SMS',
                        SmsAccess.allowed =>
                          'Allowed · read on this device only',
                        SmsAccess.notAllowed =>
                          'Permission denied · Tap to allow SMS access',
                        SmsAccess.blocked =>
                          'Permission blocked · Tap to open phone settings',
                      },
                      trailing: Switch(
                        value: sms != SmsAccess.off,
                        onChanged: (v) => v
                            ? enableSmsWithDisclosure(context, ref)
                            : ctl.disable(),
                      ),
                      onTap: () => sms == SmsAccess.allowed
                          ? ctl.disable()
                          : enableSmsWithDisclosure(context, ref),
                    );
                  },
                ),
                OptionRow(
                  grouped: true,
                  icon: AppIcons.searchRounded,
                  color: scheme.primary,
                  title: 'Scan SMS',
                  subtitle: 'Review and import transactions from bank messages',
                  onTap: () => push(const SmsScanScreen()),
                ),
              ],
            ),
          OptionGroup(
            title: 'Privacy',
            children: [
              OptionRow(
                grouped: true,
                icon: AppIcons.visibilityOffOutlined,
                color: AppPalette.teal,
                title: 'Hide balance',
                subtitle: 'Show ₹ • • • • • instead of amounts',
                trailing: Switch(
                  value: hideBalance,
                  onChanged: (_) =>
                      ref.read(hideBalanceProvider.notifier).toggle(),
                ),
                onTap: () => ref.read(hideBalanceProvider.notifier).toggle(),
              ),
              OptionRow(
                grouped: true,
                icon: AppIcons.verifiedUserOutlined,
                color: scheme.primary,
                title: 'Privacy policy',
                subtitle: 'What TYF stores, where, and why',
                onTap: openPrivacyPolicy,
              ),
              OptionRow(
                grouped: true,
                icon: AppIcons.deleteOutlineRounded,
                color: scheme.error,
                title: 'Delete account & cloud data',
                subtitle: 'Removes your Couple Mode account from the cloud',
                onTap: () => confirmDeleteAccount(context, ref),
              ),
            ],
          ),
          OptionGroup(
            title: 'About',
            children: [
              OptionRow(
                grouped: true,
                icon: AppIcons.infoOutlineRounded,
                color: scheme.primary,
                title: 'About TYF',
                subtitle: versionSummary ?? 'Track Your Finances',
                onTap: () => push(const AboutScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
