import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_icons.dart';
import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../budgets/data/budget_repository.dart';
import '../transactions/data/entry_repository.dart';
import '../../app/theme/theme_controller.dart';
import '../accounts/data/account_balances.dart';
import '../accounts/data/account_repository.dart';
import 'services/cash_flow_forecast.dart';
import 'services/forecast_engine.dart';
import 'services/historical_comparison_engine.dart';
import 'widgets/analytics_forecast_cards.dart';
import 'widgets/forecast_year_cards.dart';

/// Forecast: the next 12 months (money left each month, a typical month,
/// changes ahead, payments due, "Can we afford it?"), then this month's
/// spending projection, daily allowance and pace.
class ForecastScreen extends ConsumerWidget {
  const ForecastScreen({super.key, this.onConfigureBudget});

  final VoidCallback? onConfigureBudget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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

            void openBudgets() {
              Navigator.of(context).pop();
              onConfigureBudget?.call();
            }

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
                  FadeSlideIn(child: YearForecastCard(forecast: year)),
                  const SizedBox(height: AppSpace.md),
                  AppButton(
                    label: 'Can we afford it?',
                    icon: AppIcons.walletRounded,
                    variant: AppButtonVariant.tonal,
                    onPressed: () => showAffordSheet(context, year),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(index: 1, child: Next30DaysCard(forecast: year)),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 2,
                    child: TypicalMonthCard(forecast: year),
                  ),
                  if (year.events.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.md),
                    FadeSlideIn(
                      index: 3,
                      child: ChangesAheadCard(forecast: year),
                    ),
                  ],
                  const SizedBox(height: AppSpace.xl),
                  Text(
                    'This month · ${DateFormat('MMMM yyyy').format(now)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  FadeSlideIn(
                    child: EndOfMonthForecastCard(forecast: forecast),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 1,
                    child: DailyAllowanceCard(
                      forecast: forecast,
                      onConfigureBudget: onConfigureBudget != null
                          ? openBudgets
                          : null,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 2,
                    child: SpendingPaceCard(
                      forecast: forecast,
                      onConfigureBudget: onConfigureBudget != null
                          ? openBudgets
                          : null,
                    ),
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
