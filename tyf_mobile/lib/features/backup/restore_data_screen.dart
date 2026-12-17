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
import '../../core/utils/errors.dart';

/// Reusable recovery screen supporting:
/// - Detected backups on this device (when passed from startup discovery)
/// - Restore from a `.tyfbackup` file (no login required)
/// - Restore from Google Drive (on-demand Google Sign-In)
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
  List<DriveBackupEntry>? _driveBackups;
  bool _loadingDrive = false;
  String? _driveError;

  Future<void> _restoreCandidate(
    BuildContext context,
    BackupController controller,
    keyManager,
    DiscoveredBackupCandidate item,
  ) async {
    var restored = false;
    await runGuardedBackupAction(context, controller, () async {
      final bytes = item.file != null
          ? await item.file!.readAsBytes()
          : throw StateError('Backup file is no longer accessible.');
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

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final keyManager = ref.read(backupKeyManagerProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = scheme.primary;

    return PopScope(
      canPop: !busy && !_loadingDrive,
      child: Scaffold(
        appBar: const InnerAppBar(title: Text('Restore Data')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (busy || _loadingDrive) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: AppSpace.sm),
            ],
            if (widget.detectedBackups.isNotEmpty) ...[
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
                          '${formatBackupDate(item.modifiedAt)} • ${formatBackupSize(item.sizeBytes)}',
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
                                item,
                              ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.md),
            ],
            OptionRow(
              icon: AppIcons.downloadRounded,
              color: color,
              title: 'Choose a .tyfbackup file',
              subtitle: 'Restore from any TYF backup file without signing in',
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
            OptionRow(
              icon: AppIcons.cloudSyncOutlined,
              color: color,
              title: account.isConnected
                  ? 'Load Google Drive backups'
                  : 'Restore from Google Drive',
              subtitle: account.isConnected
                  ? 'Signed in as ${account.email ?? "Google user"}'
                  : 'Sign in with Google to view your cloud backups',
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
                    'No backups found in your Google Drive.',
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
                            ' • ${formatBackupSize(entry.sizeBytes)}',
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
            setState(
              () => _driveError = 'Google Sign-In was cancelled or failed.',
            );
          }
          return;
        }
      }
      final token = await accountNotifier.authorizeDrive(promptIfNeeded: true);
      if (token == null) {
        if (mounted) {
          setState(
            () => _driveError = 'Google Drive access was not authorized.',
          );
        }
        return;
      }
      final list = await ref
          .read(driveBackupServiceProvider)
          .listBackups(token);
      if (mounted) {
        setState(() => _driveBackups = list);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              _driveError = 'Could not load Drive backups. ${friendlyError(e)}',
        );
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
