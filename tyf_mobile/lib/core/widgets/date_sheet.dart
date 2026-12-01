import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../design/app_button.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import 'app_sheet.dart';

/// Picks a day using a clean month/year calendar sheet.
/// Returns null if dismissed.
Future<DateTime?> showDateSheet(
  BuildContext context, {
  required DateTime initial,
  DateTime? first,
  DateTime? last,
}) => showAppSheet<DateTime>(
  context: context,
  builder: (_) => DateSheet(
    initial: initial,
    first: first ?? DateTime(2000),
    last: last ?? DateTime(2100),
  ),
);

class DateSheet extends StatefulWidget {
  const DateSheet({
    super.key,
    required this.initial,
    required this.first,
    required this.last,
  });
  final DateTime initial;
  final DateTime first;
  final DateTime last;

  @override
  State<DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<DateSheet> {
  late DateTime _day = DateUtils.dateOnly(widget.initial);
  late DateTime _month = DateTime(_day.year, _day.month);
  bool _pickingYear = false;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  String _relative(DateTime d) {
    final diff = _today.difference(d).inDays;
    return switch (diff) {
      0 => 'Today',
      1 => 'Yesterday',
      -1 => 'Tomorrow',
      > 1 && < 7 => '$diff days ago',
      _ => DateFormat.EEEE().format(d),
    };
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta);
    final firstMonth = DateTime(widget.first.year, widget.first.month);
    final lastMonth = DateTime(widget.last.year, widget.last.month);
    if (next.isBefore(firstMonth) || next.isAfter(lastMonth)) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstMonth = DateTime(widget.first.year, widget.first.month);
    final lastMonth = DateTime(widget.last.year, widget.last.month);
    final canPrev = _month.isAfter(firstMonth);
    final canNext = _month.isBefore(lastMonth);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: relative label + selected date + close button.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...previous, ?current],
                    ),
                    child: Column(
                      key: ValueKey(_day),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _relative(_day),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          DateFormat('EEE, d MMMM y').format(_day),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(AppIcons.close),
                ),
              ],
            ),
          ),
          // Month/year bar with custom dropdown icon and prev/next arrows.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => setState(() => _pickingYear = !_pickingYear),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          DateFormat('MMMM y').format(_month),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        AnimatedRotation(
                          turns: _pickingYear ? 0.5 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            AppIcons.expandMoreRounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (!_pickingYear) ...[
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: canPrev ? () => _shiftMonth(-1) : null,
                    icon: const Icon(AppIcons.chevronLeftRounded, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: canNext ? () => _shiftMonth(1) : null,
                    icon: const Icon(AppIcons.chevronRightRounded, size: 20),
                  ),
                ],
              ],
            ),
          ),
          if (_pickingYear)
            _YearGrid(
              selectedYear: _month.year,
              firstYear: widget.first.year,
              lastYear: widget.last.year,
              onSelect: (y) => setState(() {
                _month = DateTime(y, _month.month);
                _pickingYear = false;
              }),
            )
          else
            _MonthGrid(
              month: _month,
              selected: _day,
              today: _today,
              first: DateUtils.dateOnly(widget.first),
              last: DateUtils.dateOnly(widget.last),
              onSelect: (d) {
                HapticFeedback.selectionClick();
                setState(() => _day = d);
              },
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: AppButton(
              label:
                  'Use ${_relative(_day).toLowerCase() == 'today' ? 'today' : DateFormat('d MMM').format(_day)}',
              onPressed: () => Navigator.pop(context, _day),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.today,
    required this.first,
    required this.last,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    // Monday = 1 -> 0 leading blanks, Sunday = 7 -> 6 leading blanks.
    final leading = firstOfMonth.weekday - 1;
    final totalCells = ((leading + daysInMonth) / 7).ceil() * 7;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              for (final w in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      w,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 1.15,
            ),
            itemBuilder: (context, index) {
              final dayNum = index - leading + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const SizedBox.shrink();
              }
              final d = DateTime(month.year, month.month, dayNum);
              final enabled = !d.isBefore(first) && !d.isAfter(last);
              final isSelected = DateUtils.isSameDay(d, selected);
              final isToday = DateUtils.isSameDay(d, today);

              return Material(
                color: isSelected ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: enabled ? () => onSelect(d) : null,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: !isSelected && isToday
                          ? Border.all(color: scheme.primary, width: 1.2)
                          : null,
                    ),
                    child: Text(
                      '$dayNum',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isSelected || isToday
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: !enabled
                            ? scheme.onSurface.withValues(alpha: 0.3)
                            : isSelected
                            ? scheme.onPrimary
                            : isToday
                            ? scheme.primary
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _YearGrid extends StatelessWidget {
  const _YearGrid({
    required this.selectedYear,
    required this.firstYear,
    required this.lastYear,
    required this.onSelect,
  });

  final int selectedYear;
  final int firstYear;
  final int lastYear;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = (lastYear - firstYear + 1).clamp(1, 200);
    return SizedBox(
      height: 240,
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: count,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.1,
        ),
        itemBuilder: (context, index) {
          final year = firstYear + index;
          final selected = year == selectedYear;
          return Material(
            color: selected
                ? scheme.primary
                : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => onSelect(year),
              child: Center(
                child: Text(
                  '$year',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.onPrimary : scheme.onSurface,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
