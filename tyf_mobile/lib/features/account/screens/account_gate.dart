import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/app_shell.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/navigation/page_route.dart';
import '../../backup/backup_screen.dart';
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

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(sharedPreferencesProvider);
    _setupComplete = prefs == null || SetupKeys.isComplete(prefs);
    _introSeen =
        prefs?.getBool(SetupKeys.introSeen) == true ||
        prefs?.containsKey(SetupKeys.step) == true;
    if (_setupComplete) _notifyDashboardReady();
  }

  void _notifyDashboardReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDashboardReady?.call();
    });
  }

  Future<void> _startSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(SetupKeys.introSeen, true);
    if (mounted) setState(() => _introSeen = true);
  }

  Future<void> _exitSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.remove(SetupKeys.step);
    await prefs?.setBool(SetupKeys.introSeen, false);
    if (mounted) setState(() => _introSeen = false);
  }

  Future<void> _restoreBackup() async {
    final restored = await Navigator.of(
      context,
    ).push(appPageRoute<bool>(const BackupScreen(restoreOnly: true)));
    if (restored == true && mounted) {
      setState(() => _setupComplete = true);
      _notifyDashboardReady();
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
          ? OnboardingScreen(
              key: const ValueKey('onboarding'),
              onGetStarted: _startSetup,
              onRestore: _restoreBackup,
            )
          : SplashScreen(
              key: const ValueKey('splash'),
              onDone: () => setState(() => _splashDone = true),
            ),
    );
  }
}
