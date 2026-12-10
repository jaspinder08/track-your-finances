import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/theme_controller.dart';
import '../../core/design/design.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../backup/backup_controller.dart';
import '../categories/data/category_repository.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/data/transaction_options.dart';
import 'data/account.dart';
import 'data/account_repository.dart';
import 'data/reclassify.dart';

/// Set once the review is finished (or skipped), so it isn't offered again.
const kV8ReviewDone = 'v8_review_done';

/// Old entries the v8 money model would record differently. Empty once the
/// review is done.
final pendingReclassificationsProvider = Provider<List<Reclassification>>((
  ref,
) {
  final prefs = ref.watch(sharedPreferencesProvider);
  // No preferences (tests) or already reviewed: nothing to offer.
  if (prefs == null || (prefs.getBool(kV8ReviewDone) ?? false)) {
    return const [];
  }
  final entries = ref.watch(entriesProvider).value;
  if (entries == null) return const [];
  final found = findReclassifications(entries, ref.watch(accountsProvider));
  // The same empty list every time, so watchers don't rebuild for nothing.
  return found.isEmpty ? const [] : found;
});

/// Lists each suggested change (old SIPs and card bills) to accept or skip.
/// A backup runs before anything changes.
class ReviewOldEntriesScreen extends ConsumerStatefulWidget {
  const ReviewOldEntriesScreen({super.key});

  @override
  ConsumerState<ReviewOldEntriesScreen> createState() =>
      _ReviewOldEntriesScreenState();
}

class _ReviewOldEntriesScreenState
    extends ConsumerState<ReviewOldEntriesScreen> {
  late final List<Reclassification> _items = ref.read(
    pendingReclassificationsProvider,
  );
  late final Set<String> _accepted = {for (final r in _items) r.entry.id};
  bool _saving = false;

  Future<void> _finish({required bool apply}) async {
    setState(() => _saving = true);
    try {
      if (apply && _accepted.isNotEmpty) {
        if (!await _backupFirst()) {
          if (mounted) setState(() => _saving = false);
          return;
        }
        await _apply();
      }
      await ref.read(sharedPreferencesProvider)?.setBool(kV8ReviewDone, true);
      ref.invalidate(pendingReclassificationsProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showErrorDialog(
        context,
        title: 'Couldn’t update your entries',
        error: e,
      );
    }
  }

  /// Runs a backup first. If it fails, asks whether to go on anyway.
  Future<bool> _backupFirst() async {
    try {
      await ref.read(autoBackupServiceProvider).runIfDue(force: true);
      return true;
    } catch (_) {
      if (!mounted) return false;
      final go = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Backup didn’t run'),
          content: const Text(
            'TYF couldn’t make a backup before changing these entries. '
            'Change them anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Change anyway'),
            ),
          ],
        ),
      );
      return go ?? false;
    }
  }

  Future<void> _apply() async {
    final chosen = _items.where((r) => _accepted.contains(r.entry.id));
    final accounts = ref.read(accountsNotifierProvider.notifier);
    final needsInvestment = chosen.any(
      (r) => r.draft.toAccount == defaultInvestmentAccount,
    );
    if (needsInvestment && !accounts.nameTaken(defaultInvestmentAccount)) {
      await accounts.add(
        name: defaultInvestmentAccount,
        type: AccountType.investment,
      );
    }
    final repo = ref.read(entryRepositoryProvider);
    for (final r in chosen) {
      await repo.update(r.entry, r.draft);
    }
    ref.invalidate(entriesProvider);
    await _tidyCategories();
  }

  /// Takes Investment and Bills › Credit Card out of the expense list, so
  /// new SIPs and card bills are added as transfers. Past entries keep
  /// their names.
  Future<void> _tidyCategories() async {
    final cats = ref.read(categoriesProvider.notifier);
    final expense = ref.read(categorySetProvider).expense;
    if (expense.any((c) => c.name == 'Investment')) {
      await cats.remove(CategoryKind.expense, 'Investment');
    }
    final bills = expense.where((c) => c.name == 'Bills').firstOrNull;
    if (bills != null && bills.subcategories.contains('Credit Card')) {
      await cats.replace(
        CategoryKind.expense,
        'Bills',
        CategoryOption(bills.name, bills.emoji, [
          for (final s in bills.subcategories)
            if (s != 'Credit Card') s,
        ]),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = DateFormat('d MMM yyyy');
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Review old entries')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          Text(
            'TYF now records SIPs and investments as money moved into an '
            'investment account, and card bill payments as money moved onto '
            'the card. Card purchases already count as spending, so the '
            'bill no longer counts twice. These entries would change. '
            'Untick any you want to keep as they are.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          for (final r in _items)
            CheckboxListTile(
              value: _accepted.contains(r.entry.id),
              onChanged: _saving
                  ? null
                  : (v) => setState(
                      () => v == true
                          ? _accepted.add(r.entry.id)
                          : _accepted.remove(r.entry.id),
                    ),
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${r.entry.title} · ${Money.format(r.entry.amountPaise)}',
              ),
              subtitle: Text(
                '${date.format(r.entry.date)} · '
                '${r.reason == ReclassifyReason.investment ? 'Investment' : 'Card bill'}: '
                'transfer ${r.draft.fromAccount} → ${r.draft.toAccount}',
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Keep all as is',
                  variant: AppButtonVariant.text,
                  onPressed: _saving ? null : () => _finish(apply: false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  label: 'Change ${_accepted.length}',
                  loading: _saving,
                  onPressed: _saving || _accepted.isEmpty
                      ? null
                      : () => _finish(apply: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
