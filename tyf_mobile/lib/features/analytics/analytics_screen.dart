import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../budgets/data/budget_repository.dart';
import '../calendar/data/calendar_month_provider.dart';
import '../categories/data/category_repository.dart';
import '../transactions/data/entry_repository.dart';
import 'analytics_data.dart';
import 'widgets/analytics_breakdown_cards.dart';
import 'widgets/analytics_chart_cards.dart';
import 'widgets/analytics_period_header.dart';
import 'widgets/analytics_summary_cards.dart';

/// Analytics tab: collapsing TopBar, pinned period/range selector, Net
/// Savings, Income/Expense totals, Spending by Category, Income vs Expense,
/// Budget vs Actual, Payment Methods, and Net Savings Trend.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key, this.header});

  /// Optional scrollable top bar (provided by `AppShell` so it collapses
  /// naturally above the pinned period filter tabs).
  final Widget? header;

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  var _period = AnalyticsPeriod.monthly;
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

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(entriesProvider);
    final cats = ref.watch(categorySetProvider);
    final budgets = ref.watch(budgetProgressProvider);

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
                        'Couldn\'t load analytics',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpace.md),
                      AppButton(
                        label: 'Retry',
                        fullWidth: false,
                        height: 40,
                        onPressed: () => ref.invalidate(entriesProvider),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      data: (entries) {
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

        return CustomScrollView(
          slivers: [
            if (widget.header != null) SliverToBoxAdapter(child: widget.header),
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
                MediaQuery.paddingOf(context).bottom + 104,
              ),
              sliver: SliverList.list(
                children: [
                  FadeSlideIn(child: AnalyticsSavingsCard(data: data)),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 1,
                    child: Row(
                      children: [
                        AnalyticsTotalTile(
                          label: 'Total Income',
                          paise: data.income,
                          icon: AppIcons.accountBalanceWalletOutlined,
                          color: FinanceColors.incomeOf(context),
                        ),
                        const SizedBox(width: 10),
                        AnalyticsTotalTile(
                          label: 'Total Expenses',
                          paise: data.expense,
                          icon: AppIcons.receiptLongOutlined,
                          color: FinanceColors.expenseOf(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 2,
                    child: AnalyticsSpendingByCategory(
                      data: data,
                      showAll: _allCategories,
                      onToggleAll: () =>
                          setState(() => _allCategories = !_allCategories),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 3,
                    child: AnalyticsIncomeVsExpense(
                      key: ValueKey(
                        '$_period$_selectedMonth$_selectedYear$_customRange',
                      ),
                      buckets: data.buckets,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 4,
                    child: AnalyticsBudgetVsActual(budgets: budgets),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 5,
                    child: AnalyticsPaymentMethods(data: data),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 6,
                    child: AnalyticsTrendCard(buckets: data.buckets),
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
