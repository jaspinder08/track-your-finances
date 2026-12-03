import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../budgets/data/budget_repository.dart';
import '../../transactions/data/entry_repository.dart';
import '../../transactions/data/transaction_options.dart';
import '../data/account.dart';
import '../../../app/shell/top_bar.dart' show hideBalanceProvider;
import '../../../core/utils/money.dart';
import '../../../core/widgets/option_row.dart';
import '../../accounts/account_balances.dart';
import '../../accounts/accounts_screen.dart';
import '../../reports/report_month_picker.dart';
import '../data/csv_export.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/widgets/inner_app_bar.dart';

/// Local profile, account balances, and exports.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, this.asTab = false});

  /// True when embedded inside [AppShell] (which already provides `TopBar`
  /// and the floating nav bar).
  final bool asTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref
        .watch(accountBalancesProvider)
        .values
        .fold(0, (s, v) => s + v);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localName = ref.watch(localProfileNameProvider);
    final entries = ref.watch(entriesProvider).value ?? const [];
    final budgets = ref.watch(budgetsProvider).value ?? const [];
    final name = localName ?? 'You';
    final count = entries
        .where((e) => !e.isDeleted && e.type != EntryType.goal)
        .length;

    final list = ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, asTab ? 120 : 32),
      children: [
        FadeSlideIn(
          child: AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: scheme.primary.withValues(alpha: 0.15),
                  child: Text(
                    name.characters.first.toUpperCase(),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit name',
                  color: scheme.primary,
                  onPressed: () => _editName(context, ref, localName),
                  icon: const Icon(AppIcons.editOutlined),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeSlideIn(
          index: 1,
          child: Row(
            children: [
              _Stat(value: '$count', label: 'Transactions'),
              const SizedBox(width: 10),
              _Stat(value: '${budgets.length}', label: 'Budgets'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // ── Your money ──
        const OptionSection(
          AppIcons.accountBalanceWalletOutlined,
          'Your Money',
        ),
        OptionRow(
          icon: AppIcons.accountBalanceWalletOutlined,
          color: const Color(0xFF8B7CF6),
          title: 'Accounts',
          subtitle: ref.watch(hideBalanceProvider)
              ? 'Cash, bank, savings, card and wallet'
              : '${Money.format(total.abs())}${total < 0 ? ' overdrawn' : ''} across all accounts',
          onTap: () => Navigator.of(
            context,
          ).push(appPageRoute<void>(const AccountsScreen())),
        ),
        OptionRow(
          icon: AppIcons.visibilityOffOutlined,
          color: const Color(0xFF2EC4C4),
          title: 'Hide balance',
          subtitle: 'Show ₹ • • • • • instead of amounts',
          trailing: Switch(
            value: ref.watch(hideBalanceProvider),
            onChanged: (_) => ref.read(hideBalanceProvider.notifier).toggle(),
          ),
          onTap: () => ref.read(hideBalanceProvider.notifier).toggle(),
        ),
        // ── Your data ──
        const OptionSection(AppIcons.databaseOutlined, 'Your Data'),
        OptionRow(
          icon: AppIcons.downloadRounded,
          color: const Color(0xFF34C77B),
          title: 'Export to CSV',
          subtitle: 'Open in Excel or Google Sheets',
          onTap: () async {
            final all = ref.read(entriesProvider).value ?? const [];
            if (all.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('No transactions to export yet'),
                ),
              );
              return;
            }
            await shareEntriesCsv(all);
          },
        ),
        OptionRow(
          icon: AppIcons.filePdf,
          color: const Color(0xFFF0616D),
          title: 'PDF report',
          subtitle: 'A monthly report to save, print or share',
          onTap: () => pickAndShareReport(context, ref),
        ),
      ],
    );

    if (asTab) return list;
    return Scaffold(
      appBar: const InnerAppBar(title: Text('Profile')),
      body: list,
    );
  }

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final c = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Your name'),
        content: AppTextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          hint: 'Name',
          onFieldSubmitted: (v) => Navigator.pop(d, v),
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
    if (name != null && name.trim().isNotEmpty) {
      await ref.read(localProfileNameProvider.notifier).rename(name);
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: AppCard(
        radius: AppTheme.radius,
        showShadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
