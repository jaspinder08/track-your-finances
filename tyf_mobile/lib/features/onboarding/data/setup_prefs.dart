import 'package:shared_preferences/shared_preferences.dart';

/// shared_preferences keys for the first-run setup and the Home hints.
abstract final class SetupKeys {
  /// 0-3: the stepper step to resume on; 4: the "All set" screen.
  /// Absent until "Get started" is tapped.
  static const step = 'setup_step';

  static const introSeen = 'onboarding_seen';
  static const complete = 'local_setup_complete';

  /// Accounts picked in step 2 (names from `accounts`).
  static const accounts = 'setup_accounts';

  /// Monthly total from step 3, in paise. 0 or absent = no budget.
  static const budgetTotal = 'setup_budget_total';

  /// The "Tap + to add your first expense" hint was dismissed.
  static const addHintSeen = 'hint_add_seen';

  static bool isComplete(SharedPreferences prefs) =>
      prefs.getBool(complete) == true ||
      prefs.getBool('onboarded') == true ||
      prefs.getBool('setup_done') == true;

  /// Copies legacy completion state without replaying any setup steps.
  static Future<void> migrateCompletion(SharedPreferences prefs) async {
    if (prefs.getBool(complete) != true && isComplete(prefs)) {
      await prefs.setBool(complete, true);
    }
  }
}
