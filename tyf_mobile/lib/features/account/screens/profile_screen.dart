import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/widgets/inner_app_bar.dart';
import '../../../core/widgets/option_row.dart';
import '../../backup/backup_screen.dart';
import '../../reports/report_month_picker.dart';
import '../../sync/screens/cloud_sync_screen.dart';
import '../../sync/sync_controller.dart';
import '../../transactions/data/entry_repository.dart';
import '../data/account.dart';
import '../data/csv_export.dart';
import '../data/google_account_service.dart';
import 'connected_account_screen.dart';

/// Local profile, data ownership, backup, and exports.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.asTab = false});

  /// True when embedded inside a tab shell.
  final bool asTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localName = ref.watch(localProfileNameProvider);
    final googleAccount = ref.watch(googleAccountProvider);
    final syncState = ref.watch(syncControllerProvider);
    final displayName = localName ?? 'You';
    final initials = (localName == null || localName.trim().isEmpty)
        ? ''
        : localName
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w.characters.first.toUpperCase())
              .join();

    final list = ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.sm,
        AppSpace.lg,
        asTab ? 120 : AppSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        FadeSlideIn(
          child: AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: 14,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: scheme.primary.withValues(alpha: 0.14),
                  child: initials.isEmpty
                      ? Icon(
                          AppIcons.personOutlineRounded,
                          color: scheme.primary,
                          size: 24,
                        )
                      : Text(
                          initials,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Personal profile',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit name',
                  color: scheme.primary,
                  onPressed: () => _editName(context, ref, localName),
                  icon: const Icon(AppIcons.editOutlined, size: 20),
                ),
              ],
            ),
          ),
        ),
        const OptionSection(AppIcons.databaseOutlined, 'Your Data'),
        FadeSlideIn(
          index: 1,
          child: AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _DataActionRow(
                  icon: AppIcons.databaseOutlined,
                  color: scheme.primary,
                  title: 'Backup & Restore',
                  subtitle: 'Protect and recover your financial data.',
                  onTap: () => Navigator.of(
                    context,
                  ).push(appPageRoute<void>(const BackupScreen())),
                ),
                Divider(
                  height: 1,
                  indent: 56,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _DataActionRow(
                  icon: AppIcons.downloadRounded,
                  color: FinanceColors.incomeOf(context),
                  title: 'Export to CSV',
                  subtitle: 'Open your transactions in Excel or Google Sheets.',
                  onTap: () async {
                    final all = ref.read(entriesProvider).value ?? const [];
                    if (all.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text('No transactions to export yet'),
                        ),
                      );
                      return;
                    }
                    await shareEntriesCsv(all);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        FadeSlideIn(
          index: 2,
          child: AppButton(
            label: 'Download financial report',
            icon: AppIcons.filePdf,
            variant: AppButtonVariant.outlined,
            onPressed: () => pickAndShareReport(context, ref),
          ),
        ),
        const SizedBox(height: AppSpace.md),
        const OptionSection(AppIcons.cloudSyncOutlined, 'Connected Services'),
        FadeSlideIn(
          index: 3,
          child: AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: EdgeInsets.zero,
            child: !googleAccount.isConnected
                ? _DataActionRow(
                    icon: AppIcons.userPlus,
                    color: scheme.primary,
                    title: 'Connect Google Account',
                    subtitle: googleAccount.busy
                        ? 'Connecting…'
                        : 'Optional Google Drive backups and cross-device sync.',
                    onTap: () {
                      if (!googleAccount.busy) {
                        ref.read(googleAccountProvider.notifier).connect();
                      }
                    },
                  )
                : Column(
                    children: [
                      _DataActionRow(
                        icon: AppIcons.personOutlineRounded,
                        color: FinanceColors.incomeOf(context),
                        title:
                            googleAccount.displayName?.trim().isNotEmpty == true
                            ? googleAccount.displayName!
                            : 'Google Account',
                        subtitle:
                            googleAccount.email ?? 'Manage connected account',
                        onTap: () => Navigator.of(context).push(
                          appPageRoute<void>(const ConnectedAccountScreen()),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 56,
                        color: scheme.outlineVariant.withValues(alpha: 0.3),
                      ),
                      _DataActionRow(
                        icon: AppIcons.cloudSyncOutlined,
                        color: syncState.enabled && !syncState.paused
                            ? FinanceColors.incomeOf(context)
                            : scheme.primary,
                        title: 'Cloud Synchronization',
                        subtitle: _syncSummary(syncState),
                        onTap: () => Navigator.of(
                          context,
                        ).push(appPageRoute<void>(const CloudSyncScreen())),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          child: Text(
            'Your financial data stays on this device unless you choose to share or synchronize it.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );

    if (asTab) return list;
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Profile')),
      body: list,
    );
  }

  String _syncSummary(SyncControllerState sync) => switch (sync.status) {
    SyncStatus.notConnected => 'Connect Google to enable sync',
    SyncStatus.disabled => 'Off — local-only mode',
    SyncStatus.waitingForFirstSync => 'Ready to configure first sync',
    SyncStatus.synchronizing => 'Synchronizing…',
    SyncStatus.upToDate => 'Up to date',
    SyncStatus.pendingChanges => '${sync.pendingCount} pending changes',
    SyncStatus.offline => 'Offline — queued locally',
    SyncStatus.paused =>
      sync.pausedAfterRestore ? 'Paused after restore — tap to review' : 'Paused',
    SyncStatus.authRequired => 'Sign-in required',
    SyncStatus.conflictDetected => 'Needs review',
    SyncStatus.failed => 'Last sync failed',
  };

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final c = TextEditingController(text: current);
    final name = await showAppSheet<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          final canSave = c.text.trim().isNotEmpty;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              MediaQuery.viewInsetsOf(ctx).bottom +
                  MediaQuery.paddingOf(ctx).bottom +
                  AppSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Edit name',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(AppIcons.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                AppTextField(
                  controller: c,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  maxLength: 30,
                  hint: 'Your name',
                  onChanged: (_) => setSheetState(() {}),
                  onFieldSubmitted: (v) {
                    if (v.trim().isNotEmpty) Navigator.pop(ctx, v);
                  },
                ),
                const SizedBox(height: AppSpace.lg),
                AppButton(
                  label: 'Save',
                  onPressed: canSave ? () => Navigator.pop(ctx, c.text) : null,
                ),
              ],
            ),
          );
        },
      ),
    );
    c.dispose();
    if (name != null && name.trim().isNotEmpty) {
      await ref.read(localProfileNameProvider.notifier).rename(name);
    }
  }
}

class _DataActionRow extends StatelessWidget {
  const _DataActionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: 13,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Icon(
              AppIcons.chevronRightRounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
