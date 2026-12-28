import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/money.dart';
import 'package:budget_app/core/sheet_file.dart';
import 'package:budget_app/core/sheet_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lkr = currencyFor('LKR'), today = dayOf(2027, 1, 12);
  ImportPreview read(String csv) {
    final sheet = readSheets(utf8.encode(csv)).single;
    return previewImport(sheet, SheetColumns.guess(sheet),
        currency: lkr, today: today);
  }

  for (final type in ['csv', 'xlsx', 'ods']) {
    test('reads the same entries from a $type file', () {
      final sheet =
          readSheets(File('test/fixtures/entries.$type').readAsBytesSync()).single;
      final columns = SheetColumns.guess(sheet);
      final p = previewImport(sheet, columns, currency: lkr, today: today);
      expect(p.problems, isEmpty);
      expect(p.orderUnclear, isFalse);
      expect([for (final r in p.rows) (r.number, isoDay(r.day), r.category, r.amount, r.note)], [
        (3, '2027-01-12', 'Groceries', 125050, 'Rice, 5 kg'),
        (4, '2027-01-11', 'Eating Out', 98000, ''),
        (5, '2026-12-31', 'Clothes', 6500000, 'නව ඇඳුම්'),
        (6, '2026-11-05', 'Groceries', 30000, ''),
        (7, '2026-11-05', 'Groceries', 30000, ''),
      ]);
    });
  }

  test('finds the columns the user named', () {
    final p = read('Data,Category,Amount,Comments/Note\n2027-01-05,Food,10,Lunch');
    expect(p.rows.single.note, 'Lunch');
    expect(p.rows.single.category, 'Food');
  });

  test('works without column names, and with semicolons', () {
    final p = read('05.01.2027;Food;1.250,50\n28.12.2026;Bus;40,00');
    expect([for (final r in p.rows) (isoDay(r.day), r.category, r.amount)],
        [('2027-01-05', 'Food', 125050), ('2026-12-28', 'Bus', 4000)]);
  });

  test('says why rows are left out', () {
    final p = read('Date,Amount,Currency\n'
        ',5,LKR\n31/02/2026,5,LKR\n13/01/2027,5,LKR\n01/12/2026,abc,LKR\n'
        '01/12/2026,,LKR\n01/12/2026,0,LKR\n01/12/2026,5,USD\n0026-01-01,5,LKR');
    expect(p.rows, isEmpty);
    expect([for (final r in p.problems) r.$2], [
      'no date',
      '"31/02/2026" is not a date',
      'the date is in the future',
      '"abc" is not an amount',
      'no amount',
      'the amount is zero',
      'it is in USD, not LKR',
      'the date is before 2000',
    ]);
    expect(p.problems.first.$1, 2);
  });

  test('a minus or a type tells income from expenses', () {
    final signs = read('Date,Amount\n2027-01-01,-50\n2027-01-02,-20\n2027-01-03,900');
    expect(signs.mixedSigns, isTrue);
    expect([for (final r in signs.rows) r.isIncome], [false, false, true]);
    final types = read('Date,Amount,Type\n2027-01-01,50,Expense\n2027-01-02,20,Income');
    expect(types.mixedSigns, isFalse);
    expect([for (final r in types.rows) r.isIncome], [false, true]);
    final minus = read('Date,Amount\n2027-01-01,-50');
    expect((minus.rows.single.amount, minus.rows.single.isIncome), (5000, false));
  });

  test('dates in every usual form', () {
    int? day(String s, [bool dayFirst = true]) => parseDay(s, dayFirst: dayFirst);
    final d = dayOf(2027, 1, 5);
    for (final s in [
      '5/1/2027', '05-01-27', '2027/1/5 14:30', '5 Jan 2027', '05-January-2027', //
      'Jan 5, 2027', 'Tue 5 Jan 2027', '20270105', '46392', '5.1.2027 08:00',
    ]) {
      expect(day(s), d, reason: s);
    }
    expect(day('1/5/2027', false), d);
    for (final s in ['', 'hello', '30/2/2027', '5/13/2027', '12.50']) {
      expect(day(s), isNull, reason: s);
    }
    expect(read('Date,Amount\n3/4/2026,1\n3/5/2026,1').orderUnclear, isTrue);
    expect(isoDay(read('Date,Amount\n3/4/2026,1\n3/25/2026,1').rows.first.day),
        '2026-03-04');
  });

  test('amounts in every usual form', () {
    for (final (s, v) in [
      ('1,250.50', 125050), ('Rs 1,250.50', 125050), ('Rs. 40', 4000), //
      ('LKR 1 250', 125000), ('-12.5', -1250), ('(12.50)', -1250), //
      ('−3', -300), ('12.345', 1235), ('.5', 50), ('1250.50 LKR', 125050), //
      ('-Rs 7', -700), (r'$-7', -700), ('+7', 700),
    ]) {
      expect(parseAmount(s, 2), v, reason: s);
    }
    for (final s in ['', 'abc', '1.2.3', '-', '5 to 6']) {
      expect(parseAmount(s, 2), isNull, reason: s);
    }
    expect(parseAmount('1.234,5', 2, decimalMark: ','), 123450);
  });

  test('other files give a clear message', () {
    for (final bytes in [
      <int>[],
      [0xD0, 0xCF, 0x11, 0xE0, 0, 0],
      utf8.encode('%PDF-1.7 x'),
      [0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4, 5, 6, 7, 8],
      [0xFF, 0xD8, 0xFF, 0x00, 0x00, 0x10],
    ]) {
      expect(() => readSheets(Uint8List.fromList(bytes)), throwsFormatException);
    }
  });

  test('names get a fitting icon', () {
    expect(iconForName('Cloths'), 'shirt');
    expect(iconForName('Transport'), 'bus');
    expect(iconForName('Charity'), 'charity');
    expect(iconForName('Fruits'), 'apple');
    expect(iconForName('Fish'), 'fish');
    expect(iconForName('Something'), 'receipt');
  });
}
