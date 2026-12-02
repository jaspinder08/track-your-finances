import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../categories/screens/categories_screen.dart';
import '../../history/history_screen.dart';
import '../data/budget_repository.dart';
import 'budget_progress_bar.dart';
import 'budget_sheet.dart';

class BudgetCategoryGroup extends StatelessWidget {
  const BudgetCategoryGroup({
    super.key,
    required this.progress,
    required this.totalLimitPaise,
  });

  final List<BudgetProgress> progress;
  final int totalLimitPaise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allocated = progress.fold(0, (s, p) => s + p.budget.limitPaise);
    final unallocated = totalLimitPaise - allocated;
    final allocationText = progress.isEmpty
        ? '${Money.format(totalLimitPaise)} unallocated'
        : unallocated > 0
        ? '${Money.format(allocated)} allocated of ${Money.format(totalLimitPaise)} · ${Money.format(unallocated)} unallocated'
        : '${Money.format(allocated)} allocated of ${Money.format(totalLimitPaise)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        AppIcons.gridViewRounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          'Category Budgets',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    allocationText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            if (progress.isNotEmpty)
              AppButton(
                label: 'Manage',
                icon: AppIcons.settingsOutlined,
                variant: AppButtonVariant.text,
                fullWidth: false,
                height: 36,
                onPressed: () => Navigator.of(
                  context,
                ).push(appPageRoute<void>(const CategoriesScreen())),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        if (progress.isEmpty)
          AppCard(
            radius: AppTheme.radius,
            showShadow: false,
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No category budgets yet',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Optionally split your monthly budget into category limits. Unallocated funds (${Money.format(totalLimitPaise)}) remain available.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          for (final (i, p) in progress.indexed) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            _CategoryBudgetRow(p: p),
          ],
        const SizedBox(height: AppSpace.sm),
        AppCard(
          radius: AppTheme.radius,
          showShadow: false,
          onTap: () => showBudgetSheet(context),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: 12,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(AppIcons.addRounded, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'Add category budget',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryBudgetRow extends StatelessWidget {
  const _CategoryBudgetRow({required this.p});
  final BudgetProgress p;

  Future<void> _openActions(BuildContext context) async {
    final name = p.budget.category;
    final action = await showAppSheet<String>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            0,
            AppSpace.lg,
            AppSpace.xl + MediaQuery.paddingOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CategoryTile(
                    name: name,
                    glyph: p.option?.emoji ?? '💸',
                    size: 40,
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${Money.format(p.spentPaise)} of ${Money.format(p.budget.limitPaise)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                onTap: () => Navigator.of(ctx).pop('edit'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(AppIcons.editOutlined, size: 20, color: scheme.primary),
                    const SizedBox(width: AppSpace.md),
                    const Expanded(child: Text('Edit category budget')),
                    Icon(
                      AppIcons.chevronRightRounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              AppCard(
                radius: AppTheme.radius,
                showShadow: false,
                onTap: () => Navigator.of(ctx).pop('tx'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(
                      AppIcons.receiptLongOutlined,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpace.md),
                    const Expanded(child: Text('View transactions')),
                    Icon(
                      AppIcons.chevronRightRounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      await showBudgetSheet(context, category: name);
    } else if (action == 'tx') {
      await Navigator.of(
        context,
      ).push(appPageRoute<void>(HistoryScreen(category: name)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = budgetColor(context, p.ratio);
    final name = p.budget.category;
    final pct = (p.ratio * 100).round();
    final remaining = p.leftPaise;

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      onTap: () => _openActions(context),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CategoryTile(name: name, glyph: p.option?.emoji ?? '💸', size: 34),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      remaining >= 0
                          ? '${Money.format(remaining)} left'
                          : '${Money.format(remaining.abs())} over budget',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: remaining >= 0
                            ? scheme.onSurface
                            : FinanceColors.expenseOf(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${Money.format(p.spentPaise)} of ${Money.format(p.budget.limitPaise)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: p.isOver
                            ? FinanceColors.expenseOf(context)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                BudgetProgressBar(ratio: p.ratio, color: color, height: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
