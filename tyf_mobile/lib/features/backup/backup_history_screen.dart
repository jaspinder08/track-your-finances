import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../account/data/google_account_service.dart';
import 'backup_controller.dart';
import 'backup_restore_flow.dart';
import 'drive_backup_service.dart';

/// Backup history for device automatic backups and Google Drive backups.
class BackupHistoryScreen extends ConsumerStatefulWidget {
  const BackupHistoryScreen({super.key});

  @override
  ConsumerState<BackupHistoryScreen> createState() =>
      _BackupHistoryScreenState();
}

class _BackupHistoryScreenState extends ConsumerState<BackupHistoryScreen> {
  Future<List<DriveBackupEntry>>? _driveFuture;
  bool _driveLoading = false;
  String? _driveError;

  Rect? _shareOrigin(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final autoBackup = ref.watch(autoBackupServiceProvider);
    final driveBackup = ref.watch(driveBackupServiceProvider);
    final keyManager = ref.read(backupKeyManagerProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: const InnerAppBar(title: Text('Backup History')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.xs,
          AppSpace.lg,
          AppSpace.xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (busy || _driveLoading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpace.sm),
          ],
          FutureBuilder<List<File>>(
            future: autoBackup.listBackups(),
            builder: (context, snap) {
              final files = snap.data ?? const <File>[];
              if (files.isEmpty) {
                return AppCard(
                  radius: AppTheme.radius,
                  showShadow: false,
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Text(
                    'No automatic backups stored on this device yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Device Backups (${files.length})',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    for (final file in files)
                      _DeviceBackupTile(
                        file: file,
                        onRestore: busy
                            ? null
                            : () async {
                                await runGuardedBackupAction(
                                  context,
                                  controller,
                                  () async {
                                    final bytes = await file.readAsBytes();
                                    if (!context.mounted) return;
                                    await restoreFromEncryptedBytes(
                                      context,
                                      controller: controller,
                                      keyManager: keyManager,
                                      bytes: bytes,
                                    );
                                  },
                                );
                              },
                        onShare: busy
                            ? null
                            : () => runGuardedBackupAction(
                                context,
                                controller,
                                () async {
                                  final bytes = await file.readAsBytes();
                                  if (!context.mounted) return;
                                  await controller.repository.files.share(
                                    p.basename(file.path),
                                    bytes,
                                    _shareOrigin(context),
                                  );
                                },
                              ),
                        onDelete: busy
                            ? null
                            : () async {
                                await autoBackup.deleteBackup(file);
                                if (mounted) setState(() {});
                              },
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: AppSpace.md),
          if (!account.isConnected)
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Text(
                'Connect a Google account in Backup & Restore to view Google Drive backups.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            OptionRow(
              icon: AppIcons.cloudSyncOutlined,
              color: scheme.primary,
              title: 'Load Google Drive backups',
              subtitle: 'View and manage backups stored in Google Drive',
              onTap: _driveLoading ? null : () => _loadDriveBackups(),
            ),
            if (_driveError != null)
              AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                padding: const EdgeInsets.all(AppSpace.md),
                child: Text(
                  _driveError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            if (_driveFuture != null)
              FutureBuilder<List<DriveBackupEntry>>(
                future: _driveFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpace.md),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snap.hasError) {
                    return AppCard(
                      radius: AppTheme.radius,
                      showShadow: false,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                        'Could not load Drive backups: ${snap.error}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    );
                  }
                  final entries = snap.data ?? const <DriveBackupEntry>[];
                  if (entries.isEmpty) {
                    return AppCard(
                      radius: AppTheme.radius,
                      showShadow: false,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                        'No backups found in Google Drive.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return AppCard(
                    radius: AppTheme.radius,
                    showShadow: false,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Google Drive Backups (${entries.length})',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        for (final entry in entries)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              entry.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${entry.createdTime != null ? formatBackupDate(entry.createdTime!) : "Unknown date"}'
                              ' • ${formatBackupSize(entry.sizeBytes)}'
                              ' • ${entry.isAutomatic ? "Auto" : "Manual"}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Restore',
                                  icon: const Icon(
                                    AppIcons.downloadRounded,
                                    size: 20,
                                  ),
                                  onPressed: busy || _driveLoading
                                      ? null
                                      : () => _restoreDriveEntry(
                                          context,
                                          controller,
                                          driveBackup,
                                          keyManager,
                                          entry,
                                        ),
                                ),
                                IconButton(
                                  tooltip: 'Delete from Drive',
                                  icon: Icon(
                                    AppIcons.deleteOutlineRounded,
                                    size: 20,
                                    color: scheme.error,
                                  ),
                                  onPressed: busy || _driveLoading
                                      ? null
                                      : () async {
                                          setState(() => _driveLoading = true);
                                          try {
                                            final token = await ref
                                                .read(
                                                  googleAccountProvider
                                                      .notifier,
                                                )
                                                .authorizeDrive(
                                                  promptIfNeeded: true,
                                                );
                                            if (token != null) {
                                              await driveBackup.deleteBackup(
                                                token,
                                                entry.id,
                                              );
                                              await _loadDriveBackups();
                                            }
                                          } finally {
                                            if (mounted) {
                                              setState(
                                                () => _driveLoading = false,
                                              );
                                            }
                                          }
                                        },
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _loadDriveBackups() async {
    setState(() {
      _driveLoading = true;
      _driveError = null;
    });
    try {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null) {
        if (mounted) {
          setState(
            () => _driveError = 'Google Drive access was not authorized.',
          );
        }
        return;
      }
      final drive = ref.read(driveBackupServiceProvider);
      if (mounted) {
        setState(() => _driveFuture = drive.listBackups(token));
      }
    } finally {
      if (mounted) setState(() => _driveLoading = false);
    }
  }

  Future<void> _restoreDriveEntry(
    BuildContext context,
    BackupController controller,
    DriveBackupService driveBackup,
    keyManager,
    DriveBackupEntry entry,
  ) async {
    await runGuardedBackupAction(context, controller, () async {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null || !context.mounted) return;
      final bytes = await driveBackup.downloadBackup(token, entry.id);
      if (!context.mounted) return;
      await restoreFromEncryptedBytes(
        context,
        controller: controller,
        keyManager: keyManager,
        bytes: bytes,
      );
    });
  }
}

class _DeviceBackupTile extends StatelessWidget {
  const _DeviceBackupTile({
    required this.file,
    required this.onRestore,
    required this.onShare,
    required this.onDelete,
  });

  final File file;
  final VoidCallback? onRestore;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final stat = file.statSync();
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        p.basename(file.path),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${formatBackupDate(stat.modified)} • ${formatBackupSize(stat.size)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Restore',
            icon: const Icon(AppIcons.downloadRounded, size: 20),
            onPressed: onRestore,
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(AppIcons.shareNetwork, size: 20),
            onPressed: onShare,
          ),
          IconButton(
            tooltip: 'Delete',
            icon: Icon(
              AppIcons.deleteOutlineRounded,
              size: 20,
              color: Theme.of(context).colorScheme.error,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
