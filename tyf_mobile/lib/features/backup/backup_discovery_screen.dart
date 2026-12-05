import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import 'backup_controller.dart';
import 'backup_discovery_service.dart';

/// Automatic backup discovery screen shown after Get Started and before
/// starting the onboarding stepper.
class BackupDiscoveryScreen extends ConsumerStatefulWidget {
  const BackupDiscoveryScreen({
    super.key,
    required this.onBackupFound,
    required this.onContinueAsNew,
    required this.onMoreOptions,
    required this.onResumeExistingData,
    required this.onFinishRecovery,
  });

  final ValueChanged<BackupDiscoveryResult> onBackupFound;
  final VoidCallback onContinueAsNew;
  final VoidCallback onMoreOptions;
  final VoidCallback onResumeExistingData;
  final VoidCallback onFinishRecovery;

  @override
  ConsumerState<BackupDiscoveryScreen> createState() =>
      _BackupDiscoveryScreenState();
}

class _BackupDiscoveryScreenState
    extends ConsumerState<BackupDiscoveryScreen> {
  BackupDiscoveryResult? _result;
  bool _running = true;
  bool _dispatched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runDiscovery();
    });
  }

  Future<void> _runDiscovery() async {
    if (_dispatched) return;
    setState(() {
      _running = true;
      _result = null;
    });
    final result = await ref.read(backupDiscoveryServiceProvider).discover();
    if (!mounted || _dispatched) return;

    // 1. Interrupted restore recovery or existing live financial data must never
    // be silently overwritten or treated as a blank new user.
    if (result.hasPendingRecovery || result.hasExistingLiveData) {
      setState(() {
        _running = false;
        _result = result;
      });
      return;
    }

    // 2. Eligible backup found -> automatically navigate to Backup Found screen.
    if (result.status == BackupDiscoveryStatus.backupFound &&
        result.latestCandidate != null) {
      _dispatched = true;
      widget.onBackupFound(result);
      return;
    }

    // 3. No backup found in accessible locations -> continue to onboarding stepper.
    if (result.status == BackupDiscoveryStatus.noBackupFound ||
        result.status == BackupDiscoveryStatus.unsupportedBackup) {
      _dispatched = true;
      widget.onContinueAsNew();
      return;
    }

    // 4. Permission required or discovery failed -> present clear recovery choices.
    setState(() {
      _running = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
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
                  _headingText(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  _bodyText(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                if (_running)
                  const Center(child: CircularProgressIndicator())
                else
                  _buildResolutionCard(context, _result!),
                const Spacer(),
                if (!_running && _result != null) ...[
                  if (_result!.hasPendingRecovery)
                    AppButton(
                      label: 'Finish recovery',
                      onPressed: widget.onFinishRecovery,
                    )
                  else if (_result!.hasExistingLiveData)
                    AppButton(
                      label: 'Keep data & continue',
                      onPressed: widget.onResumeExistingData,
                    )
                  else ...[
                    if (_result!.status ==
                        BackupDiscoveryStatus.discoveryFailed)
                      AppButton(
                        label: 'Try again',
                        onPressed: _runDiscovery,
                      )
                    else
                      AppButton(
                        label: 'Select backup folder or file',
                        onPressed: widget.onMoreOptions,
                      ),
                    const SizedBox(height: AppSpace.xs),
                    AppButton(
                      label: 'Continue as new',
                      variant: AppButtonVariant.outlined,
                      onPressed: () {
                        _dispatched = true;
                        widget.onContinueAsNew();
                      },
                    ),
                  ],
                  const SizedBox(height: AppSpace.xs),
                ],
                AppButton(
                  label: 'More options',
                  variant: AppButtonVariant.text,
                  onPressed: widget.onMoreOptions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _headingText() {
    if (_running || _result == null) return 'Getting things ready';
    if (_result!.hasPendingRecovery) return 'Interrupted recovery found';
    if (_result!.hasExistingLiveData) return 'Existing data found';
    if (_result!.status == BackupDiscoveryStatus.permissionRequired) {
      return 'Folder permission needed';
    }
    return 'Could not check all backups';
  }

  String _bodyText() {
    if (_running || _result == null) {
      return 'Checking for existing TYF data on your device...';
    }
    if (_result!.hasPendingRecovery) {
      return 'A previous restore did not finish applying settings. Resume recovery to complete it safely.';
    }
    if (_result!.hasExistingLiveData) {
      return 'We found existing financial records on this device. TYF will preserve them.';
    }
    if (_result!.status == BackupDiscoveryStatus.permissionRequired) {
      return 'Storage permission is required to check your previously selected backup folder. No backup has been assumed missing.';
    }
    return _result!.errorMessage ??
        'Automatic backup check could not complete. You can retry, restore manually, or continue setup.';
  }

  Widget _buildResolutionCard(
    BuildContext context,
    BackupDiscoveryResult result,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = result.hasExistingLiveData
        ? '${result.existingLiveEntryCount} existing transaction(s) found locally.'
        : result.status == BackupDiscoveryStatus.permissionRequired
        ? 'Select your previous TYF backup folder or choose a .tyfbackup file under More options.'
        : 'You can restore from a folder, .tyfbackup file, or Google Drive at any time.';
    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Text(
        detail,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.4,
        ),
      ),
    );
  }
}
