import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../account/data/google_account_service.dart';
import 'backup_controller.dart';
import 'backup_discovery_service.dart';
import 'backup_restore_flow.dart';
import 'drive_backup_service.dart';

/// Dedicated, reusable Restore Data screen supporting:
/// - Find local backups (user-selected external folder)
/// - Restore from file (`.tyfbackup` document picker)
/// - Restore from Google Drive (on-demand Google Sign-In + Drive authorization)
/// - Set up as new (when opened during onboarding)
class RestoreDataScreen extends ConsumerStatefulWidget {
  const RestoreDataScreen({
    super.key,
    this.fromOnboarding = false,
    this.onSetUpAsNew,
    this.detectedBackups = const [],
  });

  final bool fromOnboarding;
  final VoidCallback? onSetUpAsNew;
  final List<DiscoveredBackupCandidate> detectedBackups;

  @override
  ConsumerState<RestoreDataScreen> createState() => _RestoreDataScreenState();
}

class _RestoreDataScreenState extends ConsumerState<RestoreDataScreen> {
  List<DiscoveredBackupCandidate>? _folderBackups;
  String? _scannedFolderName;
  bool _scanningFolder = false;

  List<DriveBackupEntry>? _driveBackups;
  bool _loadingDrive = false;
  String? _driveError;

  Future<void> _restoreCandidate(
    BuildContext context,
    BackupController controller,
    keyManager,
    externalStorage,
    DiscoveredBackupCandidate item,
  ) async {
    var restored = false;
    await runGuardedBackupAction(
      context,
      controller,
      () async {
        final bytes = item.file != null
            ? await item.file!.readAsBytes()
            : await externalStorage.readBackupUri(item.pathOrUri);
        if (!context.mounted) return;
        restored = await restoreFromEncryptedBytes(
          context,
          controller: controller,
          keyManager: keyManager,
          bytes: bytes,
        );
      },
    );
    if (restored && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final keyManager = ref.read(backupKeyManagerProvider);
    final externalStorage = ref.read(externalBackupStorageProvider);
    final discovery = ref.read(backupDiscoveryServiceProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = scheme.primary;

    return PopScope(
      canPop: !busy && !_loadingDrive && !_scanningFolder,
      child: AppBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: const InnerAppBar(title: Text('Restore Data')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.xs,
              AppSpace.lg,
              AppSpace.xl + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (busy || _loadingDrive || _scanningFolder) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: AppSpace.sm),
              ],
              if (widget.detectedBackups.isNotEmpty) ...[
                const OptionSection(
                  AppIcons.scheduleRounded,
                  'Detected Local Backups',
                ),
                AppCard(
                  radius: AppTheme.radius,
                  showShadow: false,
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final item in widget.detectedBackups)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${formatBackupDate(item.modifiedAt)} • ${formatBackupSize(item.sizeBytes)} • ${item.locationLabel}',
                          ),
                          trailing: Icon(
                            AppIcons.downloadRounded,
                            size: 20,
                            color: color,
                          ),
                          onTap: busy
                              ? null
                              : () => _restoreCandidate(
                                  context,
                                  controller,
                                  keyManager,
                                  externalStorage,
                                  item,
                                ),
                        ),
                    ],
                  ),
                ),
              ],
              const OptionSection(
                AppIcons.searchRounded,
                'Find Local Backups',
              ),
              if (externalStorage.isSupported)
                OptionRow(
                  icon: AppIcons.databaseOutlined,
                  color: color,
                  title: _scannedFolderName == null
                      ? 'Select backup folder'
                      : 'Folder: $_scannedFolderName',
                  subtitle:
                      'Choose your previous TYF backup folder (e.g. Documents/TYF/Backups/)',
                  onTap: busy || _scanningFolder
                      ? null
                      : () async {
                          setState(() => _scanningFolder = true);
                          try {
                            final folder = await externalStorage
                                .pickAndSaveFolder();
                            if (folder == null) return;
                            final found = await discovery.scanExternalFolder(
                              folder,
                            );
                            if (mounted) {
                              setState(() {
                                _scannedFolderName = folder.displayName;
                                _folderBackups = found;
                              });
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _scanningFolder = false);
                            }
                          }
                        },
                )
              else
                AppCard(
                  radius: AppTheme.radius,
                  showShadow: false,
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Text(
                    'Folder-level background access is not supported on iOS. '
                    'Use "Restore from file" below to select a .tyfbackup file '
                    'from Files or iCloud Drive, or restore from Google Drive.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
              if (_folderBackups != null) ...[
                const SizedBox(height: AppSpace.xs),
                if (_folderBackups!.isEmpty)
                  AppCard(
                    radius: AppTheme.radius,
                    showShadow: false,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Text(
                      'No .tyfbackup files found in "$_scannedFolderName".',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  AppCard(
                    radius: AppTheme.radius,
                    showShadow: false,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Found in $_scannedFolderName (${_folderBackups!.length})',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        for (final item in _folderBackups!)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${formatBackupDate(item.modifiedAt)} • ${formatBackupSize(item.sizeBytes)}',
                            ),
                            trailing: Icon(
                              AppIcons.downloadRounded,
                              size: 20,
                              color: color,
                            ),
                            onTap: busy
                                ? null
                                : () async {
                                    var restored = false;
                                    await runGuardedBackupAction(
                                      context,
                                      controller,
                                      () async {
                                        final bytes = await externalStorage
                                            .readBackupUri(item.pathOrUri);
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
                                      Navigator.of(context).pop(true);
                                    }
                                  },
                          ),
                      ],
                    ),
                  ),
              ],
              const OptionSection(
                AppIcons.databaseOutlined,
                'Restore from File',
              ),
              OptionRow(
                icon: AppIcons.downloadRounded,
                color: color,
                title: 'Choose a .tyfbackup file',
                subtitle: 'Open any encrypted TYF backup file on your device',
                onTap: busy
                    ? null
                    : () async {
                        var restored = false;
                        await runGuardedBackupAction(
                          context,
                          controller,
                          () async {
                            final bytes = await controller.repository.files
                                .pick();
                            if (bytes == null || !context.mounted) return;
                            restored = await restoreFromEncryptedBytes(
                              context,
                              controller: controller,
                              keyManager: keyManager,
                              bytes: bytes,
                            );
                          },
                        );
                        if (restored && context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      },
              ),
              const OptionSection(
                AppIcons.cloudDoneOutlined,
                'Restore from Google Drive',
              ),
              OptionRow(
                icon: AppIcons.cloudSyncOutlined,
                color: color,
                title: account.isConnected
                    ? 'Load Google Drive backups'
                    : 'Sign in & load Google Drive backups',
                subtitle: account.isConnected
                    ? 'Signed in as ${account.email ?? "Google user"}'
                    : 'Optional — connects only when you choose Drive recovery',
                onTap: busy || _loadingDrive
                    ? null
                    : () => _loadDriveBackups(context),
              ),
              if (_driveError != null) ...[
                const SizedBox(height: AppSpace.xs),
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
              ],
              if (_driveBackups != null) ...[
                const SizedBox(height: AppSpace.xs),
                if (_driveBackups!.isEmpty)
                  AppCard(
                    radius: AppTheme.radius,
                    showShadow: false,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Text(
                      'No encrypted backups found in your Google Drive app folder.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  AppCard(
                    radius: AppTheme.radius,
                    showShadow: false,
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Google Drive Backups (${_driveBackups!.length})',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        for (final entry in _driveBackups!)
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
                              '${entry.sizeBytes != null ? " • ${formatBackupSize(entry.sizeBytes!)}" : ""}',
                            ),
                            trailing: Icon(
                              AppIcons.downloadRounded,
                              size: 20,
                              color: color,
                            ),
                            onTap: busy
                                ? null
                                : () => _restoreDriveEntry(
                                    context,
                                    controller,
                                    keyManager,
                                    entry,
                                  ),
                          ),
                      ],
                    ),
                  ),
              ],
              if (widget.fromOnboarding) ...[
                const SizedBox(height: AppSpace.xl),
                AppButton(
                  label: 'Set up as new',
                  variant: AppButtonVariant.text,
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.of(context).pop(false);
                          widget.onSetUpAsNew?.call();
                        },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadDriveBackups(BuildContext context) async {
    setState(() {
      _loadingDrive = true;
      _driveError = null;
    });
    try {
      final accountNotifier = ref.read(googleAccountProvider.notifier);
      if (!ref.read(googleAccountProvider).isConnected) {
        final ok = await accountNotifier.connect();
        if (!ok) {
          if (mounted) {
            setState(() => _driveError = 'Google Sign-In was cancelled or failed.');
          }
          return;
        }
      }
      final token = await accountNotifier.authorizeDrive(promptIfNeeded: true);
      if (token == null) {
        if (mounted) {
          setState(() => _driveError = 'Google Drive access was not authorized.');
        }
        return;
      }
      final list = await ref.read(driveBackupServiceProvider).listBackups(token);
      if (mounted) {
        setState(() => _driveBackups = list);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _driveError = 'Could not load Drive backups: $e');
      }
    } finally {
      if (mounted) setState(() => _loadingDrive = false);
    }
  }

  Future<void> _restoreDriveEntry(
    BuildContext context,
    BackupController controller,
    keyManager,
    DriveBackupEntry entry,
  ) async {
    var restored = false;
    await runGuardedBackupAction(context, controller, () async {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null || !context.mounted) return;
      final bytes = await ref
          .read(driveBackupServiceProvider)
          .downloadBackup(token, entry.id);
      if (!context.mounted) return;
      restored = await restoreFromEncryptedBytes(
        context,
        controller: controller,
        keyManager: keyManager,
        bytes: bytes,
      );
    });
    if (restored && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }
}
