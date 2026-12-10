import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/navigation/page_route.dart';
import '../budgets/data/budget_repository.dart';
import '../calendar/data/calendar_month_provider.dart';
import '../categories/data/category_repository.dart';
import '../transactions/data/entry_repository.dart';
import 'data/analytics_data.dart';
import 'forecast_screen.dart';
import 'services/historical_comparison_engine.dart';
import 'widgets/analytics_breakdown_cards.dart';
import 'widgets/analytics_chart_cards.dart';
import 'widgets/analytics_history_cards.dart';
import 'widgets/analytics_money_cards.dart';
import '../accounts/data/account_repository.dart';
import '../couple/data/members.dart';
import 'widgets/analytics_period_header.dart';
import 'widgets/analytics_summary_cards.dart';

/// Analytics tab: collapsing TopBar, title + Forecast action, compact pinned
/// reporting-period selector, and unified historical + current analysis.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key, this.header, this.onOpenBudgets});

  /// Optional scrollable top bar (provided by `AppShell` so it collapses
  /// naturally above the pinned period selector).
  final Widget? header;
  final VoidCallback? onOpenBudgets;

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  var _period = AnalyticsPeriod.monthly;

  /// Couple Mode filter: a member id, or null for everyone.
  String? _member;
  late DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  late int _selectedYear = DateTime.now().year;
  DateTimeRange? _customRange;
  bool _allCategories = false;
  bool _showMoreCharts = false;
  ComparisonBenchmark _benchmark = ComparisonBenchmark.previousMonth;
  DateTime? _customBenchmarkMonth;

  DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    if (next.isAfter(_currentMonth)) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedMonth = next);
  }

  Future<void> _pickMonth() async {
    await showMonthPickerSheet(
      context,
      selected: _selectedMonth,
      onSelected: (picked) {
        final m = DateTime(picked.year, picked.month);
        final clamped = m.isAfter(_currentMonth) ? _currentMonth : m;
        setState(() => _selectedMonth = clamped);
      },
    );
  }

  Future<void> _pickYear(List<int> years) async {
    final picked = await showAnalyticsYearSheet(
      context,
      years: years,
      selectedYear: _selectedYear,
    );
    if (picked != null && mounted) {
      setState(() => _selectedYear = picked);
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final picked = await showAnalyticsCustomRangeSheet(
      context,
      initialStart: _customRange?.start ?? DateTime(now.year, now.month, 1),
      initialEnd: _customRange?.end ?? today,
      maxDate: today,
    );
    if (picked != null && mounted) {
      setState(() => _customRange = picked);
    }
  }

  void _openForecast() {
    Navigator.of(context).push(
      appPageRoute<void>(
        ForecastScreen(onConfigureBudget: widget.onOpenBudgets),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(entriesProvider);
    final cats = ref.watch(categorySetProvider);
    final allBudgets =
        ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];

    return entriesAsync.when(
      loading: () => Column(
        children: [
          ?widget.header,
          const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      ),
      error: (err, _) => Column(
        children: [
          ?widget.header,
          Expanded(
            child: LoadErrorState(
              title: 'Couldn\'t load analytics',
              onRetry: () => ref.invalidate(entriesProvider),
            ),
          ),
        ],
      ),
      data: (all) {
        // Couple Mode: Everyone, Mine or the partner's entries.
        final members = ref.watch(membersProvider);
        final member = members.shared ? _member : null;
        final entries = member == null
            ? all
            : [
                for (final e in all)
                  if (members.belongs(e, member)) e,
              ];
        final years = AnalyticsData.availableYears(entries);
        final data = AnalyticsData.compute(
          entries,
          _period,
          selectedMonth: _selectedMonth,
          selectedYear: _selectedYear,
          customRange: _customRange,
          emojiFor: cats.emojiFor,
        );
        final isCurrentMonth =
            _selectedMonth.year == _currentMonth.year &&
            _selectedMonth.month == _currentMonth.month;

        final resolvedBudgets = resolveMonthBudgets(allBudgets, _selectedMonth);
        final categorySpentMap = {
          for (final c in data.categories) c.name: c.paise,
        };
        final monthBudgetProgress = [
          for (final b in resolvedBudgets.categories)
            BudgetProgress(
              b,
              categorySpentMap[b.category] ?? 0,
              cats.expense.where((o) => o.name == b.category).firstOrNull,
            ),
        ]..sort((a, b) => b.ratio.compareTo(a.ratio));

        final history = HistoricalComparisonEngine.buildMonthlyHistory(
          entries,
          allBudgets,
        );

        return CustomScrollView(
          slivers: [
            if (widget.header != null) SliverToBoxAdapter(child: widget.header),
            SliverToBoxAdapter(
              child: _AnalyticsTitleHeader(onOpenForecast: _openForecast),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: AnalyticsPeriodHeaderDelegate(
                value: _period,
                rangeLabel: data.rangeLabel,
                isCurrentMonth: isCurrentMonth,
                onChanged: (p) {
                  HapticFeedback.selectionClick();
                  setState(() => _period = p);
                  if (p == AnalyticsPeriod.custom && _customRange == null) {
                    _pickCustomRange();
                  }
                },
                onPrevMonth: () => _shiftMonth(-1),
                onNextMonth: isCurrentMonth ? null : () => _shiftMonth(1),
                onPickMonth: _pickMonth,
                onPickYear: () => _pickYear(years),
                onPickCustom: _pickCustomRange,
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.sm,
                AppSpace.lg,
                MediaQuery.paddingOf(context).bottom + 112,
              ),
              sliver: SliverList.list(
                children: [
                  if (members.shared) ...[
                    MemberSwitch(
                      value: member,
                      onChanged: (m) => setState(() => _member = m),
                    ),
                    const SizedBox(height: AppSpace.sm),
                  ],
                  // 3. Financial summary
                  FadeSlideIn(
                    child: AnalyticsFinancialSummaryCard(
                      data: data,
                      investedPaise: investedBetween(
                        entries,
                        ref.watch(accountsProvider),
                        data.rangeStart,
                        data.effectiveEndInclusive,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  // Balances as of today (household-wide).
                  const NetWorthPanel(),
                  if (member == null)
                    WhoSpentCard(
                      entries: all,
                      start: data.rangeStart,
                      end: data.effectiveEndInclusive,
                    ),

                  // 4. Interactive historical financial graph
                  FadeSlideIn(
                    index: 1,
                    child: MonthlyHistoryGraphCard(
                      allHistory: history,
                      selectedMonth: _selectedMonth,
                      onSelectMonth: (m) => setState(() {
                        _selectedMonth = DateTime(m.year, m.month);
                        _period = AnalyticsPeriod.monthly;
                      }),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 5. Month-to-month comparison
                  FadeSlideIn(
                    index: 2,
                    child: SmartComparisonCard(
                      entries: entries,
                      allHistory: history,
                      selectedMonth: _selectedMonth,
                      benchmark: _benchmark,
                      customMonth: _customBenchmarkMonth,
                      onBenchmarkChanged: (b, custom) => setState(() {
                        _benchmark = b;
                        _customBenchmarkMonth = custom;
                      }),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 6. Spending by category
                  FadeSlideIn(
                    index: 3,
                    child: AnalyticsSpendingByCategory(
                      data: data,
                      showAll: _allCategories,
                      onToggleAll: () =>
                          setState(() => _allCategories = !_allCategories),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 7. Budget vs Actual (month-scoped)
                  if (_period == AnalyticsPeriod.monthly) ...[
                    FadeSlideIn(
                      index: 4,
                      child: AnalyticsBudgetVsActual(
                        budgets: monthBudgetProgress,
                        overallLimitPaise: resolvedBudgets.overall?.limitPaise,
                        actualExpensePaise: data.expense,
                        onConfigureBudget: widget.onOpenBudgets,
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                  ],

                  // 8. Income vs Expenses
                  FadeSlideIn(
                    index: 5,
                    child: AnalyticsIncomeVsExpense(
                      key: ValueKey(
                        '$_period$_selectedMonth$_selectedYear$_customRange',
                      ),
                      buckets: data.buckets,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 9. Payment methods
                  FadeSlideIn(
                    index: 6,
                    child: AnalyticsPaymentMethods(data: data),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 10. Cumulative spending & expandable trend details
                  FadeSlideIn(
                    index: 7,
                    child: CumulativeSpendCard(
                      entries: entries,
                      allHistory: history,
                      selectedMonth: _selectedMonth,
                      benchmark: _benchmark,
                      customMonth: _customBenchmarkMonth,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _showMoreCharts = !_showMoreCharts),
                      icon: AnimatedRotation(
                        turns: _showMoreCharts ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const Icon(AppIcons.expandMoreRounded, size: 18),
                      ),
                      label: Text(
                        _showMoreCharts
                            ? 'Hide net savings trend'
                            : 'Show net savings trend',
                      ),
                    ),
                  ),
                  if (_showMoreCharts) ...[
                    const SizedBox(height: AppSpace.xs),
                    AnalyticsTrendCard(buckets: data.buckets),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AnalyticsTitleHeader extends StatelessWidget {
  const _AnalyticsTitleHeader({required this.onOpenForecast});
  final VoidCallback onOpenForecast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, 4, AppSpace.lg, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Analytics',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: onOpenForecast,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.hero),
              ),
            ),
            icon: Icon(
              AppIcons.showChartRounded,
              size: 16,
              color: scheme.primary,
            ),
            label: Text(
              'Forecast',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
