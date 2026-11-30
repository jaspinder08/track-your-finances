import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/app_shell.dart';
import '../../../app/theme/theme_controller.dart';
import '../../onboarding/onboarding_screen.dart';
import '../../sync/sync_controller.dart';
import '../data/account.dart';
import 'sign_in_screen.dart';

/// Decides what opens: first-launch onboarding, the sign-in screen, the
/// post-trial lock, or the app. Re-checks when the app comes back to the
/// foreground (so a new day or the end of the trial is noticed).
class AccountGate extends ConsumerStatefulWidget {
  const AccountGate({super.key});

  @override
  ConsumerState<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<AccountGate>
    with WidgetsBindingObserver {
  static const _kOnboardingSeen = 'onboarding_seen';
  bool? _onboardingSeen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _refresh();
    }
  }

  Future<void> _refresh() async {
    await ref.read(accountProvider.notifier).syncWithServer();
    if (mounted) await ref.read(syncProvider.notifier).syncNow();
  }

  Future<void> _finishOnboarding() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(_kOnboardingSeen, true);
    if (mounted) setState(() => _onboardingSeen = true);
    await ref.read(accountProvider.notifier).completeOnboarding('');
  }

  @override
  Widget build(BuildContext context) {
    // Keeps sync alive (it listens for local changes) without rebuilding.
    ref.listen(syncProvider, (_, _) {});
    final prefs = ref.watch(sharedPreferencesProvider);
    final seen =
        _onboardingSeen ?? (prefs?.getBool(_kOnboardingSeen) ?? false);
    final gate = ref.watch(accountProvider).gate(DateTime.now());

    // Returning and signed-in users never see onboarding.
    final showOnboarding = gate == Gate.welcome && prefs != null && !seen;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: showOnboarding
          ? OnboardingScreen(
              key: const ValueKey('onboarding'),
              onGetStarted: _finishOnboarding,
              onSignIn: _finishOnboarding,
            )
          : switch (gate) {
              Gate.welcome || Gate.dailyPrompt => const SignInScreen(
                key: ValueKey('daily'),
                mode: SignInMode.daily,
              ),
              Gate.locked => const SignInScreen(
                key: ValueKey('locked'),
                mode: SignInMode.locked,
              ),
              Gate.app => const AppShell(key: ValueKey('app')),
            },
    );
  }
}
