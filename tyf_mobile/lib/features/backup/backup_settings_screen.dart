import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../account/data/google_account_service.dart';
import 'auto_backup_service.dart';
import 'backup_controller.dart';
import 'backup_restore_flow.dart';
import 'drive_backup_service.dart';

/// Compact Backup & Restore screen with conditional Google Drive visibility
/// and bottom-sheet flows for frequency selection, Drive restore, and local restore.
class BackupSettingsScreen extends ConsumerStatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  ConsumerState<BackupSettingsScreen> createState() =>
      _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends ConsumerState<BackupSettingsScreen> {
  bool _backingUpDrive = false;
  bool _loadingDriveList = false;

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
    final driveBackup = ref.watch(driveBackupServiceProvider);
    final keyManager = ref.read(backupKeyManagerProvider);
    final account = ref.watch(googleAccountProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final driveAt = driveBackup.lastBackupAt;
    final showDriveControls = account.isConnected && account.driveAuthorized;

    return PopScope(
      canPop: !busy && !_backingUpDrive && !_loadingDriveList,
      child: Scaffold(
        appBar: const InnerAppBar(title: Text('Backup & Restore')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            AppSpace.lg,
          ),
          children: [
            if (busy || _backingUpDrive || _loadingDriveList) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: AppSpace.cardGap),
            ],
            // 1. Compact Last Google Drive backup status
            if (showDriveControls) ...[
              AppCard(
                radius: AppRadius.listCard,
                showShadow: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: AppSpace.md,
                ),
                child: Row(
                  children: [
                    IconBadge.icon(
                      AppIcons.cloudDoneOutlined,
                      size: 40,
                      color: driveAt != null
                          ? FinanceColors.incomeOf(context)
                          : scheme.primary,
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Last Google Drive backup',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            driveAt == null
                                ? 'Not backed up yet'
                                : formatBackupDate(driveAt),
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.cardGap),
            ],
            // 2. Google account card (with official Google logo)
            _buildGoogleAccountCard(context, account),
            const SizedBox(height: AppSpace.cardGap),
            // 3. Automatic backup frequency (only when authorized)
            if (showDriveControls) ...[
              AppCard(
                radius: AppRadius.listCard,
                showShadow: false,
                padding: EdgeInsets.zero,
                child: _CompactTile(
                  icon: AppIcons.cloudSyncOutlined,
                  iconColor: driveBackup.enabled
                      ? FinanceColors.incomeOf(context)
                      : scheme.primary,
                  title: 'Automatic backup',
                  subtitle: !driveBackup.enabled
                      ? 'Off (manual only)'
                      : _freqLabel(driveBackup.frequency),
                  onTap: busy
                      ? null
                      : () => _pickDriveScheduleSheet(
                          context,
                          driveBackup: driveBackup,
                        ),
                ),
              ),
              if (driveBackup.lastError != null) ...[
                const SizedBox(height: AppSpace.xs),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  child: Text(
                    driveBackup.lastError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.cardGap),
            ],
            // Recovery passphrase: needed before any backup can be encrypted.
            FutureBuilder<bool>(
              future: keyManager.isConfigured(),
              builder: (context, snap) {
                if (snap.data != false) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.cardGap),
                  child: AppCard(
                    radius: AppRadius.listCard,
                    showShadow: false,
                    padding: EdgeInsets.zero,
                    child: _CompactTile(
                      icon: AppIcons.lockOutlineRounded,
                      iconColor: scheme.error,
                      title: 'Set a recovery passphrase',
                      subtitle: 'Backups are paused until you set one',
                      onTap: busy
                          ? null
                          : () async {
                              await ensureBackupKey(context, keyManager);
                              if (mounted) setState(() {});
                            },
                    ),
                  ),
                );
              },
            ),
            // 4. Local Backup File card (Export + Restore including device history)
            AppCard(
              radius: AppRadius.listCard,
              showShadow: false,
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _CompactTile(
                    icon: AppIcons.downloadRounded,
                    iconColor: scheme.primary,
                    title: 'Export Backup',
                    subtitle: 'Save or share a .tyfbackup file',
                    onTap: busy
                        ? null
                        : () => _showExportSheet(context, controller),
                  ),
                  _Hairline(),
                  _CompactTile(
                    icon: AppIcons.databaseOutlined,
                    iconColor: scheme.primary,
                    title: 'Restore Backup',
                    subtitle: 'From a .tyfbackup file or recent device backup',
                    onTap: busy
                        ? null
                        : () => _openLocalRestoreSheet(
                            context,
                            controller,
                            autoBackup,
                            keyManager,
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.cardGap),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
              child: Text(
                'Backups are encrypted. To restore on a new phone you need your '
                'recovery passphrase. Device backups do not survive uninstalling '
                'TYF.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildBottomActions(
          context,
          account: account,
          autoBackup: autoBackup,
          driveBackup: driveBackup,
          controller: controller,
          keyManager: keyManager,
          busy: busy,
          showDriveControls: showDriveControls,
        ),
      ),
    );
  }

  Widget _buildBottomActions(
    BuildContext context, {
    required GoogleAccountState account,
    required AutoBackupService autoBackup,
    required DriveBackupService driveBackup,
    required BackupController controller,
    required dynamic keyManager,
    required bool busy,
    required bool showDriveControls,
  }) {
    final Widget content;
    if (!account.isConnected) {
      content = AppButton(
        label: account.busy ? 'Connecting…' : 'Connect Google Account',
        height: 46,
        loading: account.busy,
        onPressed: busy || account.busy
            ? null
            : () => ref.read(googleAccountProvider.notifier).connect(),
      );
    } else if (!showDriveControls) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: 'Grant Drive Access',
            height: 46,
            loading: account.busy,
            onPressed: busy || account.busy
                ? null
                : () async {
                    await ref
                        .read(googleAccountProvider.notifier)
                        .authorizeDrive(promptIfNeeded: true);
                  },
          ),
          if (account.error != null) ...[
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Reconnect',
              height: 44,
              variant: AppButtonVariant.outlined,
              loading: account.busy,
              onPressed: busy || account.busy
                  ? null
                  : () => ref.read(googleAccountProvider.notifier).connect(),
            ),
          ],
        ],
      );
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (account.error != null) ...[
            AppButton(
              label: 'Reconnect',
              height: 44,
              variant: AppButtonVariant.outlined,
              loading: account.busy,
              onPressed: busy || account.busy
                  ? null
                  : () => ref.read(googleAccountProvider.notifier).connect(),
            ),
            const SizedBox(height: AppSpace.xs),
          ],
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Back up now',
                  icon: AppIcons.cloudUploadOutlined,
                  height: 46,
                  loading: _backingUpDrive,
                  onPressed: busy || _backingUpDrive || _loadingDriveList
                      ? null
                      : () =>
                            _backUpToDriveNow(context, autoBackup, driveBackup),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: AppButton(
                  label: 'Restore Drive',
                  icon: AppIcons.downloadRounded,
                  height: 46,
                  variant: AppButtonVariant.outlined,
                  loading: _loadingDriveList,
                  onPressed: busy || _backingUpDrive || _loadingDriveList
                      ? null
                      : () => _openDriveRestoreSheet(
                          context,
                          controller,
                          driveBackup,
                          keyManager,
                        ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.sm,
          AppSpace.lg,
          AppSpace.md,
        ),
        child: content,
      ),
    );
  }

  Widget _buildGoogleAccountCard(
    BuildContext context,
    GoogleAccountState account,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (!account.isConnected) {
      return AppCard(
        radius: AppRadius.listCard,
        showShadow: false,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        child: Row(
          children: [
            const _GoogleLogo(size: 40),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Google Drive Backup',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Connect Google to back up and restore from Drive',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final displayName = account.displayName?.trim().isNotEmpty == true
        ? account.displayName!
        : 'Google Account';

    return AppCard(
      radius: AppRadius.listCard,
      showShadow: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _GoogleLogo(size: 40),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      account.email ?? 'Connected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Account options',
                padding: EdgeInsets.zero,
                icon: const Icon(AppIcons.moreVertRounded, size: 20),
                onSelected: (value) {
                  if (value == 'change') {
                    _changeGoogleAccount(context);
                  } else if (value == 'disconnect') {
                    _disconnectGoogleAccount(context);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'change', child: Text('Change account')),
                  PopupMenuItem(
                    value: 'disconnect',
                    child: Text('Disconnect account'),
                  ),
                ],
              ),
            ],
          ),
          if (!account.driveAuthorized) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              'Google Drive permission is required to enable cloud backups.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (account.error != null) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              account.error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _changeGoogleAccount(BuildContext context) async {
    final confirmed = await _confirmDisconnectSheet(
      context,
      title: 'Change Google account?',
      actionLabel: 'Change account',
      extraNote:
          'Your current Google account will be disconnected first so you can sign in with another.',
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(googleAccountProvider.notifier).disconnect();
    if (!context.mounted) return;
    await ref.read(googleAccountProvider.notifier).connect();
  }

  Future<void> _disconnectGoogleAccount(BuildContext context) async {
    final confirmed = await _confirmDisconnectSheet(
      context,
      title: 'Disconnect Google account?',
      actionLabel: 'Disconnect',
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(googleAccountProvider.notifier).disconnect();
  }

  Future<bool?> _confirmDisconnectSheet(
    BuildContext context, {
    required String title,
    required String actionLabel,
    String? extraNote,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return showAppSheet<bool>(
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
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              '• All local transactions, budgets, and categories stay on this device.\n'
              '• Automatic Google Drive backups will stop.\n'
              '• Existing backups in Google Drive remain intact.'
              '${extraNote != null ? '\n• $extraNote' : ''}',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            AppButton(
              label: actionLabel,
              height: 44,
              onPressed: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Cancel',
              height: 44,
              variant: AppButtonVariant.text,
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _backUpToDriveNow(
    BuildContext context,
    AutoBackupService autoBackup,
    DriveBackupService driveBackup,
  ) async {
    if (!await ensureBackupKey(context, ref.read(backupKeyManagerProvider))) {
      return;
    }
    setState(() => _backingUpDrive = true);
    try {
      await autoBackup.runIfDue(force: true);
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null) {
        return;
      }
      await driveBackup.uploadBackup(
        token,
        isAutomatic: false,
        skipIfUnchanged: false,
      );
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(context, title: 'Drive backup failed', error: e);
      }
    } finally {
      if (mounted) setState(() => _backingUpDrive = false);
    }
  }

  Future<void> _openDriveRestoreSheet(
    BuildContext context,
    BackupController controller,
    DriveBackupService driveBackup,
    keyManager,
  ) async {
    setState(() => _loadingDriveList = true);
    List<DriveBackupEntry>? entries;
    try {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null || !context.mounted) {
        return;
      }
      entries = await driveBackup.listBackups(token);
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(
          context,
          title: 'Couldn\'t load Drive backups',
          error: e,
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _loadingDriveList = false);
    }

    if (!context.mounted) return;
    final selected = await showAppSheet<DriveBackupEntry>(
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
              'Restore from Google Drive',
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.sm),
            if (entries!.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
                child: Text(
                  'No backups found in your Google Drive.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  itemBuilder: (_, i) {
                    final entry = entries![i];
                    return ListTile(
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
                      trailing: const Icon(AppIcons.downloadRounded, size: 20),
                      onTap: () => Navigator.pop(ctx, entry),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;

    await runGuardedBackupAction(context, controller, () async {
      final token = await ref
          .read(googleAccountProvider.notifier)
          .authorizeDrive(promptIfNeeded: true);
      if (token == null || !context.mounted) return;
      final bytes = await driveBackup.downloadBackup(token, selected.id);
      if (!context.mounted) return;
      await restoreFromEncryptedBytes(
        context,
        controller: controller,
        keyManager: keyManager,
        bytes: bytes,
      );
    });
  }

  /// Bottom sheet combining `.tyfbackup` file restore, recent device backup
  /// history, and any pre-restore safety backup in one place.
  Future<void> _openLocalRestoreSheet(
    BuildContext context,
    BackupController controller,
    AutoBackupService autoBackup,
    keyManager,
  ) async {
    final deviceBackups = await autoBackup.listBackups();
    final safetyFile = await controller.repository.files.latestSafetyFile();
    if (!context.mounted) return;

    final result = await showAppSheet<({String kind, File? file})>(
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
              'Restore Backup',
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.sm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.databaseOutlined),
              title: const Text('Choose a .tyfbackup file'),
              subtitle: const Text('Select a backup file from your device'),
              onTap: () => Navigator.pop(ctx, (kind: 'pick', file: null)),
            ),
            if (deviceBackups.isNotEmpty) ...[
              const Divider(height: 16),
              Text(
                'Recent device backups',
                style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: deviceBackups.length,
                  itemBuilder: (_, i) {
                    final file = deviceBackups[i];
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
                      trailing: const Icon(AppIcons.downloadRounded, size: 18),
                      onTap: () =>
                          Navigator.pop(ctx, (kind: 'file', file: file)),
                    );
                  },
                ),
              ),
            ],
            if (safetyFile != null) ...[
              const Divider(height: 16),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.flagOutlined),
                title: const Text('Share pre-restore safety backup'),
                subtitle: Text(p.basename(safetyFile.path)),
                onTap: () => Navigator.pop(ctx, (
                  kind: 'safety_share',
                  file: safetyFile,
                )),
              ),
            ],
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;

    if (result.kind == 'safety_share') {
      await runGuardedBackupAction(
        context,
        controller,
        () => controller.repository.files.shareSafety(_shareOrigin(context)),
      );
      return;
    }

    await runGuardedBackupAction(context, controller, () async {
      final bytes = result.kind == 'pick'
          ? await controller.repository.files.pick()
          : await result.file!.readAsBytes();
      if (bytes == null || !context.mounted) return;
      await restoreFromEncryptedBytes(
        context,
        controller: controller,
        keyManager: keyManager,
        bytes: bytes,
      );
    });
  }

  Future<void> _pickDriveScheduleSheet(
    BuildContext context, {
    required DriveBackupService driveBackup,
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
              'Automatic backup',
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.sm),
            ListTile(
              title: const Text('Off (manual only)'),
              trailing: !driveBackup.enabled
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
                trailing: driveBackup.enabled && f == driveBackup.frequency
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
    if (nextEnabled && !driveBackup.enabled) {
      final ok = await showAppSheet<bool>(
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
                'Google Drive backup',
                style: Theme.of(
                  ctx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                'Backups uploaded to Google Drive are not password-protected and '
                'can be read by anyone with access to your Google account.',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              AppButton(
                label: 'Continue',
                height: 44,
                onPressed: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: AppSpace.xs),
              AppButton(
                label: 'Cancel',
                height: 44,
                variant: AppButtonVariant.text,
                onPressed: () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    if (nextEnabled) {
      if (!context.mounted) return;
      if (!await ensureBackupKey(context, ref.read(backupKeyManagerProvider))) {
        return;
      }
    }
    await driveBackup.setSchedule(enabled: nextEnabled, frequency: nextFreq);
    if (mounted) setState(() {});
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
              'Export Backup',
              style: Theme.of(
                ctx,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Backup files are encrypted. You need your recovery passphrase '
              'to open them on another phone.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.downloadRounded),
              title: const Text('Save backup file'),
              subtitle: const Text('Save a .tyfbackup file on your device'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.shareNetwork),
              title: const Text('Share backup file'),
              subtitle: const Text('Send a .tyfbackup copy via share sheet'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (!await ensureBackupKey(context, ref.read(backupKeyManagerProvider))) {
      return;
    }
    if (!context.mounted) return;
    await runGuardedBackupAction(context, controller, () async {
      final share = action == 'share';
      await controller.export(
        null,
        share: share,
        origin: _shareOrigin(context),
      );
      if (!context.mounted) return;
    });
  }

  Rect? _shareOrigin(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
  }
}

class _CompactTile extends StatelessWidget {
  const _CompactTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        child: Row(
          children: [
            IconBadge.icon(icon, color: iconColor, size: 40),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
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
            Icon(
              AppIcons.chevronRightRounded,
              color: scheme.onSurfaceVariant,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _Hairline extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 68,
      color: Theme.of(
        context,
      ).colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
  }
}

/// Official 4-color Google "G" mark drawn crisply at any size.
class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size / 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Blue right & bar
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.35, 1.15, false, paint);
    final midY = size.height / 2;
    canvas.drawLine(
      Offset(size.width * 0.52, midY),
      Offset(size.width - stroke / 2, midY),
      paint..strokeCap = StrokeCap.round,
    );
    paint.strokeCap = StrokeCap.butt;

    // Green bottom
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.78, 1.55, false, paint);

    // Yellow left
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.32, 1.28, false, paint);

    // Red top
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, 3.60, 2.02, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
