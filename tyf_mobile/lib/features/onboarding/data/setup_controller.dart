import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/theme_controller.dart';
import '../../account/data/account.dart';
import '../../accounts/account_balances.dart';
import '../../budgets/data/budget_repository.dart';
import '../../categories/data/category_repository.dart';
import '../../transactions/data/entry_repository.dart';
import 'setup_prefs.dart';

/// Encapsulates persistence and domain operations for the multi-step
/// [SetupFlow], keeping UI widgets presentation-only.
class SetupController extends Notifier<void> {
  @override
  void build() {}

  Future<void> setStep(int step) async {
    await ref.read(sharedPreferencesProvider)?.setInt(SetupKeys.step, step);
  }

  Future<void> markDone() async {
    await ref.read(sharedPreferencesProvider)?.setBool(SetupKeys.done, true);
  }

  Future<void> saveName(String name) =>
      ref.read(accountProvider.notifier).rename(name);

  Future<void> saveAccounts({
    required List<String> orderedAccounts,
    required Set<String> picked,
    required Map<String, int> balancesRupees,
  }) async {
    await ref.read(sharedPreferencesProvider)?.setStringList(
      SetupKeys.accounts,
      [
        for (final account in orderedAccounts)
          if (picked.contains(account)) account,
      ],
    );
    final now = DateTime.now();
    final notifier = ref.read(entriesProvider.notifier);
    final balances = accountBalances(
      await ref.read(entriesProvider.future),
      now,
    );
    for (final account in orderedAccounts) {
      final typed = (balancesRupees[account] ?? 0) * 100;
      var target = picked.contains(account) ? typed : 0;
      // A card balance is money owed.
      if (account == 'Credit card') target = -target;
      final draft = adjustmentFor(
        account,
        balances[account] ?? 0,
        target,
        now,
      );
      if (draft != null) await notifier.add(draft);
    }
  }

  Future<void> saveBudget({
    required int totalRupees,
    required Map<String, double> split,
    required Iterable<String> allDefaultKeys,
  }) async {
    await ref.read(categoriesProvider.future); // creates the defaults
    final budgets = ref.read(budgetsProvider.notifier);
    final existing = await ref.read(budgetsProvider.future);
    for (final name in allDefaultKeys) {
      final share = split[name];
      if (totalRupees > 0 && share != null) {
        await budgets.save(
          CategoryBudget(
            category: name,
            limitPaise: (totalRupees * share).round() * 100,
          ),
        );
      } else if (existing.any((b) => b.category == name)) {
        await budgets.remove(name);
      }
    }
    await ref
        .read(sharedPreferencesProvider)
        ?.setInt(
          SetupKeys.budgetTotal,
          totalRupees > 0 && split.isNotEmpty ? totalRupees * 100 : 0,
        );
  }
}

final setupControllerProvider = NotifierProvider<SetupController, void>(
  SetupController.new,
);
