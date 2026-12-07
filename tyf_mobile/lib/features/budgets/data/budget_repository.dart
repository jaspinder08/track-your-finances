import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../database/database_helper.dart';
import '../../../database/tables/category_budget_table.dart';
import '../../categories/data/category_repository.dart';
import '../../transactions/data/entry.dart';
import '../../transactions/data/entry_repository.dart';
import '../../transactions/data/transaction_options.dart';

/// Formats a [DateTime] into `'YYYY-MM'` for month-scoped budget records.
String budgetMonthKey(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

DateTime _dateFromMonthKey(String key) {
  final parts = key.split('-');
  if (parts.length != 2) {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }
  return DateTime(int.parse(parts[0]), int.parse(parts[1]));
}

/// A monthly spending limit (either `'__overall__'` or an expense category),
/// scoped to [monthKey] (`'YYYY-MM'` or `'recurring'`).
@immutable
class CategoryBudget {
  const CategoryBudget({
    required this.category,
    required this.limitPaise,
    this.alertAt80 = true,
    this.monthKey = '',
    this.effectiveFrom,
  });

  final String category;
  final int limitPaise;
  final bool alertAt80;

  /// `'YYYY-MM'` for a month-specific budget, or `'recurring'` for a template.
  /// Empty string defaults to the current month when persisted.
  final String monthKey;

  /// Starting `'YYYY-MM'` when [monthKey] is `'recurring'`.
  final String? effectiveFrom;

  bool get isOverall => category == CategoryBudgetTable.overallCategory;
  bool get isRecurring => monthKey == CategoryBudgetTable.recurringMonthKey;

  CategoryBudget copyWith({
    String? category,
    int? limitPaise,
    bool? alertAt80,
    String? monthKey,
    String? effectiveFrom,
  }) => CategoryBudget(
    category: category ?? this.category,
    limitPaise: limitPaise ?? this.limitPaise,
    alertAt80: alertAt80 ?? this.alertAt80,
    monthKey: monthKey ?? this.monthKey,
    effectiveFrom: effectiveFrom ?? this.effectiveFrom,
  );
}

abstract class BudgetRepository {
  Future<List<CategoryBudget>> all();

  /// Creates or replaces the budget for `(monthKey, category)`.
  Future<void> save(CategoryBudget budget);

  /// Soft-deletes `(monthKey, category)` if [monthKey] is given, or all
  /// records for [category] when [monthKey] is null.
  Future<void> remove(String category, {String? monthKey});

  Future<void> rename(String from, String to);

  /// True if any row (active or soft-deleted) exists for `(monthKey, category)`.
  Future<bool> hasAnyRecordFor(String monthKey, String category);
}

class SqliteBudgetRepository implements BudgetRepository {
  SqliteBudgetRepository(this._helper);
  final DatabaseHelper _helper;
  static const _uuid = Uuid();
  static const _t = CategoryBudgetTable.tableName;

  String _resolvedMonthKey(String raw) =>
      raw.isEmpty ? budgetMonthKey(DateTime.now()) : raw;

  @override
  Future<List<CategoryBudget>> all() async {
    final db = await _helper.database;
    final rows = await db.query(
      _t,
      where: '${CategoryBudgetTable.colIsDeleted} = 0',
    );
    return [
      for (final r in rows)
        CategoryBudget(
          category: r[CategoryBudgetTable.colCategory] as String,
          limitPaise: r[CategoryBudgetTable.colLimitPaise] as int,
          alertAt80: r[CategoryBudgetTable.colAlert] == 1,
          monthKey: (r[CategoryBudgetTable.colMonthKey] as String?) ?? '',
          effectiveFrom: r[CategoryBudgetTable.colEffectiveFrom] as String?,
        ),
    ];
  }

  @override
  Future<void> save(CategoryBudget b) async {
    final db = await _helper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final mKey = _resolvedMonthKey(b.monthKey);
    final values = {
      CategoryBudgetTable.colLimitPaise: b.limitPaise,
      CategoryBudgetTable.colAlert: b.alertAt80 ? 1 : 0,
      CategoryBudgetTable.colEffectiveFrom: b.effectiveFrom,
      CategoryBudgetTable.colIsDeleted: 0,
      CategoryBudgetTable.colUpdatedAt: now,
    };
    final n = await db.update(
      _t,
      {...values, CategoryBudgetTable.colSyncStatus: 'pending_update'},
      where:
          '${CategoryBudgetTable.colMonthKey} = ? AND ${CategoryBudgetTable.colCategory} = ?',
      whereArgs: [mKey, b.category],
    );
    if (n == 0) {
      await db.insert(_t, {
        ...values,
        CategoryBudgetTable.colId: _uuid.v4(),
        CategoryBudgetTable.colMonthKey: mKey,
        CategoryBudgetTable.colCategory: b.category,
        CategoryBudgetTable.colCreatedAt: now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    final db = await _helper.database;
    await db.update(
      _t,
      {
        CategoryBudgetTable.colCategory: to,
        CategoryBudgetTable.colSyncStatus: 'pending_update',
        CategoryBudgetTable.colUpdatedAt: DateTime.now()
            .toUtc()
            .toIso8601String(),
      },
      where: '${CategoryBudgetTable.colCategory} = ?',
      whereArgs: [from],
    );
  }

  @override
  Future<void> remove(String category, {String? monthKey}) async {
    final db = await _helper.database;
    final where = monthKey == null
        ? '${CategoryBudgetTable.colCategory} = ?'
        : '${CategoryBudgetTable.colMonthKey} = ? AND ${CategoryBudgetTable.colCategory} = ?';
    final args = monthKey == null ? [category] : [monthKey, category];
    await db.update(
      _t,
      {
        CategoryBudgetTable.colIsDeleted: 1,
        CategoryBudgetTable.colSyncStatus: 'pending_delete',
        CategoryBudgetTable.colUpdatedAt: DateTime.now()
            .toUtc()
            .toIso8601String(),
      },
      where: where,
      whereArgs: args,
    );
  }

  @override
  Future<bool> hasAnyRecordFor(String monthKey, String category) async {
    final db = await _helper.database;
    final rows = await db.query(
      _t,
      columns: [CategoryBudgetTable.colId],
      where:
          '${CategoryBudgetTable.colMonthKey} = ? AND ${CategoryBudgetTable.colCategory} = ?',
      whereArgs: [monthKey, category],
      limit: 1,
    );
    return rows.isNotEmpty;
  }
}

class InMemoryBudgetRepository implements BudgetRepository {
  final _items = <(String, String), CategoryBudget>{};
  final _deleted = <(String, String)>{};

  String _resolvedMonthKey(String raw) =>
      raw.isEmpty ? budgetMonthKey(DateTime.now()) : raw;

  @override
  Future<List<CategoryBudget>> all() async => _items.values.toList();

  @override
  Future<void> save(CategoryBudget b) async {
    final mKey = _resolvedMonthKey(b.monthKey);
    final key = (mKey, b.category);
    _deleted.remove(key);
    _items[key] = b.copyWith(monthKey: mKey);
  }

  @override
  Future<void> remove(String category, {String? monthKey}) async {
    if (monthKey != null) {
      final key = (monthKey, category);
      _items.remove(key);
      _deleted.add(key);
      return;
    }
    final keys = [
      for (final k in _items.keys)
        if (k.$2 == category) k,
    ];
    for (final k in keys) {
      _items.remove(k);
      _deleted.add(k);
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    final matching = [
      for (final entry in _items.entries)
        if (entry.key.$2 == from) entry,
    ];
    for (final entry in matching) {
      _items.remove(entry.key);
      _items[(entry.key.$1, to)] = entry.value.copyWith(category: to);
    }
  }

  @override
  Future<bool> hasAnyRecordFor(String monthKey, String category) async =>
      _items.containsKey((monthKey, category)) ||
      _deleted.contains((monthKey, category));
}

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => SqliteBudgetRepository(DatabaseHelper.instance),
);

final budgetsProvider =
    AsyncNotifierProvider<BudgetsNotifier, List<CategoryBudget>>(
      BudgetsNotifier.new,
    );

class BudgetsNotifier extends AsyncNotifier<List<CategoryBudget>> {
  BudgetRepository get _repo => ref.read(budgetRepositoryProvider);

  @override
  Future<List<CategoryBudget>> build() async {
    final repo = ref.watch(budgetRepositoryProvider);
    final all = await repo.all();
    final now = DateTime.now();
    final currentKey = budgetMonthKey(DateTime(now.year, now.month));
    final materialized = await _materializeRecurring(repo, all, currentKey);
    return materialized ? await repo.all() : all;
  }

  /// Idempotently materializes recurring rules into [targetMonthKey] if no
  /// record (active or soft-deleted) exists for that month yet.
  Future<bool> _materializeRecurring(
    BudgetRepository repo,
    List<CategoryBudget> all,
    String targetMonthKey,
  ) async {
    var changed = false;
    final recurring = all.where(
      (b) =>
          b.isRecurring &&
          b.effectiveFrom != null &&
          targetMonthKey.compareTo(b.effectiveFrom!) >= 0,
    );
    for (final r in recurring) {
      final exists = await repo.hasAnyRecordFor(targetMonthKey, r.category);
      if (!exists) {
        await repo.save(
          CategoryBudget(
            category: r.category,
            limitPaise: r.limitPaise,
            alertAt80: r.alertAt80,
            monthKey: targetMonthKey,
          ),
        );
        changed = true;
      }
    }
    return changed;
  }

  Future<void> save(CategoryBudget b) async {
    await _repo.save(b);
    state = AsyncData(await _repo.all());
  }

  Future<void> remove(String category, {String? monthKey}) async {
    await _repo.remove(category, monthKey: monthKey);
    state = AsyncData(await _repo.all());
  }

  /// Saves the overall monthly budget for [month], optionally enabling or
  /// updating the recurring rule for [month] and future months.
  Future<void> saveMonthlyBudget({
    required DateTime month,
    required int limitPaise,
    required bool repeatMonthly,
    bool updateExistingFuture = false,
  }) async {
    final mKey = budgetMonthKey(month);
    await _repo.save(
      CategoryBudget(
        category: CategoryBudgetTable.overallCategory,
        limitPaise: limitPaise,
        monthKey: mKey,
      ),
    );
    if (repeatMonthly) {
      final all = await _repo.all();
      final existingRule = all
          .where(
            (b) => b.isRecurring && b.category == CategoryBudgetTable.overallCategory,
          )
          .firstOrNull;
      final effFrom =
          existingRule?.effectiveFrom != null &&
              existingRule!.effectiveFrom!.compareTo(mKey) < 0
          ? existingRule.effectiveFrom!
          : mKey;
      await _repo.save(
        CategoryBudget(
          category: CategoryBudgetTable.overallCategory,
          limitPaise: limitPaise,
          monthKey: CategoryBudgetTable.recurringMonthKey,
          effectiveFrom: effFrom,
        ),
      );
      if (updateExistingFuture) {
        final futureRows = all.where(
          (b) =>
              !b.isRecurring &&
              b.category == CategoryBudgetTable.overallCategory &&
              b.monthKey.compareTo(mKey) > 0,
        );
        for (final f in futureRows) {
          await _repo.save(f.copyWith(limitPaise: limitPaise));
        }
      }
    }
    state = AsyncData(await _repo.all());
  }

  /// Saves a category budget for [month], optionally updating recurring rule.
  Future<void> saveCategoryBudget({
    required DateTime month,
    required CategoryBudget budget,
    bool repeatMonthly = false,
  }) async {
    final mKey = budgetMonthKey(month);
    await _repo.save(budget.copyWith(monthKey: mKey));
    if (repeatMonthly) {
      await _repo.save(
        budget.copyWith(
          monthKey: CategoryBudgetTable.recurringMonthKey,
          effectiveFrom: mKey,
        ),
      );
    }
    state = AsyncData(await _repo.all());
  }

  /// Copies overall + category budgets from the previous month into [targetMonth].
  Future<bool> copyFromPreviousMonth(DateTime targetMonth) async {
    final prev = DateTime(targetMonth.year, targetMonth.month - 1);
    final prevKey = budgetMonthKey(prev);
    final targetKey = budgetMonthKey(targetMonth);
    final all = await _repo.all();
    final prevRows = all.where((b) => b.monthKey == prevKey).toList();
    if (prevRows.isEmpty) return false;
    for (final r in prevRows) {
      await _repo.save(r.copyWith(monthKey: targetKey));
    }
    state = AsyncData(await _repo.all());
    return true;
  }
}

/// Selected month on the Budgets screen (defaults to current month).
class BudgetSelectedMonth extends Notifier<DateTime> {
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

final budgetSelectedMonthProvider =
    NotifierProvider<BudgetSelectedMonth, DateTime>(BudgetSelectedMonth.new);

/// Selected month's expense total per category name.
final monthSpendProvider = Provider<Map<String, int>>((ref) {
  final m = ref.watch(budgetSelectedMonthProvider);
  return _spendIn(ref.watch(entriesProvider).value, m.year, m.month);
});

/// Expense transaction count per category for the selected budget month.
final monthCategoryTxCountProvider = Provider<Map<String, int>>((ref) {
  final m = ref.watch(budgetSelectedMonthProvider);
  final out = <String, int>{};
  for (final e in ref.watch(entriesProvider).value ?? const <Entry>[]) {
    if (e.isDeleted || e.type != EntryType.expense) continue;
    if (e.date.year != m.year || e.date.month != m.month) continue;
    final c = e.data.category ?? 'Other';
    out[c] = (out[c] ?? 0) + 1;
  }
  return out;
});

/// Previous month's expense total per category (for budget suggestions).
final lastMonthSpendProvider = Provider<Map<String, int>>((ref) {
  final selected = ref.watch(budgetSelectedMonthProvider);
  final prev = DateTime(selected.year, selected.month - 1);
  return _spendIn(ref.watch(entriesProvider).value, prev.year, prev.month);
});

Map<String, int> _spendIn(List<Entry>? entries, int year, int month) {
  final out = <String, int>{};
  for (final e in entries ?? const <Entry>[]) {
    if (e.isDeleted || e.type != EntryType.expense) continue;
    if (e.date.year != year || e.date.month != month) continue;
    final c = e.data.category ?? 'Other';
    out[c] = (out[c] ?? 0) + e.amountPaise;
  }
  return out;
}

/// Pure resolver for a given [month] from [allRows] (concrete + recurring).
({
  CategoryBudget? overall,
  List<CategoryBudget> categories,
  bool isPlanned,
  bool isRecurringActive,
})
resolveMonthBudgets(
  List<CategoryBudget> allRows,
  DateTime month, {
  DateTime? now,
}) {
  final mKey = budgetMonthKey(month);
  final t = now ?? DateTime.now();
  final currentKey = budgetMonthKey(DateTime(t.year, t.month));
  final isFuture = mKey.compareTo(currentKey) > 0;

  final concreteOverall = allRows
      .where(
        (b) =>
            b.monthKey == mKey &&
            b.category == CategoryBudgetTable.overallCategory,
      )
      .firstOrNull;
  final recurringOverall = allRows
      .where(
        (b) =>
            b.isRecurring &&
            b.category == CategoryBudgetTable.overallCategory &&
            b.effectiveFrom != null &&
            mKey.compareTo(b.effectiveFrom!) >= 0,
      )
      .firstOrNull;

  final concreteCats = <String, CategoryBudget>{
    for (final b in allRows)
      if (b.monthKey == mKey &&
          b.category != CategoryBudgetTable.overallCategory)
        b.category: b,
  };
  final recurringCats = <String, CategoryBudget>{
    for (final b in allRows)
      if (b.isRecurring &&
          b.category != CategoryBudgetTable.overallCategory &&
          b.effectiveFrom != null &&
          mKey.compareTo(b.effectiveFrom!) >= 0)
        b.category: b,
  };

  final mergedCats = <String, CategoryBudget>{...concreteCats};
  for (final e in recurringCats.entries) {
    mergedCats.putIfAbsent(e.key, () => e.value);
  }

  final effectiveOverall = concreteOverall ?? recurringOverall;
  final isPlanned = isFuture && concreteOverall == null && recurringOverall != null;
  final isRecurringActive = recurringOverall != null;

  return (
    overall: effectiveOverall,
    categories: mergedCats.values.toList(),
    isPlanned: isPlanned,
    isRecurringActive: isRecurringActive,
  );
}

/// One budget row for the UI: limit, spent so far, and its category.
@immutable
class BudgetProgress {
  const BudgetProgress(this.budget, this.spentPaise, this.option);
  final CategoryBudget budget;
  final int spentPaise;
  final CategoryOption? option;

  int get leftPaise => budget.limitPaise - spentPaise;
  double get ratio => budget.limitPaise == 0 ? 0 : spentPaise / budget.limitPaise;
  bool get isOver => spentPaise > budget.limitPaise;
  bool get isNear => !isOver && ratio >= 0.8;
}

/// Category budgets for the selected month with spending progress, most-used first.
final budgetProgressProvider = Provider<List<BudgetProgress>>((ref) {
  final selectedMonth = ref.watch(budgetSelectedMonthProvider);
  final spend = ref.watch(monthSpendProvider);
  final cats = ref.watch(categorySetProvider).expense;
  final allRows = ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];
  final resolved = resolveMonthBudgets(allRows, selectedMonth);

  final list = [
    for (final b in resolved.categories)
      BudgetProgress(
        b,
        spend[b.category] ?? 0,
        cats.where((c) => c.name == b.category).firstOrNull,
      ),
  ]..sort((a, b) => b.ratio.compareTo(a.ratio));
  return list;
});

enum BudgetPace { onTrack, spendingFast, overBudget }

/// Precomputed monthly overview totals & pace for [BudgetsView].
@immutable
class BudgetOverview {
  const BudgetOverview({
    required this.month,
    required this.hasBudget,
    required this.isPlanned,
    required this.isRecurring,
    required this.limitPaise,
    required this.allocatedPaise,
    required this.unallocatedPaise,
    required this.spentPaise,
    required this.unbudgetedPaise,
    required this.leftPaise,
    required this.ratio,
    required this.daysLeft,
    required this.perDayPaise,
    required this.pace,
    required this.isCurrentMonth,
    required this.isCompletedMonth,
    required this.isFutureMonth,
    required this.hasPrevMonthBudget,
  });

  final DateTime month;
  final bool hasBudget;
  final bool isPlanned;
  final bool isRecurring;
  final int limitPaise;
  final int allocatedPaise;
  final int unallocatedPaise;
  final int spentPaise;
  final int unbudgetedPaise;
  final int leftPaise;
  final double ratio;
  final int daysLeft;
  final int perDayPaise;
  final BudgetPace pace;
  final bool isCurrentMonth;
  final bool isCompletedMonth;
  final bool isFutureMonth;
  final bool hasPrevMonthBudget;
}

BudgetOverview computeBudgetOverview({
  required DateTime month,
  required List<CategoryBudget> allRows,
  required Map<String, int> spend,
  DateTime? now,
}) {
  final t = now ?? DateTime.now();
  final resolved = resolveMonthBudgets(allRows, month, now: t);
  final allocated = resolved.categories.fold(0, (s, b) => s + b.limitPaise);
  final overallLimit = resolved.overall?.limitPaise ?? 0;
  final hasBudget =
      resolved.overall != null || resolved.categories.isNotEmpty;
  final limit = overallLimit > 0 ? overallLimit : allocated;
  final unallocated = limit - allocated;

  final totalSpent = spend.values.fold(0, (s, v) => s + v);
  final budgetedNames = {for (final c in resolved.categories) c.category};
  final budgetedSpent = spend.entries
      .where((e) => budgetedNames.contains(e.key))
      .fold(0, (s, e) => s + e.value);
  final unbudgetedSpent = (totalSpent - budgetedSpent).clamp(0, totalSpent);

  final left = limit - totalSpent;
  final ratio = limit == 0 ? 0.0 : totalSpent / limit;

  final currentMonth = DateTime(t.year, t.month);
  final selected = DateTime(month.year, month.month);
  final isCurrentMonth =
      selected.year == currentMonth.year &&
      selected.month == currentMonth.month;
  final isFutureMonth = selected.isAfter(currentMonth);
  final isCompletedMonth = selected.isBefore(currentMonth);

  final daysInMonth = DateTime(selected.year, selected.month + 1, 0).day;
  final int daysLeft;
  final double monthElapsed;
  if (isCompletedMonth) {
    daysLeft = 0;
    monthElapsed = 1.0;
  } else if (isFutureMonth) {
    daysLeft = daysInMonth;
    monthElapsed = 0.0;
  } else {
    daysLeft = (daysInMonth - t.day + 1).clamp(1, daysInMonth);
    monthElapsed = t.day / daysInMonth;
  }

  final perDay = (isCurrentMonth && left > 0 && daysLeft > 0)
      ? left ~/ daysLeft
      : 0;

  final pace = ratio > 1
      ? BudgetPace.overBudget
      : ratio > monthElapsed + 0.08
      ? BudgetPace.spendingFast
      : BudgetPace.onTrack;

  final prevKey = budgetMonthKey(DateTime(selected.year, selected.month - 1));
  final hasPrev = allRows.any((b) => b.monthKey == prevKey);

  return BudgetOverview(
    month: selected,
    hasBudget: hasBudget,
    isPlanned: resolved.isPlanned,
    isRecurring: resolved.isRecurringActive,
    limitPaise: limit,
    allocatedPaise: allocated,
    unallocatedPaise: unallocated,
    spentPaise: totalSpent,
    unbudgetedPaise: unbudgetedSpent,
    leftPaise: left,
    ratio: ratio,
    daysLeft: daysLeft,
    perDayPaise: perDay,
    pace: pace,
    isCurrentMonth: isCurrentMonth,
    isCompletedMonth: isCompletedMonth,
    isFutureMonth: isFutureMonth,
    hasPrevMonthBudget: hasPrev,
  );
}

final budgetOverviewProvider = Provider<BudgetOverview>((ref) {
  final allRows = ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];
  final spend = ref.watch(monthSpendProvider);
  final month = ref.watch(budgetSelectedMonthProvider);
  return computeBudgetOverview(month: month, allRows: allRows, spend: spend);
});

/// Expense categories that have spending in the selected month but no budget yet.
final unbudgetedSpendProvider = Provider<List<MapEntry<String, int>>>((ref) {
  final progress = ref.watch(budgetProgressProvider);
  final spend = ref.watch(monthSpendProvider);
  final budgeted = {for (final p in progress) p.budget.category};
  return spend.entries.where((e) => !budgeted.contains(e.key)).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
});

/// One month in a category's historical spending trend.
class CategoryTrendPoint {
  const CategoryTrendPoint({required this.month, required this.spentPaise});

  final DateTime month;
  final int spentPaise;
}

/// One historical budget record for a category.
class CategoryBudgetHistoryPoint {
  const CategoryBudgetHistoryPoint({
    required this.month,
    required this.limitPaise,
    required this.spentPaise,
  });

  final DateTime month;
  final int limitPaise;
  final int spentPaise;
}

/// Computed metrics, trend, history, and transactions for a single category budget.
class CategoryBudgetDetail {
  const CategoryBudgetDetail({
    required this.category,
    required this.month,
    required this.option,
    required this.budget,
    required this.spentPaise,
    required this.txCount,
    required this.avgSpendPaise,
    required this.maxSpendPaise,
    required this.trend,
    required this.history,
    required this.transactions,
  });

  final String category;
  final DateTime month;
  final CategoryOption? option;
  final CategoryBudget? budget;
  final int spentPaise;
  final int txCount;
  final int avgSpendPaise;
  final int maxSpendPaise;
  final List<CategoryTrendPoint> trend;
  final List<CategoryBudgetHistoryPoint> history;
  final List<Entry> transactions;

  int get limitPaise => budget?.limitPaise ?? 0;
  int get leftPaise => limitPaise - spentPaise;
  double get ratio => limitPaise == 0 ? 0.0 : spentPaise / limitPaise;
  bool get isOver => limitPaise > 0 && spentPaise > limitPaise;
}

/// Pure computation for [CategoryBudgetDetail] from stored entries and budgets.
CategoryBudgetDetail computeCategoryBudgetDetail({
  required String category,
  required DateTime month,
  required List<Entry> entries,
  required List<CategoryBudget> allBudgets,
  CategoryOption? option,
  DateTime? now,
}) {
  final selected = DateTime(month.year, month.month);
  final resolved = resolveMonthBudgets(allBudgets, selected, now: now);
  final activeBudget = resolved.categories
      .where((b) => b.category == category)
      .firstOrNull;

  final catEntries = entries
      .where(
        (e) =>
            !e.isDeleted &&
            e.type == EntryType.expense &&
            (e.data.category ?? 'Other') == category,
      )
      .toList();

  final monthEntries =
      catEntries
          .where(
            (e) => e.date.year == selected.year && e.date.month == selected.month,
          )
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  var spent = 0;
  var maxSpend = 0;
  for (final e in monthEntries) {
    spent += e.amountPaise;
    if (e.amountPaise > maxSpend) maxSpend = e.amountPaise;
  }
  final txCount = monthEntries.length;
  final avgSpend = txCount == 0 ? 0 : spent ~/ txCount;

  final monthTotals = <(int, int), int>{};
  for (final e in catEntries) {
    final k = (e.date.year, e.date.month);
    monthTotals[k] = (monthTotals[k] ?? 0) + e.amountPaise;
  }
  final trend = <CategoryTrendPoint>[
    for (var offset = 5; offset >= 0; offset--)
      () {
        final m = DateTime(selected.year, selected.month - offset);
        return CategoryTrendPoint(
          month: m,
          spentPaise: monthTotals[(m.year, m.month)] ?? 0,
        );
      }(),
  ];

  final history =
      allBudgets
          .where(
            (b) =>
                !b.isRecurring &&
                b.category == category &&
                b.monthKey.isNotEmpty,
          )
          .map((b) {
            final m = _dateFromMonthKey(b.monthKey);
            return CategoryBudgetHistoryPoint(
              month: m,
              limitPaise: b.limitPaise,
              spentPaise: monthTotals[(m.year, m.month)] ?? 0,
            );
          })
          .toList()
        ..sort((a, b) => b.month.compareTo(a.month));

  return CategoryBudgetDetail(
    category: category,
    month: selected,
    option: option,
    budget: activeBudget,
    spentPaise: spent,
    txCount: txCount,
    avgSpendPaise: avgSpend,
    maxSpendPaise: maxSpend,
    trend: trend,
    history: history,
    transactions: monthEntries,
  );
}

final categoryBudgetDetailProvider =
    Provider.family<CategoryBudgetDetail, String>((ref, category) {
      final month = ref.watch(budgetSelectedMonthProvider);
      final entries = ref.watch(entriesProvider).value ?? const <Entry>[];
      final budgets =
          ref.watch(budgetsProvider).value ?? const <CategoryBudget>[];
      final cats = ref.watch(categorySetProvider).expense;
      final opt = cats.where((c) => c.name == category).firstOrNull;
      return computeCategoryBudgetDetail(
        category: category,
        month: month,
        entries: entries,
        allBudgets: budgets,
        option: opt,
      );
    });
