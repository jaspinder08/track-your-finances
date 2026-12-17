import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/account/screens/account_gate.dart';
import '../core/design/app_background.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

/// Lets code outside widgets (notification taps) open pages.
final appNavigatorKey = GlobalKey<NavigatorState>();

class TyfApp extends ConsumerWidget {
  const TyfApp({super.key, this.onDashboardReady});

  final VoidCallback? onDashboardReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(themeControllerProvider);
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'TYF',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(settings.accent),
      darkTheme: AppTheme.dark(settings.accent),
      themeMode: settings.mode,
      // Tablets and landscape: keep content at a comfortable phone-like
      // width, centred, instead of stretching rows edge to edge.
      builder: (context, child) => _ComfortableWidth(child: child!),
      home: AppBackground(
        child: AccountGate(onDashboardReady: onDashboardReady),
      ),
    );
  }
}

class _ComfortableWidth extends StatelessWidget {
  const _ComfortableWidth({required this.child});
  final Widget child;

  static const _maxWidth = 640.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= _maxWidth + 80) return child;
    return AppBackground(
      child: Center(
        child: SizedBox(
          width: _maxWidth,
          child: MediaQuery(
            data: mq.copyWith(size: Size(_maxWidth, mq.size.height)),
            child: child,
          ),
        ),
      ),
    );
  }
}
