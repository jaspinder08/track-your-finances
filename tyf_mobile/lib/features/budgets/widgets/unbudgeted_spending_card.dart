import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../categories/data/category_repository.dart';
import '../../history/history_screen.dart';
import '../data/budget_repository.dart';
import 'budget_sheet.dart';

class UnbudgetedSpendingCard extends ConsumerWidget {
  const UnbudgetedSpendingCard({
    super.key,
    required this.unbudgeted,
    required this.totalPaise,
    this.isOverBudget = false,
  });

  final List<MapEntry<String, int>> unbudgeted;
  final int totalPaise;
  final bool isOverBudget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (unbudgeted.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cats = ref.watch(categorySetProvider);
    final txCounts = ref.watch(monthCategoryTxCountProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Non Budgeted Categories',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        for (final (i, entry) in unbudgeted.indexed) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          _UnbudgetedRowCard(
            category: entry.key,
            glyph: cats.emojiFor(entry.key) ?? '💸',
            spentPaise: entry.value,
            txCount: txCounts[entry.key] ?? 0,
            onTapCard: () => Navigator.of(context).push(
              appPageRoute<void>(HistoryScreen(category: entry.key)),
            ),
            onSetBudget: () => showBudgetSheet(context, category: entry.key),
            primaryColor: scheme.primary,
          ),
        ],
      ],
    );
  }
}

class _UnbudgetedRowCard extends StatelessWidget {
  const _UnbudgetedRowCard({
    required this.category,
    required this.glyph,
    required this.spentPaise,
    required this.txCount,
    required this.onTapCard,
    required this.onSetBudget,
    required this.primaryColor,
  });

  final String category;
  final String glyph;
  final int spentPaise;
  final int txCount;
  final VoidCallback onTapCard;
  final VoidCallback onSetBudget;
  final Color primaryColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final txLabel = txCount == 1 ? '1 Transaction' : '$txCount Transactions';

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      onTap: onTapCard,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 12,
      ),
      child: Row(
        children: [
          CategoryTile(name: category, glyph: glyph, size: 40),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  txLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                Money.format(spentPaise),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              InkWell(
                onTap: onSetBudget,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Set now',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: primaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        AppIcons.chevronRightRounded,
                        size: 16,
                        color: primaryColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
