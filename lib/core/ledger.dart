import 'dart:math';

import 'cycle.dart';
import 'day.dart';
import 'models.dart';
import 'portfolio.dart';
import 'tax.dart';

/// One category's figures for one budget period, usually a month.
class CategoryMonth {
  const CategoryMonth(
      {required this.budget, required this.carried, required this.spent});

  final int budget;
  final int carried;
  final int spent;

  int get available => budget + carried;

  /// A zero budget means the user only wants to see the spending.
  bool get trackOnly => budget == 0 && carried == 0;

  int get remaining => trackOnly ? 0 : available - spent;
  bool get isOver => remaining < 0;
}

/// All budget arithmetic for one profile. Built fresh whenever data changes.
class Ledger {
  Ledger({
    required this.profile,
    required List<int> starts,
    required this.categories,
    required this.expenses,
    this.income = const [],
    this.parties = const [],
    this.holdings = const [],
    this.incomeCategories = const [],
    this.taxRules = const [],
    this.today,
  })  : assert(starts.isNotEmpty),
        monthStarts = List.unmodifiable(starts) {
    if (profile.period == BudgetPeriod.custom) {
      var start = profile.customStartOf(monthStarts.first);
      final current = profile.customStartOf(today ?? monthStarts.last);
      do {
        this.starts.add(start);
        start += profile.customDays;
      } while (start <= current);
      nextStart = start;
    } else {
      final cycle = profile.cycle;
      for (final (i, m) in monthStarts.indexed) {
        // The first period is whole, even if the first month is part way in.
        if (i == 0) {
          this.starts.add(cycle.startOf(m));
        } else if (!cycle.together(monthStarts[i - 1], m)) {
          this.starts.add(m);
        }
      }
      nextStart = cycle.nextStart(monthStarts.last, profile.nextStart);
    }
    _spent = {
      for (final c in categories) c.id: List.filled(this.starts.length, 0)
    };
    for (final e in expenses) {
      final i = monthIndexOf(e.day);
      if (e.day >= this.starts.first) _spent[e.categoryId]?[i] += e.amount;
    }
    _months = {for (final c in categories) c.id: _run(c)};
  }

  final Profile profile;

  /// First day of every stored month so far. The last one is the current month.
  final List<int> monthStarts;

  /// First day of every budget period so far. The last one is the current
  /// period. These are the months themselves when budgets are monthly.
  final List<int> starts = [];

  /// Decides which custom period is the current one.
  final int? today;

  /// First day of the period after the current one.
  late final int nextStart;
  final List<Category> categories;
  final List<Expense> expenses;
  final List<Income> income;
  final List<Party> parties;

  /// Values, sales and payouts of an investment profile, by day.
  final List<HoldingRecord> holdings;

  final List<Category> incomeCategories;
  final List<TaxRule> taxRules;

  /// What income without a category is grouped under.
  static const noCategory = '';

  /// The income as books of its own, with its categories in place of those for
  /// spending. A budget there is a target to reach.
  late final Ledger incomeBook = () {
    final known = {for (final c in incomeCategories) c.id};
    String group(Income e) =>
        known.contains(e.categoryId) ? e.categoryId! : noCategory;
    final first = monthStarts.first;
    return Ledger(
      profile: profile,
      starts: monthStarts,
      categories: [
        ...incomeCategories,
        if (income.any((e) => group(e) == noCategory))
          Category(
            id: noCategory,
            profileId: profile.id,
            name: 'No category',
            icon: 'cash',
            color: 7,
            position: 1 << 30,
            settings: [
              BudgetSetting(
                  id: noCategory, fromStart: first, amount: 0, carryOver: false)
            ],
            // Never in use, so it only shows in periods with such income.
            removedFrom: first,
            isIncome: true,
          ),
      ],
      expenses: [
        for (final e in income)
          Expense(
              id: e.id,
              profileId: e.profileId,
              categoryId: group(e),
              amount: e.amount,
              day: e.day,
              note: e.note,
              partyId: e.partyId,
              vat: e.vat),
      ],
      today: today,
    );
  }();

  late final Map<String, List<int>> _spent;
  late final Map<String, List<CategoryMonth>> _months;

  int get currentIndex => starts.length - 1;

  int firstDay(int i) => starts[i];
  int lastDay(int i) =>
      (i + 1 < starts.length ? starts[i + 1] : nextStart) - 1;

  int monthIndexOf(int day) {
    var low = 0, high = currentIndex;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      starts[middle] <= day ? low = middle : high = middle - 1;
    }
    return low;
  }

  CategoryMonth month(String categoryId, int i) => _months[categoryId]![i];

  List<CategoryMonth> _run(Category c) {
    final result = <CategoryMonth>[];
    var carried = 0;
    for (var i = 0; i < starts.length; i++) {
      // The budget in force at the end of a period applies to all of it.
      final at = c.lastUseIn(firstDay(i), lastDay(i));
      final setting = at == null ? null : c.settingFor(at);
      final m = CategoryMonth(
        budget: setting?.amountFor(profile) ?? 0,
        carried: setting == null ? 0 : carried,
        spent: _spent[c.id]![i],
      );
      result.add(m);
      carried = at == lastDay(i) && setting!.carryOver
          ? m.remaining
          : 0;
    }
    return result;
  }

  /// Categories in use at the end of a period, or with spending in it.
  List<Category> categoriesIn(int i) => [
        for (final c in categories)
          if (c.lastUseIn(lastDay(i), lastDay(i)) != null ||
              _spent[c.id]![i] > 0)
            c
      ];

  /// The budget and carry-over setting a category has now.
  BudgetSetting currentSetting(Category c) => c.settingFor(lastDay(currentIndex));

  /// The day from which a change to a category applies: the latest start of a
  /// month, a budget period or an earlier change.
  int changeStart([Category? c]) => [
        monthStarts.last,
        starts.last,
        if (c != null) c.settings.last.fromStart,
      ].reduce(max);

  /// A category's usual budget for one period, without anything carried over.
  int currentBudget(Category c) => currentSetting(c).amountFor(profile);

  Category category(String id) => categories.firstWhere((c) => c.id == id);

  List<Expense> expensesBetween(int first, int last) => [
        for (final e in expenses) if (e.day >= first && e.day <= last) e
      ];

  Party? party(String? id) =>
      parties.where((p) => p.id == id).firstOrNull;

  int totalAvailable(int i) => categoriesIn(i)
      .fold(0, (t, c) => t + month(c.id, i).available);
  int totalSpent(int i) =>
      categories.fold(0, (t, c) => t + month(c.id, i).spent);

  /// The same books month by month, for charts and reports.
  late final Ledger byMonth = profile.period == BudgetPeriod.month
      ? this
      : Ledger(
          profile: profile.copyWith(period: BudgetPeriod.month),
          starts: monthStarts,
          categories: categories,
          expenses: expenses,
          income: income,
          parties: parties,
          holdings: holdings,
          incomeCategories: incomeCategories,
          taxRules: taxRules,
          today: today,
        );

  /// Only the dates, as they would be with other profile settings.
  Ledger datesWith(Profile p) => Ledger(
      profile: p,
      starts: monthStarts,
      categories: const [],
      expenses: const [],
      today: today);

  /// The same books without one expense, for previewing an edit to it.
  Ledger without(String? expenseId) => expenseId == null
      ? this
      : Ledger(
          profile: profile,
          starts: monthStarts,
          categories: categories,
          expenses: [for (final e in expenses) if (e.id != expenseId) e],
          income: income,
          parties: parties,
          holdings: holdings,
          incomeCategories: incomeCategories,
          taxRules: taxRules,
          today: today,
        );

  /// Usual first day of the next month, for a chosen [startDay].
  int usualNextStart(int startDay, int today) {
    if (startDay == profile.startDay) {
      final next = followingStart(monthStarts.last, startDay);
      if (next > today) return next;
    }
    return nextOccurrence(today, startDay);
  }
}

/// Starts of the months to add before [firstStart] so that [day] falls in one.
/// Oldest first, and empty when no month is missing.
List<int> monthsBefore(
    {required int firstStart, required int startDay, required int day}) {
  final added = <int>[];
  var start = firstStart;
  while (start > day) {
    start = startOnOrBefore(start - minMonthGap, startDay);
    added.insert(0, start);
  }
  return added;
}

/// Opens every month that has begun by [today]. Returns the new month starts
/// and the start of the month after them.
({List<int> opened, int nextStart}) openMonths(
    {required int nextStart, required int startDay, required int today}) {
  final opened = <int>[];
  var next = nextStart;
  while (next <= today) {
    opened.add(next);
    next = followingStart(next, startDay);
  }
  return (opened: opened, nextStart: next);
}
