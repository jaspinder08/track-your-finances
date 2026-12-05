import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../account/data/google_account_service.dart';
import '../account/screens/connected_account_screen.dart';
import 'auto_backup_service.dart';
import 'backup_controller.dart';
import 'backup_history_screen.dart';
import 'backup_restore_flow.dart';
import 'external_backup_storage.dart';
import 'restore_data_screen.dart';

/// Backup settings page following TYF's SettingsScreen OptionRow pattern.
class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() =>
      _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  String _freqLabel(AutoBackupFrequency f) => switch (f) {
    AutoBackupFrequency.daily => 'Daily',
    AutoBackupFrequency.weekly => 'Weekly',
    AutoBackupFrequency.monthly => 'Monthly',
  };

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final autoBackup = ref.watch(autoBackupServiceProvider);
    final externalStorage = ref.watch(externalBackupStorageProvider);
    final driveBackup = ref.watch(driveBackupServiceProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = scheme.primary;

    final autoSummary = !autoBackup.enabled
        ? 'Only when I tap "Back Up Now"'
        : _freqLabel(autoBackup.frequency);

    final driveSummary = !account.isConnected
        ? 'Connect Google to enable Drive backups'
        : !driveBackup.enabled
        ? 'Only when I tap "Back Up Now"'
        : _freqLabel(driveBackup.frequency);

    return Scaffold(
      appBar: const InnerAppBar(title: Text('Backup settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.xs,
          AppSpace.lg,
          AppSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpace.sm),
          ],
          OptionRow(
            icon: AppIcons.personOutlineRounded,
            color: account.isConnected
                ? FinanceColors.incomeOf(context)
                : color,
            title: 'Google Account',
            subtitle: account.isConnected
                ? (account.email ?? account.displayName ?? 'Connected')
                : 'Not connected — tap to sign in',
            onTap: busy || account.busy
                ? null
                : () {
                    if (account.isConnected) {
                      Navigator.of(context).push(
                        appPageRoute<void>(const ConnectedAccountScreen()),
                      );
                    } else {
                      ref.read(googleAccountProvider.notifier).connect();
                    }
                  },
          ),
          OptionRow(
            icon: AppIcons.scheduleRounded,
            color: autoBackup.enabled
                ? FinanceColors.incomeOf(context)
                : scheme.onSurfaceVariant,
            title: 'Automatic local backups',
            subtitle: autoSummary,
            onTap: busy
                ? null
                : () => _pickScheduleSheet(
                    context,
                    title: 'Automatic local backups',
                    enabled: autoBackup.enabled,
                    current: autoBackup.frequency,
                    onSelected: (enabled, freq) async {
                      await autoBackup.setSchedule(
                        enabled: enabled,
                        frequency: freq,
                      );
                      if (mounted) setState(() {});
                    },
                  ),
          ),
          if (account.isConnected) ...[
            OptionRow(
              icon: AppIcons.cloudSyncOutlined,
              color: driveBackup.enabled
                  ? FinanceColors.incomeOf(context)
                  : scheme.onSurfaceVariant,
              title: 'Automatic Google Drive backups',
              subtitle: driveSummary,
              onTap: busy
                  ? null
                  : () => _pickScheduleSheet(
                      context,
                      title: 'Automatic Google Drive backups',
                      enabled: driveBackup.enabled,
                      current: driveBackup.frequency,
                      noticeBody:
                          'Backup files uploaded to Google Drive are not password-protected '
                          'and can be read by anyone who gains access to your Google account.',
                      onSelected: (enabled, freq) async {
                        if (enabled) {
                          final token = await ref
                              .read(googleAccountProvider.notifier)
                              .authorizeDrive(promptIfNeeded: true);
                          if (token == null) return;
                        }
                        await driveBackup.setSchedule(
                          enabled: enabled,
                          frequency: freq,
                        );
                        if (mounted) setState(() {});
                      },
                    ),
            ),
            OptionRow(
              icon: AppIcons.tuneRounded,
              color: scheme.onSurfaceVariant,
              title: 'Back up over mobile data',
              subtitle: driveBackup.wifiOnly
                  ? 'Off — uploads wait for Wi-Fi'
                  : 'On — uses Wi-Fi or mobile data',
              showChevron: false,
              trailing: Switch.adaptive(
                value: !driveBackup.wifiOnly,
                onChanged: busy
                    ? null
                    : (allowMobile) async {
                        await driveBackup.setSchedule(
                          enabled: driveBackup.enabled,
                          wifiOnly: !allowMobile,
                        );
                        if (mounted) setState(() {});
                      },
              ),
            ),
          ],
          const SizedBox(height: AppSpace.sm),
          FutureBuilder<ExternalBackupFolder?>(
            future: externalStorage.currentFolder(),
            builder: (context, snap) {
              final folder = snap.data;
              final String subtitle;
              if (!externalStorage.isSupported) {
                subtitle =
                    'Internal app storage (use Export for Files/iCloud on iOS)';
              } else if (folder == null) {
                subtitle =
                    'Internal storage only (tap to choose Documents/TYF/Backups/)';
              } else if (!folder.hasAccess) {
                subtitle =
                    '${folder.displayName} — permission unavailable (tap to re-grant)';
              } else {
                subtitle = 'Internal + ${folder.displayName}';
              }

              return Column(
                children: [
                  OptionRow(
                    icon: AppIcons.databaseOutlined,
                    color: folder?.hasAccess == true
                        ? FinanceColors.incomeOf(context)
                        : color,
                    title: 'Backup location',
                    subtitle: subtitle,
                    onTap: busy || !externalStorage.isSupported
                        ? null
                        : () async {
                            final proceed = await _confirmNoticeSheet(
                              context,
                              title: 'External backup folder notice',
                              body:
                                  'Backups saved to an external folder are not password-protected '
                                  'and can be read by anyone with access to that folder.',
                            );
                            if (proceed != true || !context.mounted) return;
                            final picked = await externalStorage
                                .pickAndSaveFolder();
                            if (picked != null && context.mounted) {
                              _message(
                                context,
                                'External folder set to ${picked.displayName}.',
                              );
                              setState(() {});
                            }
                          },
                  ),
                  if (externalStorage.isSupported && folder != null)
                    OptionRow(
                      icon: AppIcons.close,
                      color: scheme.onSurfaceVariant,
                      title: 'Clear external backup folder',
                      subtitle: 'Stop saving copies to ${folder.displayName}',
                      onTap: busy
                          ? null
                          : () async {
                              await externalStorage.clearFolder();
                              if (mounted) setState(() {});
                            },
                    ),
                ],
              );
            },
          ),
          OptionRow(
            icon: AppIcons.scheduleRounded,
            color: color,
            title: 'Backup retention',
            subtitle: 'Keep latest ${autoBackup.retention} managed backups',
            onTap: busy
                ? null
                : () => _pickRetentionSheet(
                    context,
                    autoBackup.retention,
                    onPicked: (count) async {
                      await autoBackup.setSchedule(
                        enabled: autoBackup.enabled,
                        retention: count,
                      );
                      await driveBackup.setSchedule(
                        enabled: driveBackup.enabled,
                        retention: count,
                      );
                      if (mounted) setState(() {});
                    },
                  ),
          ),
          const SizedBox(height: AppSpace.sm),
          OptionRow(
            icon: AppIcons.downloadRounded,
            color: color,
            title: 'Export backup file',
            subtitle: 'Save or share a .tyfbackup file',
            onTap: busy ? null : () => _showExportSheet(context, controller),
          ),
          OptionRow(
            icon: AppIcons.databaseOutlined,
            color: color,
            title: 'Restore backup',
            subtitle: 'Restore from local folder, file, or Google Drive',
            onTap: busy
                ? null
                : () => Navigator.of(context).push(
                    appPageRoute<void>(const RestoreDataScreen()),
                  ),
          ),
          FutureBuilder(
            future: controller.repository.files.latestSafetyFile(),
            builder: (context, snapshot) {
              if (snapshot.data == null) return const SizedBox.shrink();
              return OptionRow(
                icon: AppIcons.flagOutlined,
                color: color,
                title: 'Safety backups',
                subtitle: 'Share latest pre-restore safety copy (up to 3 kept)',
                onTap: busy
                    ? null
                    : () => runGuardedBackupAction(
                        context,
                        controller,
                        () => controller.repository.files.shareSafety(
                          _shareOrigin(context),
                        ),
                      ),
              );
            },
          ),
          const SizedBox(height: AppSpace.sm),
          AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your backups',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'You can view, restore, or delete old local and Google Drive backups '
                  'to save storage space. New backups are SHA-256 verified and do not require a password.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    appPageRoute<void>(const BackupHistoryScreen()),
                  ),
                  icon: const Icon(AppIcons.northEastRounded, size: 16),
                  label: const Text('Manage backup history'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickScheduleSheet(
    BuildContext context, {
    required String title,
    required bool enabled,
    required AutoBackupFrequency current,
    String? noticeBody,
    required Future<void> Function(bool enabled, AutoBackupFrequency? freq)
    onSelected,
  }) async {
    final choice = await showAppSheet<(bool, AutoBackupFrequency?)>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            ListTile(
              title: const Text('Only when I tap "Back Up Now"'),
              trailing: !enabled
                  ? Icon(
                      AppIcons.checkRounded,
                      color: Theme.of(ctx).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.pop(ctx, (false, null)),
            ),
            for (final f in AutoBackupFrequency.values)
              ListTile(
                title: Text(_freqLabel(f)),
                trailing: enabled && f == current
                    ? Icon(
                        AppIcons.checkRounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, (true, f)),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final (nextEnabled, nextFreq) = choice;
    if (nextEnabled && !enabled && noticeBody != null) {
      final ok = await _confirmNoticeSheet(
        context,
        title: title,
        body: noticeBody,
      );
      if (ok != true || !context.mounted) return;
    }
    await onSelected(nextEnabled, nextFreq);
  }

  Future<void> _pickRetentionSheet(
    BuildContext context,
    int current, {
    required Future<void> Function(int count) onPicked,
  }) async {
    final picked = await showAppSheet<int>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backup retention',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            for (final count in autoBackupRetentionOptions)
              ListTile(
                title: Text('Keep latest $count backups'),
                trailing: count == current
                    ? Icon(
                        AppIcons.checkRounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(ctx).pop(count),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await onPicked(picked);
    }
  }

  Future<bool?> _confirmNoticeSheet(
    BuildContext context, {
    required String title,
    required String body,
  }) => showAppSheet<bool>(
    context: context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.xl,
        AppSpace.md,
        AppSpace.xl,
        AppSpace.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            body,
            style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          AppButton(
            label: 'Continue',
            onPressed: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: AppSpace.xs),
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    ),
  );

  Future<void> _showExportSheet(
    BuildContext context,
    BackupController controller,
  ) async {
    final action = await showAppSheet<String>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Export backup file',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            ListTile(
              leading: const Icon(AppIcons.downloadRounded),
              title: const Text('Save backup file'),
              subtitle: const Text('Choose a folder on this device'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            ListTile(
              leading: const Icon(AppIcons.shareNetwork),
              title: const Text('Share backup file'),
              subtitle: const Text('Send a copy via share sheet'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    await runGuardedBackupAction(context, controller, () async {
      final share = action == 'share';
      final ok = await controller.export(
        null,
        share: share,
        origin: _shareOrigin(context),
      );
      if (!context.mounted) return;
      if (share && ok) {
        _message(context, 'Backup shared.');
      } else if (!share && ok) {
        _message(context, 'Backup saved and verified.');
      }
    });
  }

  Rect? _shareOrigin(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  void _message(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(text)),
      );
}
