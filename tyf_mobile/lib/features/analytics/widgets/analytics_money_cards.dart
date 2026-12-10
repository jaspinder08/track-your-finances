import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/top_bar.dart' show hideBalanceProvider;
import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../../accounts/data/account.dart';
import '../../accounts/data/account_balances.dart';
import '../../couple/data/members.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/transaction_options.dart';
import 'analytics_panel.dart';

/// Money moved into investment accounts between [start] and [end]
/// (inclusive), e.g. SIPs. Transfers, so never counted as spending.
int investedBetween(
  List<Entry> entries,
  List<Account> accounts,
  DateTime start,
  DateTime end,
) {
  final invest = {
    for (final a in accounts)
      if (a.type == AccountType.investment) a.name,
  };
  final last = DateTime(end.year, end.month, end.day + 1);
  return entries
      .where(
        (e) =>
            !e.isDeleted &&
            e.type == EntryType.transfer &&
            invest.contains(e.data.toAccount) &&
            !invest.contains(e.data.fromAccount) &&
            !e.date.isBefore(start) &&
            e.date.isBefore(last),
      )
      .fold(0, (s, e) => s + e.amountPaise);
}

/// Spending per member between [start] and [end]: (mine, partner's).
(int, int) spendingByMember(
  List<Entry> entries,
  Members members,
  DateTime start,
  DateTime end,
) {
  var mine = 0, theirs = 0;
  final last = DateTime(end.year, end.month, end.day + 1);
  for (final e in entries) {
    if (e.isDeleted || e.type != EntryType.expense) continue;
    if (e.date.isBefore(start) || !e.date.isBefore(last)) continue;
    if (members.belongs(e, members.me!)) {
      mine += e.amountPaise;
    } else {
      theirs += e.amountPaise;
    }
  }
  return (mine, theirs);
}

/// Everyone / Mine / partner, shown once a partner has joined.
class MemberSwitch extends ConsumerWidget {
  const MemberSwitch({super.key, required this.value, required this.onChanged});

  /// Member id, or null for everyone.
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider);
    if (!members.shared) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      children: [
        for (final (label, id) in [
          ('Everyone', null),
          ('Mine', members.me),
          (members.names[members.partner] ?? 'Partner', members.partner),
        ])
          // Same chip look as the add sheet's pickers.
          ChoiceChip(
            label: Text(label),
            selected: value == id,
            onSelected: (_) => onChanged(id),
            showCheckmark: false,
            selectedColor: scheme.primary.withValues(alpha: 0.14),
            labelStyle: TextStyle(
              fontWeight: value == id ? FontWeight.w600 : FontWeight.w500,
              color: value == id ? scheme.primary : scheme.onSurface,
            ),
            side: BorderSide(
              color: value == id ? scheme.primary : scheme.outlineVariant,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
      ],
    );
  }
}

/// Net worth with what it's made of: investments, goal money and debts.
/// Balances as of today, for the household. "Available to spend" isn't
/// repeated here: it's the balance in the header. Hidden when there's
/// nothing beyond that balance to show.
class NetWorthPanel extends ConsumerWidget {
  const NetWorthPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(moneySummaryProvider);
    final owed = m.cardDue + m.loansOwed;
    if (m.invested == 0 && m.reserved == 0 && owed == 0) {
      return const SizedBox.shrink();
    }
    final hidden = ref.watch(hideBalanceProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String amount(int paise) => hidden
        ? '₹ •••'
        : '${paise < 0 ? '−' : ''}${Money.format(paise.abs())}';
    Widget metricTile(String label, int paise, Color dotColor, {Color? valueColor}) =>
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm + 4,
            vertical: AppSpace.sm + 2,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: scheme.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                amount(paise),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );

    final tiles = <Widget>[
      if (m.invested != 0)
        metricTile('Invested', m.invested, FinanceColors.incomeOf(context)),
      if (m.reserved != 0)
        metricTile('Goals', m.reserved, scheme.primary),
      if (owed != 0)
        metricTile(
          'Owed',
          -owed,
          FinanceColors.expenseOf(context),
          valueColor: FinanceColors.expenseOf(context),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: AnalyticsPanel(
        icon: AppIcons.accountBalanceOutlined,
        title: 'Net worth',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Assets minus liabilities · Today',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              amount(m.netWorth),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (tiles.isNotEmpty) ...[
              const SizedBox(height: AppSpace.md),
              Row(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpace.sm),
                    Expanded(child: tiles[i]),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Couple Mode: each partner's share of the period's spending.
class WhoSpentCard extends ConsumerWidget {
  const WhoSpentCard({
    super.key,
    required this.entries,
    required this.start,
    required this.end,
  });
  final List<Entry> entries;
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider);
    if (!members.shared) return const SizedBox.shrink();
    final (mine, theirs) = spendingByMember(entries, members, start, end);
    final total = mine + theirs;
    if (total == 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final you = theme.colorScheme.primary;
    const them = AppPalette.amber;
    final partner = members.names[members.partner] ?? 'Partner';
    Widget legend(Color c, String label, int paise) =>
        AnalyticsLegend(c, '$label · ${Money.format(paise)}');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: AnalyticsPanel(
      icon: AppIcons.usersRounded,
      title: 'Who spent',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  if (mine > 0)
                    Expanded(flex: mine, child: ColoredBox(color: you)),
                  if (theirs > 0)
                    Expanded(
                      flex: theirs,
                      child: const ColoredBox(color: them),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.lg,
            runSpacing: 4,
            children: [
              legend(you, 'You', mine),
              legend(them, partner, theirs),
            ],
          ),
        ],
      ),
    ),
    );
  }
}
