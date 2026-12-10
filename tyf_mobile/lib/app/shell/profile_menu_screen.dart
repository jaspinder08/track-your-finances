import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/couple/couple_screen.dart';
import '../../features/transactions/screens/recently_deleted_screen.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../features/account/data/csv_export.dart';
import '../../features/backup/backup_settings_screen.dart';
import '../../features/reports/report_month_picker.dart';
import '../../features/transactions/data/entry_repository.dart';
import '../../core/widgets/option_row.dart';
import '../../features/account/widgets/profile_card.dart';
import '../../features/accounts/accounts_screen.dart';
import '../../features/categories/screens/categories_screen.dart';
import '../../features/goals/screens/goals_screen.dart';
import '../../features/help/how_to_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/support/support.dart';

/// Full-page profile menu with grouped navigation and app version footer.
class ProfileMenuScreen extends ConsumerStatefulWidget {
  const ProfileMenuScreen({super.key});

  @override
  ConsumerState<ProfileMenuScreen> createState() => _ProfileMenuScreenState();
}

class _ProfileMenuScreenState extends ConsumerState<ProfileMenuScreen> {
  bool _navigating = false;

  void _open(Widget page) {
    if (_navigating) return;
    _navigating = true;
    final nav = Navigator.of(context);
    nav.push(appPageRoute<void>(page)).whenComplete(() {
      if (mounted) _navigating = false;
    });
  }

  Future<void> _exportCsv() async {
    final entries = ref.read(entriesProvider).value ?? const [];
    if (entries.isEmpty) {
      await showErrorDialog(
        context,
        title: 'Nothing to export yet',
        message: 'Add a transaction first, then export it to CSV.',
      );
      return;
    }
    await shareEntriesCsv(entries);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pkgAsync = ref.watch(appPackageInfoProvider);
    final versionText = pkgAsync.whenOrNull(
      data: (info) => 'v${info.version} (${info.buildNumber})',
    );
    Widget item(
      IconData icon,
      String title,
      String subtitle,
      VoidCallback onTap,
    ) => OptionRow(
      grouped: true,
      icon: icon,
      color: scheme.primary,
      title: title,
      subtitle: subtitle,
      onTap: onTap,
    );
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Profile & Settings')),
      body: AppBackground(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.sm,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            const ProfileCard(),
            OptionGroup(
              title: 'Your data',
              children: [
                item(
                  AppIcons.usersRounded,
                  'Share with partner',
                  'Track money together on both your phones',
                  () => _open(const CoupleScreen()),
                ),
                item(
                  AppIcons.databaseOutlined,
                  'Backup & Restore',
                  'Google Drive, backup files and restore',
                  () => _open(const BackupSettingsScreen()),
                ),
                item(
                  AppIcons.deleteOutlineRounded,
                  'Recently deleted',
                  'Bring back entries deleted in the last 30 days',
                  () => _open(const RecentlyDeletedScreen()),
                ),
                item(
                  AppIcons.downloadRounded,
                  'Export to CSV',
                  'Open your transactions in Excel or Google Sheets',
                  _exportCsv,
                ),
                item(
                  AppIcons.filePdf,
                  'Download financial report',
                  'Choose a month and share a PDF report',
                  () => pickAndShareReport(context, ref),
                ),
              ],
            ),
            OptionGroup(
              title: 'Your finances',
              children: [
                item(
                  AppIcons.accountBalanceWalletOutlined,
                  'Accounts',
                  'View and manage your balances',
                  () => _open(const AccountsScreen()),
                ),
                item(
                  AppIcons.gridViewRounded,
                  'Categories',
                  'Manage categories and subcategories',
                  () => _open(const CategoriesScreen()),
                ),
                item(
                  AppIcons.flagOutlined,
                  'Savings goals',
                  'Track progress towards your goals',
                  () => _open(const GoalsScreen()),
                ),
              ],
            ),
            OptionGroup(
              title: 'App',
              children: [
                item(
                  AppIcons.settingsOutlined,
                  'Settings',
                  'Appearance, reminders, bank SMS and privacy',
                  () => _open(const SettingsScreen()),
                ),
                item(
                  AppIcons.schoolOutlined,
                  'How to use TYF',
                  'A quick guide to every feature',
                  () => _open(const HowToScreen()),
                ),
                if (supportEmailConfigured) ...[
                  item(
                    AppIcons.chatCircle,
                    'Send feedback',
                    'Share ideas or suggestions',
                    () => sendFeedback(FeedbackKind.feedback),
                  ),
                  item(
                    AppIcons.bug,
                    'Report a bug',
                    'Includes app version and device model',
                    () => sendFeedback(FeedbackKind.bug),
                  ),
                ],
                item(
                  AppIcons.starOutline,
                  'Rate TYF',
                  'Leave a review on Google Play',
                  openStoreListing,
                ),
                item(
                  AppIcons.shareNetwork,
                  'Recommend TYF',
                  'Share TYF with friends',
                  shareTyf,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text('Track Your Finances', style: theme.textTheme.labelMedium),
            if (versionText != null)
              Text(
                versionText,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
