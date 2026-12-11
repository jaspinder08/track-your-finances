import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/features.dart';
import '../budgets/data/budget_repository.dart';
import '../budgets/widgets/monthly_budget_sheet.dart';
import '../budgets/widgets/budget_sheet.dart';
import '../calendar/data/calendar_month_provider.dart';
import '../categories/data/category_repository.dart';
import '../transactions/data/entry_repository.dart';
import 'data/analytics_data.dart';
import 'forecast_screen.dart';
import 'services/historical_comparison_engine.dart';
import 'widgets/analytics_breakdown_cards.dart';
import 'widgets/analytics_history_cards.dart';
import 'widgets/analytics_money_cards.dart';
import '../couple/data/members.dart';
import 'widgets/analytics_period_header.dart';
import 'widgets/analytics_summary_cards.dart';

/// Analytics tab: collapsing TopBar, title + Forecast action, compact pinned
/// reporting-period selector, and unified historical + current analysis.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({
    super.key,
    this.header,
    this.showForecast = kForecastEnabled,
  });

  /// Shows the Spending | Forecast switch (off in MVP 1; see
  /// [kForecastEnabled]).
  final bool showForecast;

  /// Optional scrollable top bar (provided by `AppShell` so it collapses
  /// naturally above the pinned period selector).
  final Widget? header;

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

  /// Spending (looking back) or Forecast (are we okay?).
  bool _forecast = false;

  /// Sets the monthly total or a category budget for the month shown.
  Future<void> _editBudgets() async {
    ref.read(budgetSelectedMonthProvider.notifier).setMonth(_selectedMonth);
    final choice = await showAppSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(AppIcons.walletRounded),
              title: const Text('Monthly budget'),
              subtitle: const Text('One limit for all spending'),
              onTap: () => Navigator.pop(c, 'month'),
            ),
            ListTile(
              leading: const Icon(AppIcons.pieChartOutlineRounded),
              title: const Text('Category budget'),
              subtitle: const Text('A limit for one category'),
              onTap: () => Navigator.pop(c, 'category'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'month') {
      await showMonthlyBudgetSheet(
        context,
        overview: ref.read(budgetOverviewProvider),
      );
    } else {
      await showBudgetSheet(context);
    }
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

        // This month's budgets, with what's been spent against them.
        final resolved = resolveMonthBudgets(allBudgets, _selectedMonth);
        final spent = {for (final c in data.categories) c.name: c.paise};
        final budgetProgress = [
          for (final b in resolved.categories)
            BudgetProgress(
              b,
              spent[b.category] ?? 0,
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
              child: _AnalyticsTitleHeader(
                forecast: _forecast,
                onChanged: widget.showForecast
                    ? (f) => setState(() => _forecast = f)
                    : null,
              ),
            ),
            if (_forecast)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.sm,
                  AppSpace.lg,
                  MediaQuery.paddingOf(context).bottom + 112,
                ),
                sliver: const SliverToBoxAdapter(child: ForecastView()),
              ),
            if (!_forecast)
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
            if (!_forecast)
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
                    // 1. Summary: money in, money out, saved & invested, vs last month
                    FadeSlideIn(
                      index: 0,
                      child: AnalyticsFinancialSummaryCard(
                        data: data,
                        savedPaise: savedBetween(
                          entries,
                          data.rangeStart,
                          data.effectiveEndInclusive,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),

                    // 2. Spending by category (tap to drill in)
                    FadeSlideIn(
                      index: 1,
                      child: AnalyticsSpendingByCategory(
                        data: data,
                        showAll: _allCategories,
                        onToggleAll: () =>
                            setState(() => _allCategories = !_allCategories),
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),

                    // 3. Budgets for the month (set and edit here)
                    if (_period == AnalyticsPeriod.monthly) ...[
                      FadeSlideIn(
                        index: 2,
                        child: AnalyticsBudgetVsActual(
                          budgets: budgetProgress,
                          overallLimitPaise: resolved.overall?.limitPaise,
                          actualExpensePaise: data.expense,
                          onConfigureBudget: _editBudgets,
                          onEditBudget: (c) {
                            ref
                                .read(budgetSelectedMonthProvider.notifier)
                                .setMonth(_selectedMonth);
                            showBudgetSheet(context, category: c);
                          },
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                    ],

                    // 4. Monthly history (single trend chart)
                    FadeSlideIn(
                      index: 2,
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

                    // 5. Who spent (Couple Mode only)
                    if (member == null)
                      WhoSpentCard(
                        entries: all,
                        start: data.rangeStart,
                        end: data.effectiveEndInclusive,
                      ),

                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// "Analytics" with the Spending | Forecast switch.
class _AnalyticsTitleHeader extends StatelessWidget {
  const _AnalyticsTitleHeader({
    required this.forecast,
    required this.onChanged,
  });
  final bool forecast;

  /// Null hides the Spending | Forecast switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, 4, AppSpace.lg, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Analytics',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (onChanged != null) ...[
            const SizedBox(height: AppSpace.sm),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Spending')),
                ButtonSegment(value: true, label: Text('Forecast')),
              ],
              selected: {forecast},
              onSelectionChanged: (s) => onChanged!(s.first),
            ),
          ],
        ],
      ),
    );
  }
}
