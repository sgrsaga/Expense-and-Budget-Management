import 'day.dart';
import 'ledger.dart';
import 'models.dart';

/// One column of a chart: a budget month, or a year when there are many months.
class Period {
  Period(this.label, this.first, this.last, this.months);

  /// Short text for under the column.
  final String label;
  final int first;
  final int last;

  /// The budget months that are whole within this period, for their budgets.
  /// Empty when the chosen dates cut a month short.
  final List<int> months;
}

/// Spending and income over time between two days. Amounts are what was paid,
/// including any VAT, the same as in the budget.
class Trend {
  Trend(Ledger ledger, int first, int last)
      : ledger = ledger.byMonth,
        periods = _periods(ledger.byMonth, first, last) {
    final n = periods.length;
    for (final e in ledger.expenses) {
      final i = _periodOf(e.day);
      if (i == null) continue;
      (byCategory[e.categoryId] ??= List.filled(n, 0))[i] += e.amount;
      count.update(e.categoryId, (c) => c + 1, ifAbsent: () => 1);
    }
    for (final e in ledger.income) {
      if (_periodOf(e.day) case final i?) income[i] += e.amount;
    }
    for (final amounts in byCategory.values) {
      for (var i = 0; i < n; i++) {
        spent[i] += amounts[i];
      }
    }
  }

  /// Always month by month, however long the budgets last.
  final Ledger ledger;

  /// Oldest first.
  final List<Period> periods;
  late final List<int> spent = List.filled(periods.length, 0);
  late final List<int> income = List.filled(periods.length, 0);
  final Map<String, List<int>> byCategory = {};
  final Map<String, int> count = {};

  /// Whether each period is a year.
  bool get byYear => int.tryParse(periods.first.label) != null;
  int get totalSpent => sum(spent);
  int get totalIncome => sum(income);

  static int sum(List<int> amounts) => amounts.fold(0, (t, a) => t + a);

  /// Categories with spending, largest first.
  List<(Category, int)> get ranked => [
        for (final c in ledger.categories)
          if (byCategory[c.id] case final amounts?) (c, sum(amounts))
      ]..sort((a, b) => b.$2 - a.$2);

  /// What a category had available in each period, or null where it had no
  /// budget or the dates cut a month short.
  List<int?> budgetOf(String categoryId) => [
        for (final p in periods)
          p.months.isEmpty ||
                  p.months.every((i) => ledger.month(categoryId, i).trackOnly)
              ? null
              : p.months.fold<int>(
                  0, (t, i) => t + ledger.month(categoryId, i).available)
      ];

  int? _periodOf(int day) {
    if (day < periods.first.first || day > periods.last.last) return null;
    var low = 0, high = periods.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      periods[middle].first <= day ? low = middle : high = middle - 1;
    }
    return low;
  }

  static List<Period> _periods(Ledger ledger, int first, int last) {
    final months = <Period>[];
    for (var i = 0; i <= ledger.currentIndex; i++) {
      final from = ledger.firstDay(i), to = ledger.lastDay(i);
      if (to < first || from > last) continue;
      final whole = from >= first && to <= last;
      final start = dateOfDay(from);
      months.add(Period(
        start.day == 1 ? shortDay(from).substring(2) : shortDay(from),
        whole ? from : from < first ? first : from,
        to > last ? last : to,
        whole ? [i] : const [],
      ));
    }
    if (months.length <= 24) return months;

    // A month belongs to the year in which most of it falls.
    final years = <int, List<Period>>{};
    for (final m in months) {
      (years[dateOfDay((m.first + m.last) ~/ 2).year] ??= []).add(m);
    }
    return [
      for (final MapEntry(key: year, value: m) in years.entries)
        Period('$year', m.first.first, m.last.last,
            m.any((p) => p.months.isEmpty) ? const [] : [for (final p in m) ...p.months])
    ];
  }
}
