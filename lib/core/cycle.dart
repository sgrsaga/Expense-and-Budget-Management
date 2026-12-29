import 'day.dart';

/// How long one budget lasts. The number of months is in the database, where 0
/// means the profile's own number of days.
enum BudgetPeriod {
  month(1, 'month', 'Monthly'),
  quarter(3, 'quarter', 'Quarterly'),
  halfYear(6, 'half year', 'Half-yearly'),
  year(12, 'year', 'Yearly'),
  custom(0, 'period', 'Period');

  const BudgetPeriod(this.months, this.unit, this.adjective);
  final int months;

  /// As in "this quarter" and "a quarter".
  final String unit;
  final String adjective;

  String get title => '${unit[0].toUpperCase()}${unit.substring(1)}';

  static BudgetPeriod of(int months) =>
      values.firstWhere((p) => p.months == months);

  /// The length in months, where [days] is the length of a custom period.
  double span(int days) =>
      this == custom ? days / (365.25 / 12) : months.toDouble();
}

/// Groups months into budget periods, other than custom ones. Months are always what is stored, so
/// changing the period never changes any records.
class Cycle {
  const Cycle(this.period, this.firstMonth, this.startDay);
  final BudgetPeriod period;

  /// The calendar month, 1 to 12, in which a period starts.
  final int firstMonth;
  final int startDay;

  /// The period that a month belongs to. The month's start may have been moved
  /// by some days, so the nearest usual start decides.
  int _key(int monthStart) {
    final before = startOnOrBefore(monthStart, startDay);
    final after = nextOccurrence(monthStart, startDay);
    final d = dateOfDay(
        monthStart - before <= after - monthStart ? before : after);
    return (d.year * 12 + d.month - firstMonth) ~/ period.months;
  }

  /// Whether the months starting on [a] and [b] share one period.
  bool together(int a, int b) =>
      period != BudgetPeriod.month && _key(a) == _key(b);

  /// First day of the period that the month starting on [monthStart] is in.
  int startOf(int monthStart) {
    var start = monthStart;
    while (true) {
      final before = startOnOrBefore(start - minMonthGap, startDay);
      if (!together(before, monthStart)) return start;
      start = before;
    }
  }

  /// First day of the next period, given the current month and the one after.
  int nextStart(int monthStart, int nextMonthStart) {
    var next = nextMonthStart;
    while (together(next, monthStart)) {
      next = followingStart(next, startDay);
    }
    return next;
  }
}
