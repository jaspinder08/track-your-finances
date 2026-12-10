import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/app_icons.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../app/theme/theme_controller.dart';
import '../../accounts/data/account_balances.dart';
import '../../accounts/data/account_repository.dart';
import '../../couple/data/members.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/entry_repository.dart';
import '../../transactions/data/transaction_options.dart';
import '../../../core/design/tokens.dart';

/// Holds the currently viewed month on the Calendar tab so both the TopBar
/// month dropdown and CalendarScreen stay in sync.
class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month);
  }

  void shift(int deltaMonths) {
    state = DateTime(state.year, state.month + deltaMonths);
  }
}

final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

/// Couple Mode: whose entries the calendar shows (a member id, or null for
/// everyone).
class CalendarMemberNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? member) => state = member;
}

final calendarMemberProvider =
    NotifierProvider<CalendarMemberNotifier, String?>(
      CalendarMemberNotifier.new,
    );

/// [byDay] with only [member]'s entries (all of them when null or not
/// sharing).
Map<DateTime, List<Entry>> entriesOfMember(
  Map<DateTime, List<Entry>> byDay,
  Members members,
  String? member,
) {
  if (member == null || !members.shared) return byDay;
  return {
    for (final d in byDay.entries)
      d.key: [
        for (final e in d.value)
          if (members.belongs(e, member)) e,
      ],
  };
}

/// Precomputed monthly presentation data for [CalendarScreen].
@immutable
class CalendarMonthSummary {
  const CalendarMonthSummary({
    required this.month,
    required this.today,
    required this.days,
    required this.monthIncome,
    required this.monthExpense,
    required this.maxDayExpense,
    required this.balancePaise,
    required this.streak,
    required this.sortedCategories,
  });

  final DateTime month;
  final DateTime today;
  final List<DateTime> days;
  final int monthIncome;
  final int monthExpense;
  final int maxDayExpense;
  final int balancePaise;
  final int streak;
  final List<MapEntry<String, int>> sortedCategories;
}

int computeActivityStreak(Map<DateTime, List<Entry>> byDay, DateTime today) {
  var cursor = byDay.containsKey(today)
      ? today
      : today.subtract(const Duration(days: 1));
  var streak = 0;
  while (byDay.containsKey(cursor) && byDay[cursor]!.isNotEmpty) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

final calendarMonthSummaryProvider = Provider<CalendarMonthSummary>((ref) {
  final month = ref.watch(selectedMonthProvider);
  final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
  final byDay = entriesOfMember(
    ref.watch(entriesByDayProvider),
    ref.watch(membersProvider),
    ref.watch(calendarMemberProvider),
  );
  final today = DateUtils.dateOnly(DateTime.now());

  final isCurrentMonth = month.year == today.year && month.month == today.month;
  final asOf = isCurrentMonth
      ? today
      : DateTime(month.year, month.month + 1, 0);
  final accountList = ref.watch(accountsProvider);
  // Same rule as the header's balance: spending money minus card due and
  // goal money; investments and loans aren't counted.
  final m = summarizeMoney(
    accountBalances(
      entries,
      asOf,
      list: accountList,
      from: balancesFrom(ref.watch(sharedPreferencesProvider)),
    ),
    accountList,
    entries,
  );
  final balancePaise = m.spendable - m.cardDue - m.reserved;

  final first = DateTime(month.year, month.month, 1);
  final start = first.subtract(Duration(days: first.weekday - 1));
  final last = DateTime(month.year, month.month + 1, 0);
  final end = last.add(Duration(days: 7 - last.weekday));
  final days = List.generate(
    end.difference(start).inDays + 1,
    (i) => DateTime(start.year, start.month, start.day + i),
  );

  var monthIncome = 0, monthExpense = 0, maxDayExpense = 0;
  final categorySpend = <String, int>{};
  for (final e in byDay.entries) {
    if (e.key.year != month.year || e.key.month != month.month) continue;
    var dayExpense = 0;
    for (final x in e.value) {
      if (x.type == EntryType.income) monthIncome += x.amountPaise;
      if (x.type == EntryType.expense) {
        dayExpense += x.amountPaise;
        final cat = x.data.category ?? 'Other';
        categorySpend[cat] = (categorySpend[cat] ?? 0) + x.amountPaise;
      }
    }
    monthExpense += dayExpense;
    if (dayExpense > maxDayExpense) maxDayExpense = dayExpense;
  }

  final sortedCategories = categorySpend.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  return CalendarMonthSummary(
    month: month,
    today: today,
    days: days,
    monthIncome: monthIncome,
    monthExpense: monthExpense,
    maxDayExpense: maxDayExpense,
    balancePaise: balancePaise,
    streak: computeActivityStreak(byDay, today),
    sortedCategories: sortedCategories,
  );
});

/// Precomputed daily summary for [DayEntriesSheet].
@immutable
class DaySummary {
  const DaySummary({
    required this.entries,
    required this.spent,
    required this.income,
    required this.net,
  });

  final List<Entry> entries;
  final int spent;
  final int income;
  final int net;
  int get headerAmount => spent > 0 ? spent : net.abs();
}

final daySummaryProvider = Provider.family<DaySummary, DateTime>((ref, day) {
  final entries =
      entriesOfMember(
        ref.watch(entriesByDayProvider),
        ref.watch(membersProvider),
        ref.watch(calendarMemberProvider),
      )[day] ??
      const <Entry>[];
  final spent = entries
      .where((e) => e.type == EntryType.expense)
      .fold(0, (s, e) => s + e.amountPaise);
  final income = entries
      .where((e) => e.type == EntryType.income)
      .fold(0, (s, e) => s + e.amountPaise);
  final net = entries.fold(0, (s, e) => s + e.balanceEffect);
  return DaySummary(entries: entries, spent: spent, income: income, net: net);
});

/// Opens a clean month/year picker bottom sheet.
Future<void> showMonthPickerSheet(
  BuildContext context, {
  required DateTime selected,
  required ValueChanged<DateTime> onSelected,
}) async {
  await showAppSheet<void>(
    context: context,
    builder: (ctx) => _MonthPickerSheet(
      initial: selected,
      onSelected: (m) {
        HapticFeedback.selectionClick();
        onSelected(m);
        Navigator.of(ctx).pop();
      },
    ),
  );
}

class _MonthPickerSheet extends StatefulWidget {
  const _MonthPickerSheet({required this.initial, required this.onSelected});

  final DateTime initial;
  final ValueChanged<DateTime> onSelected;

  @override
  State<_MonthPickerSheet> createState() => _MonthPickerSheetState();
}

class _MonthPickerSheetState extends State<_MonthPickerSheet> {
  late int _year = widget.initial.year;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous year',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _year--);
                },
                icon: const Icon(AppIcons.chevronLeftRounded),
              ),
              Expanded(
                child: Text(
                  '$_year',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next year',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => _year++);
                },
                icon: const Icon(AppIcons.chevronRightRounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.3,
            ),
            itemCount: 12,
            itemBuilder: (context, index) {
              final monthNum = index + 1;
              final isSelected =
                  _year == widget.initial.year &&
                  monthNum == widget.initial.month;
              final isCurrent = _year == now.year && monthNum == now.month;
              final label = DateFormat('MMM').format(DateTime(_year, monthNum));

              return Material(
                color: isSelected
                    ? scheme.primary
                    : scheme.surfaceContainerHigh.withValues(alpha: 0.65),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.hero),
                  side: BorderSide(
                    color: isSelected
                        ? scheme.primary
                        : isCurrent
                        ? scheme.primary.withValues(alpha: 0.5)
                        : scheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.hero),
                  onTap: () => widget.onSelected(DateTime(_year, monthNum)),
                  child: Center(
                    child: Text(
                      label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: isSelected ? scheme.onPrimary : scheme.onSurface,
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
