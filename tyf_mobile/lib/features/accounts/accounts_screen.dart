import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme/app_theme.dart';
import '../insights/insights_sheet.dart';
import '../../app/shell/top_bar.dart' show hideBalanceProvider;

import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../../core/utils/money.dart';
import '../history/history_screen.dart';
import '../transactions/data/entry_repository.dart';
import '../transactions/data/transaction_options.dart';
import '../transactions/screens/add_transaction_screen.dart';
import 'data/account_balances.dart';
import '../../core/design/app_icons.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../../core/widgets/round_icon_button.dart';
import '../../core/design/palette.dart';

/// Each account's look: tile colour and a short description.
const _accountStyle = <String, (Color, String)>{
  'Cash': (AppPalette.brightBlue, 'Physical cash'),
  'Bank account': (AppPalette.violet, 'UPI, debit card & net banking'),
  'Savings account': (AppPalette.green, 'Money set aside'),
  'Credit card': (AppPalette.orange, 'Card spending to pay back'),
  'Wallet': (AppPalette.purple, 'Paytm, PhonePe & other wallets'),
};

/// Where your money is: each account's balance and the total.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final balances = ref.watch(accountBalancesProvider);
    final total = balances.values.fold(0, (s, v) => s + v);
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
          for (final (i, a) in accounts.indexed) ...[
            FadeSlideIn(
              index: i,
              child: _AccountTile(name: a, paise: balances[a] ?? 0),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const _AccountTile({required this.name, required this.paise});
  final String name;
  final int paise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (color, about) = _accountStyle[name] ?? (scheme.primary, 'Account');
    final isCard = name == 'Credit card';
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
            child: Icon(
              accountIcons[name] ?? AppIcons.accountBalanceOutlined,
              color: color,
              size: 20,
            ),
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
    }
  }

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
            helperText: name == 'Credit card'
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
