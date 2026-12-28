/// Reads the cells of CSV, Excel (.xlsx) and OpenDocument (.ods) files.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'day.dart';

/// One row with something in it. [number] is its row in the file, from 1.
class SheetRow {
  const SheetRow(this.number, this.cells);
  final int number;
  final List<String> cells;

  /// The text of a column, or nothing when the row is shorter.
  String operator [](int column) =>
      column >= 0 && column < cells.length ? cells[column] : '';
}

/// A sheet, as text. Dates are written as 2027-01-31, and numbers plainly.
class Sheet {
  const Sheet(this.name, this.rows);
  final String name;
  final List<SheetRow> rows;
}

const _maxUnpacked = 200 << 20;
const _maxColumns = 500;

/// Every sheet that has rows. Throws a [FormatException] with a message for the
/// user when the file can't be read.
List<Sheet> readSheets(Uint8List bytes) {
  bool startsWith(List<int> magic) =>
      bytes.length > magic.length &&
      [for (var i = 0; i < magic.length; i++) bytes[i] == magic[i]]
          .every((same) => same);
  if (startsWith([0xD0, 0xCF, 0x11, 0xE0])) {
    throw const FormatException('This is an older Excel file, or it has a '
        'password. Open it in a spreadsheet app, save it as .xlsx or .csv, and '
        'try again.');
  }
  if (startsWith([0x25, 0x50, 0x44, 0x46])) {
    throw const FormatException('This is a PDF. Choose a CSV, Excel or ODS file.');
  }
  final List<Sheet> sheets;
  if (startsWith([0x50, 0x4B, 0x03, 0x04])) {
    try {
      sheets = _readZip(bytes);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('This file is damaged and can\'t be read.');
    }
  } else {
    sheets = [Sheet('', _readCsv(_decodeText(bytes)))];
  }
  final filled = [for (final s in sheets) if (s.rows.isNotEmpty) s];
  if (filled.isEmpty) throw const FormatException('This file has no rows.');
  return filled;
}

// CSV

String _decodeText(Uint8List b) {
  if (b.length >= 2 && (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
    final data = ByteData.sublistView(b);
    final endian = b[0] == 0xFF ? Endian.little : Endian.big;
    return String.fromCharCodes(
        [for (var i = 2; i + 1 < b.length; i += 2) data.getUint16(i, endian)]);
  }
  try {
    return utf8.decode(b).replaceFirst('﻿', '');
  } on FormatException {
    return latin1.decode(b);
  }
}

List<SheetRow> _readCsv(String text) {
  if (text.contains('\u0000')) {
    throw const FormatException(
        'This is not a spreadsheet. Choose a CSV, Excel or ODS file.');
  }
  var body = text;
  String? delimiter;
  if (RegExp(r'^sep=(.)\r?\n').firstMatch(text) case final m?) {
    delimiter = m[1];
    body = text.substring(m.end);
  }
  delimiter ??= _delimiterOf(body);

  final rows = <SheetRow>[];
  var cells = <String>[], number = 0;
  final cell = StringBuffer();
  void endRow() {
    cells.add(cell.toString().trim());
    cell.clear();
    number++;
    if (cells.any((c) => c.isNotEmpty)) rows.add(SheetRow(number, cells));
    cells = [];
  }

  var quoted = false;
  for (var i = 0; i < body.length; i++) {
    final c = body[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < body.length && body[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
    } else if (c == delimiter) {
      cells.add(cell.toString().trim());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < body.length && body[i + 1] == '\n') i++;
      endRow();
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || cells.isNotEmpty) endRow();
  return rows;
}

/// The separator that divides the first lines most evenly.
String _delimiterOf(String text) {
  final lines = text
      .substring(0, text.length < 20000 ? text.length : 20000)
      .replaceAll(RegExp('"[^"]*"'), '')
      .split(RegExp(r'[\r\n]+'))
      .where((l) => l.trim().isNotEmpty)
      .take(20)
      .toList();
  var best = ',', bestScore = 0;
  for (final d in const [',', ';', '\t', '|']) {
    // A title above the table may have none, so allow a few lines without.
    final counts = [for (final l in lines) d.allMatches(l).length]..sort();
    final score = counts.isEmpty ? 0 : counts[counts.length ~/ 4];
    if (score > bestScore) (best, bestScore) = (d, score);
  }
  return best;
}

// Excel and OpenDocument, both zip files of XML

List<Sheet> _readZip(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  if (zip.files.fold(0, (t, f) => t + f.size) > _maxUnpacked) {
    throw const FormatException('This file is too large.');
  }
  XmlDocument? part(String name) {
    final content = zip.findFile(name)?.content;
    return content == null ? null : XmlDocument.parse(utf8.decode(content));
  }

  if (part('xl/workbook.xml') case final workbook?) {
    return _readExcel(workbook, part);
  }
  if (part('content.xml') case final content?) return _readOds(content);
  throw const FormatException(
      'This is not a spreadsheet. Choose a CSV, Excel or ODS file.');
}

Iterable<XmlElement> _all(XmlNode node, String name) => node.descendants
    .whereType<XmlElement>()
    .where((e) => e.name.local == name);

Iterable<XmlElement> _children(XmlElement e, String name) =>
    e.childElements.where((c) => c.name.local == name);

String? _attribute(XmlElement e, String name) =>
    e.attributes.where((a) => a.name.local == name).firstOrNull?.value;

List<Sheet> _readExcel(
    XmlDocument workbook, XmlDocument? Function(String) part) {
  final targets = {
    if (part('xl/_rels/workbook.xml.rels') case final rels?)
      for (final r in _all(rels, 'Relationship'))
        _attribute(r, 'Id'): _attribute(r, 'Target') ?? '',
  };
  final shared = [
    if (part('xl/sharedStrings.xml') case final strings?)
      for (final s in _all(strings, 'si')) _richText(s),
  ];
  final dateStyles = _dateStyles(part('xl/styles.xml'));
  final from1904 = _all(workbook, 'workbookPr').any(
      (e) => const ['1', 'true'].contains(_attribute(e, 'date1904')));

  String value(XmlElement c) {
    final raw = _children(c, 'v').firstOrNull?.innerText ?? '';
    switch (_attribute(c, 't')) {
      case 's':
        final i = int.tryParse(raw) ?? -1;
        return i >= 0 && i < shared.length ? shared[i] : '';
      case 'inlineStr':
        return [for (final i in _children(c, 'is')) _richText(i)].join();
      case 'e':
        return '';
      case 'str' || 'b' || 'd':
        return raw;
    }
    final style = int.tryParse(_attribute(c, 's') ?? '');
    final number = double.tryParse(raw);
    return number != null && dateStyles.contains(style)
        ? isoDay(dayOfSerial(number.floor()) + (from1904 ? 1462 : 0))
        : _plainNumber(raw);
  }

  return [
    for (final s in _all(workbook, 'sheet'))
      if (targets[s.attributes
              .where((a) => a.name.local == 'id' && a.name.prefix != null)
              .firstOrNull
              ?.value]
          case final target?)
        if (part(target.startsWith('/') ? target.substring(1) : 'xl/$target')
            case final sheet?)
          Sheet(_attribute(s, 'name') ?? '', [
            for (final (i, row) in _all(sheet, 'row').indexed)
              if (_excelCells(row, value) case final cells
                  when cells.any((c) => c.isNotEmpty))
                SheetRow(int.tryParse(_attribute(row, 'r') ?? '') ?? i + 1, cells)
          ]),
  ];
}

List<String> _excelCells(XmlElement row, String Function(XmlElement) value) {
  final cells = <String>[];
  for (final c in _children(row, 'c')) {
    var column = cells.length;
    if (_attribute(c, 'r') case final ref?) {
      column = 0;
      for (final unit in ref.toUpperCase().codeUnits) {
        if (unit < 65 || unit > 90) break;
        column = column * 26 + unit - 64;
      }
      column--;
    }
    if (column < cells.length || column >= _maxColumns) continue;
    while (cells.length < column) {
      cells.add('');
    }
    cells.add(value(c).trim());
  }
  return cells;
}

/// Joined text, without the reading aids that Japanese files can hold.
String _richText(XmlElement e) => [
      for (final c in e.childElements)
        if (c.name.local == 't')
          c.innerText
        else if (c.name.local == 'r')
          for (final t in _children(c, 't')) t.innerText
    ].join();

Set<int> _dateStyles(XmlDocument? styles) {
  if (styles == null) return const {};
  final custom = {
    for (final f in _all(styles, 'numFmt'))
      int.tryParse(_attribute(f, 'numFmtId') ?? ''): _attribute(f, 'formatCode') ?? ''
  };
  bool isDate(int? id) {
    if (id == null) return false;
    if (custom[id] case final code?) {
      return code
          .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '')
          .contains(RegExp('[dy]', caseSensitive: false));
    }
    return id >= 14 && id <= 17 || id == 22 || id >= 27 && id <= 36 ||
        id >= 50 && id <= 58;
  }

  final formats = _all(styles, 'cellXfs').firstOrNull;
  return {
    if (formats != null)
      for (final (i, xf) in _children(formats, 'xf').indexed)
        if (isDate(int.tryParse(_attribute(xf, 'numFmtId') ?? ''))) i
  };
}

List<Sheet> _readOds(XmlDocument content) => [
      for (final table in _all(content, 'table'))
        Sheet(_attribute(table, 'name') ?? '', _odsRows(table))
    ];

List<SheetRow> _odsRows(XmlElement table) {
  final rows = <SheetRow>[];
  var number = 0;
  for (final row in _all(table, 'table-row')) {
    final repeat =
        int.tryParse(_attribute(row, 'number-rows-repeated') ?? '') ?? 1;
    final cells = <String>[];
    var gap = 0;
    for (final c in row.childElements) {
      if (!c.name.local.endsWith('table-cell')) continue;
      final times =
          int.tryParse(_attribute(c, 'number-columns-repeated') ?? '') ?? 1;
      final text = _odsValue(c).trim();
      if (text.isEmpty) {
        gap += times;
        continue;
      }
      if (cells.length + gap + times > _maxColumns) break;
      cells
        ..addAll(List.filled(gap, ''))
        ..addAll(List.filled(times, text));
      gap = 0;
    }
    if (cells.isNotEmpty) {
      for (var i = 0; i < repeat && i < 1000; i++) {
        rows.add(SheetRow(number + i + 1, cells));
      }
    }
    number += repeat;
  }
  return rows;
}

String _odsValue(XmlElement c) => switch (_attribute(c, 'value-type')) {
      'float' || 'currency' || 'percentage' =>
        _plainNumber(_attribute(c, 'value') ?? ''),
      'date' => (_attribute(c, 'date-value') ?? '').split('T').first,
      _ => [for (final p in _children(c, 'p')) p.innerText].join(' '),
    };

/// Writes 1.2E3 as 1200, and drops the noise in 12.300000000000001.
String _plainNumber(String raw) {
  final n = double.tryParse(raw);
  if (n == null || n.abs() >= 1e15) return raw;
  return n == n.roundToDouble()
      ? '${n.round()}'
      : n.toStringAsFixed(6).replaceFirst(RegExp(r'0+$'), '');
}
