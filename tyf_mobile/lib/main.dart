import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/theme/theme_controller.dart';
import 'core/navigation/page_route.dart';
import 'database/database_helper.dart';
import 'features/backup/backup_controller.dart';
import 'features/backup/restore_coordinator.dart';
import 'features/couple/data/couple_auth.dart';
import 'features/couple/data/couple_controller.dart';
import 'features/notifications/notifications.dart';
import 'features/onboarding/data/setup_prefs.dart';
import 'features/sms/sms_scan_screen.dart';
import 'features/sms/sms_watch.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'en_IN';
  await initializeDateFormatting('en_IN');
  final prefs = await SharedPreferences.getInstance();
  // Couple Mode needs Firebase before the first sync; Personal Mode never
  // starts it. Offline is fine: Firebase starts without a network.
  if (prefs.getString(kCoupleWorkspaceId) != null) {
    try {
      await FirebaseCoupleAuth.ensureInitialized();
    } catch (error) {
      debugPrint('Firebase did not start: $error');
    }
  }
  try {
    await RestoreCoordinator.recoverPending(DatabaseHelper.instance, prefs);
  } catch (_) {
    var retrying = false;
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () {
                if (retrying) return;
                retrying = true;
                unawaited(main());
              },
              child: const Text('Retry opening local data'),
            ),
          ),
        ),
      ),
    );
    return;
  }
  try {
    await SetupKeys.migrateCompletion(prefs);
  } on PlatformException catch (error) {
    // Legacy completion flags still route to the dashboard.
    debugPrint('Could not migrate local setup completion: ${error.code}');
  }

  var dashboardReady = false;
  var pendingSmsTap = false;
  var smsScreenOpen = false;

  Future<void> openPendingSmsScan() async {
    final navigator = appNavigatorKey.currentState;
    if (!dashboardReady || !pendingSmsTap || navigator == null) return;
    pendingSmsTap = false;
    if (smsScreenOpen) return;

    smsScreenOpen = true;
    try {
      await navigator.push(appPageRoute<void>(const SmsScanScreen()));
    } finally {
      smsScreenOpen = false;
    }
  }

  void handleNotificationTap(String payload) {
    if (payload != smsNotificationPayload) return;
    pendingSmsTap = true;
    unawaited(openPendingSmsScan());
  }

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: TyfApp(
        onDashboardReady: () {
          dashboardReady = true;
          unawaited(openPendingSmsScan());
        },
      ),
    ),
  );

  final notifications = Notifications.instance;
  notifications.taps.stream.listen(handleNotificationTap);
  unawaited(() async {
    try {
      await notifications.init();
      await reconcileRestoredNotifications(prefs);
      final payload = await notifications.launchPayload();
      if (payload != null) handleNotificationTap(payload);
    } finally {
      await startSmsWatch();
    }
  }());
}
