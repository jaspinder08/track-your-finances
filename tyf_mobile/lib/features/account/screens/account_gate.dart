import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/app_shell.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/navigation/page_route.dart';
import '../../backup/backup_controller.dart';
import '../../backup/backup_discovery_screen.dart';
import '../../backup/backup_discovery_service.dart';
import '../../backup/backup_found_screen.dart';
import '../../backup/restore_data_screen.dart';
import '../../onboarding/data/setup_prefs.dart';
import '../../onboarding/onboarding_screen.dart';
import '../../onboarding/setup_flow.dart';
import '../../onboarding/splash_screen.dart';

/// Chooses between local setup and the Calendar-first app shell.
class AccountGate extends ConsumerStatefulWidget {
  const AccountGate({super.key, this.onDashboardReady});

  final VoidCallback? onDashboardReady;

  @override
  ConsumerState<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<AccountGate> {
  late bool _setupComplete;
  late bool _introSeen;
  bool _splashDone = false;
  bool _finishing = false;
  bool _discovering = false;
  bool _discoveryDone = false;
  bool _skippedDiscovery = false;
  bool _openingRoute = false;
  BackupDiscoveryResult? _discoveryResult;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPreferencesProvider);
    _setupComplete = prefs == null || SetupKeys.isComplete(prefs);
    _introSeen =
        prefs?.getBool(SetupKeys.introSeen) == true ||
        prefs?.containsKey(SetupKeys.step) == true;
    if (_setupComplete) {
      _notifyDashboardReady();
    } else if (!_introSeen && prefs != null) {
      _runStartupDiscovery();
    }
  }

  Future<void> _runStartupDiscovery() async {
    try {
      final result = await ref.read(backupDiscoveryServiceProvider).discover();
      if (mounted) {
        setState(() {
          _discoveryResult = result;
          _discoveryDone = true;
        });
      }
    } catch (_) {
      // Fall back cleanly if startup discovery throws.
    }
  }

  void _notifyDashboardReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDashboardReady?.call();
    });
  }

  void _handleWelcomeGetStarted() {
    final result = _discoveryResult;
    if (_discoveryDone &&
        result != null &&
        !result.hasPendingRecovery &&
        !result.hasExistingLiveData &&
        result.status != BackupDiscoveryStatus.permissionRequired &&
        result.status != BackupDiscoveryStatus.discoveryFailed) {
      _proceedToSetupFlow();
      return;
    }
    if (mounted) {
      setState(() => _discovering = true);
    }
  }

  Future<void> _proceedToSetupFlow() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(SetupKeys.introSeen, true);
    if (mounted) {
      setState(() {
        _discovering = false;
        _discoveryDone = true;
        _introSeen = true;
      });
    }
  }

  Future<void> _completeWithDashboard() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(SetupKeys.complete, true);
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _discovering = false;
      _discoveryDone = true;
      _setupComplete = true;
    });
    _notifyDashboardReady();
  }

  Future<void> _exitSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.remove(SetupKeys.step);
    await prefs?.setBool(SetupKeys.introSeen, false);
    if (mounted) {
      setState(() {
        _introSeen = false;
        _discovering = false;
      });
    }
  }

  Future<void> _openRestoreData() async {
    if (_openingRoute) return;
    _openingRoute = true;
    try {
      final restored = await Navigator.of(context).push(
        appPageRoute<bool>(
          RestoreDataScreen(
            fromOnboarding: true,
            detectedBackups: _discoveryResult?.candidates ?? const [],
            onSetUpAsNew: _proceedToSetupFlow,
          ),
        ),
      );
      if (restored == true && mounted) {
        await _completeWithDashboard();
      }
    } finally {
      _openingRoute = false;
    }
  }

  Future<void> _openFinishRecovery() async {
    if (_openingRoute) return;
    _openingRoute = true;
    try {
      await ref.read(backupControllerProvider.notifier).recover();
      if (mounted) {
        await _completeWithDashboard();
      }
    } finally {
      _openingRoute = false;
    }
  }

  Future<void> _finishSetup() async {
    if (_finishing) return;
    _finishing = true;
    try {
      final prefs = ref.read(sharedPreferencesProvider)!;
      if (!await prefs.setBool(SetupKeys.complete, true)) {
        await prefs.remove(SetupKeys.complete);
        throw StateError('Could not save setup completion');
      }
      if (!mounted) return;
      setState(() => _setupComplete = true);
      _notifyDashboardReady();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not finish setup. Try again.')),
        );
      }
    } finally {
      _finishing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(sharedPreferencesProvider);
    final reduce = MediaQuery.of(context).disableAnimations;

    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 300),
      child: _setupComplete
          ? const AppShell(key: ValueKey('app'))
          : _introSeen
          ? SetupFlow(
              key: const ValueKey('setup'),
              initialStep: (prefs?.getInt(SetupKeys.step) ?? 0).clamp(0, 4),
              onExit: _exitSetup,
              onFinished: _finishSetup,
            )
          : _splashDone
          ? (_discoveryResult?.status == BackupDiscoveryStatus.backupFound &&
                    _discoveryResult?.latestCandidate != null &&
                    !_skippedDiscovery
                ? BackupFoundScreen(
                    key: const ValueKey('backup-found'),
                    candidate: _discoveryResult!.latestCandidate!,
                    onRestored: _completeWithDashboard,
                    onChooseAnother: _openRestoreData,
                    onSkip: () {
                      setState(() => _skippedDiscovery = true);
                      _proceedToSetupFlow();
                    },
                  )
                : _discovering
                ? BackupDiscoveryScreen(
                    key: const ValueKey('backup-discovery'),
                    onBackupFound: (result) {
                      if (mounted) {
                        setState(() {
                          _discoveryResult = result;
                          _discoveryDone = true;
                        });
                      }
                    },
                    onContinueAsNew: _proceedToSetupFlow,
                    onMoreOptions: _openRestoreData,
                    onResumeExistingData: _completeWithDashboard,
                    onFinishRecovery: _openFinishRecovery,
                  )
                : OnboardingScreen(
                    key: const ValueKey('onboarding'),
                    onGetStarted: _handleWelcomeGetStarted,
                  ))
          : SplashScreen(
              key: const ValueKey('splash'),
              onDone: () => setState(() => _splashDone = true),
            ),
    );
  }
}
