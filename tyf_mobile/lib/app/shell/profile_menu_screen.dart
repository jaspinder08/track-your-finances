import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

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
    Widget group(List<Widget> rows) => AppCard(
      radius: AppRadius.listCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 68,
                endIndent: AppSpace.lg,
                color: scheme.outlineVariant.withValues(alpha: 0.3),
              ),
            rows[i],
          ],
        ],
      ),
    );
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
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
            section('Your data'),
            group([
              item(
                AppIcons.databaseOutlined,
                'Backup & Restore',
                'Google Drive, backup files & restore.',
                () => _open(const BackupSettingsScreen()),
              ),
              item(
                AppIcons.downloadRounded,
                'Export to CSV',
                'Open your transactions in Excel or Google Sheets.',
                () async {
                  final entries = ref.read(entriesProvider).value ?? const [];
                  if (entries.isNotEmpty) await shareEntriesCsv(entries);
                },
              ),
              item(
                AppIcons.filePdf,
                'Download financial report',
                'Choose a month and share a PDF report.',
                () => pickAndShareReport(context, ref),
              ),
            ]),
            section('Your Finances'),
            group([
              item(
                AppIcons.accountBalanceWalletOutlined,
                'Accounts',
                'View and manage your balances.',
                () => _open(const AccountsScreen()),
              ),
              item(
                AppIcons.gridViewRounded,
                'Categories',
                'Manage categories and sub-categories.',
                () => _open(const CategoriesScreen()),
              ),
              item(
                AppIcons.flagOutlined,
                'Savings goals',
                'Track progress towards your goals.',
                () => _open(const GoalsScreen()),
              ),
            ]),
            section('Application'),
            group([
              item(
                AppIcons.settingsOutlined,
                'Settings',
                'Appearance, notifications and preferences.',
                () => _open(const SettingsScreen()),
              ),
              item(
                AppIcons.schoolOutlined,
                'How to use TYF',
                'A guide to the app.',
                () => _open(const HowToScreen()),
              ),
              item(
                AppIcons.starOutline,
                'Rate TYF',
                'Leave a review on the store.',
                () async {
                  await openStoreListing();
                },
              ),
              item(
                AppIcons.shareNetwork,
                'Recommend TYF',
                'Share TYF with friends.',
                () {
                  SharePlus.instance.share(
                    ShareParams(
                      text:
                          'I track my money with TYF – Track Your Finances. '
                          'Track spending, set budgets, and see where your money goes.',
                    ),
                  );
                },
              ),
            ]),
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
