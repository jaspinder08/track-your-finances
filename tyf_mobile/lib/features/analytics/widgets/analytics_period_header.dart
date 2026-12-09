import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/design.dart';
import '../../../core/widgets/date_sheet.dart';
import '../data/analytics_data.dart';

/// Compact single-row pinned header containing the reporting-period dropdown
/// and the context-sensitive date selector.
class AnalyticsPeriodHeaderDelegate extends SliverPersistentHeaderDelegate {
  const AnalyticsPeriodHeaderDelegate({
    required this.value,
    required this.rangeLabel,
    required this.isCurrentMonth,
    required this.onChanged,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onPickMonth,
    required this.onPickYear,
    required this.onPickCustom,
  });

  final AnalyticsPeriod value;
  final String rangeLabel;
  final bool isCurrentMonth;
  final ValueChanged<AnalyticsPeriod> onChanged;
  final VoidCallback onPrevMonth;
  final VoidCallback? onNextMonth;
  final VoidCallback onPickMonth;
  final VoidCallback onPickYear;
  final VoidCallback onPickCustom;

  @override
  double get minExtent => 52;

  @override
  double get maxExtent => 52;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canvas = theme.brightness == Brightness.dark
        ? AppBackground.backgroundBase(scheme.primary)
        : AppBackground.lightBackgroundBase(scheme.primary);
    return SizedBox.expand(
      child: Container(
        decoration: BoxDecoration(
          color: canvas,
          border: overlapsContent
              ? Border(bottom: BorderSide(color: scheme.cardBorder, width: 0.75))
              : null,
        ),
        padding: const EdgeInsets.fromLTRB(AppSpace.lg, 6, AppSpace.lg, 8),
        alignment: Alignment.center,
        child: Row(
          children: [
            _PeriodDropdownChip(value: value, onChanged: onChanged),
            const SizedBox(width: 8),
            Expanded(
              child: AnalyticsPeriodRangeBar(
                period: value,
                rangeLabel: rangeLabel,
                isCurrentMonth: isCurrentMonth,
                onPrevMonth: onPrevMonth,
                onNextMonth: onNextMonth,
                onPickMonth: onPickMonth,
                onPickYear: onPickYear,
                onPickCustom: onPickCustom,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(AnalyticsPeriodHeaderDelegate old) =>
      old.value != value ||
      old.rangeLabel != rangeLabel ||
      old.isCurrentMonth != isCurrentMonth ||
      old.onNextMonth != onNextMonth;
}

class _PeriodDropdownChip extends StatelessWidget {
  const _PeriodDropdownChip({required this.value, required this.onChanged});

  final AnalyticsPeriod value;
  final ValueChanged<AnalyticsPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;
    return PopupMenuButton<AnalyticsPeriod>(
      initialValue: value,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      itemBuilder: (ctx) => [
        for (final p in AnalyticsPeriod.values)
          PopupMenuItem<AnalyticsPeriod>(
            value: p,
            child: Row(
              children: [
                if (p == value)
                  Icon(AppIcons.checkRounded, size: 16, color: scheme.primary)
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 8),
                Text(
                  p.label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: p == value ? FontWeight.w700 : FontWeight.w500,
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
            Text(
              value.label,
              style: theme.textTheme.labelLarge?.copyWith(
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
    );
  }
}

class AnalyticsPeriodSwitch extends StatelessWidget {
  const AnalyticsPeriodSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final AnalyticsPeriod value;
  final ValueChanged<AnalyticsPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final (i, p) in AnalyticsPeriod.values.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              selected: p == value,
              child: GestureDetector(
                onTap: () => onChanged(p),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: p == value
                        ? scheme.primary
                        : scheme.isLight
                        ? scheme.surface
                        : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    border: p != value && scheme.isLight
                        ? Border.all(color: scheme.cardBorder)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (p == value) ...[
                          Icon(
                            AppIcons.checkRounded,
                            size: 14,
                            color: scheme.onPrimary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          p.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: p == value
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class AnalyticsPeriodRangeBar extends StatelessWidget {
  const AnalyticsPeriodRangeBar({
    super.key,
    required this.period,
    required this.rangeLabel,
    required this.isCurrentMonth,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onPickMonth,
    required this.onPickYear,
    required this.onPickCustom,
  });

  final AnalyticsPeriod period;
  final String rangeLabel;
  final bool isCurrentMonth;
  final VoidCallback onPrevMonth;
  final VoidCallback? onNextMonth;
  final VoidCallback onPickMonth;
  final VoidCallback onPickYear;
  final VoidCallback onPickCustom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;

    if (period == AnalyticsPeriod.monthly) {
      return SizedBox(
        height: 36,
        child: Row(
          children: [
            _ChevronButton(
              icon: AppIcons.chevronLeftRounded,
              tooltip: 'Previous month',
              onTap: onPrevMonth,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.hero),
                onTap: onPickMonth,
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: light ? scheme.surface : scheme.cardFill(0.45),
                    borderRadius: BorderRadius.circular(AppRadius.hero),
                    border: Border.all(color: scheme.cardBorder, width: 0.75),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          rangeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isCurrentMonth) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(
                              alpha: light ? 0.12 : 0.22,
                            ),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            'Current',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        AppIcons.expandMoreRounded,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _ChevronButton(
              icon: AppIcons.chevronRightRounded,
              tooltip: 'Next month',
              onTap: onNextMonth,
            ),
          ],
        ),
      );
    }

    if (period == AnalyticsPeriod.sixMonths) {
      return SizedBox(
        height: 36,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: light ? scheme.surface : scheme.cardFill(0.45),
            borderRadius: BorderRadius.circular(AppRadius.hero),
            border: Border.all(color: scheme.cardBorder, width: 0.75),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                AppIcons.calendarMonthOutlined,
                size: 15,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                rangeLabel,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isYearly = period == AnalyticsPeriod.yearly;
    return SizedBox(
      height: 36,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        onTap: isYearly ? onPickYear : onPickCustom,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: light ? scheme.surface : scheme.cardFill(0.45),
            borderRadius: BorderRadius.circular(AppRadius.hero),
            border: Border.all(color: scheme.cardBorder, width: 0.75),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isYearly
                    ? AppIcons.calendarMonthOutlined
                    : AppIcons.tuneRounded,
                size: 15,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  rangeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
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
      ),
    );
  }
}

class _ChevronButton extends StatelessWidget {
  const _ChevronButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.isLight;
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.hero),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: light ? scheme.surface : scheme.cardFill(0.45),
            borderRadius: BorderRadius.circular(AppRadius.hero),
            border: Border.all(
              color: enabled
                  ? scheme.cardBorder
                  : scheme.cardBorder.withValues(alpha: 0.4),
              width: 0.75,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 18,
            color: enabled
                ? scheme.onSurface
                : scheme.onSurfaceVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}

Future<int?> showAnalyticsYearSheet(
  BuildContext context, {
  required List<int> years,
  required int selectedYear,
}) => showAppSheet<int>(
  context: context,
  builder: (ctx) {
    final theme = Theme.of(ctx);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.xl + MediaQuery.paddingOf(ctx).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select year',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Choose a year to view',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          for (var i = 0; i < years.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            Builder(
              builder: (_) {
                final y = years[i];
                final selected = y == selectedYear;
                return AppCard(
                  showShadow: false,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(ctx, y);
                  },
                  borderColor: selected ? scheme.primary : null,
                  borderWidth: selected ? 1.5 : 0.75,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.md,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$y',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(
                          AppIcons.checkRounded,
                          size: 20,
                          color: scheme.primary,
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  },
);

Future<DateTimeRange?> showAnalyticsCustomRangeSheet(
  BuildContext context, {
  required DateTime initialStart,
  required DateTime initialEnd,
  required DateTime maxDate,
}) => showAppSheet<DateTimeRange>(
  context: context,
  builder: (_) => _CustomRangeSheet(
    initialStart: initialStart,
    initialEnd: initialEnd,
    maxDate: maxDate,
  ),
);

class _CustomRangeSheet extends StatefulWidget {
  const _CustomRangeSheet({
    required this.initialStart,
    required this.initialEnd,
    required this.maxDate,
  });

  final DateTime initialStart;
  final DateTime initialEnd;
  final DateTime maxDate;

  @override
  State<_CustomRangeSheet> createState() => _CustomRangeSheetState();
}

class _CustomRangeSheetState extends State<_CustomRangeSheet> {
  late DateTime _start = widget.initialStart;
  late DateTime _end = widget.initialEnd;

  String? get _error =>
      _end.isBefore(_start) ? 'End date must be on or after start date' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fmt = DateFormat('EEE, d MMM y');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Custom date range',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Pick start and end dates',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          AppCard(
            showShadow: false,
            onTap: () async {
              final d = await showDateSheet(
                context,
                initial: _start,
                first: DateTime(2000),
                last: widget.maxDate,
              );
              if (d != null) {
                setState(() {
                  _start = d;
                  if (_end.isBefore(_start)) _end = _start;
                });
              }
            },
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.md,
            ),
            child: Row(
              children: [
                Icon(
                  AppIcons.calendarMonthOutlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start date',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        fmt.format(_start),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  AppIcons.chevronRightRounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          AppCard(
            showShadow: false,
            onTap: () async {
              final d = await showDateSheet(
                context,
                initial: _end,
                first: _start,
                last: widget.maxDate,
              );
              if (d != null) setState(() => _end = d);
            },
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.md,
            ),
            child: Row(
              children: [
                Icon(
                  AppIcons.eventAvailableRounded,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'End date',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        fmt.format(_end),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  AppIcons.chevronRightRounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: FinanceColors.expenseOf(context),
              ),
            ),
          ],
          const SizedBox(height: AppSpace.lg),
          AppButton(
            label: 'Apply range',
            onPressed: _error != null
                ? null
                : () => Navigator.pop(
                    context,
                    DateTimeRange(start: _start, end: _end),
                  ),
          ),
        ],
      ),
    );
  }
}
