/// Turns the rows of a sheet into entries: which column is which, how dates and
/// amounts are written, and which rows can't be used.
library;

import 'day.dart';
import 'models.dart';
import 'money.dart';
import 'portfolio.dart';
import 'sheet_file.dart';

/// The columns to read, or -1 for one that the sheet doesn't have.
class SheetColumns {
  const SheetColumns({
    required this.header,
    this.date = -1,
    this.category = -1,
    this.amount = -1,
    this.note = -1,
    this.type = -1,
    this.currency = -1,
  });

  /// Position in the sheet's rows of the column names, or -1 without any.
  final int header;
  final int date;
  final int category;
  final int amount;
  final int note;

  /// Says whether a row is income or an expense.
  final int type;
  final int currency;

  bool get complete => date >= 0 && amount >= 0;

  SheetColumns copyWith({int? date, int? category, int? amount, int? note}) =>
      SheetColumns(
        header: header,
        date: date ?? this.date,
        category: category ?? this.category,
        amount: amount ?? this.amount,
        note: note ?? this.note,
        type: type,
        currency: currency,
      );

  /// Finds the columns by their names, or by their contents without names.
  factory SheetColumns.guess(Sheet sheet) {
    for (final (i, row) in sheet.rows.take(20).indexed) {
      final names = [for (final c in row.cells) _words(c)];
      final date = _find(names, _dateNames), amount = _find(names, _amountNames);
      if (date < 0 || amount < 0 || date == amount) continue;
      return SheetColumns(
        header: i,
        date: date,
        amount: amount,
        category: _find(names, _categoryNames),
        note: _find(names, _noteNames),
        type: names.indexWhere((n) => _typeNames.contains(n)),
        currency: names.indexWhere(
            (n) => n.endsWith('currency') && !n.contains('amount')),
      );
    }
    return _byContents(sheet);
  }

  static SheetColumns _byContents(Sheet sheet) {
    final rows = sheet.rows.take(50).toList();
    final width = rows.fold(0, (w, r) => r.cells.length > w ? r.cells.length : w);
    int best(bool Function(String) fits, Set<int> taken) {
      var found = -1, most = rows.length ~/ 2;
      for (var c = 0; c < width; c++) {
        final n = rows.where((r) => fits(r[c])).length;
        if (!taken.contains(c) && n > most) (found, most) = (c, n);
      }
      return found;
    }

    final date = best((s) => _looksLikeDate(s), const {});
    final amount = best(
        (s) => !_looksLikeDate(s) && parseAmount(s, 2) != null, {date});
    final category = best(
        (s) => s.isNotEmpty && parseAmount(s, 2) == null && !_looksLikeDate(s),
        {date, amount});
    return SheetColumns(
      header: date >= 0 && !_looksLikeDate(rows.first[date]) ? 0 : -1,
      date: date,
      amount: amount,
      category: category,
    );
  }
}

const _dateNames = ['date', 'data', 'date and time', 'transaction date', 'day', 'when'];
const _categoryNames = ['category', 'category name', 'categories', 'expense category', 'group'];
const _amountNames = [
  'amount', 'amount in default currency', 'value', 'expense', 'expenses', //
  'cost', 'price', 'total', 'debit', 'sum', 'spent',
];
const _noteNames = [
  'note', 'notes', 'comment', 'comments', 'comments note', 'comment note', //
  'description', 'memo', 'details', 'remarks', 'title', 'payee',
];
/// Types in this app's own export that are neither expense nor income.
final _portfolioTypes = {for (final k in HoldingKind.values) _words(k.past)};

const _typeNames = [
  'type', 'transaction type', 'income expense', 'expense income', 'entry type',
];

String _words(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// The column with the best-known name, or else one that begins with it.
int _find(List<String> columns, List<String> names) {
  for (final n in names) {
    final i = columns.indexOf(n);
    if (i >= 0) return i;
  }
  for (final n in names) {
    final i = columns.indexWhere((c) => c.startsWith('$n '));
    if (i >= 0) return i;
  }
  return -1;
}

bool _looksLikeDate(String s) =>
    !RegExp(r'^\d+([.,]\d+)?$').hasMatch(s) &&
    (parseDay(s, dayFirst: true) ?? parseDay(s, dayFirst: false)) != null;

class ImportRow {
  const ImportRow({
    required this.number,
    required this.day,
    required this.category,
    required this.amount,
    required this.note,
    required this.isIncome,
  });

  final int number;
  final int day;
  final String category;
  final int amount;
  final String note;
  final bool isIncome;
}

/// The rows of a sheet as entries, and the reasons for any left out.
class ImportPreview {
  const ImportPreview({
    required this.rows,
    required this.problems,
    required this.dayFirst,
    required this.orderUnclear,
    required this.mixedSigns,
    required this.minusIsExpense,
  });

  final List<ImportRow> rows;
  final List<(int row, String reason)> problems;

  /// Whether 3/4/2027 was read as 3 April.
  final bool dayFirst;

  /// True when every such date could be read either way.
  final bool orderUnclear;

  /// True when some amounts have a minus, some don't, and no column says which
  /// ones are income.
  final bool mixedSigns;
  final bool minusIsExpense;
}

const noCategoryName = 'Uncategorised';
const maxImportedNote = 200;
const _incomeWords = ['income', 'in', 'inflow', 'credit', 'deposit', 'revenue', 'earning', 'earnings'];

ImportPreview previewImport(
  Sheet sheet,
  SheetColumns columns, {
  required Currency currency,
  required int today,
  bool? dayFirst,
  bool? minusIsExpense,
}) {
  final rows = sheet.rows.skip(columns.header + 1).toList();
  final (order, unclear) = _dayOrder([for (final r in rows) r[columns.date]]);
  final first = dayFirst ?? order;
  final mark = _decimalMark([for (final r in rows) r[columns.amount]]);
  int? amountOf(SheetRow r) =>
      parseAmount(r[columns.amount], currency.decimals, decimalMark: mark);

  final minus = rows.where((r) => (amountOf(r) ?? 0) < 0).length;
  final plus = rows.where((r) => (amountOf(r) ?? 0) > 0).length;
  final mixed = columns.type < 0 && minus > 0 && plus > 0;
  final minusExpense = minusIsExpense ?? minus >= plus;

  final good = <ImportRow>[], problems = <(int, String)>[];
  for (final r in rows) {
    void skip(String reason) => problems.add((r.number, reason));
    final day = parseDay(r[columns.date], dayFirst: first);
    final amount = amountOf(r);
    final type = _words(r[columns.type]), code = r[columns.currency];
    if (r[columns.date].isEmpty) {
      skip('no date');
    } else if (day == null) {
      skip('"${r[columns.date]}" is not a date');
    } else if (day < dayOf(2000, 1, 1)) {
      skip('the date is before 2000');
    } else if (day > today) {
      skip('the date is in the future');
    } else if (r[columns.amount].isEmpty) {
      skip('no amount');
    } else if (amount == null) {
      skip('"${r[columns.amount]}" is not an amount');
    } else if (amount == 0) {
      skip('the amount is zero');
    } else if (code.isNotEmpty && code.toUpperCase() != currency.code) {
      skip('it is in $code, not ${currency.code}');
    } else if (type.contains('transfer')) {
      skip('it is a transfer between accounts');
    } else if (_portfolioTypes.contains(type)) {
      skip('it is a portfolio record, not money put in');
    } else {
      final category = r[columns.category], note = r[columns.note];
      good.add(ImportRow(
        number: r.number,
        day: day,
        category: category.isEmpty ? noCategoryName : category,
        amount: amount.abs(),
        note: note.length > maxImportedNote
            ? note.substring(0, maxImportedNote)
            : note,
        isIncome: columns.type >= 0
            ? type.split(' ').any(_incomeWords.contains)
            : mixed && (amount < 0) != minusExpense,
      ));
    }
  }
  return ImportPreview(
    rows: good,
    problems: problems,
    dayFirst: first,
    orderUnclear: unclear,
    mixedSigns: mixed,
    minusIsExpense: minusExpense,
  );
}

/// Counts how many of [rows] match entries the profile already has. A row
/// that appears twice in the file is new the second time, unless the profile
/// has it twice too.
List<ImportRow> withoutDuplicates(
    List<ImportRow> rows,
    Iterable<Entry> existing,
    String Function(Entry) categoryOf,
    String Function(ImportRow) targetOf) {
  final known = <(bool, int, int, String, String), int>{};
  for (final e in existing) {
    final key = (
      e is Income, e.day, e.amount, //
      e is Income ? '' : categoryOf(e), e.note,
    );
    known.update(key, (n) => n + 1, ifAbsent: () => 1);
  }
  return [
    for (final r in rows)
      if (() {
        final key = (r.isIncome, r.day, r.amount, r.isIncome ? '' : targetOf(r), r.note);
        final left = known[key] ?? 0;
        if (left > 0) known[key] = left - 1;
        return left == 0;
      }())
        r
  ];
}

final _numericDate =
    RegExp(r'^(\d{1,2})[/.\- ](\d{1,2})[/.\- ](\d{4}|\d{2})(?!\d)');

/// Whether the day comes before the month, and whether that is a guess.
(bool, bool) _dayOrder(List<String> dates) {
  var dayFirst = 0, monthFirst = 0, either = 0;
  for (final s in dates) {
    final m = _numericDate.firstMatch(s);
    if (m == null) continue;
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    if (a > 12) {
      dayFirst++;
    } else if (b > 12) {
      monthFirst++;
    } else if (a != b) {
      either++;
    }
  }
  return (
    dayFirst >= monthFirst,
    either > 0 && (dayFirst > 0) == (monthFirst > 0),
  );
}

const _monthNames = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Reads a date in any usual form. A time after it is ignored.
int? parseDay(String text, {required bool dayFirst}) {
  final s = text.trim();
  int? valid(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final result = dayOf(year, month, day);
    return dateOfDay(result).month == month ? result : null;
  }

  int n(String? digits) => int.parse(digits!);
  int year(String? digits) => n(digits) + (digits!.length == 2 ? 2000 : 0);
  if (RegExp(r'^(\d{4})[/.\- ](\d{1,2})[/.\- ](\d{1,2})(?!\d)').firstMatch(s)
      case final m?) {
    return valid(n(m[1]), n(m[2]), n(m[3]));
  }
  if (_numericDate.firstMatch(s) case final m?) {
    final a = n(m[1]), b = n(m[2]);
    return dayFirst ? valid(year(m[3]), b, a) : valid(year(m[3]), a, b);
  }
  // 5 Jan 2027, 05-January-27, Tue 5 Jan 2027
  if (RegExp(r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?[ \-/.]*([A-Za-z]{3,9})[ \-/.,]*(\d{4}|\d{2})(?!\d)')
          .firstMatch(s)
      case final m?) {
    final month = _monthNames.indexWhere(m[2]!.toLowerCase().startsWith) + 1;
    if (month > 0) return valid(year(m[3]), month, n(m[1]));
  }
  // Jan 5, 2027
  if (RegExp(r'([A-Za-z]{3,9})[ \-/.]*(\d{1,2})(?:st|nd|rd|th)?[ \-/.,]+(\d{4})')
          .firstMatch(s)
      case final m?) {
    final month = _monthNames.indexWhere(m[1]!.toLowerCase().startsWith) + 1;
    if (month > 0) return valid(n(m[3]), month, n(m[2]));
  }
  if (RegExp(r'^\d{8}$').hasMatch(s)) {
    return valid(n(s.substring(0, 4)), n(s.substring(4, 6)), n(s.substring(6)));
  }
  // A spreadsheet's own day number, when the cell lost its date format.
  if (RegExp(r'^\d{5}(\.\d+)?$').hasMatch(s)) {
    return dayOfSerial(n(s.substring(0, 5)));
  }
  return null;
}

String _digitsAndMarks(String s) => s.replaceAll(RegExp(r'[^\d.,]'), '');

/// Which of . and , comes before the cents. A column is read one way
/// throughout, so that 1.234 means the same in every row.
String _decimalMark(List<String> amounts) {
  for (final text in amounts) {
    final s = _digitsAndMarks(text);
    final dot = s.lastIndexOf('.'), comma = s.lastIndexOf(',');
    if (dot >= 0 && comma >= 0) return dot > comma ? '.' : ',';
    if (RegExp(r'^\d*,\d{1,2}$').hasMatch(s)) return ',';
    if (RegExp(r'^\d*\.(\d{1,2}|\d{4,})$').hasMatch(s)) return '.';
    if (RegExp(r'\..*\.').hasMatch(s)) return ',';
  }
  return '.';
}

/// An amount in minor units, or null when [text] isn't one. Accepts currency
/// names, thousands marks, and a minus or brackets for a negative amount.
int? parseAmount(String text, int decimals, {String decimalMark = '.'}) {
  final s = text.trim().replaceAll('−', '-');
  final m = RegExp(r"^[(\-+]?\s*(?:[^\d\-+(]*[^\d\-+(.\s]\.?\s*)?[(\-+]?\s*(\.?\d[\d.,'\s  ]*)\s*[^\d]*$",
          unicode: true)
      .firstMatch(s);
  if (m == null) return null;
  final parts = m[1]!
      .replaceAll(RegExp(decimalMark == '.' ? r"[^\d.]" : r"[^\d,]"), '')
      .split(decimalMark);
  if (parts.length > 2 || parts.join().isEmpty) return null;
  final whole = parts.first, fraction = parts.length == 2 ? parts.last : '';
  if (whole.length > 11) return null;
  // One digit more than needed, to round on.
  final digits = int.parse(
      '${whole.isEmpty ? '0' : whole}${fraction.padRight(decimals + 1, '0').substring(0, decimals + 1)}');
  final minor = (digits + 5) ~/ 10;
  final negative = s.contains('(') && s.contains(')') ||
      RegExp(r'^[^\d]*-').hasMatch(s) ||
      s.endsWith('-');
  return negative ? -minor : minor;
}

/// Icons for new categories, by words that their names contain. The first
/// match wins.
const _iconWords = {
  'carrot': ['vegetable', 'veg'],
  'apple': ['fruit'],
  'fish': ['fish'],
  'seafood': ['seafood', 'prawn'],
  'meat': ['meat', 'beef', 'pork', 'mutton'],
  'chicken': ['chicken', 'poultry'],
  'egg': ['egg'],
  'milk': ['milk', 'dairy'],
  'rice': ['rice'],
  'chilli': ['spice'],
  'coconut': ['coconut'],
  'cake': ['cake', 'sweet', 'dessert'],
  'cookie': ['snack'],
  'basket': ['grocer', 'supermarket', 'market', 'food'],
  'bread': ['breakfast', 'bakery', 'bread'],
  'meal': ['lunch', 'dinner', 'eating', 'restaurant', 'dining', 'meal'],
  'cup': ['coffee', 'tea', 'cafe'],
  'drink': ['alcohol', 'drink', 'bar', 'beer'],
  'fuel': ['fuel', 'petrol', 'diesel'],
  'gas': ['gas'],
  'car': ['car', 'vehicle', 'auto'],
  'taxi': ['taxi', 'uber', 'pickme', 'cab'],
  'train': ['train'],
  'bus': ['transport', 'bus', 'travel', 'commut'],
  'plane': ['flight', 'trip', 'holiday', 'vacation'],
  'home': ['rent', 'house', 'home', 'mortgage'],
  'water': ['water'],
  'power': ['electric', 'power', 'utilit', 'bill'],
  'wifi': ['internet', 'wifi', 'broadband'],
  'phone': ['phone', 'mobile', 'telephone', 'communication'],
  'medicine': ['medicine', 'pharmacy'],
  'health': ['health', 'doctor', 'medical', 'hospital'],
  'gym': ['gym', 'fitness'],
  'sport': ['sport'],
  'shirt': ['cloth', 'shoe', 'fashion', 'dress', 'apparel'],
  'haircut': ['hair', 'salon', 'beauty', 'barber'],
  'school': ['school', 'education', 'tuition', 'course', 'class'],
  'book': ['book', 'stationer'],
  'baby': ['baby', 'kid', 'child'],
  'family': ['family', 'parent', 'responsib'],
  'paw': ['pet', 'dog', 'cat'],
  'gift': ['gift', 'present'],
  'charity': ['charit', 'donat', 'alms'],
  'temple': ['temple', 'church', 'religio'],
  'film': ['film', 'movie', 'cinema'],
  'ticket': ['fun', 'leisure', 'entertain', 'hobby'],
  'games': ['game'],
  'tv': ['subscription', 'netflix', 'streaming'],
  'savings': ['saving'],
  'bank': ['bank', 'loan', 'fee'],
  'card': ['credit', 'card'],
  'insurance': ['insurance'],
  'percent': ['tax', 'interest', 'vat'],
  'gold': ['gold'],
  'stocks': ['stock', 'share', 'equit'],
  'fund': ['fund', 'trust'],
  'property': ['property', 'land'],
  'invest': ['invest'],
  'people': ['wage', 'salar', 'staff'],
  'horn': ['marketing', 'advert'],
  'laptop': ['computer', 'software', 'electronic', 'gadget'],
  'wrench': ['repair', 'maintenance'],
  'chair': ['furniture'],
  'garden': ['garden'],
  'laundry': ['laundry'],
};

String iconForName(String name) {
  final words = _words(name).split(' ');
  for (final MapEntry(key: icon, value: starts) in _iconWords.entries) {
    if (words.any((w) => starts.any(w.startsWith))) return icon;
  }
  return 'receipt';
}
