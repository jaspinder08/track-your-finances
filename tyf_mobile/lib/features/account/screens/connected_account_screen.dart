import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/option_row.dart';
import '../../../app/theme/app_theme.dart';
import '../../sync/sync_controller.dart';
import '../data/google_account_service.dart';

/// Manage the optionally connected Google account, Drive authorization,
/// and Firebase synchronization identity.
class ConnectedAccountScreen extends ConsumerWidget {
  const ConnectedAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(googleAccountProvider);
    final sync = ref.watch(syncControllerProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Connected Account')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.xl,
            AppSpace.md,
            AppSpace.xl,
            AppSpace.xxxl,
          ),
          children: [
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(
                children: [
                  _AccountAvatar(
                    photoUrl: account.photoUrl,
                    label: account.displayName ?? account.email ?? 'G',
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.isConnected
                              ? (account.displayName?.trim().isNotEmpty == true
                                    ? account.displayName!
                                    : 'Google Account')
                              : 'Not connected',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          account.email ?? 'Sign in to enable Drive & Sync',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (account.error != null) ...[
              const SizedBox(height: AppSpace.md),
              AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                padding: const EdgeInsets.all(AppSpace.md),
                child: Row(
                  children: [
                    Icon(
                      AppIcons.infoOutlineRounded,
                      color: scheme.error,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        account.error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            const OptionSection(
              AppIcons.cloudSyncOutlined,
              'Permissions & Services',
            ),
            OptionRow(
              icon: AppIcons.cloudUploadOutlined,
              color: account.driveAuthorized
                  ? FinanceColors.incomeOf(context)
                  : scheme.primary,
              title: 'Google Drive (appDataFolder)',
              subtitle: account.driveAuthorized
                  ? 'Authorized for private encrypted app backups'
                  : 'Not authorized yet — tap to grant Drive access',
              showChevron: !account.driveAuthorized,
              onTap: account.busy || account.driveAuthorized
                  ? null
                  : () async {
                      final token = await ref
                          .read(googleAccountProvider.notifier)
                          .authorizeDrive();
                      if (!context.mounted) return;
                      if (token != null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Google Drive access authorized'),
                          ),
                        );
                      }
                    },
            ),
            OptionRow(
              icon: AppIcons.cloudSyncOutlined,
              color: account.isFirebaseConnected
                  ? FinanceColors.incomeOf(context)
                  : scheme.onSurfaceVariant,
              title: 'Firebase Cloud Sync Identity',
              subtitle: account.isFirebaseConnected
                  ? 'Active (${sync.enabled ? (sync.paused ? "Paused" : "Sync enabled") : "Sync off"})'
                  : 'Not signed in to Firebase yet',
              showChevron: false,
            ),
            const SizedBox(height: AppSpace.md),
            const OptionSection(AppIcons.settingsOutlined, 'Account Actions'),
            if (!account.isConnected)
              AppButton(
                label: 'Connect Google Account',
                icon: AppIcons.userPlus,
                loading: account.busy,
                onPressed: () async {
                  await ref.read(googleAccountProvider.notifier).connect();
                },
              )
            else ...[
              AppButton(
                label: 'Reconnect / Refresh Sign-In',
                icon: AppIcons.cloudSyncOutlined,
                variant: AppButtonVariant.tonal,
                loading: account.busy,
                onPressed: () async {
                  final ok = await ref
                      .read(googleAccountProvider.notifier)
                      .connect();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Google account refreshed'
                            : 'Could not refresh Google sign-in',
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpace.sm),
              AppButton(
                label: 'Change Google Account',
                icon: AppIcons.personOutlineRounded,
                variant: AppButtonVariant.outlined,
                loading: account.busy,
                onPressed: () async {
                  final confirmed = await _confirmDisconnectSheet(
                    context,
                    title: 'Switch Google account?',
                    actionLabel: 'Switch Account',
                    extraNote:
                        'Your current Google account will be disconnected first, '
                        'then you can sign in with another Google account.',
                  );
                  if (confirmed != true || !context.mounted) return;
                  await ref.read(syncControllerProvider.notifier).disable();
                  await ref.read(googleAccountProvider.notifier).disconnect();
                  if (!context.mounted) return;
                  await ref.read(googleAccountProvider.notifier).connect();
                },
              ),
              const SizedBox(height: AppSpace.sm),
              AppButton(
                label: 'Disconnect Google Account',
                icon: AppIcons.logoutRounded,
                variant: AppButtonVariant.text,
                foregroundColor: scheme.error,
                loading: account.busy,
                onPressed: () async {
                  final confirmed = await _confirmDisconnectSheet(
                    context,
                    title: 'Disconnect Google account?',
                    actionLabel: 'Disconnect',
                  );
                  if (confirmed != true || !context.mounted) return;
                  await ref.read(syncControllerProvider.notifier).disable();
                  await ref.read(googleAccountProvider.notifier).disconnect();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
            const SizedBox(height: AppSpace.lg),
            AppCard(
              radius: AppTheme.radius,
              showShadow: false,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Text(
                'Disconnecting removes your Google session from this device and stops '
                'automatic cloud synchronization. Your local transactions, budgets, '
                'categories, and local backups stay on this device, and existing '
                'Google Drive or Firestore backups remain intact unless deleted.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
              title,
              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              '• All local transactions, budgets, and categories stay on this device.\n'
              '• Automatic cloud sync will stop.\n'
              '• Existing cloud backups in Google Drive and Firestore remain intact unless you delete them.'
              '${extraNote != null ? '\n• $extraNote' : ''}',
              style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            AppButton(
              label: actionLabel,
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
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({required this.photoUrl, required this.label});

  final String? photoUrl;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = label.trim().isEmpty
        ? 'G'
        : label.trim().characters.first.toUpperCase();

    return CircleAvatar(
      radius: 26,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      backgroundImage: photoUrl != null && photoUrl!.isNotEmpty
          ? NetworkImage(photoUrl!)
          : null,
      child: photoUrl == null || photoUrl!.isEmpty
          ? Text(
              initial,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            )
          : null,
    );
  }
}
