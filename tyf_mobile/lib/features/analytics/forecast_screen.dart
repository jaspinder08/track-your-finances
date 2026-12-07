import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/design.dart';
import '../../core/widgets/inner_app_bar.dart';
import '../budgets/data/budget_repository.dart';
import '../transactions/data/entry_repository.dart';
import 'services/forecast_engine.dart';
import 'services/historical_comparison_engine.dart';
import 'widgets/analytics_forecast_cards.dart';

/// Dedicated Forecast page showing current-month spending projections,
/// daily budget allowance, spending pace, and upcoming commitments.
/// Does not display historical reporting-period controls.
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
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: AppButton(
                label: 'Retry',
                fullWidth: false,
                onPressed: () => ref.invalidate(entriesProvider),
              ),
            ),
          ),
          data: (entries) {
            final history = HistoricalComparisonEngine.buildMonthlyHistory(
              entries,
              allBudgets,
              now: now,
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
                  Text(
                    'Current period · ${DateFormat('MMMM yyyy').format(now)}',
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
                  const SizedBox(height: AppSpace.md),
                  FadeSlideIn(
                    index: 3,
                    child: UpcomingCommitmentsCard(forecast: forecast),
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
