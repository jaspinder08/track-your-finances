import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../analytics_data.dart';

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
            rate: data.savingsRate ?? 0,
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
    final color = FinanceColors.incomeOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(TabVisit.of(context)),
      tween: Tween(begin: 0, end: rate),
      duration: const Duration(milliseconds: 900),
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
                  'saved',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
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
  });

  final String label;
  final int paise;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
