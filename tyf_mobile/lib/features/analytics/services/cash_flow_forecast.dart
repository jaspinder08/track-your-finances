import 'package:flutter/foundation.dart';

import '../../accounts/data/account.dart';
import '../../accounts/data/account_balances.dart';
import '../../goals/data/goal.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/recurrence.dart';
import '../../transactions/data/transaction_options.dart';

/// One planned payment or receipt from a repeating entry.
@immutable
class PlannedItem {
  const PlannedItem({
    required this.date,
    required this.name,
    required this.paise,
    required this.kind,
    this.left,
  });

  final DateTime date;
  final String name;

  /// Effect on spendable money: + comes in, − goes out.
  final int paise;
  final PlannedKind kind;

  /// For a series that ends: payments still to come after this one.
  final int? left;
}

enum PlannedKind { income, bill, investment, loan, card, other }

/// One month of the forecast. All amounts in paise; outflows positive.
@immutable
class ForecastMonth {
  const ForecastMonth({
    required this.month,
    required this.income,
    required this.fixed,
    required this.everyday,
    required this.invested,
    required this.goals,
    required this.endPaise,
  });

  final DateTime month;
  final int income;

  /// Repeating bills and EMIs (expenses, and transfers to loans or cards).
  final int fixed;

  /// Day-to-day spending, from the recent average.
  final int everyday;

  /// Repeating money put aside: SIPs and the like (savings category, or a
  /// transfer into an investment account).
  final int invested;

  /// Put aside for goals this month.
  final int goals;

  /// Spendable money expected at the end of the month.
  final int endPaise;

  int get net => income - fixed - everyday - invested - goals;
}

/// Something that changes the months ahead, for "Changes ahead".
@immutable
class ForecastEvent {
  const ForecastEvent({
    required this.month,
    required this.label,
    this.paise,
    this.monthly = false,
  });
  final DateTime month;
  final String label;

  /// + frees money, − costs money. Null for a milestone.
  final int? paise;

  /// True when [paise] is per month from then on.
  final bool monthly;
}

@immutable
class AffordAnswer {
  const AffordAnswer({
    required this.month,
    required this.ok,
    required this.leftPaise,
    this.earliest,
  });

  final DateTime month;
  final bool ok;

  /// Money left that month after paying (negative = short by).
  final int leftPaise;

  /// When [ok] is false: the first month it would work, if any.
  final DateTime? earliest;
}

/// A 12-month cash-flow estimate, from:
/// - spendable money today (after goal money and the card bill),
/// - repeating entries (salaries, rent, EMIs, SIPs), stopping when a
///   series ends,
/// - everyday spending: the average of the last 3 full months,
/// - what each goal needs per month to finish on time.
/// One-off income isn't assumed, so the estimate leans cautious.
@immutable
class CashFlowForecast {
  const CashFlowForecast({
    required this.startPaise,
    required this.months,
    required this.upcoming,
    required this.events,
    required this.everydayAverage,
    required this.historyMonths,
  });

  final int startPaise;
  final List<ForecastMonth> months;

  /// Planned items in the next 30 days, soonest first.
  final List<PlannedItem> upcoming;
  final List<ForecastEvent> events;
  final int everydayAverage;

  /// How many past months the average is based on (0–3).
  final int historyMonths;

  /// The month with the least money left.
  ForecastMonth get tightest =>
      months.reduce((a, b) => b.endPaise < a.endPaise ? b : a);

  /// An average of the months after this one.
  ForecastMonth get typical {
    final rest = months.length > 1 ? months.sublist(1) : months;
    int avg(int Function(ForecastMonth) f) =>
        (rest.fold(0, (s, m) => s + f(m)) / rest.length).round();
    return ForecastMonth(
      month: rest.first.month,
      income: avg((m) => m.income),
      fixed: avg((m) => m.fixed),
      everyday: avg((m) => m.everyday),
      invested: avg((m) => m.invested),
      goals: avg((m) => m.goals),
      endPaise: rest.last.endPaise,
    );
  }

  /// Can [paise] be spent in [month] without any later month going below
  /// zero? If not, the first month where it can.
  AffordAnswer canAfford(int paise, DateTime month) {
    bool fits(int i) => months.skip(i).every((m) => m.endPaise - paise >= 0);
    final i = months.indexWhere(
      (m) => m.month.year == month.year && m.month.month == month.month,
    );
    if (i < 0) {
      return AffordAnswer(month: month, ok: false, leftPaise: -paise);
    }
    final left = months[i].endPaise - paise;
    if (fits(i)) return AffordAnswer(month: month, ok: true, leftPaise: left);
    DateTime? earliest;
    for (var j = i + 1; j < months.length; j++) {
      if (fits(j)) {
        earliest = months[j].month;
        break;
      }
    }
    return AffordAnswer(
      month: month,
      ok: false,
      leftPaise: left,
      earliest: earliest,
    );
  }

  static CashFlowForecast compute({
    required List<Entry> entries,
    required List<Account> accounts,
    required DateTime now,
    int monthsAhead = 12,
    DateTime? balancesFrom,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final live = [
      for (final e in entries)
        if (!e.isDeleted) e,
    ];
    final summary = summarizeMoney(
      accountBalances(live, now, list: accounts, from: balancesFrom),
      accounts,
      live,
    );
    final start = summary.available;

    // Everyday spending: one-off expenses in the last 3 full months.
    final thisMonth = DateTime(today.year, today.month);
    final past = [
      for (var i = 1; i <= 3; i++)
        DateTime(thisMonth.year, thisMonth.month - i),
    ];
    bool oneOff(Entry e) => e.seriesId == null && e.data.repeat == null;
    int spentIn(DateTime m, {DateTime? upTo}) => live
        .where(
          (e) =>
              e.isSpending &&
              oneOff(e) &&
              e.date.year == m.year &&
              e.date.month == m.month &&
              (upTo == null || !e.date.isAfter(upTo)),
        )
        .fold(0, (s, e) => s + e.amountPaise);
    final firstEntry = live.isEmpty
        ? null
        : live.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);
    final counted = [
      for (final m in past)
        if (firstEntry != null &&
            !DateTime(
              m.year,
              m.month + 1,
            ).isBefore(DateTime(firstEntry.year, firstEntry.month + 1)))
          m,
    ];
    final everydayAvg = counted.isEmpty
        ? 0
        : (counted.fold(0, (s, m) => s + spentIn(m)) / counted.length).round();

    // Planned items from repeating entries, from tomorrow on.
    final end = DateTime(thisMonth.year, thisMonth.month + monthsAhead);
    final planned = plannedItems(
      entries: live,
      accounts: accounts,
      after: today,
      before: end,
    );

    // Goals: what each needs per month until its target month.
    final goals = [
      for (final e in live)
        if (e.type == EntryType.goal) Goal(e, now: now),
    ];

    final months = <ForecastMonth>[];
    var balance = start;
    for (var i = 0; i < monthsAhead; i++) {
      final m = DateTime(thisMonth.year, thisMonth.month + i);
      final items = planned.where(
        (p) => p.date.year == m.year && p.date.month == m.month,
      );
      int sum(bool Function(PlannedItem) test) =>
          items.where(test).fold(0, (s, p) => s + p.paise.abs());
      final income = sum((p) => p.paise > 0);
      final invested = sum((p) => p.kind == PlannedKind.investment);
      final fixed = sum((p) => p.paise < 0 && p.kind != PlannedKind.investment);
      // This month: only what's left of the usual everyday spending.
      final everyday = i == 0
          ? (everydayAvg - spentIn(m, upTo: today)).clamp(0, everydayAvg)
          : everydayAvg;
      final goalSaving = goals.fold(0, (s, g) {
        if (g.isDone) return s;
        final target = DateTime(g.targetDate.year, g.targetDate.month);
        return target.isBefore(m) ? s : s + g.perMonthPaise;
      });
      balance += income - fixed - everyday - invested - goalSaving;
      months.add(
        ForecastMonth(
          month: m,
          income: income,
          fixed: fixed,
          everyday: everyday,
          invested: invested,
          goals: goalSaving,
          endPaise: balance,
        ),
      );
    }

    // Changes ahead: series that end, yearly payments, goals reached.
    final events = <ForecastEvent>[];
    for (final root in live.where((e) => e.isSeriesRoot)) {
      final r = root.data.repeat!;
      final last = lastOccurrence(root.date, r);
      final name = root.data.name ?? root.data.category ?? 'Payment';
      if (last != null && last.isAfter(today) && last.isBefore(end)) {
        final next = DateTime(last.year, last.month + 1);
        if (next.isBefore(end)) {
          events.add(
            ForecastEvent(
              month: next,
              label: '$name ends',
              paise: root.type == EntryType.income
                  ? -root.amountPaise
                  : root.amountPaise,
              monthly: r.unit == RepeatUnit.month && r.every == 1,
            ),
          );
        }
      }
      final yearly =
          r.unit == RepeatUnit.year ||
          (r.unit == RepeatUnit.month && r.every >= 6);
      if (yearly && root.type != EntryType.income) {
        for (final p in planned.where(
          (p) => p.name == name && p.paise < 0 && p.date.isAfter(today),
        )) {
          events.add(
            ForecastEvent(
              month: DateTime(p.date.year, p.date.month),
              label: name,
              paise: p.paise,
            ),
          );
        }
      }
    }
    for (final g in goals) {
      if (g.isDone) continue;
      final target = DateTime(g.targetDate.year, g.targetDate.month);
      if (!target.isBefore(thisMonth) && target.isBefore(end)) {
        events.add(
          ForecastEvent(month: target, label: '${g.name} goal reached'),
        );
      }
    }
    events.sort((a, b) => a.month.compareTo(b.month));

    final soon = today.add(const Duration(days: 30));
    return CashFlowForecast(
      startPaise: start,
      months: months,
      upcoming: [
        for (final p in planned)
          if (!p.date.isAfter(soon)) p,
      ],
      events: events,
      everydayAverage: everydayAvg,
      historyMonths: counted.length,
    );
  }

  /// What repeating entries will bring in or take out, dated after [after]
  /// and before [before], soonest first. Series that end stop on time.
  static List<PlannedItem> plannedItems({
    required List<Entry> entries,
    required List<Account> accounts,
    required DateTime after,
    required DateTime before,
  }) {
    final types = {for (final a in accounts) a.name: a.type};
    AccountType typeOf(String? name) => types[name] ?? AccountType.bank;
    bool liquid(String? name) =>
        name != null && name != adjustmentAccount && typeOf(name).isLiquid;
    final out = <PlannedItem>[];
    for (final root in entries.where((e) => !e.isDeleted && e.isSeriesRoot)) {
      final r = root.data.repeat!;
      final d = root.data;
      final total = r.times;
      for (var n = 0; ; n++) {
        if (total != null && n >= total) break;
        final date = occurrence(root.date, r, n);
        if (!date.isBefore(before)) break;
        if (!date.isAfter(after)) continue;
        final (paise, kind) = switch (root.type) {
          EntryType.income => (d.amountPaise, PlannedKind.income),
          EntryType.expense => (
            -d.amountPaise,
            isSavingsCategory(d.category)
                ? PlannedKind.investment
                : PlannedKind.bill,
          ),
          EntryType.transfer => _transfer(d, liquid, typeOf),
          EntryType.goal => (0, PlannedKind.other),
        };
        if (paise == 0) continue;
        out.add(
          PlannedItem(
            date: date,
            name: d.name ?? d.category ?? d.toAccount ?? 'Payment',
            paise: paise,
            kind: kind,
            left: total == null ? null : total - n - 1,
          ),
        );
      }
    }
    return out..sort((a, b) => a.date.compareTo(b.date));
  }

  /// A transfer's effect on spendable money: leaving it is an outflow,
  /// arriving in it an inflow, moving between two spendable accounts
  /// nothing.
  static (int, PlannedKind) _transfer(
    EntryDraft d,
    bool Function(String?) liquid,
    AccountType Function(String?) typeOf,
  ) {
    final fromLiquid = liquid(d.fromAccount);
    final toLiquid = liquid(d.toAccount);
    if (fromLiquid == toLiquid) return (0, PlannedKind.other);
    // Card purchases already count as everyday spending, and the card bill
    // was taken off at the start: paying it isn't spending again.
    if (typeOf(d.toAccount) == AccountType.creditCard) {
      return (0, PlannedKind.card);
    }
    if (!fromLiquid) return (d.amountPaise, PlannedKind.income);
    final kind = switch (typeOf(d.toAccount)) {
      AccountType.investment => PlannedKind.investment,
      AccountType.loan => PlannedKind.loan,
      AccountType.creditCard => PlannedKind.card,
      _ => PlannedKind.other,
    };
    return (-d.amountPaise, kind);
  }
}
