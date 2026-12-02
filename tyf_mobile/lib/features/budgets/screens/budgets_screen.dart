import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../../calendar/data/calendar_month_provider.dart';
import '../../transactions/data/entry_repository.dart';
import '../data/budget_repository.dart';
import '../widgets/budget_category_group.dart';
import '../widgets/budget_summary_card.dart';
import '../widgets/monthly_budget_sheet.dart';
import '../widgets/unbudgeted_spending_card.dart';

/// Budgets tab.
class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key, this.header});

  /// Optional scrollable top bar (provided by `AppShell` so it collapses
  /// naturally above the pinned month & edit row).
  final Widget? header;

  @override
  Widget build(BuildContext context) => BudgetsView(header: header);
}

/// Collapsing TopBar, pinned month + Edit row, compact monthly summary card,
/// grouped category budgets card, and actionable unbudgeted spending list.
class BudgetsView extends ConsumerWidget {
  const BudgetsView({super.key, this.header});

  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetsAsync = ref.watch(budgetsProvider);
    final entriesAsync = ref.watch(entriesProvider);

    if (budgetsAsync.isLoading || entriesAsync.isLoading) {
      return Column(
        children: [
          ?header,
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      );
    }
    if (budgetsAsync.hasError || entriesAsync.hasError) {
      return Column(
        children: [
          ?header,
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: AppCard(
                  showShadow: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.infoOutlineRounded,
                        size: 28,
                        color: FinanceColors.expenseOf(context),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Text(
                        'Couldn\'t load budgets',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppButton(
                        label: 'Retry',
                        fullWidth: false,
                        height: 40,
                        onPressed: () {
                          ref.invalidate(budgetsProvider);
                          ref.invalidate(entriesProvider);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final progress = ref.watch(budgetProgressProvider);
    final overview = ref.watch(budgetOverviewProvider);
    final unbudgeted = ref.watch(unbudgetedSpendProvider);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return CustomScrollView(
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPersistentHeader(
          pinned: true,
          delegate: _MonthBarDelegate(
            month: overview.month,
            hasBudget: overview.hasBudget,
            isCurrentMonth: overview.isCurrentMonth,
            onPrevMonth: () => ref
                .read(budgetSelectedMonthProvider.notifier)
                .setMonth(
                  DateTime(overview.month.year, overview.month.month - 1),
                ),
            onNextMonth: () => ref
                .read(budgetSelectedMonthProvider.notifier)
                .setMonth(
                  DateTime(overview.month.year, overview.month.month + 1),
                ),
            onPickMonth: () => showMonthPickerSheet(
              context,
              selected: overview.month,
              onSelected: ref
                  .read(budgetSelectedMonthProvider.notifier)
                  .setMonth,
            ),
            onEditBudget: () =>
                showMonthlyBudgetSheet(context, overview: overview),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.xs,
            AppSpace.lg,
            MediaQuery.paddingOf(context).bottom + 104,
          ),
          sliver: SliverList.list(
            children: [
              if (!overview.hasBudget) ...[
                _NoMonthBudgetCard(
                  overview: overview,
                  onCreate: () =>
                      showMonthlyBudgetSheet(context, overview: overview),
                  onCopyPrevious: overview.hasPrevMonthBudget
                      ? () => ref
                            .read(budgetsProvider.notifier)
                            .copyFromPreviousMonth(overview.month)
                      : null,
                ),
                if (unbudgeted.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  UnbudgetedSpendingCard(
                    unbudgeted: unbudgeted,
                    totalPaise: overview.unbudgetedPaise,
                    isOverBudget: false,
                  ),
                ],
              ] else ...[
                FadeSlideIn(child: BudgetSummaryCard(overview: overview)),
                const SizedBox(height: 14),
                FadeSlideIn(
                  index: 2,
                  child: BudgetCategoryGroup(
                    progress: progress,
                    totalLimitPaise: overview.limitPaise,
                  ),
                ),
                if (unbudgeted.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  FadeSlideIn(
                    index: 3,
                    child: UnbudgetedSpendingCard(
                      unbudgeted: unbudgeted,
                      totalPaise: overview.unbudgetedPaise,
                      isOverBudget: overview.pace == BudgetPace.overBudget,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _NoMonthBudgetCard extends StatelessWidget {
  const _NoMonthBudgetCard({
    required this.overview,
    required this.onCreate,
    this.onCopyPrevious,
  });

  final BudgetOverview overview;
  final VoidCallback onCreate;
  final VoidCallback? onCopyPrevious;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prevLabel = DateFormat(
      'MMMM y',
    ).format(DateTime(overview.month.year, overview.month.month - 1));
    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: [
          Icon(AppIcons.trackChangesRounded, size: 32, color: scheme.primary),
          const SizedBox(height: AppSpace.sm),
          Text(
            'No budget for this month',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Create a spending limit for ${DateFormat('MMMM y').format(overview.month)} to track your remaining budget and daily allowance.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          AppButton(label: 'Create budget', onPressed: onCreate),
          if (onCopyPrevious != null) ...[
            const SizedBox(height: AppSpace.sm),
            AppButton(
              label: 'Copy from $prevLabel',
              variant: AppButtonVariant.outlined,
              onPressed: onCopyPrevious,
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthBarDelegate extends SliverPersistentHeaderDelegate {
  const _MonthBarDelegate({
    required this.month,
    required this.hasBudget,
    required this.isCurrentMonth,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onPickMonth,
    required this.onEditBudget,
  });

  final DateTime month;
  final bool hasBudget;
  final bool isCurrentMonth;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onPickMonth;
  final VoidCallback onEditBudget;

  @override
  double get minExtent => 52;

  @override
  double get maxExtent => 52;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;
    final canvas = theme.brightness == Brightness.dark
        ? AppBackground.backgroundBase(scheme.primary)
        : AppBackground.lightBackgroundBase(scheme.primary);
    return Container(
      decoration: BoxDecoration(
        color: canvas,
        border: overlapsContent
            ? Border(bottom: BorderSide(color: scheme.cardBorder, width: 0.75))
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, 6, AppSpace.lg, 8),
      alignment: Alignment.center,
      child: SizedBox(
        height: 38,
        child: Row(
          children: [
            _MonthChevronButton(
              icon: AppIcons.chevronLeftRounded,
              tooltip: 'Previous month',
              onTap: onPrevMonth,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.hero),
                onTap: onPickMonth,
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: light ? scheme.surface : scheme.cardFill(0.45),
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    border: Border.all(color: scheme.cardBorder, width: 0.75),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          DateFormat('MMMM y').format(month),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isCurrentMonth) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(
                              alpha: light ? 0.12 : 0.22,
                            ),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            'Current',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        AppIcons.expandMoreRounded,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _MonthChevronButton(
              icon: AppIcons.chevronRightRounded,
              tooltip: 'Next month',
              onTap: onNextMonth,
            ),
            const SizedBox(width: 6),
            AppButton(
              label: hasBudget ? 'Edit' : 'Create',
              icon: hasBudget ? AppIcons.editOutlined : AppIcons.addRounded,
              variant: AppButtonVariant.text,
              fullWidth: false,
              height: 38,
              onPressed: onEditBudget,
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_MonthBarDelegate old) =>
      old.month != month ||
      old.hasBudget != hasBudget ||
      old.isCurrentMonth != isCurrentMonth;
}

class _MonthChevronButton extends StatelessWidget {
  const _MonthChevronButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: scheme.isLight ? scheme.surface : scheme.cardFill(0.45),
            shape: BoxShape.circle,
            border: Border.all(color: scheme.cardBorder, width: 0.75),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 18, color: scheme.onSurface),
        ),
      ),
    );
  }
}
