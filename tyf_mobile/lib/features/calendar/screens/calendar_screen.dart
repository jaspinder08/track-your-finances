import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/design/app_icons.dart';
import '../../../core/design/surface.dart';
import '../../../core/design/tokens.dart';
import '../../../core/utils/money.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/entry_repository.dart';
import '../../transactions/data/transaction_options.dart';
import '../../accounts/data/account_repository.dart';
import '../../analytics/services/cash_flow_forecast.dart';
import '../../analytics/widgets/analytics_money_cards.dart' show MemberSwitch;
import '../../couple/data/members.dart';
import '../data/calendar_month_provider.dart';
import '../widgets/day_entries_sheet.dart';
import '../../../core/design/palette.dart';

enum _CalendarFilter { all, income, expense }

/// Home tab: month summary header, category spend bar, and month calendar.
/// Tap any day to select it and open its bottom sheet.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  DateTime? _selectedDay;
  _CalendarFilter _filter = _CalendarFilter.all;
  bool _heatmapOn = false;

  void _open(BuildContext context, DateTime day) {
    setState(() => _selectedDay = day);
    showDayEntriesSheet(context, day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;
    final summary = ref.watch(calendarMonthSummaryProvider);
    final members = ref.watch(membersProvider);
    final member = ref.watch(calendarMemberProvider);
    final byDay = entriesOfMember(
      ref.watch(entriesByDayProvider),
      members,
      member,
    );

    final month = summary.month;
    final today = summary.today;
    final selectedDay = _selectedDay ?? today;
    final days = summary.days;
    final maxDayExpense = summary.maxDayExpense;
    final rows = (days.length / 7).ceil();

    // Repeating payments still to come on the visible days.
    final plannedOut = <DateTime, int>{};
    for (final p in CashFlowForecast.plannedItems(
      entries: ref.watch(entriesProvider).value ?? const <Entry>[],
      accounts: ref.watch(accountsProvider),
      after: today,
      before: days.last.add(const Duration(days: 1)),
    )) {
      if (p.paise >= 0) continue;
      final d = DateUtils.dateOnly(p.date);
      plannedOut[d] = (plannedOut[d] ?? 0) - p.paise;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        4,
        12,
        MediaQuery.paddingOf(context).bottom + 4,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        decoration: BoxDecoration(
          color: light ? scheme.surface : scheme.cardFill(0.45),
          borderRadius: BorderRadius.circular(AppTheme.radius),
          border: Border.all(color: scheme.cardBorder),
        ),
        child: Column(
          children: [
            _CalendarToolbar(
              month: month,
              filter: _filter,
              heatmapOn: _heatmapOn,
              onMonthTap: () => showMonthPickerSheet(
                context,
                selected: month,
                onSelected: ref.read(selectedMonthProvider.notifier).setMonth,
              ),
              onFilterChanged: (f) {
                HapticFeedback.selectionClick();
                setState(() => _filter = f);
              },
              onToggleHeatmap: () {
                HapticFeedback.selectionClick();
                setState(() => _heatmapOn = !_heatmapOn);
              },
            ),
            if (members.shared) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: MemberSwitch(
                  value: member,
                  onChanged: ref.read(calendarMemberProvider.notifier).set,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                for (final d in [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ])
                  Expanded(
                    child: Text(
                      d,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: LayoutBuilder(
                builder: (context, grid) {
                  final cellW = (grid.maxWidth - 6 * 6) / 7;
                  final cellH = (grid.maxHeight - 6 * (rows - 1)) / rows;
                  return GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      childAspectRatio: cellW / cellH,
                    ),
                    itemCount: days.length,
                    itemBuilder: (context, i) {
                      final day = days[i];
                      final entries = byDay[day] ?? const <Entry>[];
                      // Money saved shows like a transfer, not as spending.
                      int total(EntryType t) => entries
                          .where((e) => e.type == t && !e.isSaving)
                          .fold(0, (s, e) => s + e.amountPaise);
                      final expense = total(EntryType.expense);
                      return _DayCell(
                        day: day,
                        inMonth: day.month == month.month,
                        isToday: day == today,
                        isSelected: DateUtils.isSameDay(day, selectedDay),
                        income: total(EntryType.income),
                        expense: expense,
                        heat: day.month == month.month && maxDayExpense > 0
                            ? expense / maxDayExpense
                            : 0,
                        heatmapOn: _heatmapOn,
                        filter: _filter,
                        hasTransfer: entries.any(
                          (e) => e.type == EntryType.transfer || e.isSaving,
                        ),
                        planned: plannedOut[day] ?? 0,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _open(context, day);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarToolbar extends StatelessWidget {
  const _CalendarToolbar({
    required this.month,
    required this.filter,
    required this.heatmapOn,
    required this.onMonthTap,
    required this.onFilterChanged,
    required this.onToggleHeatmap,
  });

  final DateTime month;
  final _CalendarFilter filter;
  final bool heatmapOn;
  final VoidCallback onMonthTap;
  final ValueChanged<_CalendarFilter> onFilterChanged;
  final VoidCallback onToggleHeatmap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;
    final showYear = month.year != DateTime.now().year;
    final monthLabel = DateFormat(showYear ? 'MMM y' : 'MMMM').format(month);

    Widget chip(String label, _CalendarFilter value) {
      final selected = filter == value;
      return InkWell(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        onTap: () => onFilterChanged(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: light ? 0.12 : 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.45)
                  : scheme.cardBorder,
              width: 0.75,
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip('All', _CalendarFilter.all),
                const SizedBox(width: 5),
                chip('Income', _CalendarFilter.income),
                const SizedBox(width: 5),
                chip('Expense', _CalendarFilter.expense),
                const SizedBox(width: 5),
                Tooltip(
                  message: 'Spending heatmap',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    onTap: onToggleHeatmap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: heatmapOn
                            ? const Color(
                                0xFFF5A97F,
                              ).withValues(alpha: light ? 0.24 : 0.20)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: heatmapOn
                              ? AppPalette.heat.withValues(alpha: 0.6)
                              : scheme.cardBorder,
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: heatmapOn
                                  ? AppPalette.heatStrong
                                  : scheme.onSurfaceVariant.withValues(
                                      alpha: 0.6,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Heat',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: heatmapOn
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: heatmapOn
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: 'Select month, ${DateFormat('MMMM y').format(month)}',
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            onTap: onMonthTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    monthLabel,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 2),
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
      ],
    );
  }
}

/// Neutral day cell with subtle borders, clean income/expense text,
/// primary-blue selection highlight, and optional peach spending heatmap.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.income,
    required this.expense,
    required this.heat,
    required this.heatmapOn,
    required this.filter,
    required this.hasTransfer,
    required this.onTap,
    this.planned = 0,
  });

  /// Repeating payments due this (future) day, e.g. an EMI.
  final int planned;
  final DateTime day;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final int income;
  final int expense;
  final double heat;
  final bool heatmapOn;
  final _CalendarFilter filter;
  final bool hasTransfer;
  final VoidCallback onTap;

  Color? _heatmapColor(bool light) {
    if (!heatmapOn || !inMonth || expense <= 0) return null;
    const peach = AppPalette.heat;
    if (heat <= 0.33) {
      return peach.withValues(alpha: light ? 0.12 : 0.10);
    }
    if (heat <= 0.66) {
      return peach.withValues(alpha: light ? 0.22 : 0.17);
    }
    return peach.withValues(alpha: light ? 0.34 : 0.25);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = scheme.isLight;

    final showIncome =
        income > 0 &&
        (filter == _CalendarFilter.all || filter == _CalendarFilter.income);
    final showExpense =
        expense > 0 &&
        (filter == _CalendarFilter.all || filter == _CalendarFilter.expense);
    final showTransfer = hasTransfer && filter == _CalendarFilter.all;
    final active = showIncome || showExpense || showTransfer;

    final baseFill = inMonth
        ? (light ? scheme.surface : scheme.cardFill(0.35))
        : (light ? scheme.surfaceContainerLowest : scheme.cardFill(0.14));

    final heatFill = _heatmapColor(light);
    final selectedFill = scheme.primary.withValues(alpha: light ? 0.10 : 0.18);

    final Color fill = isSelected
        ? Color.alphaBlend(selectedFill, heatFill ?? baseFill)
        : (heatFill != null ? Color.alphaBlend(heatFill, baseFill) : baseFill);

    final borderColor = isSelected
        ? scheme.primary
        : inMonth
        ? scheme.cardBorder
        : scheme.cardBorder.withValues(alpha: 0.45);

    // One announcement per day instead of loose numbers: date, what
    // happened, and what a tap does.
    final label = [
      DateFormat('EEEE d MMMM').format(day),
      if (isToday) 'today',
      if (isSelected) 'selected',
      if (showExpense) 'spent ${Money.format(expense)}',
      if (showIncome) 'earned ${Money.format(income)}',
      if (showTransfer) 'has a transfer',
      if (planned > 0) 'planned payments ${Money.format(planned)}',
      if (!active && planned == 0) 'nothing added',
    ].join(', ');

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      hint: active ? 'Show entries' : 'Add an entry',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.5 : 0.75,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${day.day}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: isSelected || isToday
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: isSelected || isToday
                          ? scheme.primary
                          : inMonth
                          ? scheme.onSurface
                          : scheme.onSurface.withValues(alpha: 0.35),
                    ),
                  ),
                  if (isToday && !isSelected) ...[
                    const SizedBox(width: 2),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
              if (!active && planned > 0 && filter != _CalendarFilter.income)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          AppIcons.eventRounded,
                          size: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '−${Money.compact(planned)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontStyle: FontStyle.italic,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (active) ...[
                const SizedBox(height: 2),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showIncome)
                          _CellAmount(
                            '+${Money.compact(income)}',
                            FinanceColors.incomeOf(context),
                          ),
                        if (showExpense)
                          _CellAmount(
                            '−${Money.compact(expense)}',
                            FinanceColors.expenseOf(context),
                          ),
                        if (showTransfer)
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              AppIcons.swapHorizRounded,
                              size: 11,
                              color: scheme.primary,
                              semanticLabel: 'Transfer',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CellAmount extends StatelessWidget {
  const _CellAmount(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    ),
  );
}
