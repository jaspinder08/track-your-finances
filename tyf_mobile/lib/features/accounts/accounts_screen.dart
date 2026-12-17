import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme/app_theme.dart';
import '../insights/insights_sheet.dart';
import '../../app/shell/top_bar.dart' show hideBalanceProvider;

import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/utils/money.dart';
import '../analytics/widgets/analytics_money_cards.dart' show NetWorthPanel;
import '../history/history_screen.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/screens/add_transaction_screen.dart';
import 'data/account.dart';
import 'data/account_balances.dart';
import '../couple/data/members.dart';
import 'data/account_repository.dart';
import 'review_old_entries_screen.dart';
import 'widgets/account_editor.dart';
import '../../core/design/app_icons.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/round_icon_button.dart';

/// Where your money is: each account's balance and the total.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final balances = ref.watch(accountBalancesProvider);
    final list = ref.watch(accountsProvider);
    final total = ref.watch(totalBalanceProvider);
    final pending = ref.watch(pendingReclassificationsProvider).length;
    final members = ref.watch(membersProvider);
    final hidden = ref.watch(hideBalanceProvider);
    final balanceText = hidden
        ? '₹ • • • • •'
        : '${total < 0 ? '−' : ''}${Money.format(total.abs())}';

    return Scaffold(
      appBar: InnerAppBar(
        title: GestureDetector(
          onTap: () => ref.read(hideBalanceProvider.notifier).toggle(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Accounts',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    balanceText,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    hidden
                        ? AppIcons.visibilityOffOutlined
                        : AppIcons.visibilityOutlined,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          RoundIconButton(
            tooltip: 'View Insights',
            onPressed: () => showInsightsSheet(
              context,
              onOpenReports: () => Navigator.maybePop(context),
            ),
            icon: AppIcons.barChartRounded,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'accounts-add',
        tooltip: 'Add a transaction',
        elevation: 0,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const CircleBorder(),
        onPressed: () => showAddTransactionScreen(context),
        child: const Icon(AppIcons.addRounded, size: 28),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          const NetWorthPanel(),
          if (pending > 0) ...[
            AppCard(
              showShadow: false,
              onTap: () => Navigator.of(
                context,
              ).push(appPageRoute<void>(const ReviewOldEntriesScreen())),
              child: Row(
                children: [
                  Icon(AppIcons.tuneRounded, color: scheme.primary),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Text(
                      'Review $pending old ${pending == 1 ? 'entry' : 'entries'} '
                      '(SIPs and card bills)',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Icon(
                    AppIcons.chevronRightRounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          // Couple Mode: whose money is where.
          if (members.shared) ...[
            _OwnerTotals(list: list, balances: balances, members: members),
            const SizedBox(height: 10),
          ],
          for (final (i, a) in list.indexed) ...[
            FadeSlideIn(
              index: i,
              child: _AccountTile(account: a, paise: balances[a.name] ?? 0),
            ),
            const SizedBox(height: 10),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => showAccountEditor(context, ref),
              icon: const Icon(AppIcons.addRounded),
              label: const Text('Add account'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const _AccountTile({required this.account, required this.paise});
  final Account account;
  final int paise;

  String get name => account.name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = account.type.color;
    final members = ref.watch(membersProvider);
    final whose = !members.shared
        ? null
        : account.owner == null
        ? 'Joint'
        : account.owner == members.me
        ? 'Yours'
        : '${members.names[account.owner] ?? 'Partner'}’s';
    final about = whose == null
        ? account.type.description
        : '$whose · ${account.type.label}';
    final isCard = account.type.isLiability;
    final hidden = ref.watch(hideBalanceProvider);
    final label = hidden
        ? '₹ •••'
        : paise < 0
        ? (isCard ? '${Money.format(-paise)} owed' : '−${Money.format(-paise)}')
        : Money.format(paise);
    final valueColor = paise < 0 && !isCard && !hidden
        ? FinanceColors.expenseOf(context)
        : scheme.onSurface;

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      onTap: () => _actions(context, ref),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 12,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              color: color.withValues(alpha: 0.12),
            ),
            child: Icon(account.type.icon, color: color, size: 20),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  about,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            AppIcons.chevronRightRounded,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final entries = ref.read(entriesProvider).value ?? const [];
    final inUse = paise != 0 || entries.any((e) => entryTouches(e, name));
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.receiptLongOutlined),
              title: const Text('See transactions'),
              onTap: () => Navigator.pop(c, 'see'),
            ),
            ListTile(
              leading: const Icon(AppIcons.editOutlined),
              title: const Text('Set current balance'),
              subtitle: const Text('Match what your bank or wallet shows'),
              onTap: () => Navigator.pop(c, 'set'),
            ),
            ListTile(
              leading: const Icon(AppIcons.tuneRounded),
              title: const Text('Edit account'),
              subtitle: const Text('Name and type'),
              onTap: () => Navigator.pop(c, 'edit'),
            ),
            if (!inUse)
              ListTile(
                leading: const Icon(AppIcons.deleteOutlineRounded),
                title: const Text('Remove account'),
                onTap: () => Navigator.pop(c, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (choice == 'see') {
      await Navigator.of(
        context,
      ).push(appPageRoute<void>(HistoryScreen(account: name)));
    } else if (choice == 'set') {
      await _setBalance(context, ref);
    } else if (choice == 'edit') {
      await showAccountEditor(context, ref, existing: account);
    } else if (choice == 'remove') {
      await ref.read(accountsNotifierProvider.notifier).remove(account.id);
    }
  }

  bool get isLiability => account.type.isLiability;

  Future<void> _setBalance(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('$name balance'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d{0,2}')),
          ],
          decoration: InputDecoration(
            prefixText: '₹ ',
            hintText: '0',
            helperText: isLiability
                ? 'Use a minus for what you owe, e.g. -4500'
                : 'What it shows today',
          ),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final rupees = double.tryParse(value ?? '');
    if (rupees == null) return;
    final draft = adjustmentFor(
      name,
      paise,
      (rupees * 100).round(),
      DateTime.now(),
    );
    if (draft != null) await ref.read(entriesProvider.notifier).add(draft);
  }
}

/// Yours / partner's / joint balances, from each account's "Belongs to".
class _OwnerTotals extends ConsumerWidget {
  const _OwnerTotals({
    required this.list,
    required this.balances,
    required this.members,
  });
  final List<Account> list;
  final Map<String, int> balances;
  final Members members;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hidden = ref.watch(hideBalanceProvider);
    int sum(bool Function(Account) test) =>
        list.where(test).fold(0, (s, a) => s + (balances[a.name] ?? 0));
    final cols = [
      ('Yours', sum((a) => a.owner == members.me)),
      (
        members.names[members.partner] ?? 'Partner',
        sum((a) => a.owner != null && a.owner != members.me),
      ),
      ('Joint', sum((a) => a.owner == null)),
    ];
    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 12,
      ),
      child: Row(
        children: [
          for (final (label, paise) in cols)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    hidden
                        ? '₹ •••'
                        : '${paise < 0 ? '−' : ''}${Money.format(paise.abs())}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
