import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/option_row.dart';
import '../../../app/theme/app_theme.dart';
import '../../account/data/google_account_service.dart';
import '../sync_controller.dart';

/// Dedicated Cloud Synchronization screen for optional Firebase multi-device sync.
class CloudSyncScreen extends ConsumerStatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  ConsumerState<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends ConsumerState<CloudSyncScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(googleAccountProvider);
    final sync = ref.watch(syncControllerProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Cloud Synchronization')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xl,
            AppSpace.md,
            AppSpace.xl,
            AppSpace.xxxl,
          ),
          children: [
            _buildStatusCard(context, account, sync),
            if (sync.pausedAfterRestore) ...[
              const SizedBox(height: AppSpace.md),
              AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          AppIcons.infoOutlineRounded,
                          color: scheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Sync paused after backup restore',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Your local data was recently restored from a backup. Choose '
                      'how to reconcile it with your cloud dataset before resuming sync.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                    AppButton(
                      label: 'Reconcile & Resume Sync',
                      icon: AppIcons.cloudSyncOutlined,
                      loading: _busy,
                      onPressed: () => _openFirstSyncReconciliation(context),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            const OptionSection(AppIcons.tuneRounded, 'Sync Preferences'),
            OptionRow(
              icon: sync.enabled
                  ? AppIcons.cloudDoneOutlined
                  : AppIcons.cloudOffOutlined,
              color: sync.enabled
                  ? FinanceColors.incomeOf(context)
                  : scheme.onSurfaceVariant,
              title: 'Cloud Synchronization',
              subtitle: sync.enabled
                  ? 'Enabled for your Google account'
                  : 'Off — data stays local unless you enable sync',
              showChevron: false,
              trailing: Switch.adaptive(
                value: sync.enabled,
                onChanged: _busy
                    ? null
                    : (val) async {
                        if (val) {
                          await _enableSyncFlow(context);
                        } else {
                          await ref
                              .read(syncControllerProvider.notifier)
                              .disable();
                        }
                      },
              ),
            ),
            if (sync.enabled) ...[
              OptionRow(
                icon: AppIcons.scheduleRounded,
                color: sync.paused
                    ? scheme.tertiary
                    : scheme.onSurfaceVariant,
                title: sync.paused ? 'Sync Paused' : 'Pause Synchronization',
                subtitle: sync.paused
                    ? 'Tap to resume automatic background sync'
                    : 'Temporarily pause without disconnecting your account',
                showChevron: false,
                trailing: Switch.adaptive(
                  value: sync.paused,
                  onChanged: _busy
                      ? null
                      : (pause) async {
                          final ctrl = ref.read(
                            syncControllerProvider.notifier,
                          );
                          if (pause) {
                            await ctrl.pause();
                          } else {
                            await ctrl.resume();
                          }
                        },
                ),
              ),
              OptionRow(
                icon: AppIcons.cloudUploadOutlined,
                color: scheme.primary,
                title: 'Sync on Wi-Fi Only',
                subtitle: sync.wifiOnly
                    ? 'Automatic sync waits for Wi-Fi'
                    : 'Syncs on Wi-Fi or mobile data',
                showChevron: false,
                trailing: Switch.adaptive(
                  value: sync.wifiOnly,
                  onChanged: _busy
                      ? null
                      : (val) => ref
                          .read(syncControllerProvider.notifier)
                          .setWifiOnly(val),
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            const OptionSection(
              AppIcons.databaseOutlined,
              'Data Synchronized',
            ),
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Text(
                '• Transactions, transfers, and recurring metadata\n'
                '• Category budgets and recurring budget templates\n'
                '• Custom categories, subcategories, and ordering\n'
                '• Financial accounts, opening balances, and key preferences\n\n'
                'Local SQLite remains your primary source of truth so TYF always '
                'works offline.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ),
            if (account.isConnected) ...[
              const SizedBox(height: AppSpace.lg),
              AppButton(
                label: 'Delete Cloud Sync Data',
                icon: AppIcons.deleteOutlineRounded,
                variant: AppButtonVariant.text,
                foregroundColor: scheme.error,
                loading: _busy,
                onPressed: () => _confirmDeleteCloudData(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    BuildContext context,
    GoogleAccountState account,
    SyncControllerState sync,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final statusLabel = switch (sync.status) {
      SyncStatus.notConnected => 'Google account not connected',
      SyncStatus.disabled => 'Cloud sync is off',
      SyncStatus.waitingForFirstSync => 'Ready for initial sync',
      SyncStatus.synchronizing => 'Synchronizing…',
      SyncStatus.upToDate => 'Up to date',
      SyncStatus.pendingChanges =>
        '${sync.pendingCount} local change${sync.pendingCount == 1 ? '' : 's'} pending',
      SyncStatus.offline => 'Offline — changes queued locally',
      SyncStatus.paused =>
        sync.pausedAfterRestore
            ? 'Paused after backup restore'
            : 'Synchronization paused',
      SyncStatus.authRequired => 'Google / Firebase sign-in required',
      SyncStatus.conflictDetected => 'Conflict detected — review required',
      SyncStatus.failed => sync.lastError ?? 'Last sync failed',
    };

    final lastSyncStr = sync.lastSyncAt == null
        ? 'Never synced'
        : DateFormat('d MMM yyyy, h:mm a').format(sync.lastSyncAt!.toLocal());

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                sync.status == SyncStatus.upToDate
                    ? AppIcons.cloudDoneRounded
                    : AppIcons.cloudSyncOutlined,
                color: sync.status == SyncStatus.upToDate
                    ? FinanceColors.incomeOf(context)
                    : sync.status == SyncStatus.failed ||
                          sync.status == SyncStatus.authRequired
                    ? scheme.error
                    : scheme.primary,
                size: 24,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Last synced: $lastSyncStr',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (sync.lastError != null &&
              sync.status != SyncStatus.failed) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              sync.lastError!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: AppSpace.md),
          if (!account.isConnected)
            AppButton(
              label: 'Connect Google Account',
              icon: AppIcons.userPlus,
              loading: account.busy || _busy,
              onPressed: () async {
                final ok = await ref
                    .read(googleAccountProvider.notifier)
                    .connect();
                if (ok && context.mounted) {
                  await _enableSyncFlow(context);
                }
              },
            )
          else
            AppButton(
              label: sync.enabled ? 'Sync Now' : 'Enable & Sync Now',
              icon: AppIcons.cloudSyncOutlined,
              loading: _busy || sync.status == SyncStatus.synchronizing,
              onPressed: () async {
                if (!sync.enabled || sync.pausedAfterRestore) {
                  await _enableSyncFlow(context);
                } else {
                  setState(() => _busy = true);
                  try {
                    await ref.read(syncControllerProvider.notifier).syncNow();
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                }
              },
            ),
        ],
      ),
    );
  }

  Future<void> _enableSyncFlow(BuildContext context) async {
    final account = ref.read(googleAccountProvider);
    if (!account.isConnected) {
      final ok = await ref.read(googleAccountProvider.notifier).connect();
      if (!ok || !context.mounted) return;
    }
    await _openFirstSyncReconciliation(context);
  }

  Future<void> _openFirstSyncReconciliation(BuildContext context) async {
    setState(() => _busy = true);
    SyncDatasetComparison? comparison;
    try {
      comparison = await ref
          .read(syncControllerProvider.notifier)
          .inspectDatasets();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not inspect cloud dataset: $e')),
        );
      }
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (mounted) setState(() => _busy = false);
    if (!context.mounted) return;

    final hasBoth = !comparison.localEmpty && !comparison.remoteEmpty;
    if (!hasBoth) {
      final autoResolution = !comparison.remoteEmpty && comparison.localEmpty
          ? FirstSyncResolution.restoreCloudToLocal
          : FirstSyncResolution.merge;
      await _applyResolution(context, autoResolution);
      return;
    }

    final chosen = await showAppSheet<FirstSyncResolution>(
      context: context,
      builder: (sheetCtx) => Padding(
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
              'Choose how to sync your data',
              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Text(
                'On this device: ${comparison!.localEntries} transactions, '
                '${comparison.localBudgets} budgets, '
                '${comparison.localCategories} categories.\n'
                'In the cloud: ${comparison.remoteEntries} transactions, '
                '${comparison.remoteBudgets} budgets, '
                '${comparison.remoteCategories} categories.',
                style: Theme.of(sheetCtx).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AppButton(
              label: 'Merge Local & Cloud Data',
              onPressed: () =>
                  Navigator.of(sheetCtx).pop(FirstSyncResolution.merge),
            ),
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Keep Local Data (Replace Cloud)',
              variant: AppButtonVariant.tonal,
              onPressed: () => Navigator.of(
                sheetCtx,
              ).pop(FirstSyncResolution.keepLocalReplaceCloud),
            ),
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Restore Cloud Data (Replace Local)',
              variant: AppButtonVariant.outlined,
              onPressed: () => Navigator.of(
                sheetCtx,
              ).pop(FirstSyncResolution.restoreCloudToLocal),
            ),
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.text,
              onPressed: () => Navigator.of(sheetCtx).pop(),
            ),
          ],
        ),
      ),
    );

    if (chosen != null && context.mounted) {
      await _applyResolution(context, chosen);
    }
  }

  Future<void> _applyResolution(
    BuildContext context,
    FirstSyncResolution resolution,
  ) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(syncControllerProvider.notifier)
          .applyReconciliationAndEnable(resolution);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cloud synchronization updated')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sync failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDeleteCloudData(BuildContext context) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showAppSheet<bool>(
      context: context,
      builder: (sheetCtx) => Padding(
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
              'Delete cloud sync data?',
              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'This permanently removes your synchronized records from Cloud '
              'Firestore and turns off sync on this device. Your local data and '
              'local or Google Drive .tyfbackup files are not deleted.',
              style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            AppButton(
              label: 'Delete Cloud Data',
              foregroundColor: scheme.onError,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
            const SizedBox(height: AppSpace.xs),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.text,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(syncControllerProvider.notifier).deleteCloudData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cloud sync data deleted')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete cloud data: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
