import 'dart:math';

import 'ledger.dart';
import 'models.dart';

/// What can be recorded about an investment besides putting money in from the
/// budget. The names are stored, so never rename one.
enum HoldingKind {
  value('Value now', 'Value'),
  received('Money received', 'Money received'),
  sold('Sold', 'Sold'),
  owned('Already owned', 'Already owned');

  const HoldingKind(this.label, this.past);

  /// As a choice in the form, and as a line in a list.
  final String label;
  final String past;
}

/// One such record, for one category of an investment profile.
class HoldingRecord {
  const HoldingRecord({
    required this.id,
    required this.profileId,
    required this.categoryId,
    required this.kind,
    required this.amount,
    required this.day,
    this.counted = 0,
    this.note = '',
  });

  final String id;
  final String profileId;
  final String categoryId;
  final HoldingKind kind;
  final int amount;
  final int day;

  /// For a value: the money that had gone in on its own day when it was
  /// entered, and is therefore part of it. Anything added later that day is not.
  final int counted;
  final String note;

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'category_id': categoryId,
        'kind': kind.name,
        'amount': amount,
        'day': day,
        'counted': counted,
        'note': note,
      };

  factory HoldingRecord.fromRow(DbRow r) => HoldingRecord(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        categoryId: r['category_id'] as String,
        kind: HoldingKind.values.byName(r['kind'] as String),
        amount: r['amount'] as int,
        day: r['day'] as int,
        counted: r['counted'] as int,
        note: r['note'] as String,
      );
}

/// Everything about one investment up to now.
class Holding {
  const Holding({
    required this.category,
    required this.paid,
    required this.worth,
    required this.sold,
    required this.received,
    required this.valuedOn,
  });

  final Category category;

  /// All the money put in, whether or not some was taken out again.
  final int paid;

  /// The last value entered, changed by what went in and out since. Without a
  /// value it is what was put in, less what was sold.
  final int worth;
  final int sold;

  /// Interest, dividends and rent that were paid out.
  final int received;

  /// The day of the last value, or null if there is none.
  final int? valuedOn;

  int get gain => worth + sold + received - paid;
}

/// All investments of a profile, those worth the most first.
class Portfolio {
  Portfolio(Ledger ledger)
      : holdings = [
          for (final c in ledger.categories)
            ?_holding(ledger, c)
        ]..sort((a, b) => b.worth - a.worth);

  final List<Holding> holdings;

  int _sum(int Function(Holding) of) => holdings.fold(0, (t, h) => t + of(h));
  int get paid => _sum((h) => h.paid);
  int get worth => _sum((h) => h.worth);
  int get sold => _sum((h) => h.sold);
  int get received => _sum((h) => h.received);
  int get gain => _sum((h) => h.gain);

  /// Money that went into a category, less what was sold, on the days that
  /// [on] picks.
  static int flow(Ledger ledger, String categoryId, bool Function(int day) on) {
    var total = 0;
    for (final e in ledger.expenses) {
      if (e.categoryId == categoryId && on(e.day)) total += e.amount;
    }
    for (final r in ledger.holdings) {
      if (r.categoryId != categoryId || !on(r.day)) continue;
      if (r.kind == HoldingKind.owned) total += r.amount;
      if (r.kind == HoldingKind.sold) total -= r.amount;
    }
    return total;
  }

  static Holding? _holding(Ledger ledger, Category c) {
    final sums = {for (final k in HoldingKind.values) k: 0};
    // Money in less money out, and the last value entered, for each day.
    final flows = <int, int>{}, values = <int, HoldingRecord>{};
    void add(int day, int amount) =>
        flows.update(day, (t) => t + amount, ifAbsent: () => amount);

    var paid = 0;
    for (final e in ledger.expenses) {
      if (e.categoryId != c.id) continue;
      paid += e.amount;
      add(e.day, e.amount);
    }
    for (final r in ledger.holdings) {
      if (r.categoryId != c.id) continue;
      sums[r.kind] = sums[r.kind]! + r.amount;
      if (r.kind == HoldingKind.value) values[r.day] = r;
      add(r.day, switch (r.kind) {
        HoldingKind.owned => r.amount,
        HoldingKind.sold => -r.amount,
        HoldingKind.value || HoldingKind.received => 0,
      });
    }
    if (flows.isEmpty) return null;

    // Day by day, because selling at a profit takes out more than went in and
    // must not count against what is bought later.
    var worth = 0;
    int? valuedOn;
    for (final day in flows.keys.toList()..sort()) {
      if (values[day] case final v?) {
        worth = v.amount - v.counted;
        valuedOn = day;
      }
      worth = max(0, worth + flows[day]!);
    }
    return Holding(
      category: c,
      paid: paid + sums[HoldingKind.owned]!,
      worth: worth,
      sold: sums[HoldingKind.sold]!,
      received: sums[HoldingKind.received]!,
      valuedOn: valuedOn,
    );
  }
}
