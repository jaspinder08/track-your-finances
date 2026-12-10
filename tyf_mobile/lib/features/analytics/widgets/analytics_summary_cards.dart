import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/analytics_data.dart';

/// Unified financial summary card combining Net Savings/Deficit,
/// a compact savings-rate indicator (without forcing negative/zero-income
/// into a circular ring), and connected Income & Expenses sub-tiles.
class AnalyticsFinancialSummaryCard extends StatelessWidget {
  const AnalyticsFinancialSummaryCard({
    super.key,
    required this.data,
    this.investedPaise = 0,
  });
  final AnalyticsData data;

  /// Moved into investment accounts in the period (SIPs). A transfer, so
  /// it's shown as a note under the totals, not as spending.
  final int investedPaise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onSurface;
    final dim = scheme.onSurfaceVariant;
    final saved = data.saved;
    final change = data.savedChange;
    final up = (change ?? 0) >= 0;
    final than = data.previousPeriodLabel;
    final incomeColor = FinanceColors.incomeOf(context);
    final expenseColor = FinanceColors.expenseOf(context);

    final String comparisonNote;
    if (data.isEmpty) {
      comparisonNote = 'Nothing recorded yet';
    } else if (data.previousHasData) {
      comparisonNote = 'Previous $than was ₹0';
    } else if (data.previousFullPeriodHasData && data.isPartialPeriod) {
      comparisonNote = 'No transactions in equivalent prior window';
    } else {
      comparisonNote = 'No data for $than';
    }

    return AppCard(
      radius: AppTheme.radius,
      showShadow: false,
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          saved >= 0
                              ? AppIcons.trendingUpRounded
                              : AppIcons.trendingDownRounded,
                          color: saved >= 0 ? incomeColor : expenseColor,
                          size: 17,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          saved >= 0 ? 'Net Savings' : 'Net Deficit',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: dim,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Income minus expenses · Not account balance',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: dim.withValues(alpha: 0.8),
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (saved < 0)
                            Text(
                              '−',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: on,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          AnimatedMoney(
                            saved.abs(),
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: on,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (change != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${up ? '↑' : '↓'} ${(change.abs() * 100).round()}%',
                              style: TextStyle(
                                color: up ? incomeColor : expenseColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(text: ' vs $than'),
                          ],
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(color: dim),
                      )
                    else
                      Text(
                        comparisonNote,
                        style: theme.textTheme.bodySmall?.copyWith(color: dim),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.md),
              _CompactSavingsRateIndicator(
                rate: data.savingsRate,
                percent: data.savingsRatePercent,
                hasIncome: data.income > 0,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Divider(height: 1, color: scheme.cardBorder.withValues(alpha: 0.7)),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Expanded(
                child: _ConnectedFlowStat(
                  label: 'Income',
                  paise: data.income,
                  color: incomeColor,
                  previousPaise: data.previousIncome,
                  previousHasData: data.previousHasData,
                  isExpense: false,
                ),
              ),
              Container(
                width: 1,
                height: 36,
                margin: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                color: scheme.cardBorder.withValues(alpha: 0.7),
              ),
              Expanded(
                child: _ConnectedFlowStat(
                  label: 'Expenses',
                  paise: data.expense,
                  color: expenseColor,
                  previousPaise: data.previousExpense,
                  previousHasData: data.previousHasData,
                  isExpense: true,
                ),
              ),
            ],
          ),
          if (investedPaise > 0) ...[
            const SizedBox(height: AppSpace.md),
            Text(
              '${Money.format(investedPaise)} moved into investments, not '
              'counted as spending',
              style: theme.textTheme.labelSmall?.copyWith(color: dim),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactSavingsRateIndicator extends StatelessWidget {
  const _CompactSavingsRateIndicator({
    required this.rate,
    required this.percent,
    required this.hasIncome,
  });

  final double? rate;
  final int percent;
  final bool hasIncome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (!hasIncome || rate == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          'No income',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (percent < 0) {
      final expColor = FinanceColors.expenseOf(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: expColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Text(
          '${percent.abs()}% deficit',
          style: theme.textTheme.labelSmall?.copyWith(
            color: expColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return _SavingsRing(
      rate: rate!.clamp(0.0, 1.0),
      percent: percent,
      hasIncome: true,
    );
  }
}

class _ConnectedFlowStat extends StatelessWidget {
  const _ConnectedFlowStat({
    required this.label,
    required this.paise,
    required this.color,
    required this.previousPaise,
    required this.previousHasData,
    required this.isExpense,
  });

  final String label;
  final int paise;
  final Color color;
  final int previousPaise;
  final bool previousHasData;
  final bool isExpense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String? delta;
    Color? deltaColor;
    if (previousHasData && previousPaise > 0) {
      final diff = paise - previousPaise;
      final pct = ((diff.abs() / previousPaise) * 100).round();
      if (diff != 0) {
        final good = isExpense ? diff < 0 : diff > 0;
        deltaColor = good
            ? FinanceColors.incomeOf(context)
            : FinanceColors.expenseOf(context);
        delta = '${diff > 0 ? '↑' : '↓'} $pct%';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (delta != null) ...[
              const Spacer(),
              Text(
                delta,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: deltaColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedMoney(
            paise,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class AnalyticsSavingsCard extends StatelessWidget {
  const AnalyticsSavingsCard({super.key, required this.data});
  final AnalyticsData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = scheme.onSurface;
    final dim = scheme.onSurfaceVariant;
    final saved = data.saved;
    final change = data.savedChange;
    final up = (change ?? 0) >= 0;
    final than = data.previousPeriodLabel;

    return AppCard(
      radius: AppRadius.cardLarge,
      showShadow: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: 14,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      up && saved >= 0
                          ? AppIcons.trendingUpRounded
                          : AppIcons.trendingDownRounded,
                      color: saved >= 0
                          ? FinanceColors.incomeOf(context)
                          : FinanceColors.expenseOf(context),
                      size: 17,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      saved >= 0 ? 'Net Savings' : 'Net Deficit',
                      style: theme.textTheme.titleSmall?.copyWith(color: dim),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (saved < 0)
                        Text(
                          '−',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: on,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      AnimatedMoney(
                        saved.abs(),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: on,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                if (change != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${up ? '↑' : '↓'} ${(change.abs() * 100).round()}%',
                          style: TextStyle(
                            color: up
                                ? FinanceColors.incomeOf(context)
                                : FinanceColors.expenseOf(context),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(text: ' vs $than'),
                      ],
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(color: dim),
                  )
                else
                  Text(
                    data.isEmpty
                        ? 'Nothing recorded yet'
                        : data.previousHasData
                        ? 'Previous $than was ₹0'
                        : 'No data for $than',
                    style: theme.textTheme.bodySmall?.copyWith(color: dim),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),
          _SavingsRing(
            rate: (data.savingsRate ?? 0).clamp(0.0, 1.0),
            percent: data.savingsRatePercent,
            hasIncome: data.income > 0,
          ),
        ],
      ),
    );
  }
}

class _SavingsRing extends StatelessWidget {
  const _SavingsRing({
    required this.rate,
    required this.percent,
    required this.hasIncome,
  });

  final double rate;
  final int percent;
  final bool hasIncome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = percent < 0
        ? FinanceColors.expenseOf(context)
        : FinanceColors.incomeOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(TabVisit.of(context)),
      tween: Tween(begin: 0, end: rate),
      duration: motionDuration(context, const Duration(milliseconds: 900)),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => SizedBox.square(
        dimension: 74,
        child: CustomPaint(
          painter: _ArcPainter(v, color, stroke: 7),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasIncome ? '$percent%' : '—',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: hasIncome ? color : scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  percent < 0 ? 'deficit' : 'saved',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.value, this.color, {this.stroke = 7});
  final double value;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      r,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = color.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (value <= 0) return;
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * value,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter o) => o.value != value || o.color != color;
}

class AnalyticsTotalTile extends StatelessWidget {
  const AnalyticsTotalTile({
    super.key,
    required this.label,
    required this.paise,
    required this.icon,
    required this.color,
    this.previousPaise,
    this.previousHasData = false,
    this.isExpense = false,
  });

  final String label;
  final int paise;
  final IconData icon;
  final Color color;
  final int? previousPaise;
  final bool previousHasData;
  final bool isExpense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String? deltaText;
    Color? deltaColor;
    if (previousHasData && previousPaise != null && previousPaise! > 0) {
      final diff = paise - previousPaise!;
      final pct = ((diff.abs() / previousPaise!) * 100).round();
      if (diff != 0) {
        final good = isExpense ? diff < 0 : diff > 0;
        deltaColor = good
            ? FinanceColors.incomeOf(context)
            : FinanceColors.expenseOf(context);
        deltaText =
            '${diff > 0 ? '↑' : '↓'} $pct% (${Money.compact(diff.abs())})';
      }
    }
    return Expanded(
      child: AppCard(
        radius: AppRadius.cardLarge,
        showShadow: false,
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.14),
              ),
              child: Icon(icon, color: color, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      Money.format(paise),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (deltaText != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      deltaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: deltaColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
