import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../budgets/data/budget_repository.dart';
import '../transactions/data/entry_repository.dart';
import '../../app/theme/theme_controller.dart';
import '../accounts/data/account_balances.dart';
import '../accounts/data/account_repository.dart';
import 'services/cash_flow_forecast.dart';
import 'services/forecast_engine.dart';
import 'services/historical_comparison_engine.dart';
import 'widgets/analytics_panel.dart';
import 'widgets/forecast_year_cards.dart';

/// Forecast: the next 12 months (money left each month, a typical month,
/// changes ahead, payments due, "Can we afford it?"), then this month's
/// spending projection, daily allowance and pace.
class ForecastScreen extends ConsumerWidget {
  const ForecastScreen({super.key, this.onConfigureBudget});

  final VoidCallback? onConfigureBudget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final entriesAsync = ref.watch(entriesProvider);
    final allBudgets =
        ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];

    return Scaffold(
      appBar: const InnerAppBar(title: Text('Forecast')),
      body: AppBackground(
        child: entriesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => LoadErrorState(
            title: 'Couldn\'t load the forecast',
            onRetry: () => ref.invalidate(entriesProvider),
          ),
          data: (entries) {
            final history = HistoricalComparisonEngine.buildMonthlyHistory(
              entries,
              allBudgets,
              now: now,
            );
            final year = CashFlowForecast.compute(
              entries: entries,
              accounts: ref.watch(accountsProvider),
              now: now,
              balancesFrom: balancesFrom(ref.watch(sharedPreferencesProvider)),
            );
            final forecast = ForecastEngine.compute(
              entries: entries,
              budgets: allBudgets,
              history: history,
              now: now,
            );

            return SafeArea(
              top: false,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.md,
                  AppSpace.lg,
                  MediaQuery.paddingOf(context).bottom + AppSpace.xl,
                ),
                children: [
                  // 1. This month: single plain-English sentence
                  FadeSlideIn(
                    index: 0,
                    child: _ThisMonthSummaryCard(forecast: forecast, now: now),
                  ),
                  const SizedBox(height: AppSpace.md),

                  // 2. Next 12 months + "How is this worked out?"
                  FadeSlideIn(index: 1, child: YearForecastCard(forecast: year)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => showAppSheet<void>(
                        context: context,
                        builder: (_) => Padding(
                          padding: const EdgeInsets.all(AppSpace.lg),
                          child: TypicalMonthCard(forecast: year),
                        ),
                      ),
                      child: const Text('How is this worked out?'),
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),

                  // 3. Coming up
                  FadeSlideIn(index: 2, child: Next30DaysCard(forecast: year)),
                  const SizedBox(height: AppSpace.md),

                  // 4. Can we afford it?
                  AppButton(
                    label: 'Can we afford it?',
                    icon: AppIcons.walletRounded,
                    variant: AppButtonVariant.tonal,
                    onPressed: () => showAffordSheet(context, year),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ThisMonthSummaryCard extends StatelessWidget {
  const _ThisMonthSummaryCard({required this.forecast, required this.now});

  final MonthForecast forecast;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final endDate = DateFormat('d MMM').format(
      DateTime(now.year, now.month + 1, 0),
    );
    final limit = forecast.budgetLimitPaise;
    final daily = forecast.dailyFlexibleAllowancePaise ?? 0;
    final String message;
    if (limit != null) {
      final left = limit - forecast.projectedMonthEndPaise;
      message = left >= 0
          ? 'On track: about ${Money.format(left)} left by $endDate, ${Money.format(daily)}/day is safe to spend.'
          : 'Tight month: projected ${Money.format(left.abs())} over budget by $endDate at this pace.';
    } else {
      message =
          'Projected spend by $endDate: ${Money.format(forecast.projectedMonthEndPaise)}.';
    }

    return AnalyticsPanel(
      icon: AppIcons.calendarMonthOutlined,
      title: 'This month',
      child: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
      ),
    );
  }
}
