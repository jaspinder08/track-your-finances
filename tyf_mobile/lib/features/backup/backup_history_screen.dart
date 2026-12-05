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
import 'external_backup_storage.dart';

/// Detailed history for internal automatic backups, external folder backups,
/// and Google Drive backups. Keeps the main Backup & Restore page compact.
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
    final externalStorage = ref.watch(externalBackupStorageProvider);
    final driveBackup = ref.watch(driveBackupServiceProvider);
    final keyManager = ref.read(backupKeyManagerProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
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
            const OptionSection(
              AppIcons.scheduleRounded,
              'Internal Auto Backups',
            ),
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
                      'No internal automatic backups stored yet.',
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
                    children: [
                      for (final file in files) ...[
                        _InternalTile(
                          file: file,
                          onRestore: busy
                              ? null
                              : () async {
                                  var restored = false;
                                  await runGuardedBackupAction(
                                    context,
                                    controller,
                                    () async {
                                      final bytes = await file.readAsBytes();
                                      if (!context.mounted) return;
                                      restored =
                                          await restoreFromEncryptedBytes(
                                            context,
                                            controller: controller,
                                            keyManager: keyManager,
                                            bytes: bytes,
                                          );
                                    },
                                  );
                                  if (restored && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Backup restored.'),
                                      ),
                                    );
                                  }
                                },
                          onShare: busy
                              ? null
                              : () => runGuardedBackupAction(
                                  context,
                                  controller,
                                  () async {
                                    await controller.repository.files.share(
                                      p.basename(file.path),
                                      await file.readAsBytes(),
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
                    ],
                  ),
                );
              },
            ),
            if (externalStorage.isSupported) ...[
              const OptionSection(
                AppIcons.databaseOutlined,
                'External Folder Backups',
              ),
              FutureBuilder<(ExternalBackupFolder?, List<ExternalBackupEntry>)>(
                future: () async {
                  final folder = await externalStorage.currentFolder();
                  if (folder == null || !folder.hasAccess) {
                    return (folder, const <ExternalBackupEntry>[]);
                  }
                  final entries = await externalStorage.listBackupsInFolder(
                    folder.uri,
                  );
                  return (folder, entries);
                }(),
                builder: (context, snap) {
                  final data = snap.data;
                  final folder = data?.$1;
                  final entries = data?.$2 ?? const <ExternalBackupEntry>[];
                  if (folder == null) {
                    return AppCard(
                      radius: AppTheme.radius,
                      showShadow: false,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                        'No external backup folder configured.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  if (!folder.hasAccess) {
                    return AppCard(
                      radius: AppTheme.radius,
                      showShadow: false,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                        'Permission for "${folder.displayName}" is unavailable. '
                        'Re-select the folder in Backup & Restore.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    );
                  }
                  if (entries.isEmpty) {
                    return AppCard(
                      radius: AppTheme.radius,
                      showShadow: false,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Text(
                        'No .tyfbackup files found in "${folder.displayName}".',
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
                      children: [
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
                              '${formatBackupDate(entry.modifiedAt)} • ${formatBackupSize(entry.sizeBytes)}',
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
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          var restored = false;
                                          await runGuardedBackupAction(
                                            context,
                                            controller,
                                            () async {
                                              final bytes =
                                                  await externalStorage
                                                      .readBackupUri(entry.uri);
                                              if (!context.mounted) return;
                                              restored =
                                                  await restoreFromEncryptedBytes(
                                                    context,
                                                    controller: controller,
                                                    keyManager: keyManager,
                                                    bytes: bytes,
                                                  );
                                            },
                                          );
                                          if (restored && context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Backup restored.',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: Icon(
                                    AppIcons.deleteOutlineRounded,
                                    size: 20,
                                    color: scheme.error,
                                  ),
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          await externalStorage.deleteBackupUri(
                                            entry.uri,
                                          );
                                          if (mounted) setState(() {});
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
            const OptionSection(
              AppIcons.cloudDoneOutlined,
              'Google Drive Backups',
            ),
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
                subtitle: 'View and manage encrypted backups in Drive',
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
                          'No backups found in Google Drive appDataFolder.',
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
                        children: [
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
                                '${entry.sizeBytes != null ? " • ${formatBackupSize(entry.sizeBytes!)}" : ""}'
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
          setState(() => _driveError = 'Google Drive access was not authorized.');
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
    var restored = false;
    await runGuardedBackupAction(context, controller, () async {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null || !context.mounted) return;
      final bytes = await driveBackup.downloadBackup(token, entry.id);
      if (!context.mounted) return;
      restored = await restoreFromEncryptedBytes(
        context,
        controller: controller,
        keyManager: keyManager,
        bytes: bytes,
      );
    });
    if (restored && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored.')),
      );
    }
  }
}

class _InternalTile extends StatelessWidget {
  const _InternalTile({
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
