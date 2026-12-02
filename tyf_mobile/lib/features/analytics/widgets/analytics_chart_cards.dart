import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/utils/money.dart';
import '../analytics_data.dart';
import 'analytics_panel.dart';

class AnalyticsIncomeVsExpense extends StatefulWidget {
  const AnalyticsIncomeVsExpense({super.key, required this.buckets});
  final List<ChartBucket> buckets;

  @override
  State<AnalyticsIncomeVsExpense> createState() =>
      _AnalyticsIncomeVsExpenseState();
}

class _AnalyticsIncomeVsExpenseState extends State<AnalyticsIncomeVsExpense> {
  int? _selected;

  void _pickAt(Offset pos, double width) {
    if (widget.buckets.isEmpty) return;
    const left = 36.0;
    final chartW = (width - left).clamp(1.0, double.infinity);
    final slot = chartW / widget.buckets.length;
    final idx = ((pos.dx - left) / slot).floor();
    if (idx < 0 || idx >= widget.buckets.length) return;
    HapticFeedback.selectionClick();
    setState(() => _selected = _selected == idx ? null : idx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final incomeColor = FinanceColors.incomeOf(context);
    final expenseColor = FinanceColors.expenseOf(context);
    final active = _selected != null && _selected! < widget.buckets.length
        ? widget.buckets[_selected!]
        : null;

    return AnalyticsPanel(
      icon: AppIcons.barChartRounded,
      title: 'Income vs Expense',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnalyticsLegend(incomeColor, 'Income'),
          const SizedBox(width: 10),
          AnalyticsLegend(expenseColor, 'Expense'),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (active != null)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Text(
                    active.tooltipLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '+${Money.compact(active.income)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: incomeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '−${Money.compact(active.expense)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: expenseColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pickAt(d.localPosition, box.maxWidth),
              child: TweenAnimationBuilder<double>(
                key: ValueKey('${TabVisit.of(context)}${widget.buckets.length}'),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => SizedBox(
                  height: 145,
                  child: CustomPaint(
                    painter: _BarsPainter(
                      buckets: widget.buckets,
                      selected: _selected,
                      t: t,
                      income: incomeColor,
                      expense: expenseColor,
                      text: scheme.onSurfaceVariant,
                      grid: scheme.outlineVariant.withValues(alpha: 0.25),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.buckets,
    required this.selected,
    required this.t,
    required this.income,
    required this.expense,
    required this.text,
    required this.grid,
  });

  final List<ChartBucket> buckets;
  final int? selected;
  final double t;
  final Color income, expense, text, grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    const left = 36.0, bottom = 20.0, top = 6.0;
    final chartH = size.height - bottom - top;
    final chartW = size.width - left;
    final maxV = buckets.fold<int>(
      0,
      (m, x) => math.max(m, math.max(x.income, x.expense)),
    );
    final topVal = AnalyticsData.niceAxisMax(maxV / 100);
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + chartH * (1 - i / 3);
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      paintAnalyticsCanvasText(
        canvas,
        AnalyticsData.formatAxisRupees(topVal * i / 3),
        Offset(left - 6, y),
        text,
        right: true,
      );
    }

    final slot = chartW / buckets.length;
    final barW = math.min(12.0, slot * 0.26);
    for (final (i, b) in buckets.indexed) {
      final cx = left + slot * (i + 0.5);
      final dimmed = selected != null && selected != i;

      void bar(int paise, double x, Color c) {
        final h = (paise / 100 / topVal) * chartH * t;
        if (h <= 0) return;
        final rect = Rect.fromLTWH(x, top + chartH - h, barW, h);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            rect,
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          Paint()..color = dimmed ? c.withValues(alpha: 0.3) : c,
        );
      }

      bar(b.income, cx - barW - 2, income);
      bar(b.expense, cx + 2, expense);
      paintAnalyticsCanvasText(
        canvas,
        b.label,
        Offset(cx, size.height - bottom / 2 + 2),
        selected == i ? income : text,
        center: true,
        size: 10,
        weight: selected == i ? FontWeight.w700 : FontWeight.w500,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) =>
      o.t != t || o.buckets != buckets || o.selected != selected;
}

class AnalyticsTrendCard extends StatelessWidget {
  const AnalyticsTrendCard({super.key, required this.buckets});
  final List<ChartBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAny = buckets.any((b) => b.hasData);
    return AnalyticsPanel(
      icon: AppIcons.showChartRounded,
      title: 'Net Savings Trend',
      child: !hasAny
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Text(
                'No transactions in this period to plot a trend.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          : TweenAnimationBuilder<double>(
              key: ValueKey('${TabVisit.of(context)}${buckets.length}'),
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => SizedBox(
                height: 140,
                child: CustomPaint(
                  painter: _LinePainter(
                    buckets: buckets,
                    t: t,
                    line: scheme.primary,
                    onLine: scheme.onPrimary,
                    zeroLine: scheme.outlineVariant.withValues(alpha: 0.7),
                    text: scheme.onSurfaceVariant,
                    grid: scheme.outlineVariant.withValues(alpha: 0.22),
                  ),
                ),
              ),
            ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.buckets,
    required this.t,
    required this.line,
    required this.onLine,
    required this.zeroLine,
    required this.text,
    required this.grid,
  });

  final List<ChartBucket> buckets;
  final double t;
  final Color line, onLine, zeroLine, text, grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    const left = 44.0, bottom = 22.0, top = 22.0, right = 14.0;
    final h = size.height - bottom - top;
    final w = size.width - left - right;

    final dataValues = [
      for (final b in buckets)
        if (b.hasData) b.net,
    ];
    final minNet = dataValues.isEmpty ? 0 : dataValues.reduce(math.min);
    final maxNet = dataValues.isEmpty ? 0 : dataValues.reduce(math.max);
    final lo = minNet < 0
        ? -AnalyticsData.niceAxisMax(minNet.abs() / 100)
        : 0.0;
    final hi = AnalyticsData.niceAxisMax(math.max(1, maxNet / 100));

    double y(int paise) => top + h * (1 - ((paise / 100) - lo) / (hi - lo));

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    final ticks = lo < 0 ? [lo, 0.0, hi] : [0.0, hi / 2, hi];
    for (final v in ticks) {
      final yy = top + h * (1 - (v - lo) / (hi - lo));
      final isZero = v == 0;
      canvas.drawLine(
        Offset(left, yy),
        Offset(size.width - right, yy),
        isZero
            ? (Paint()
                ..color = zeroLine
                ..strokeWidth = 1.2)
            : gridPaint,
      );
      paintAnalyticsCanvasText(
        canvas,
        v == 0
            ? '₹0'
            : '${v < 0 ? '−' : ''}₹${AnalyticsData.formatAxisRupees(v.abs())}',
        Offset(left - 6, yy),
        text,
        right: true,
        weight: isZero ? FontWeight.w700 : FontWeight.w500,
      );
    }

    final step = buckets.length == 1 ? 0.0 : w / (buckets.length - 1);
    final linePaint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    // Straight segments only between consecutive buckets that actually have
    // data, so missing periods never show a misleading curve.
    Offset? prevPoint;
    Offset? lastDataPoint;
    int? lastDataValue;
    for (final (i, b) in buckets.indexed) {
      final dx = left + step * i;
      paintAnalyticsCanvasText(
        canvas,
        b.label,
        Offset(dx, size.height - bottom / 2 + 2),
        text,
        center: true,
        size: 10,
      );
      if (!b.hasData) {
        prevPoint = null;
        final zeroY = y(0);
        canvas.drawCircle(
          Offset(dx, zeroY),
          3.0,
          Paint()
            ..color = grid
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
        continue;
      }
      final pt = Offset(dx, y((b.net * t).round()));
      if (prevPoint != null) {
        canvas.drawLine(prevPoint, pt, linePaint);
      }
      prevPoint = pt;
      lastDataPoint = pt;
      lastDataValue = b.net;
      canvas.drawCircle(pt, 4, Paint()..color = line);
      canvas.drawCircle(pt, 1.8, Paint()..color = onLine);
    }

    if (lastDataPoint != null && lastDataValue != null) {
      final label =
          '${lastDataValue < 0 ? '−' : ''}${Money.compact(lastDataValue.abs())}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: onLine,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            fontFamily: 'Inter',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final bw = tp.width + 12, bh = tp.height + 6;
      final bx = (lastDataPoint.dx - bw / 2).clamp(left, size.width - bw);
      final by = math.max(2.0, lastDataPoint.dy - bh - 8);
      final box = Rect.fromLTWH(bx, by, bw, bh);
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(AppRadius.sm)),
        Paint()..color = line,
      );
      tp.paint(canvas, Offset(box.left + 6, box.top + 3));
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.t != t || o.buckets != buckets;
}
