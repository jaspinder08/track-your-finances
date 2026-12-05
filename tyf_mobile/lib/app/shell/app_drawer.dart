import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../features/account/data/account.dart';
import '../../features/account/screens/profile_screen.dart';
import '../../features/accounts/accounts_screen.dart';
import '../../features/categories/screens/categories_screen.dart';
import '../../features/goals/screens/goals_screen.dart';
import '../../features/help/how_to_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/support/support.dart';

/// Side menu: interactive profile header, grouped navigation, and app version footer.
class AppDrawer extends ConsumerStatefulWidget {
  const AppDrawer({super.key});

  @override
  ConsumerState<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends ConsumerState<AppDrawer> {
  bool _navigating = false;

  void _open(Widget page) {
    if (_navigating) return;
    _navigating = true;
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(appPageRoute<void>(page)).whenComplete(() {
      if (mounted) _navigating = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = ref.watch(localProfileNameProvider)?.trim();
    final pkgAsync = ref.watch(appPackageInfoProvider);
    final initials = (name == null || name.isEmpty)
        ? ''
        : name
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();

    Widget sectionLabel(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );

    Widget item(IconData icon, String label, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: scheme.onSurfaceVariant, size: 20),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  AppIcons.chevronRightRounded,
                  color: scheme.onSurfaceVariant,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final versionText = pkgAsync.whenOrNull(
      data: (info) => 'v${info.version} (${info.buildNumber})',
    );

    return Drawer(
      backgroundColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: AppBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Interactive Profile header.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.cardLarge),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.cardLarge),
                    onTap: () => _open(const ProfileScreen()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: scheme.primary.withValues(
                              alpha: 0.14,
                            ),
                            child: initials.isEmpty
                                ? Icon(
                                    AppIcons.personOutlineRounded,
                                    color: scheme.primary,
                                    size: 22,
                                  )
                                : Text(
                                    initials,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (name == null || name.isEmpty)
                                      ? 'Hello there'
                                      : 'Hello, $name',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'View your profile',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            AppIcons.chevronRightRounded,
                            color: scheme.onSurfaceVariant,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    sectionLabel('Your Finances'),
                    item(
                      AppIcons.accountBalanceWalletOutlined,
                      'Accounts',
                      () => _open(const AccountsScreen()),
                    ),
                    item(
                      AppIcons.gridViewRounded,
                      'Categories',
                      () => _open(const CategoriesScreen()),
                    ),
                    item(
                      AppIcons.flagOutlined,
                      'Savings goals',
                      () => _open(const GoalsScreen()),
                    ),
                    sectionLabel('Application'),
                    item(
                      AppIcons.settingsOutlined,
                      'Settings',
                      () => _open(const SettingsScreen()),
                    ),
                    item(
                      AppIcons.schoolOutlined,
                      'How to use TYF',
                      () => _open(const HowToScreen()),
                    ),
                    item(
                      AppIcons.starOutline,
                      'Rate TYF',
                      () async {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.of(context).pop();
                        if (!await openStoreListing()) {
                          messenger.showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('Couldn\'t open the store'),
                            ),
                          );
                        }
                      },
                    ),
                    item(
                      AppIcons.shareNetwork,
                      'Recommend TYF',
                      () {
                        Navigator.of(context).pop();
                        SharePlus.instance.share(
                          ShareParams(
                            text:
                                'I track my money with TYF – Track Your Finances. '
                                'Track spending, set budgets, and see where your money goes.',
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Track Your Finances',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
            ],
          ),
        ),
      ),
    );
  }
}
