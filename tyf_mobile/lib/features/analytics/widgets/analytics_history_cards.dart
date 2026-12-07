import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/navigation/page_route.dart';
import '../../../core/utils/money.dart';
import '../../history/history_screen.dart';
import '../../transactions/data/transaction_options.dart';
import '../data/analytics_data.dart';
import '../services/historical_comparison_engine.dart';
import 'analytics_panel.dart';

/// Interactive monthly history bar chart with compact metric & range
/// dropdowns, graph settings sheet, average reference line, and tap-to-inspect.
class MonthlyHistoryGraphCard extends StatefulWidget {
  const MonthlyHistoryGraphCard({
    super.key,
    required this.allHistory,
    required this.selectedMonth,
    required this.onSelectMonth,
    this.now,
  });

  final List<MonthlyHistoryPoint> allHistory;
  final DateTime selectedMonth;
  final ValueChanged<DateTime> onSelectMonth;
  final DateTime? now;

  @override
  State<MonthlyHistoryGraphCard> createState() =>
      _MonthlyHistoryGraphCardState();
}

class _MonthlyHistoryGraphCardState extends State<MonthlyHistoryGraphCard> {
  HistoryMetric _metric = HistoryMetric.expenses;
  HistoricalRange _range = HistoricalRange.last6Months;
  DateTimeRange? _customRange;
  bool _showAverageLine = true;
  DateTime? _inspectedMonth;

  Future<void> _pickCustomRange() async {
    final now = widget.now ?? DateTime.now();
    final first = widget.allHistory.isNotEmpty
        ? widget.allHistory.first.month
        : DateTime(now.year - 2, 1, 1);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(first.year, first.month, 1),
      lastDate: DateTime(now.year, now.month + 1, 0),
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month - 5, 1),
            end: DateTime(now.year, now.month, 1),
          ),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _range = HistoricalRange.custom;
        _inspectedMonth = null;
      });
    }
  }

  Future<void> _openGraphOptions(
    double avg,
    MonthlyHistoryPoint? minP,
    MonthlyHistoryPoint? maxP,
  ) async {
    await showAppSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              0,
              AppSpace.lg,
              AppSpace.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Graph options',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show historical average line'),
                  subtitle: Text(
                    'Dotted reference: ${_formatMetricValue(avg)}',
                  ),
                  value: _showAverageLine,
                  onChanged: (v) {
                    setState(() => _showAverageLine = v);
                    setSheetState(() {});
                  },
                ),
                if (minP != null && maxP != null) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Lowest completed (${DateFormat('MMM yyyy').format(minP.month)})',
                    ),
                    trailing: Text(
                      _formatMetricValue(minP.valueFor(_metric)),
                      style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Highest completed (${DateFormat('MMM yyyy').format(maxP.month)})',
                    ),
                    trailing: Text(
                      _formatMetricValue(maxP.valueFor(_metric)),
                      style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatMetricValue(double value, {bool signed = false}) {
    switch (_metric) {
      case HistoryMetric.expenses:
      case HistoryMetric.income:
      case HistoryMetric.netSavings:
        final rounded = value.round();
        final prefix = rounded < 0
            ? '−'
            : (signed && rounded > 0 ? '+' : '');
        return '$prefix${Money.format(rounded.abs())}';
      case HistoryMetric.savingsRate:
      case HistoryMetric.budgetUtilization:
        final rounded = value.round();
        final prefix = signed && rounded > 0 ? '+' : '';
        return '$prefix$rounded%';
      case HistoryMetric.transactionCount:
        return '${value.round()} tx';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visible = HistoricalComparisonEngine.filterByRange(
      widget.allHistory,
      _range,
      customRange: _customRange,
      now: widget.now,
    );

    final eligible = HistoricalComparisonEngine.eligibleCompletedMonths(
      visible,
    );
    final avg = HistoricalComparisonEngine.averageForMetric(
      eligible.isNotEmpty ? eligible : visible,
      _metric,
    );

    MonthlyHistoryPoint? inspected;
    if (_inspectedMonth != null) {
      for (final p in visible) {
        if (p.month.year == _inspectedMonth!.year &&
            p.month.month == _inspectedMonth!.month) {
          inspected = p;
          break;
        }
      }
    }

    MonthlyHistoryPoint? minPoint;
    MonthlyHistoryPoint? maxPoint;
    final benchmarkPool = eligible.where((p) => p.hasValueFor(_metric)).toList();
    if (benchmarkPool.length >= 2) {
      var minP = benchmarkPool.first;
      var maxP = benchmarkPool.first;
      for (final p in benchmarkPool.skip(1)) {
        if (p.valueFor(_metric) < minP.valueFor(_metric)) minP = p;
        if (p.valueFor(_metric) > maxP.valueFor(_metric)) maxP = p;
      }
      minPoint = minP;
      maxPoint = maxP;
    }

    final chartHeight = visible.length <= 2 ? 136.0 : 184.0;

    return AnalyticsPanel(
      icon: AppIcons.barChartRounded,
      title: 'Monthly History',
      trailing: visible.isEmpty
          ? null
          : IconButton(
              icon: const Icon(AppIcons.tuneRounded, size: 20),
              tooltip: 'Graph options',
              visualDensity: VisualDensity.compact,
              onPressed: () => _openGraphOptions(avg, minPoint, maxPoint),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _CompactMenuPill<HistoryMetric>(
                  value: _metric,
                  label: _metric.label,
                  items: HistoryMetric.values,
                  labelOf: (m) => m.label,
                  onSelected: (m) => setState(() => _metric = m),
                ),
              ),
              const SizedBox(width: 8),
              _CompactMenuPill<HistoricalRange>(
                value: _range,
                label: _range.label,
                items: HistoricalRange.values,
                labelOf: (r) => r.label,
                onSelected: (r) {
                  if (r == HistoricalRange.custom) {
                    _pickCustomRange();
                  } else {
                    setState(() {
                      _range = r;
                      _inspectedMonth = null;
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
              child: Text(
                'No monthly history recorded in this range yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            SizedBox(
              height: chartHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) {
                      const left = 46.0;
                      const right = 8.0;
                      final w = constraints.maxWidth - left - right;
                      if (w <= 0 || visible.isEmpty) return;
                      final x = details.localPosition.dx - left;
                      if (x < 0 || x > w) return;
                      final idx = ((x / w) * visible.length)
                          .floor()
                          .clamp(0, visible.length - 1);
                      setState(() {
                        _inspectedMonth = visible[idx].month;
                      });
                    },
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, chartHeight),
                      painter: _MonthlyHistoryPainter(
                        points: visible,
                        metric: _metric,
                        selectedMonth: widget.selectedMonth,
                        inspectedMonth: _inspectedMonth,
                        minMonth: minPoint?.month,
                        maxMonth: maxPoint?.month,
                        average: _showAverageLine && visible.length >= 2
                            ? avg
                            : null,
                        primaryColor: scheme.primary,
                        expenseColor: FinanceColors.expenseOf(context),
                        incomeColor: FinanceColors.incomeOf(context),
                        gridColor: scheme.outlineVariant.withValues(alpha: 0.35),
                        textColor: scheme.onSurfaceVariant,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                AnalyticsLegend(scheme.primary, 'Selected'),
                if (_showAverageLine && visible.length >= 2)
                  AnalyticsLegend(
                    scheme.onSurfaceVariant,
                    'Avg: ${_formatMetricValue(avg)}',
                  ),
                if (visible.any((p) => !p.isCompleted))
                  AnalyticsLegend(
                    scheme.primary.withValues(alpha: 0.45),
                    'Ongoing month',
                  ),
              ],
            ),
            if (inspected != null) ...[
              const SizedBox(height: AppSpace.md),
              () {
                final inspectedPoint = inspected!;
                return _InspectedMonthBanner(
                  point: inspectedPoint,
                  metric: _metric,
                  valueLabel: inspectedPoint.hasValueFor(_metric)
                      ? _formatMetricValue(inspectedPoint.valueFor(_metric))
                      : 'No data',
                  avgDeltaLabel:
                      visible.length >= 2 &&
                          inspectedPoint.hasValueFor(_metric)
                      ? '${_formatMetricValue(inspectedPoint.valueFor(_metric) - avg, signed: true)} vs avg'
                      : null,
                  onExplore: () => widget.onSelectMonth(inspectedPoint.month),
                );
              }(),
            ],
          ],
        ],
      ),
    );
  }
}

class _CompactMenuPill<T> extends StatelessWidget {
  const _CompactMenuPill({
    required this.value,
    required this.label,
    required this.items,
    required this.labelOf,
    required this.onSelected,
  });

  final T value;
  final String label;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;
    return PopupMenuButton<T>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      itemBuilder: (ctx) => [
        for (final item in items)
          PopupMenuItem<T>(
            value: item,
            child: Row(
              children: [
                if (item == value)
                  Icon(AppIcons.checkRounded, size: 16, color: scheme.primary)
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 8),
                Text(
                  labelOf(item),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: item == value
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: light ? scheme.surface : scheme.cardFill(0.45),
          borderRadius: BorderRadius.circular(AppRadius.hero),
          border: Border.all(color: scheme.cardBorder, width: 0.75),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              AppIcons.expandMoreRounded,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _InspectedMonthBanner extends StatelessWidget {
  const _InspectedMonthBanner({
    required this.point,
    required this.metric,
    required this.valueLabel,
    required this.onExplore,
    this.avgDeltaLabel,
  });

  final MonthlyHistoryPoint point;
  final HistoryMetric metric;
  final String valueLabel;
  final String? avgDeltaLabel;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final monthStr = DateFormat('MMMM yyyy').format(point.month);
    final subtitleParts = <String>[
      valueLabel,
      if (avgDeltaLabel != null) avgDeltaLabel!,
      if (!point.isCompleted) 'Ongoing',
      if (point.isCompleted && !point.isLikelyComplete) 'Partial history',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.cardBorder, width: 0.75),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$monthStr · ${metric.label}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleParts.join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onExplore,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('Select'),
          ),
        ],
      ),
    );
  }
}

class _MonthlyHistoryPainter extends CustomPainter {
  _MonthlyHistoryPainter({
    required this.points,
    required this.metric,
    required this.selectedMonth,
    required this.inspectedMonth,
    required this.minMonth,
    required this.maxMonth,
    required this.average,
    required this.primaryColor,
    required this.expenseColor,
    required this.incomeColor,
    required this.gridColor,
    required this.textColor,
  });

  final List<MonthlyHistoryPoint> points;
  final HistoryMetric metric;
  final DateTime selectedMonth;
  final DateTime? inspectedMonth;
  final DateTime? minMonth;
  final DateTime? maxMonth;
  final double? average;
  final Color primaryColor;
  final Color expenseColor;
  final Color incomeColor;
  final Color gridColor;
  final Color textColor;

  bool _sameMonth(DateTime a, DateTime? b) =>
      b != null && a.year == b.year && a.month == b.month;

  String _axisLabel(double raw) {
    switch (metric) {
      case HistoryMetric.expenses:
      case HistoryMetric.income:
      case HistoryMetric.netSavings:
        final neg = raw < 0;
        final absRupees = raw.abs() / 100;
        return '${neg ? '−' : ''}₹${AnalyticsData.formatAxisRupees(absRupees)}';
      case HistoryMetric.savingsRate:
      case HistoryMetric.budgetUtilization:
        return '${raw.round()}%';
      case HistoryMetric.transactionCount:
        return '${raw.round()}';
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 46.0;
    const right = 8.0;
    const top = 12.0;
    const bottom = 24.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0 || points.isEmpty) return;

    final values = <double>[
      for (final p in points)
        if (p.hasValueFor(metric)) p.valueFor(metric),
      if (average != null) average!,
    ];

    double minVal = 0;
    double maxVal = 1;
    if (values.isNotEmpty) {
      final rawMin = values.reduce(math.min);
      final rawMax = values.reduce(math.max);
      minVal = rawMin < 0 ? rawMin * 1.15 : 0;
      maxVal = rawMax > 0 ? rawMax * 1.15 : (minVal < 0 ? 0 : 1);
      if ((maxVal - minVal).abs() < 1e-6) maxVal = minVal + 1;
    }

    double yFor(double v) => top + h * (1 - (v - minVal) / (maxVal - minVal));

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    final ticks = minVal < 0
        ? [minVal, 0.0, maxVal]
        : [0.0, (maxVal + minVal) / 2, maxVal];
    for (final tick in ticks) {
      final yy = yFor(tick);
      canvas.drawLine(
        Offset(left, yy),
        Offset(size.width - right, yy),
        gridPaint,
      );
      paintAnalyticsCanvasText(
        canvas,
        _axisLabel(tick),
        Offset(left - 6, yy),
        textColor,
        right: true,
        size: 9.5,
      );
    }

    final slotW = w / points.length;
    final barW = math.min(28.0, math.max(8.0, slotW * 0.48));
    final zeroY = yFor(0).clamp(top, top + h);
    final labelStep = points.length > 8 ? (points.length / 6).ceil() : 1;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = left + slotW * (i + 0.5);

      if (i % labelStep == 0 || i == points.length - 1) {
        paintAnalyticsCanvasText(
          canvas,
          DateFormat('MMM').format(p.month),
          Offset(cx, size.height - bottom / 2 + 2),
          _sameMonth(p.month, selectedMonth) ? primaryColor : textColor,
          center: true,
          size: 9.5,
          weight: _sameMonth(p.month, selectedMonth)
              ? FontWeight.w700
              : FontWeight.w500,
        );
      }

      if (!p.hasValueFor(metric)) continue;

      final v = p.valueFor(metric);
      final valY = yFor(v).clamp(top, top + h);
      final barTop = math.min(valY, zeroY);
      final barBottom = math.max(valY, zeroY);
      final barHeight = math.max(2.0, barBottom - barTop);

      final isSelected = _sameMonth(p.month, selectedMonth);
      final isInspected = _sameMonth(p.month, inspectedMonth);
      final isMax = _sameMonth(p.month, maxMonth);
      final isMin = _sameMonth(p.month, minMonth);

      Color barColor;
      if (isSelected) {
        barColor = primaryColor;
      } else if (v < 0) {
        barColor = expenseColor.withValues(alpha: 0.78);
      } else if (metric == HistoryMetric.expenses && isMax) {
        barColor = expenseColor.withValues(alpha: 0.72);
      } else if (metric == HistoryMetric.expenses && isMin) {
        barColor = incomeColor.withValues(alpha: 0.72);
      } else if (metric != HistoryMetric.expenses && isMax) {
        barColor = incomeColor.withValues(alpha: 0.72);
      } else {
        barColor = primaryColor.withValues(alpha: 0.35);
      }

      if (!p.isCompleted) {
        barColor = barColor.withValues(alpha: 0.55);
      }

      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, barTop, barW, barHeight),
        topLeft: Radius.circular(v >= 0 ? 4 : 0),
        topRight: Radius.circular(v >= 0 ? 4 : 0),
        bottomLeft: Radius.circular(v < 0 ? 4 : 0),
        bottomRight: Radius.circular(v < 0 ? 4 : 0),
      );
      canvas.drawRRect(rect, Paint()..color = barColor);

      if (isInspected) {
        canvas.drawRRect(
          rect,
          Paint()
            ..color = primaryColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }

    if (average != null) {
      final avgY = yFor(average!).clamp(top, top + h);
      final dashPaint = Paint()
        ..color = textColor.withValues(alpha: 0.8)
        ..strokeWidth = 1.4;
      var dx = left;
      while (dx < size.width - right) {
        canvas.drawLine(
          Offset(dx, avgY),
          Offset(math.min(dx + 4, size.width - right), avgY),
          dashPaint,
        );
        dx += 8;
      }
    }
  }

  @override
  bool shouldRepaint(_MonthlyHistoryPainter o) =>
      o.points != points ||
      o.metric != metric ||
      o.selectedMonth != selectedMonth ||
      o.inspectedMonth != inspectedMonth ||
      o.average != average;
}

/// Compact month-to-month comparison card with bottom-sheet benchmark picker,
/// side-by-side comparison figures, and category-level drivers.
class SmartComparisonCard extends StatelessWidget {
  const SmartComparisonCard({
    super.key,
    required this.entries,
    required this.allHistory,
    required this.selectedMonth,
    required this.benchmark,
    required this.customMonth,
    required this.onBenchmarkChanged,
    this.now,
  });

  final List entries;
  final List<MonthlyHistoryPoint> allHistory;
  final DateTime selectedMonth;
  final ComparisonBenchmark benchmark;
  final DateTime? customMonth;
  final void Function(ComparisonBenchmark benchmark, DateTime? customMonth)
      onBenchmarkChanged;
  final DateTime? now;

  Future<void> _pickBenchmark(BuildContext context) async {
    await showAppSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                0,
                AppSpace.lg,
                AppSpace.sm,
              ),
              child: Text(
                'Compare with',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final b in ComparisonBenchmark.values)
              ListTile(
                title: Text(b.label),
                trailing: b == benchmark
                    ? Icon(
                        AppIcons.checkRounded,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  if (b == ComparisonBenchmark.customMonth) {
                    await _pickCustomMonth(context);
                  } else {
                    onBenchmarkChanged(b, null);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCustomMonth(BuildContext context) async {
    final candidates = allHistory
        .where(
          (p) =>
              !(p.month.year == selectedMonth.year &&
                  p.month.month == selectedMonth.month),
        )
        .toList()
        .reversed
        .toList();
    if (candidates.isEmpty) return;

    final picked = await showAppSheet<DateTime>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                0,
                AppSpace.lg,
                AppSpace.sm,
              ),
              child: Text(
                'Choose month to compare',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final p in candidates)
              ListTile(
                title: Text(DateFormat('MMMM yyyy').format(p.month)),
                subtitle: Text(
                  '${Money.format(p.expensePaise)} spent${p.isLikelyComplete ? '' : ' · partial'}',
                ),
                onTap: () => Navigator.pop(ctx, p.month),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      onBenchmarkChanged(ComparisonBenchmark.customMonth, picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final comparison = HistoricalComparisonEngine.compareMonth(
      entries: entries.cast(),
      allHistory: allHistory,
      primaryMonth: selectedMonth,
      benchmark: benchmark,
      customComparisonMonth: customMonth,
      now: now,
    );

    final primaryStart = DateTime(selectedMonth.year, selectedMonth.month, 1);
    final t = now ?? DateTime.now();
    final isCurrentMonth =
        primaryStart.year == t.year && primaryStart.month == t.month;
    final primaryEnd = isCurrentMonth
        ? DateTime(t.year, t.month, t.day)
        : DateTime(primaryStart.year, primaryStart.month + 1, 0);

    final benchmarkLabel =
        benchmark == ComparisonBenchmark.customMonth && customMonth != null
        ? DateFormat('MMM yy').format(customMonth!)
        : benchmark.label;

    return AnalyticsPanel(
      icon: AppIcons.insightsRounded,
      title: 'Month Comparison',
      trailing: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        onTap: () => _pickBenchmark(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(AppRadius.hero),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                benchmarkLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                AppIcons.expandMoreRounded,
                size: 16,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ),
      child: comparison == null
          ? Text(
              'Not enough completed historical data for this comparison yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ComparisonCallout(comparison: comparison),
                if (comparison.coverageNote != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    comparison.coverageNote!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: _MetricPair(
                        label: DateFormat(
                          'MMM yyyy',
                        ).format(comparison.primaryMonth),
                        value: Money.format(comparison.primaryExpensePaise),
                      ),
                    ),
                    Expanded(
                      child: _MetricPair(
                        label: comparison.comparisonLabel,
                        value: Money.format(comparison.comparisonExpensePaise),
                      ),
                    ),
                    Expanded(
                      child: _MetricPair(
                        label: 'Difference',
                        value: _formatDelta(
                          comparison.expenseDeltaPaise,
                          comparison.expensePercentChange,
                        ),
                        valueColor: comparison.expenseDeltaPaise > 0
                            ? FinanceColors.expenseOf(context)
                            : (comparison.expenseDeltaPaise < 0
                                  ? FinanceColors.incomeOf(context)
                                  : null),
                      ),
                    ),
                  ],
                ),
                if (comparison.categoryDeltas.length > 1) ...[
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'Category drivers',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  for (final d in comparison.categoryDeltas.take(5)) ...[
                    _CategoryDeltaRow(
                      delta: d,
                      maxAbsDelta: comparison.categoryDeltas
                          .map((e) => e.deltaPaise.abs())
                          .reduce(math.max),
                      onTap: () => Navigator.of(context).push(
                        appPageRoute<void>(
                          HistoryScreen(
                            category: d.category,
                            type: EntryType.expense,
                            startDate: primaryStart,
                            endDate: primaryEnd,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
    );
  }

  String _formatDelta(int deltaPaise, double? pct) {
    final sign = deltaPaise > 0 ? '+' : (deltaPaise < 0 ? '−' : '');
    final base = '$sign${Money.format(deltaPaise.abs())}';
    if (pct == null) return base;
    return '$base (${(pct * 100).abs().round()}%)';
  }
}

class _ComparisonCallout extends StatelessWidget {
  const _ComparisonCallout({required this.comparison});
  final SmartMonthComparison comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            comparison.headlineInsight,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (comparison.attributionInsight != null) ...[
            const SizedBox(height: 4),
            Text(
              comparison.attributionInsight!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricPair extends StatelessWidget {
  const _MetricPair({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _CategoryDeltaRow extends StatelessWidget {
  const _CategoryDeltaRow({
    required this.delta,
    required this.maxAbsDelta,
    required this.onTap,
  });

  final CategoryDelta delta;
  final int maxAbsDelta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isUp = delta.deltaPaise > 0;
    final color = isUp
        ? FinanceColors.expenseOf(context)
        : FinanceColors.incomeOf(context);
    final ratio = maxAbsDelta > 0
        ? (delta.deltaPaise.abs() / maxAbsDelta).clamp(0.05, 1.0)
        : 0.0;
    final sign = isUp ? '+' : '−';

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    delta.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$sign${Money.format(delta.deltaPaise.abs())}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Day-by-day cumulative expense line chart.
/// Both primary and comparison historical months render as solid lines;
/// only reference averages render as dotted lines.
class CumulativeSpendCard extends StatefulWidget {
  const CumulativeSpendCard({
    super.key,
    required this.entries,
    required this.allHistory,
    required this.selectedMonth,
    required this.benchmark,
    this.customMonth,
    this.now,
  });

  final List entries;
  final List<MonthlyHistoryPoint> allHistory;
  final DateTime selectedMonth;
  final ComparisonBenchmark benchmark;
  final DateTime? customMonth;
  final DateTime? now;

  @override
  State<CumulativeSpendCard> createState() => _CumulativeSpendCardState();
}

class _CumulativeSpendCardState extends State<CumulativeSpendCard> {
  int? _inspectedDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final effectiveBenchmark =
        widget.benchmark == ComparisonBenchmark.historicalMedian
        ? ComparisonBenchmark.historicalAverage
        : widget.benchmark;

    final series = HistoricalComparisonEngine.buildCumulativeSeries(
      entries: widget.entries.cast(),
      allHistory: widget.allHistory,
      primaryMonth: widget.selectedMonth,
      benchmark: effectiveBenchmark,
      customComparisonMonth: widget.customMonth,
      now: widget.now,
    );

    final primaryLabel = DateFormat('MMM yyyy').format(series.primaryMonth);
    final isReferenceLine =
        effectiveBenchmark == ComparisonBenchmark.historicalAverage;

    return AnalyticsPanel(
      icon: AppIcons.showChartRounded,
      title: 'Cumulative Spending',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 175,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) {
                    const left = 46.0;
                    const right = 8.0;
                    final w = constraints.maxWidth - left - right;
                    if (w <= 0) return;
                    final x = details.localPosition.dx - left;
                    if (x < 0 || x > w) return;
                    final day = ((x / w) * (series.daysInPrimaryMonth - 1))
                            .round()
                            .clamp(0, series.daysInPrimaryMonth - 1) +
                        1;
                    setState(() => _inspectedDay = day);
                  },
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, 175),
                    painter: _CumulativePainter(
                      series: series,
                      inspectedDay: _inspectedDay,
                      dashedComparison: isReferenceLine,
                      primaryColor: scheme.primary,
                      compareColor: scheme.onSurfaceVariant,
                      gridColor: scheme.outlineVariant.withValues(alpha: 0.35),
                      textColor: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              AnalyticsLegend(scheme.primary, primaryLabel),
              if (series.comparisonCumulativePaise.isNotEmpty)
                AnalyticsLegend(
                  scheme.onSurfaceVariant.withValues(alpha: 0.65),
                  series.comparisonLabel,
                ),
            ],
          ),
          if (_inspectedDay != null) ...[
            const SizedBox(height: AppSpace.sm),
            _CumulativeDayTooltip(series: series, day: _inspectedDay!),
          ],
          if (series.observation != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              series.observation!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CumulativeDayTooltip extends StatelessWidget {
  const _CumulativeDayTooltip({required this.series, required this.day});
  final CumulativeSpendSeries series;
  final int day;

  @override
  Widget build(BuildContext context) {
    final idx = day - 1;
    final hasPrimary = idx < series.primaryCumulativePaise.length;
    final hasCompare = idx < series.comparisonCumulativePaise.length;
    final pVal = hasPrimary ? series.primaryCumulativePaise[idx] : null;
    final cVal = hasCompare ? series.comparisonCumulativePaise[idx] : null;

    final parts = <String>['Day $day'];
    if (pVal != null) {
      parts.add('Actual: ${Money.format(pVal)}');
    } else {
      parts.add('Not reached yet');
    }
    if (cVal != null) {
      parts.add('${series.comparisonLabel}: ${Money.format(cVal)}');
    }

    return Text(
      parts.join(' · '),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _CumulativePainter extends CustomPainter {
  _CumulativePainter({
    required this.series,
    required this.inspectedDay,
    required this.dashedComparison,
    required this.primaryColor,
    required this.compareColor,
    required this.gridColor,
    required this.textColor,
  });

  final CumulativeSpendSeries series;
  final int? inspectedDay;
  final bool dashedComparison;
  final Color primaryColor;
  final Color compareColor;
  final Color gridColor;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 46.0;
    const right = 8.0;
    const top = 12.0;
    const bottom = 24.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;

    var maxPaise = 100;
    for (final v in series.primaryCumulativePaise) {
      if (v > maxPaise) maxPaise = v;
    }
    for (final v in series.comparisonCumulativePaise) {
      if (v > maxPaise) maxPaise = v;
    }
    final maxAxis = AnalyticsData.niceAxisMax(maxPaise / 100) * 100;

    double yFor(int paise) =>
        top + h * (1 - (paise / maxAxis).clamp(0.0, 1.0));
    double xForDay(int day) {
      final denom = math.max(1, series.daysInPrimaryMonth - 1);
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

    for (final day in [1, 10, 20, series.daysInPrimaryMonth]) {
      paintAnalyticsCanvasText(
        canvas,
        '$day',
        Offset(xForDay(day), size.height - bottom / 2 + 2),
        textColor,
        center: true,
        size: 9.5,
      );
    }

    // Comparison line: solid for actual historical months, dashed only for
    // reference averages.
    if (series.comparisonCumulativePaise.isNotEmpty) {
      final cmpPaint = Paint()
        ..color = compareColor.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (dashedComparison) {
        for (var i = 1; i < series.comparisonCumulativePaise.length; i++) {
          if (i.isOdd) {
            canvas.drawLine(
              Offset(xForDay(i), yFor(series.comparisonCumulativePaise[i - 1])),
              Offset(xForDay(i + 1), yFor(series.comparisonCumulativePaise[i])),
              cmpPaint,
            );
          }
        }
      } else {
        final cmpPath = Path();
        for (var i = 0; i < series.comparisonCumulativePaise.length; i++) {
          final pt = Offset(
            xForDay(i + 1),
            yFor(series.comparisonCumulativePaise[i]),
          );
          if (i == 0) {
            cmpPath.moveTo(pt.dx, pt.dy);
          } else {
            cmpPath.lineTo(pt.dx, pt.dy);
          }
        }
        canvas.drawPath(cmpPath, cmpPaint);
      }
    }

    // Primary actual line (stops at stoppedAtDay)
    if (series.primaryCumulativePaise.isNotEmpty) {
      final path = Path();
      for (var i = 0; i < series.primaryCumulativePaise.length; i++) {
        final pt = Offset(
          xForDay(i + 1),
          yFor(series.primaryCumulativePaise[i]),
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

      final lastIdx = series.primaryCumulativePaise.length - 1;
      final endPt = Offset(
        xForDay(lastIdx + 1),
        yFor(series.primaryCumulativePaise[lastIdx]),
      );
      canvas.drawCircle(endPt, 4, Paint()..color = primaryColor);
    }

    if (inspectedDay != null) {
      final ix = xForDay(inspectedDay!);
      canvas.drawLine(
        Offset(ix, top),
        Offset(ix, top + h),
        Paint()
          ..color = primaryColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(_CumulativePainter o) =>
      o.series != series ||
      o.inspectedDay != inspectedDay ||
      o.dashedComparison != dashedComparison;
}
