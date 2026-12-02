import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../categories/data/category_repository.dart';
import '../../history/history_screen.dart';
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              AppIcons.receiptLongOutlined,
              size: 18,
              color: scheme.primary,
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                'Unbudgeted Spending',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              Money.format(totalPaise),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: isOverBudget
                    ? FinanceColors.expenseOf(context)
                    : scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        AppCard(
          radius: AppTheme.radius,
          showShadow: false,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, entry) in unbudgeted.indexed) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 58,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                InkWell(
                  onTap: () => Navigator.of(context).push(
                    appPageRoute<void>(HistoryScreen(category: entry.key)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.lg,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        CategoryTile(
                          name: entry.key,
                          glyph: cats.emojiFor(entry.key) ?? '💸',
                          size: 34,
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${Money.format(entry.value)} spent',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        AppButton(
                          label: 'Set budget',
                          variant: AppButtonVariant.tonal,
                          fullWidth: false,
                          height: 34,
                          radius: AppRadius.md,
                          onPressed: () =>
                              showBudgetSheet(context, category: entry.key),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
