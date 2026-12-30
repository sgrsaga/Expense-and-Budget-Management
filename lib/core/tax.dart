import 'dart:convert';
import 'dart:math';

import 'day.dart';
import 'models.dart';

/// First month and day of the usual financial year, where it isn't 1 January.
/// It is only a starting point, because the user can set any dates.
const _usualStarts = {
  'AUD': (7, 1),
  'GBP': (4, 6),
  'INR': (4, 1),
  'JPY': (4, 1),
  'LKR': (4, 1),
};

/// The financial years of a business. The user sets the dates of one, and the
/// years before and after it are twelve months each.
class FinancialYears {
  FinancialYears(Profile p) : this._(p, _usualStarts[p.currency] ?? (1, 1));

  FinancialYears._(Profile p, (int, int) usual)
      : first = p.yearLast > 0 ? p.yearFirst : dayOf(2025, usual.$1, usual.$2),
        last = p.yearLast > 0
            ? p.yearLast
            : dayOf(2026, usual.$1, usual.$2) - 1;

  final int first;
  final int last;

  /// The same date [years] later, or the last of its month for 29 February.
  static int _shift(int day, int years) {
    final d = dateOfDay(day), year = d.year + years;
    return min(dayOf(year, d.month, d.day), dayOf(year, d.month + 1, 0));
  }

  /// The last day of twelve months that begin on [first].
  static int usualLast(int first) => _shift(first, 1) - 1;

  /// Year 0 is the one with the dates that were set.
  (int, int) operator [](int i) => i == 0
      ? (first, last)
      : i > 0
          ? (_shift(last + 1, i - 1), _shift(last + 1, i) - 1)
          : (_shift(first, i), _shift(first, i + 1) - 1);

  int indexOf(int day) {
    var i = 0;
    while (day > this[i].$2) {
      i++;
    }
    while (day < this[i].$1) {
      i--;
    }
    return i;
  }
}

/// One step of the tax scale. The rate, in hundredths of a percent, applies
/// only to the taxable income between the step below and [upTo].
class TaxBand {
  const TaxBand(this.upTo, this.rate);

  /// Null for the last band, which has no limit.
  final int? upTo;
  final int rate;
}

/// The exempt amount and tax bands from one financial year onwards. Keeping
/// each change means that new rates never rewrite an earlier year.
class TaxRule {
  const TaxRule({
    required this.id,
    required this.profileId,
    required this.fromDay,
    required this.exempt,
    required this.bands,
  });

  final String id;
  final String profileId;
  final int fromDay;
  final int exempt;

  /// Lowest first. Only the last has no limit.
  final List<TaxBand> bands;

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'from_day': fromDay,
        'exempt': exempt,
        'bands': jsonEncode([for (final b in bands) [b.upTo, b.rate]]),
      };

  factory TaxRule.fromRow(DbRow r) => TaxRule(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        fromDay: r['from_day'] as int,
        exempt: r['exempt'] as int,
        bands: [
          for (final b in jsonDecode(r['bands'] as String) as List)
            TaxBand((b as List)[0] as int?, b[1] as int)
        ],
      );

  /// The rule for a year that ends on [last]: the latest one by then, or else
  /// the oldest there is.
  static TaxRule? forYear(List<TaxRule> rules, int last) {
    if (rules.isEmpty) return null;
    final sorted = [...rules]..sort((a, b) => a.fromDay - b.fromDay);
    return sorted.lastWhere((r) => r.fromDay <= last,
        orElse: () => sorted.first);
  }

  TaxResult on(int profit) {
    final taxable = max(0, profit - exempt);
    final steps = <TaxStep>[];
    var from = 0;
    for (final b in bands) {
      final amount = max(0, min(taxable, b.upTo ?? taxable) - from);
      steps.add(TaxStep(
          from: from,
          upTo: b.upTo,
          rate: b.rate,
          amount: amount,
          tax: (amount * b.rate + 5000) ~/ 10000));
      from = b.upTo ?? from;
    }
    return TaxResult(
        profit: profit, exempt: exempt, taxable: taxable, steps: steps);
  }
}

/// The part of the taxable income in one band, and the tax on it.
class TaxStep {
  const TaxStep({
    required this.from,
    required this.upTo,
    required this.rate,
    required this.amount,
    required this.tax,
  });
  final int from;
  final int? upTo;
  final int rate;
  final int amount;
  final int tax;
}

class TaxResult {
  const TaxResult({
    required this.profit,
    required this.exempt,
    required this.taxable,
    required this.steps,
  });
  final int profit;
  final int exempt;
  final int taxable;
  final List<TaxStep> steps;

  int get due => steps.fold(0, (t, s) => t + s.tax);
  int get afterTax => profit - due;
}
