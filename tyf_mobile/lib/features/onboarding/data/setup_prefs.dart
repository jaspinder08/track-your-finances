import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/theme_controller.dart';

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

/// Day of the month the user's month starts on (1-28). Editable in
/// Settings.
final monthStartDayProvider = NotifierProvider<MonthStartDay, int>(
  MonthStartDay.new,
);

class MonthStartDay extends Notifier<int> {
  static const _k = 'month_start_day';

  @override
  int build() =>
      (ref.watch(sharedPreferencesProvider)?.getInt(_k) ?? 1).clamp(1, 28);

  Future<void> set(int day) async {
    state = day.clamp(1, 28);
    await ref.read(sharedPreferencesProvider)?.setInt(_k, state);
  }
}

/// 1 -> "1st", 2 -> "2nd", 23 -> "23rd".
String ordinal(int n) {
  if (n >= 11 && n <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}
