import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/option_row.dart';
import '../account/data/google_account_service.dart';
import '../onboarding/data/setup_prefs.dart';
import 'auto_backup_service.dart';
import 'backup_controller.dart';
import 'backup_history_screen.dart';
import 'backup_key_manager.dart';
import 'backup_restore_flow.dart';
import 'drive_backup_service.dart';
import 'external_backup_storage.dart';
import 'restore_data_screen.dart';

/// Compact WhatsApp-inspired Backup & Restore settings page under Profile.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.restoreOnly = false});

  final bool restoreOnly;

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _backingUpNow = false;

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
    final keyManager = ref.watch(backupKeyManagerProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dim = scheme.onSurfaceVariant;
    final color = scheme.primary;
    final pending = controller.recoveryPending;

    return PopScope(
      canPop: !busy && !pending && !_backingUpNow,
      child: Scaffold(
        appBar: const InnerAppBar(title: Text('Backup & Restore')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (busy || _backingUpNow) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: AppSpace.sm),
            ],
            if (pending) ...[
              OptionRow(
                icon: AppIcons.databaseOutlined,
                color: FinanceColors.expenseOf(context),
                title: 'Finish restore recovery',
                subtitle: 'Retry applying the restored settings.',
                onTap: busy
                    ? null
                    : () => _recover(context, controller),
              ),
            ] else ...[
              if (!widget.restoreOnly) ...[
                _buildStatusCard(
                  context,
                  busy: busy || _backingUpNow,
                  controller: controller,
                  autoBackup: autoBackup,
                  externalStorage: externalStorage,
                  driveBackup: driveBackup,
                  keyManager: keyManager,
                  account: account,
                ),
                _buildLocalSettingsSection(
                  context,
                  busy: busy,
                  controller: controller,
                  autoBackup: autoBackup,
                  externalStorage: externalStorage,
                  keyManager: keyManager,
                ),
                _buildDriveSettingsSection(
                  context,
                  busy: busy,
                  account: account,
                  driveBackup: driveBackup,
                  keyManager: keyManager,
                ),
              ],
              const OptionSection(AppIcons.databaseOutlined, 'Manage Backups'),
              OptionRow(
                icon: AppIcons.scheduleRounded,
                color: color,
                title: 'Backup history',
                subtitle: 'View, restore, share, or delete saved backups',
                onTap: busy
                    ? null
                    : () => Navigator.of(context).push(
                        appPageRoute<void>(const BackupHistoryScreen()),
                      ),
              ),
              if (!widget.restoreOnly) ...[
                OptionRow(
                  icon: AppIcons.downloadRounded,
                  color: color,
                  title: 'Export backup file',
                  subtitle: 'Save or share an encrypted .tyfbackup file',
                  onTap: busy
                      ? null
                      : () => _showExportSheet(context, controller),
                ),
              ],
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
              if (!widget.restoreOnly)
                FutureBuilder<bool>(
                  future: keyManager.isConfigured(),
                  builder: (context, snap) {
                    final configured = snap.data ?? false;
                    return OptionRow(
                      icon: AppIcons.lockClockRounded,
                      color: color,
                      title: configured
                          ? 'Change recovery passphrase'
                          : 'Set up recovery passphrase',
                      subtitle: configured
                          ? 'Required to unlock automatic backups on a new device'
                          : 'Required before enabling automatic backups',
                      onTap: busy
                          ? null
                          : () => _setupOrChangePassphrase(
                              context,
                              keyManager,
                              alreadyConfigured: configured,
                            ),
                    );
                  },
                ),
              FutureBuilder(
                future: controller.repository.files.latestSafetyFile(),
                builder: (context, snapshot) {
                  if (snapshot.data == null) return const SizedBox.shrink();
                  return OptionRow(
                    icon: AppIcons.flagOutlined,
                    color: color,
                    title: 'Share pre-restore safety backup',
                    subtitle:
                        'Latest internal safety copy (kept up to 3 on this device)',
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
            ],
            const SizedBox(height: AppSpace.lg),
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text(
                'All TYF backups are encrypted with Argon2id and AES-256-GCM before '
                'leaving your device. Internal backups are removed if you uninstall TYF. '
                'Background schedules are best-effort.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: dim,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    BuildContext context, {
    required bool busy,
    required BackupController controller,
    required AutoBackupService autoBackup,
    required ExternalBackupStorage externalStorage,
    required DriveBackupService driveBackup,
    required BackupKeyManager keyManager,
    required GoogleAccountState account,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final internalAt = autoBackup.lastAutoBackupAt;
    final internalSize = autoBackup.lastAutoBackupSizeBytes;
    final externalAt = externalStorage.lastBackupAt;
    final externalSize = externalStorage.lastBackupSizeBytes;
    final driveAt = driveBackup.lastBackupAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OptionSection(AppIcons.infoOutlineRounded, 'Backup Status'),
        AppCard(
          radius: AppTheme.radius,
          showShadow: false,
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusLine(
                label: 'Local backup',
                value: internalAt == null
                    ? 'Never'
                    : '${formatBackupDate(internalAt)}'
                          '${internalSize != null ? " (${formatBackupSize(internalSize)})" : ""}',
                emphasize: internalAt != null,
              ),
              const SizedBox(height: 6),
              _StatusLine(
                label: 'External backup',
                value: externalAt == null
                    ? (externalStorage.configuredUri == null
                          ? 'Not configured'
                          : 'Not run yet')
                    : '${formatBackupDate(externalAt)}'
                          '${externalSize != null ? " (${formatBackupSize(externalSize)})" : ""}',
                emphasize: externalAt != null,
              ),
              const SizedBox(height: 6),
              _StatusLine(
                label: 'Google Drive backup',
                value: driveAt == null
                    ? (account.isConnected ? 'Never' : 'Not connected')
                    : formatBackupDate(driveAt),
                emphasize: driveAt != null,
              ),
              if (autoBackup.lastError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Local issue: ${autoBackup.lastError}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              if (externalStorage.lastError != null) ...[
                const SizedBox(height: 4),
                Text(
                  'External folder issue: ${externalStorage.lastError}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              if (driveBackup.lastError != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Drive issue: ${driveBackup.lastError}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              AppButton(
                label: 'Back Up Now',
                icon: AppIcons.cloudUploadOutlined,
                loading: _backingUpNow,
                onPressed: busy
                    ? null
                    : () => _backUpNow(
                        context,
                        controller,
                        autoBackup,
                        driveBackup,
                        keyManager,
                        account,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLocalSettingsSection(
    BuildContext context, {
    required bool busy,
    required BackupController controller,
    required AutoBackupService autoBackup,
    required ExternalBackupStorage externalStorage,
    required BackupKeyManager keyManager,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OptionSection(
          AppIcons.scheduleRounded,
          'Local Backup Settings',
        ),
        OptionRow(
          icon: AppIcons.scheduleRounded,
          color: autoBackup.enabled
              ? FinanceColors.incomeOf(context)
              : scheme.onSurfaceVariant,
          title: 'Automatic local backup',
          subtitle: autoBackup.enabled
              ? '${_freqLabel(autoBackup.frequency)} • Keep latest ${autoBackup.retention}'
              : 'Off — back up automatically on a schedule',
          showChevron: false,
          trailing: Switch.adaptive(
            value: autoBackup.enabled,
            onChanged: busy
                ? null
                : (enable) async {
                    if (enable && !await keyManager.isConfigured()) {
                      if (!context.mounted) return;
                      final ok = await _setupOrChangePassphrase(
                        context,
                        keyManager,
                        alreadyConfigured: false,
                      );
                      if (!ok) return;
                    }
                    await autoBackup.setSchedule(enabled: enable);
                    if (mounted) setState(() {});
                  },
          ),
        ),
        if (autoBackup.enabled) ...[
          OptionRow(
            icon: AppIcons.calendarMonthOutlined,
            color: color,
            title: 'Backup frequency',
            subtitle: _freqLabel(autoBackup.frequency),
            onTap: busy
                ? null
                : () async {
                    final picked = await _pickFrequency(
                      context,
                      autoBackup.frequency,
                    );
                    if (picked != null) {
                      await autoBackup.setSchedule(
                        enabled: true,
                        frequency: picked,
                      );
                      if (mounted) setState(() {});
                    }
                  },
          ),
          OptionRow(
            icon: AppIcons.databaseOutlined,
            color: color,
            title: 'Backup retention',
            subtitle: 'Keep latest ${autoBackup.retention} managed backups',
            onTap: busy
                ? null
                : () async {
                    final picked = await _pickRetention(
                      context,
                      autoBackup.retention,
                    );
                    if (picked != null) {
                      await autoBackup.setSchedule(
                        enabled: true,
                        retention: picked,
                      );
                      if (mounted) setState(() {});
                    }
                  },
          ),
        ],
        FutureBuilder<ExternalBackupFolder?>(
          future: externalStorage.currentFolder(),
          builder: (context, snap) {
            final folder = snap.data;
            final String locationSubtitle;
            if (!externalStorage.isSupported) {
              locationSubtitle =
                  'Internal app storage (use Export for Files/iCloud Drive on iOS)';
            } else if (folder == null) {
              locationSubtitle =
                  'Internal storage only (tap to choose Documents/TYF/Backups/)';
            } else if (!folder.hasAccess) {
              locationSubtitle =
                  '${folder.displayName} — permission unavailable (tap to re-grant)';
            } else {
              locationSubtitle = 'Internal + ${folder.displayName}';
            }

            return Column(
              children: [
                OptionRow(
                  icon: AppIcons.databaseOutlined,
                  color: folder?.hasAccess == true
                      ? FinanceColors.incomeOf(context)
                      : color,
                  title: 'Backup location',
                  subtitle: locationSubtitle,
                  onTap: busy || !externalStorage.isSupported
                      ? null
                      : () async {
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
                    subtitle: 'Stop saving automatic copies to ${folder.displayName}',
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
      ],
    );
  }

  Widget _buildDriveSettingsSection(
    BuildContext context, {
    required bool busy,
    required GoogleAccountState account,
    required DriveBackupService driveBackup,
    required BackupKeyManager keyManager,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OptionSection(
          AppIcons.cloudDoneOutlined,
          'Google Drive Backup',
        ),
        if (!account.isConnected)
          OptionRow(
            icon: AppIcons.userPlus,
            color: color,
            title: 'Connect Google account',
            subtitle: 'Optional — back up encrypted copies to Google Drive',
            onTap: busy || account.busy
                ? null
                : () => ref.read(googleAccountProvider.notifier).connect(),
          )
        else ...[
          OptionRow(
            icon: AppIcons.personOutlineRounded,
            color: FinanceColors.incomeOf(context),
            title: 'Connected Google account',
            subtitle: account.email ?? account.displayName ?? 'Connected',
            showChevron: false,
          ),
          OptionRow(
            icon: AppIcons.cloudSyncOutlined,
            color: driveBackup.enabled
                ? FinanceColors.incomeOf(context)
                : scheme.onSurfaceVariant,
            title: 'Automatic Google Drive backup',
            subtitle: driveBackup.enabled
                ? '${_freqLabel(driveBackup.frequency)} • Keep ${driveBackup.retention}'
                : 'Off — upload encrypted backups to Drive appDataFolder',
            showChevron: false,
            trailing: Switch.adaptive(
              value: driveBackup.enabled,
              onChanged: busy
                  ? null
                  : (enable) async {
                      if (enable) {
                        final token = await ref
                            .read(googleAccountProvider.notifier)
                            .authorizeDrive(promptIfNeeded: true);
                        if (token == null) return;
                        if (!await keyManager.isConfigured()) {
                          if (!context.mounted) return;
                          final ok = await _setupOrChangePassphrase(
                            context,
                            keyManager,
                            alreadyConfigured: false,
                          );
                          if (!ok) return;
                        }
                      }
                      await driveBackup.setSchedule(enabled: enable);
                      if (mounted) setState(() {});
                    },
            ),
          ),
          if (driveBackup.enabled) ...[
            OptionRow(
              icon: AppIcons.calendarMonthOutlined,
              color: color,
              title: 'Drive backup frequency',
              subtitle: _freqLabel(driveBackup.frequency),
              onTap: busy
                  ? null
                  : () async {
                      final picked = await _pickFrequency(
                        context,
                        driveBackup.frequency,
                      );
                      if (picked != null) {
                        await driveBackup.setSchedule(
                          enabled: true,
                          frequency: picked,
                        );
                        if (mounted) setState(() {});
                      }
                    },
            ),
            OptionRow(
              icon: AppIcons.tuneRounded,
              color: color,
              title: 'Back up over Wi-Fi only',
              subtitle: driveBackup.wifiOnly
                  ? 'Automatic Drive uploads wait for Wi-Fi'
                  : 'Allows Wi-Fi or mobile data',
              showChevron: false,
              trailing: Switch.adaptive(
                value: driveBackup.wifiOnly,
                onChanged: busy
                    ? null
                    : (val) async {
                        await driveBackup.setSchedule(
                          enabled: true,
                          wifiOnly: val,
                        );
                        if (mounted) setState(() {});
                      },
              ),
            ),
          ],
        ],
      ],
    );
  }

  Future<void> _backUpNow(
    BuildContext context,
    BackupController controller,
    AutoBackupService autoBackup,
    DriveBackupService driveBackup,
    BackupKeyManager keyManager,
    GoogleAccountState account,
  ) async {
    setState(() => _backingUpNow = true);
    try {
      if (!await keyManager.isConfigured()) {
        if (!context.mounted) return;
        final ok = await _setupOrChangePassphrase(
          context,
          keyManager,
          alreadyConfigured: false,
        );
        if (!ok || !context.mounted) return;
      }

      final localOk = await autoBackup.runIfDue(force: true);
      var driveOk = false;
      if (account.isConnected && (driveBackup.enabled || account.driveAuthorized)) {
        final token = await ref
            .read(googleAccountProvider.notifier)
            .authorizeDrive(promptIfNeeded: false);
        if (token != null) {
          final uploaded = await driveBackup.uploadBackup(
            token,
            isAutomatic: false,
            skipIfUnchanged: false,
          );
          driveOk = uploaded != null;
        }
      }
      if (!context.mounted) return;
      if (localOk && driveOk) {
        _message(context, 'Local and Google Drive backups completed.');
      } else if (localOk) {
        _message(context, 'Encrypted local backup completed.');
      } else if (driveOk) {
        _message(context, 'Encrypted Google Drive backup completed.');
      } else {
        _message(
          context,
          autoBackup.lastError ??
              driveBackup.lastError ??
              'Backup could not be completed.',
        );
      }
    } finally {
      if (mounted) setState(() => _backingUpNow = false);
    }
  }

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
              'Export encrypted backup',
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
              subtitle: const Text('Send an encrypted copy via share sheet'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    await _export(context, controller, share: action == 'share');
  }

  Future<void> _export(
    BuildContext context,
    BackupController controller, {
    bool share = false,
  }) => runGuardedBackupAction(context, controller, () async {
    final password = await promptBackupPassword(context, creating: true);
    if (password == null || !context.mounted) return;
    final ok = await controller.export(
      password,
      share: share,
      origin: _shareOrigin(context),
    );
    if (!context.mounted) return;
    if (share && ok) {
      _message(context, 'Encrypted backup shared.');
    } else if (!share && ok) {
      _message(context, 'Backup saved and verified.');
    }
  });

  Future<bool> _setupOrChangePassphrase(
    BuildContext context,
    BackupKeyManager keyManager, {
    required bool alreadyConfigured,
  }) async {
    if (!alreadyConfigured) {
      final pass = await promptBackupPassword(
        context,
        creating: true,
        title: 'Set recovery passphrase',
        subtitle:
            'Used to unlock automatic backups when moving to another device.',
      );
      if (pass == null) return false;
      await keyManager.setupRecoveryPassphrase(pass);
      if (context.mounted) {
        _message(context, 'Recovery passphrase configured.');
        setState(() {});
      }
      return true;
    }

    final current = await promptBackupPassword(
      context,
      title: 'Current recovery passphrase',
    );
    if (current == null || !context.mounted) return false;
    final next = await promptBackupPassword(
      context,
      creating: true,
      title: 'New recovery passphrase',
    );
    if (next == null || !context.mounted) return false;
    try {
      await keyManager.changeRecoveryPassphrase(
        currentPassphrase: current,
        newPassphrase: next,
      );
      if (context.mounted) {
        _message(context, 'Recovery passphrase updated.');
        setState(() {});
      }
      return true;
    } catch (e) {
      if (context.mounted) {
        _message(context, 'Could not update recovery passphrase: $e');
      }
      return false;
    }
  }

  Future<AutoBackupFrequency?> _pickFrequency(
    BuildContext context,
    AutoBackupFrequency current,
  ) => showAppSheet<AutoBackupFrequency>(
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
            'Backup frequency',
            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          for (final f in AutoBackupFrequency.values)
            ListTile(
              title: Text(_freqLabel(f)),
              trailing: f == current
                  ? Icon(
                      AppIcons.checkRounded,
                      color: Theme.of(ctx).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(ctx).pop(f),
            ),
        ],
      ),
    ),
  );

  Future<int?> _pickRetention(BuildContext context, int current) =>
      showAppSheet<int>(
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
                'Retention limit',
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

  Future<void> _recover(
    BuildContext context,
    BackupController controller,
  ) async {
    var recovered = false;
    await runGuardedBackupAction(context, controller, () async {
      await controller.recover();
      recovered = true;
    });
    if (!recovered || !context.mounted) return;
    if (widget.restoreOnly &&
        SetupKeys.isComplete(controller.repository.preferences)) {
      Navigator.pop(context, true);
    } else {
      _message(context, 'Restore recovery finished.');
    }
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

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
              color: emphasize ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
