import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/analytics_data.dart';
import '../services/forecast_engine.dart';
import 'analytics_panel.dart';
import '../../../core/design/palette.dart';

/// End-of-month expense projection with visual trajectory chart (solid actuals,
/// dotted projection, budget reference line, and today marker) plus an
/// expandable calculation breakdown.
class EndOfMonthForecastCard extends StatefulWidget {
  const EndOfMonthForecastCard({super.key, required this.forecast});
  final MonthForecast forecast;

  @override
  State<EndOfMonthForecastCard> createState() => _EndOfMonthForecastCardState();
}

class _EndOfMonthForecastCardState extends State<EndOfMonthForecastCard> {
  bool _showBreakdown = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final forecast = widget.forecast;
    final isInsufficient =
        forecast.sufficiency == ForecastSufficiency.insufficient;
    final isPreliminary =
        forecast.sufficiency == ForecastSufficiency.preliminary;
    final warningColor = theme.brightness == Brightness.light
        ? AppPalette.warningOnLight
        : AppPalette.warning;

    return AnalyticsPanel(
      icon: AppIcons.showChartRounded,
      title: 'End-of-Month Forecast',
      trailing: isPreliminary
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: warningColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                'Preliminary',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: warningColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : null,
      child: isInsufficient
          ? Text(
              forecast.insufficientReason ??
                  'More transaction history is needed before projecting month-end spending.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      Money.format(forecast.projectedMonthEndPaise),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'estimated in ${DateFormat('MMMM').format(forecast.month)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (forecast.projectedBudgetDeltaPaise != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    forecast.projectedBudgetDeltaPaise! >= 0
                        ? '${Money.format(forecast.projectedBudgetDeltaPaise!)} projected under monthly budget'
                        : '${Money.format(-forecast.projectedBudgetDeltaPaise!)} projected over monthly budget',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: forecast.projectedBudgetDeltaPaise! >= 0
                          ? FinanceColors.incomeOf(context)
                          : FinanceColors.expenseOf(context),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
                SizedBox(
                  height: 170,
                  child: CustomPaint(
                    painter: _ForecastTrajectoryPainter(
                      forecast: forecast,
                      primaryColor: scheme.primary,
                      budgetColor: FinanceColors.expenseOf(context),
                      gridColor: scheme.outlineVariant.withValues(alpha: 0.35),
                      textColor: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    AnalyticsLegend(scheme.primary, 'Actual so far'),
                    AnalyticsLegend(
                      scheme.primary.withValues(alpha: 0.65),
                      'Projected path',
                    ),
                    if (forecast.budgetLimitPaise != null)
                      AnalyticsLegend(
                        FinanceColors.expenseOf(context),
                        'Budget (${Money.format(forecast.budgetLimitPaise!)})',
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.md),
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  onTap: () => setState(() => _showBreakdown = !_showBreakdown),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Text(
                          'How this is calculated',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _showBreakdown ? 0.5 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            AppIcons.expandMoreRounded,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showBreakdown) ...[
                  const SizedBox(height: AppSpace.sm),
                  _ForecastLine(
                    label: 'Spent so far (recurring + variable)',
                    amountPaise: forecast.actualTotalPaise,
                  ),
                  const SizedBox(height: 6),
                  _ForecastLine(
                    label: 'Upcoming unpaid recurring',
                    amountPaise: forecast.unpaidUpcomingRecurringPaise,
                  ),
                  const SizedBox(height: 6),
                  _ForecastLine(
                    label:
                        'Estimated variable (${forecast.remainingDays} days left)',
                    amountPaise: forecast.estimatedRemainingVariablePaise,
                  ),
                  if (forecast.unusualOneTimePaise > 0) ...[
                    const SizedBox(height: 6),
                    _ForecastLine(
                      label: 'One-time spikes excluded from run-rate',
                      amountPaise: forecast.unusualOneTimePaise,
                    ),
                  ],
                  if (forecast.assumptions.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.sm),
                    for (final a in forecast.assumptions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '• $a',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ],
              ],
            ),
    );
  }
}

class _ForecastTrajectoryPainter extends CustomPainter {
  _ForecastTrajectoryPainter({
    required this.forecast,
    required this.primaryColor,
    required this.budgetColor,
    required this.gridColor,
    required this.textColor,
  });

  final MonthForecast forecast;
  final Color primaryColor;
  final Color budgetColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 46.0;
    const right = 10.0;
    const top = 14.0;
    const bottom = 24.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;

    var maxPaise = math.max(100, forecast.projectedMonthEndPaise);
    if (forecast.budgetLimitPaise != null &&
        forecast.budgetLimitPaise! > maxPaise) {
      maxPaise = forecast.budgetLimitPaise!;
    }
    final maxAxis = AnalyticsData.niceAxisMax(maxPaise / 100) * 100;

    double yFor(int paise) =>
        top + h * (1 - (paise / maxAxis).clamp(0.0, 1.0));
    double xForDay(int day) {
      final denom = math.max(1, forecast.daysInMonth - 1);
      return left + w * ((day - 1) / denom);
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final frac in [0.0, 0.5, 1.0]) {
      final v = (maxAxis * frac).round();
      final yy = yFor(v);
      canvas.drawLine(
        Offset(left, yy),
        Offset(size.width - right, yy),
        gridPaint,
      );
      paintAnalyticsCanvasText(
        canvas,
        v == 0 ? '₹0' : '₹${AnalyticsData.formatAxisRupees(v / 100)}',
        Offset(left - 6, yy),
        textColor,
        right: true,
        size: 9.5,
      );
    }

    for (final day in [1, 10, 20, forecast.daysInMonth]) {
      paintAnalyticsCanvasText(
        canvas,
        '$day',
        Offset(xForDay(day), size.height - bottom / 2 + 2),
        textColor,
        center: true,
        size: 9.5,
      );
    }

    // Monthly budget horizontal dashed reference line
    if (forecast.budgetLimitPaise != null && forecast.budgetLimitPaise! > 0) {
      final by = yFor(forecast.budgetLimitPaise!);
      final budgetPaint = Paint()
        ..color = budgetColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.4;
      var dx = left;
      while (dx < size.width - right) {
        canvas.drawLine(
          Offset(dx, by),
          Offset(math.min(dx + 5, size.width - right), by),
          budgetPaint,
        );
        dx += 9;
      }
    }

    // Vertical today marker
    final todayX = xForDay(forecast.elapsedDays);
    canvas.drawLine(
      Offset(todayX, top),
      Offset(todayX, top + h),
      Paint()
        ..color = textColor.withValues(alpha: 0.35)
        ..strokeWidth = 1.2,
    );
    paintAnalyticsCanvasText(
      canvas,
      'Today',
      Offset(todayX, top - 7),
      textColor,
      center: true,
      size: 9,
      weight: FontWeight.w600,
    );

    // Solid actual spending line up to today
    if (forecast.actualCumulativeByDay.isNotEmpty) {
      final path = Path();
      for (var i = 0; i < forecast.actualCumulativeByDay.length; i++) {
        final pt = Offset(
          xForDay(i + 1),
          yFor(forecast.actualCumulativeByDay[i]),
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = primaryColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );

      final endPt = Offset(
        xForDay(forecast.actualCumulativeByDay.length),
        yFor(forecast.actualCumulativeByDay.last),
      );
      canvas.drawCircle(endPt, 4, Paint()..color = primaryColor);
    }

    // Dotted future projection line from today to month end
    if (forecast.projectedCumulativeByDay.length > 1) {
      final projPaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.75)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < forecast.projectedCumulativeByDay.length; i++) {
        final d0 = forecast.elapsedDays + i - 1;
        final d1 = forecast.elapsedDays + i;
        final p0 = Offset(
          xForDay(d0),
          yFor(forecast.projectedCumulativeByDay[i - 1]),
        );
        final p1 = Offset(
          xForDay(d1),
          yFor(forecast.projectedCumulativeByDay[i]),
        );
        if (i.isOdd) {
          canvas.drawLine(p0, p1, projPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ForecastTrajectoryPainter o) => o.forecast != forecast;
}

/// Estimated flexible daily spending allowance after reserving unpaid
/// recurring commitments from the configured monthly budget.
class DailyAllowanceCard extends StatelessWidget {
  const DailyAllowanceCard({
    super.key,
    required this.forecast,
    this.onConfigureBudget,
  });

  final MonthForecast forecast;
  final VoidCallback? onConfigureBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allowance = forecast.dailyFlexibleAllowancePaise;
    final remainingBudget = forecast.remainingBudgetPaise;

    return AnalyticsPanel(
      icon: AppIcons.accountBalanceWalletOutlined,
      title: 'Daily Budget Allowance',
      child: allowance == null || remainingBudget == null
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    'Set a monthly budget to calculate a flexible daily spending allowance.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (onConfigureBudget != null) ...[
                  const SizedBox(width: AppSpace.sm),
                  TextButton(
                    onPressed: onConfigureBudget,
                    child: const Text('Budgets'),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${Money.format(allowance)} / day',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: allowance > 0
                            ? FinanceColors.incomeOf(context)
                            : FinanceColors.expenseOf(context),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'for ${forecast.remainingDays} ${forecast.remainingDays == 1 ? 'day' : 'days'} left',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                _ForecastLine(
                  label: 'Remaining monthly budget',
                  amountPaise: remainingBudget,
                ),
                const SizedBox(height: 4),
                _ForecastLine(
                  label: 'Reserved for upcoming recurring bills',
                  amountPaise: forecast.unpaidUpcomingRecurringPaise,
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'Estimate based on your budget and scheduled bills — not a guarantee of overall financial safety.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Current-month spending pace vs elapsed calendar days and monthly budget.
class SpendingPaceCard extends StatelessWidget {
  const SpendingPaceCard({
    super.key,
    required this.forecast,
    this.onConfigureBudget,
  });

  final MonthForecast forecast;
  final VoidCallback? onConfigureBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthPct = (forecast.monthCompletedShare * 100).round();
    final budgetPct = forecast.budgetConsumedShare == null
        ? null
        : (forecast.budgetConsumedShare! * 100).round();

    final (statusLabel, statusColor) = switch (forecast.paceStatus) {
      SpendingPaceStatus.onTrack => (
        'On track',
        FinanceColors.incomeOf(context),
      ),
      SpendingPaceStatus.slower => (
        'Slower than pace',
        FinanceColors.incomeOf(context),
      ),
      SpendingPaceStatus.faster => (
        'Faster than pace',
        FinanceColors.expenseOf(context),
      ),
      SpendingPaceStatus.noBudget => (
        'No monthly budget',
        scheme.onSurfaceVariant,
      ),
    };

    return AnalyticsPanel(
      icon: AppIcons.trackChangesRounded,
      title: 'Spending Pace',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          statusLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            color: statusColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PaceBar(
            label:
                'Month elapsed (Day ${forecast.elapsedDays} of ${forecast.daysInMonth})',
            valueText: '$monthPct%',
            ratio: forecast.monthCompletedShare,
            color: scheme.primary,
          ),
          const SizedBox(height: 12),
          if (forecast.budgetLimitPaise != null && budgetPct != null) ...[
            _PaceBar(
              label:
                  'Budget used (${Money.format(forecast.actualTotalPaise)} / ${Money.format(forecast.budgetLimitPaise!)})',
              valueText: '$budgetPct%',
              ratio: forecast.budgetConsumedShare!.clamp(0.0, 1.0),
              color: forecast.paceStatus == SpendingPaceStatus.faster
                  ? FinanceColors.expenseOf(context)
                  : FinanceColors.incomeOf(context),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              forecast.paceExplanation,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    forecast.paceExplanation,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (onConfigureBudget != null) ...[
                  const SizedBox(width: AppSpace.sm),
                  TextButton(
                    onPressed: onConfigureBudget,
                    child: const Text('Set budget'),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PaceBar extends StatelessWidget {
  const _PaceBar({
    required this.label,
    required this.valueText,
    required this.ratio,
    required this.color,
  });

  final String label;
  final String valueText;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              valueText,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

/// Upcoming scheduled recurring bills remaining in the current month.
class UpcomingCommitmentsCard extends StatelessWidget {
  const UpcomingCommitmentsCard({super.key, required this.forecast});
  final MonthForecast forecast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = forecast.upcomingCommitments;

    return AnalyticsPanel(
      icon: AppIcons.eventRounded,
      title: 'Upcoming Expenses',
      child: items.isEmpty
          ? Text(
              'No unpaid recurring expenses scheduled for the rest of ${DateFormat('MMMM').format(forecast.month)}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 14,
                      color: scheme.cardBorder.withValues(alpha: 0.6),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${items[i].category} · Due ${DateFormat('d MMM').format(items[i].dueDate)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        Money.format(items[i].amountPaise),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _ForecastLine extends StatelessWidget {
  const _ForecastLine({required this.label, required this.amountPaise});
  final String label;
  final int amountPaise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          Money.format(amountPaise),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
