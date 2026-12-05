import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../../core/widgets/option_row.dart';
import '../../support/support.dart';

/// Application info and open-source licenses.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pkgAsync = ref.watch(appPackageInfoProvider);
    final versionLine = pkgAsync.whenOrNull(
      data: (info) => 'Version ${info.version} (${info.buildNumber})',
    );

    return Scaffold(
      appBar: const InnerAppBar(title: Text('About TYF')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: const EdgeInsets.all(AppSpace.xl),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Icon(
                    AppIcons.chartBarRising,
                    color: scheme.primary,
                    size: 30,
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                Text(
                  'Track Your Finances',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (versionLine != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    versionLine,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
                Text(
                  'Offline-first personal finance tracker for daily expenses, '
                  'accounts, budgets, and analytics.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
          OptionRow(
            icon: AppIcons.infoOutlineRounded,
            color: scheme.primary,
            title: 'Open-source licenses',
            subtitle: 'Third-party packages used in TYF',
            onTap: () {
              final info = pkgAsync.asData?.value;
              showLicensePage(
                context: context,
                applicationName: 'Track Your Finances',
                applicationVersion: info == null
                    ? null
                    : '${info.version} (${info.buildNumber})',
              );
            },
          ),
        ],
      ),
    );
  }
}
