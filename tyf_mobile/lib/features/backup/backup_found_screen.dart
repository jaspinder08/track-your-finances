import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import 'backup_controller.dart';
import 'backup_discovery_service.dart';
import 'backup_restore_flow.dart';

/// WhatsApp-inspired recovery prompt shown on startup when local onboarding
/// is incomplete and an eligible `.tyfbackup` candidate is discovered.
class BackupFoundScreen extends ConsumerWidget {
  const BackupFoundScreen({
    super.key,
    required this.candidate,
    required this.onRestored,
    required this.onChooseAnother,
    required this.onSkip,
  });

  final DiscoveredBackupCandidate candidate;
  final VoidCallback onRestored;
  final VoidCallback onChooseAnother;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(backupControllerProvider);
    final controller = ref.read(backupControllerProvider.notifier);
    final keyManager = ref.read(backupKeyManagerProvider);
    final externalStorage = ref.read(externalBackupStorageProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xl,
              AppSpace.xl,
              AppSpace.xl,
              AppSpace.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy) const LinearProgressIndicator(),
                const Spacer(),
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      AppIcons.databaseOutlined,
                      color: scheme.primary,
                      size: 34,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                Text(
                  'Welcome back!',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'We found an existing TYF backup on your device.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                AppCard(
                  radius: AppTheme.radius,
                  showShadow: false,
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MetaRow(
                        label: 'Backup date',
                        value: formatBackupDate(candidate.modifiedAt),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      _MetaRow(
                        label: 'File size',
                        value: formatBackupSize(candidate.sizeBytes),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      _MetaRow(
                        label: 'Location',
                        value: candidate.locationLabel,
                      ),
                      const SizedBox(height: AppSpace.sm),
                      _MetaRow(
                        label: 'Encryption',
                        value: candidate.encryptionLabel,
                      ),
                      const SizedBox(height: AppSpace.md),
                      Divider(
                        height: 1,
                        color: scheme.outlineVariant.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        'File details are unverified until you unlock the backup '
                        'with your password or recovery passphrase.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                AppButton(
                  label: 'Restore my data',
                  icon: AppIcons.downloadRounded,
                  loading: busy,
                  onPressed: () async {
                    var restored = false;
                    await runGuardedBackupAction(
                      context,
                      controller,
                      () async {
                        final bytes = candidate.file != null
                            ? await candidate.file!.readAsBytes()
                            : await externalStorage.readBackupUri(
                                candidate.pathOrUri,
                              );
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
                      onRestored();
                    }
                  },
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton(
                  label: 'Choose another backup',
                  variant: AppButtonVariant.outlined,
                  onPressed: busy ? null : onChooseAnother,
                ),
                const SizedBox(height: AppSpace.xs),
                AppButton(
                  label: 'Skip and continue',
                  variant: AppButtonVariant.text,
                  onPressed: busy ? null : onSkip,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
