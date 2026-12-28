import 'day.dart';
import 'models.dart';

/// One category's figures for one budget month.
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
  })  : assert(starts.isNotEmpty),
        starts = List.unmodifiable(starts) {
    _spent = {for (final c in categories) c.id: List.filled(starts.length, 0)};
    for (final e in expenses) {
      final i = monthIndexOf(e.day);
      if (e.day >= starts.first) _spent[e.categoryId]?[i] += e.amount;
    }
    _months = {for (final c in categories) c.id: _run(c)};
  }

  final Profile profile;

  /// First day of every month so far. The last one is the current month.
  final List<int> starts;
  final List<Category> categories;
  final List<Expense> expenses;
  final List<Income> income;
  final List<Party> parties;

  late final Map<String, List<int>> _spent;
  late final Map<String, List<CategoryMonth>> _months;

  int get currentIndex => starts.length - 1;

  int firstDay(int i) => starts[i];
  int lastDay(int i) =>
      (i + 1 < starts.length ? starts[i + 1] : profile.nextStart) - 1;

  int monthIndexOf(int day) {
    var i = currentIndex;
    while (i > 0 && starts[i] > day) {
      i--;
    }
    return i;
  }

  CategoryMonth month(String categoryId, int i) => _months[categoryId]![i];

  List<CategoryMonth> _run(Category c) {
    final result = <CategoryMonth>[];
    var carried = 0;
    for (var i = 0; i < starts.length; i++) {
      final visible = c.visibleIn(starts[i]);
      final setting = c.settingFor(starts[i]);
      final m = CategoryMonth(
        budget: visible ? setting.amount : 0,
        carried: visible ? carried : 0,
        spent: _spent[c.id]![i],
      );
      result.add(m);
      carried = visible && setting.carryOver ? m.remaining : 0;
    }
    return result;
  }

  List<Category> categoriesIn(int i) =>
      [for (final c in categories) if (c.visibleIn(starts[i])) c];

  Category category(String id) => categories.firstWhere((c) => c.id == id);

  List<Expense> expensesBetween(int first, int last) => [
        for (final e in expenses) if (e.day >= first && e.day <= last) e
      ];

  Party? party(String? id) =>
      parties.where((p) => p.id == id).firstOrNull;

  int totalAvailable(int i) => categoriesIn(i)
      .fold(0, (t, c) => t + month(c.id, i).available);
  int totalRemaining(int i) => categoriesIn(i)
      .fold(0, (t, c) => t + month(c.id, i).remaining);

  /// The same books without one expense, for previewing an edit to it.
  Ledger without(String? expenseId) => expenseId == null
      ? this
      : Ledger(
          profile: profile,
          starts: starts,
          categories: categories,
          expenses: [for (final e in expenses) if (e.id != expenseId) e],
          income: income,
          parties: parties,
        );

  /// Usual first day of the next month, for a chosen [startDay].
  int usualNextStart(int startDay, int today) {
    if (startDay == profile.startDay) {
      final next = followingStart(starts.last, startDay);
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
