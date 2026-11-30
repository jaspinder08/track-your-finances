import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/app_shell.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/navigation/page_route.dart';
import '../../onboarding/onboarding_screen.dart';
import '../../onboarding/setup_flow.dart';
import '../../onboarding/data/setup_prefs.dart';
import '../../onboarding/splash_screen.dart';
import '../../sync/sync_controller.dart';
import '../data/account.dart';
import 'sign_in_screen.dart';

/// Decides what opens: first-launch splash, intro and setup, the
/// sign-in screen, the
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
  bool _splashDone = false;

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

  /// "Get started": open the setup stepper on step 1.
  Future<void> _startSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(_kOnboardingSeen, true);
    await prefs?.setInt(SetupKeys.step, 0);
    if (mounted) setState(() => _onboardingSeen = true);
  }

  /// Back from step 1: return to the intro.
  Future<void> _exitSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.remove(SetupKeys.step);
    await prefs?.setBool(_kOnboardingSeen, false);
    if (mounted) setState(() => _onboardingSeen = false);
  }

  /// "Go to my calendar": finish setup as a guest and open Home.
  Future<void> _finishSetup() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(SetupKeys.done, true);
    await prefs?.remove(SetupKeys.step);
    final account = ref.read(accountProvider.notifier);
    // Today's sign-in prompt is skipped: they just chose to start.
    await account.dismissForToday();
    await account.completeOnboarding(ref.read(accountProvider).name ?? '');
  }

  /// "I already have an account": sign in, restore, straight to Home.
  Future<void> _signInInstead() async {
    await Navigator.of(
      context,
    ).push(appPageRoute<void>(const SignInScreen(mode: SignInMode.voluntary)));
    if (!mounted || ref.read(accountProvider).email == null) return;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs?.setBool(_kOnboardingSeen, true);
    await prefs?.setBool(SetupKeys.done, true);
    await prefs?.setBool(SetupKeys.addHintSeen, true);
    if (mounted) setState(() => _onboardingSeen = true);
    await ref.read(accountProvider.notifier).completeOnboarding('');
    await _refresh(); // brings their data down
  }

  @override
  Widget build(BuildContext context) {
    // Keeps sync alive (it listens for local changes) without rebuilding.
    ref.listen(syncProvider, (_, _) {});
    final prefs = ref.watch(sharedPreferencesProvider);
    final seen = _onboardingSeen ?? (prefs?.getBool(_kOnboardingSeen) ?? false);
    final gate = ref.watch(accountProvider).gate(DateTime.now());

    // Returning and signed-in users never see the intro or setup.
    final firstRun = gate == Gate.welcome && prefs != null;
    final setupDone = prefs?.getBool(SetupKeys.done) ?? false;
    final reduce = MediaQuery.of(context).disableAnimations;

    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 300),
      child: firstRun && !seen && !_splashDone
          ? SplashScreen(
              key: const ValueKey('splash'),
              onDone: () => setState(() => _splashDone = true),
            )
          : firstRun && !seen
          ? OnboardingScreen(
              key: const ValueKey('onboarding'),
              onGetStarted: _startSetup,
              onSignIn: _signInInstead,
            )
          : firstRun && !setupDone
          ? SetupFlow(
              key: const ValueKey('setup'),
              initialStep: prefs!.getInt(SetupKeys.step) ?? 0,
              onExit: _exitSetup,
              onFinished: _finishSetup,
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
