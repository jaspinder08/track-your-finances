import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../data/budget_repository.dart';

typedef BudgetDonutSegment = ({Color color, int paise});

class BudgetSummaryCard extends StatelessWidget {
  const BudgetSummaryCard({
    super.key,
    required this.overview,
    this.segments = const [],
    this.onEditBudget,
  });

  final BudgetOverview overview;
  final List<BudgetDonutSegment> segments;
  final VoidCallback? onEditBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final dim = scheme.onSurfaceVariant;
    final limit = overview.limitPaise;
    final spent = overview.spentPaise;
    final left = overview.leftPaise;
    final monthLabel = '${DateFormat('MMMM').format(overview.month)} Budget';
    final pillColor = left >= 0
        ? FinanceColors.incomeOf(context)
        : FinanceColors.expenseOf(context);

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
                    Text(
                      monthLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: dim,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: AnimatedMoney(
                        limit,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (onEditBudget != null)
                IconButton(
                  onPressed: onEditBudget,
                  tooltip: 'Edit budget',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(AppIcons.editOutlined, size: 19, color: dim),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Center(
            child: SizedBox.square(
              dimension: 176,
              child: CustomPaint(
                painter: _BudgetDonutPainter(
                  segments: segments,
                  limitPaise: limit,
                  spentPaise: spent,
                  trackColor: scheme.outlineVariant.withValues(
                    alpha: isDark ? 0.25 : 0.35,
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Total Expenses',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: dim,
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedMoney(
                            spent,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                left >= 0 ? 'Left to Spend:' : 'Over Budget:',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: dim,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: pillColor.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: pillColor.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  Money.format(left.abs()),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: pillColor,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetDonutPainter extends CustomPainter {
  const _BudgetDonutPainter({
    required this.segments,
    required this.limitPaise,
    required this.spentPaise,
    required this.trackColor,
  });

  final List<BudgetDonutSegment> segments;
  final int limitPaise;
  final int spentPaise;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 24.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final totalBasis = math.max(limitPaise, spentPaise);
    if (totalBasis <= 0 || spentPaise <= 0) return;

    var startAngle = -math.pi / 2;
    for (final seg in segments) {
      if (seg.paise <= 0) continue;
      final sweep = (seg.paise / totalBasis) * math.pi * 2;
      final segPaint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle, sweep, false, segPaint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _BudgetDonutPainter oldDelegate) =>
      oldDelegate.limitPaise != limitPaise ||
      oldDelegate.spentPaise != spentPaise ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.segments.length != segments.length;
}
