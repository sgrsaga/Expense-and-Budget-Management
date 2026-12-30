import 'dart:convert';

import 'day.dart';
import 'ledger.dart';
import 'models.dart';
import 'money.dart';
import 'portfolio.dart';
import 'tax.dart';
import 'vat.dart';

/// Income and expenses between two days, with the profit and VAT of a business.
class Report {
  /// Everything ever entered in the profile.
  Report.all(Ledger ledger)
      : this(ledger, ledger.firstDay(0), ledger.lastDay(ledger.currentIndex));

  Report(Ledger ledger, this.first, this.last)
      : ledger = ledger.byMonth,
        income = [for (final e in ledger.income) if (_in(e, first, last)) e],
        expenses = [for (final e in ledger.expenses) if (_in(e, first, last)) e],
        records = [
          for (final r in ledger.holdings)
            if (r.day >= first && r.day <= last) r
        ];

  /// Always month by month, however long the budgets last.
  final Ledger ledger;
  final int first;
  final int last;
  final List<Income> income;
  final List<Expense> expenses;

  /// What an investment profile recorded besides money put in.
  final List<HoldingRecord> records;

  static bool _in(Entry e, int first, int last) =>
      e.day >= first && e.day <= last;

  int get count => income.length + expenses.length + records.length;

  bool get _vat => ledger.profile.vatRegistered;

  /// A VAT-registered business passes VAT on, so it does not count as profit.
  int value(Entry e) => _vat ? e.amount - e.vat.amount : e.amount;

  int _total(Iterable<Entry> entries) => entries.fold(0, (t, e) => t + value(e));
  int get incomeTotal => _total(income);
  int get expenseTotal => _total(expenses);
  int get profit => incomeTotal - expenseTotal;

  int get vatOnIncome => income.fold(0, (t, e) => t + e.vat.amount);
  int get vatOnExpenses => expenses.fold(0, (t, e) => t + e.vat.amount);
  int get vatDifference => vatOnIncome - vatOnExpenses;

  List<(String, int)> get incomeBySource => _group(
      income, (e) => ledger.party(e.partyId)?.name ?? 'No source given');
  String? _incomeCategory(Income e) => ledger.incomeCategories
      .where((c) => c.id == e.categoryId)
      .firstOrNull
      ?.name;
  List<(String, int)> get incomeByCategory =>
      _group(income, (e) => _incomeCategory(e as Income) ?? 'No category');

  /// Tax on the profit by the rule for the year that ends on the last day, or
  /// null when none is set.
  TaxResult? get tax => TaxRule.forYear(ledger.taxRules, last)?.on(profit);

  /// Whether the dates are those of a whole financial year.
  bool get isFinancialYear {
    final years = FinancialYears(ledger.profile);
    return years[years.indexOf(first)] == (first, last);
  }

  List<(String, int)> get expensesByCategory =>
      _group(expenses, (e) => ledger.category((e as Expense).categoryId).name);

  List<(String, int)> _group(List<Entry> entries, String Function(Entry) name) {
    final totals = <String, int>{};
    for (final e in entries) {
      totals.update(name(e), (t) => t + value(e), ifAbsent: () => value(e));
    }
    return [for (final e in totals.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2 - a.$2);
  }

  /// Income and expenses of each budget month in the report, newest first. The
  /// first and last may be cut short by the report's own dates.
  List<({String name, int income, int expenses})> get months => [
        for (var i = ledger.currentIndex; i >= 0; i--)
          if (ledger.firstDay(i) <= last && ledger.lastDay(i) >= first)
            (
              name: '${fullDay(ledger.firstDay(i))} to ${fullDay(ledger.lastDay(i))}',
              income: _total(_inMonth(income, i)),
              expenses: _total(_inMonth(expenses, i)),
            )
      ];

  Iterable<Entry> _inMonth(List<Entry> entries, int i) =>
      entries.where((e) => _in(e, ledger.firstDay(i), ledger.lastDay(i)));

  /// One row for each entry, with only the columns this profile uses. The leading mark tells spreadsheet programs that
  /// the file is UTF-8, so Sinhala and Tamil names open correctly.
  List<int> toCsv() {
    final currency = currencyFor(ledger.profile.currency);
    final entries = <Entry>[...income, ...expenses]
      ..sort((a, b) => a.day - b.day);
    final business = ledger.profile.isBusiness;
    final rows = [
      [
        'Date', 'Budget month', 'Profile', 'Type', 'Category', //
        if (business) ...['Supplier or customer', 'TIN'],
        'Note',
        if (business) ...['Amount before VAT', 'VAT rate %', 'VAT amount'],
        'Amount', 'Currency',
      ],
      for (final e in entries)
        [
          isoDay(e.day),
          isoDay(ledger.firstDay(ledger.monthIndexOf(e.day))),
          ledger.profile.name,
          e is Income ? 'Income' : ledger.profile.words.title,
          switch (e) {
            Expense() => ledger.category(e.categoryId).name,
            Income() => _incomeCategory(e) ?? '',
          },
          if (business) ...[
            ledger.party(e.partyId)?.name ?? '',
            ledger.party(e.partyId)?.tin ?? '',
          ],
          e.note,
          if (business) ...[
            currency.plain(e.amount - e.vat.amount),
            e.vat.rate == null ? '' : rateText(e.vat.rate!),
            currency.plain(e.vat.amount),
          ],
          currency.plain(e.amount),
          currency.code,
        ],
      for (final r in records)
        [
          isoDay(r.day),
          isoDay(ledger.firstDay(ledger.monthIndexOf(r.day))),
          ledger.profile.name,
          r.kind.past,
          ledger.category(r.categoryId).name,
          r.note,
          currency.plain(r.amount),
          currency.code,
        ],
    ];
    return utf8.encode(
        '\uFEFF${rows.map((r) => r.map(_csvCell).join(',')).join('\r\n')}\r\n');
  }

  static String _csvCell(String s) =>
      s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;

  /// The summary as lines for the PDF: style, text and amount.
  List<(String, String, String)> toLines() {
    final currency = currencyFor(ledger.profile.currency);
    String money(int v) => currency.format(v);
    final suffix = _vat ? ', excluding VAT' : '';
    final business = ledger.profile.isBusiness, byMonth = months;
    final words = ledger.profile.words, all = Words.capital(words.expenses);
    final portfolio = Portfolio(ledger);
    return [
      ('title', ledger.profile.name, ''),
      ('note', '${fullDay(first)} to ${fullDay(last)}', ''),
      if (business) ...[
        ('heading', 'Income by category$suffix', ''),
        for (final (name, v) in incomeByCategory) ('row', name, money(v)),
        ('heading', 'Income by source$suffix', ''),
        for (final (name, v) in incomeBySource) ('row', name, money(v)),
        ('total', 'Total income', money(incomeTotal)),
      ],
      ('heading', '$all by category$suffix', ''),
      for (final (name, v) in expensesByCategory) ('row', name, money(v)),
      ('total', 'Total ${words.expenses}', money(expenseTotal)),
      if (byMonth.length > 1) ...[
        ('heading', '$all by month$suffix', ''),
        for (final m in byMonth) ('row', m.name, money(m.expenses)),
      ],
      if (business) ...[
        if (byMonth.length > 1) ...[
          ('heading', 'Profit by month$suffix', ''),
          for (final m in byMonth) ('row', m.name, money(m.income - m.expenses)),
        ],
        ('heading', profit < 0 ? 'Loss' : 'Profit', ''),
        ('total', 'Income minus expenses', money(profit)),
        if (isFinancialYear)
          if (tax case final t?) ...[
            ('heading', 'Income tax for the financial year', ''),
            ('row', 'Net profit before tax', money(t.profit)),
            ('row', 'Exempt amount', money(t.exempt)),
            ('row', 'Taxable income', money(t.taxable)),
            for (final s in t.steps)
              ('row', '${rateText(s.rate)}% of ${money(s.amount)}', money(s.tax)),
            ('total', 'Tax due', money(t.due)),
            ('row', 'Profit after tax', money(t.afterTax)),
            ('note', 'An estimate from the entries in the app, not a tax return.', ''),
          ],
      ],
      if (ledger.profile.isInvestment && portfolio.holdings.isNotEmpty) ...[
        ('heading', 'Portfolio, everything up to now', ''),
        for (final h in portfolio.holdings)
          ('row', '${h.category.name}, worth', money(h.worth)),
        ('total', 'Worth now', money(portfolio.worth)),
        ('row', 'Put in', money(portfolio.paid)),
        ('row', 'Sold', money(portfolio.sold)),
        ('row', 'Interest and dividends received', money(portfolio.received)),
        ('total', portfolio.gain < 0 ? 'Loss' : 'Gain', money(portfolio.gain.abs())),
      ],
      if (_vat) ...[
        ('heading', 'VAT', ''),
        ('row', 'VAT on income', money(vatOnIncome)),
        ('row', 'VAT on expenses', money(vatOnExpenses)),
        ('total', 'Difference', money(vatDifference)),
        ('note', 'A record for your accountant, not a tax return.', ''),
      ],
    ];
  }
}
