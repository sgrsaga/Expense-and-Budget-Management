import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/report.dart';
import 'common.dart';
import 'files.dart';
import 'theme.dart';

/// Android draws the PDF itself, because its text engine shapes Sinhala and
/// Tamil correctly. See MainActivity.kt.
const _pdfChannel = MethodChannel('budget_app/pdf');

enum _Format {
  csv('csv', 'text/csv'),
  pdf('pdf', 'application/pdf');

  const _Format(this.extension, this.mimeType);
  final String extension;
  final String mimeType;
}

/// Totals for any dates, and the entries behind them as files.
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key, this.first, this.last});

  /// The dates to begin with. Without them, all dates are shown.
  final int? first;
  final int? last;

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late int _first;
  late int _last;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ledger = AppScope.read(context).ledger;
    _first = widget.first ?? ledger.firstDay(0);
    _last = widget.last ?? ledger.lastDay(ledger.currentIndex);
  }

  Future<void> _pickRange() async {
    final picked = await pickRange(context, _first, _last);
    if (picked != null && mounted) _show(picked.$1, picked.$2);
  }

  Future<void> _export(_Format format, {required bool save}) async {
    final messenger = ScaffoldMessenger.of(context);
    final ledger = AppScope.read(context).ledger;
    final report = Report(ledger, _first, _last);
    final profile =
        ledger.profile.name.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-');
    final name =
        '$profile-${isoDay(_first)}-to-${isoDay(_last)}.${format.extension}';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = switch (format) {
        _Format.csv => Uint8List.fromList(report.toCsv()),
        _Format.pdf => (await _pdfChannel.invokeMethod<Uint8List>('render', [
            for (final (style, text, amount) in report.toLines())
              [style, text, amount]
          ]))!,
      };
      if (save) {
        if (await saveFile(name, format.mimeType, bytes)) {
          showMessage(messenger, 'Saved to your phone.');
        }
      } else {
        await shareFile(name, format.mimeType, bytes);
      }
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = 'The file was not created: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(int first, int last) => setState(() {
        _first = first;
        _last = last;
      });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final business = state.profile.isBusiness;
    final words = state.profile.words, all = Words.capital(words.expenses);
    final report = Report(ledger, _first, _last), months = report.months;
    final current = ledger.currentIndex;
    final from = ledger.firstDay(0), to = ledger.lastDay(current);
    final suffix = state.profile.vatRegistered ? ', excluding VAT' : '';

    Widget chip(String label, int first, int last) => ChoiceChip(
          label: Text(label),
          selected: _first == first && _last == last,
          onSelected: (_) => _show(first, last),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Reports and export')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const SectionTitle('Dates'),
        Wrap(spacing: 8, children: [
          // With a single month, "All dates" and that month are the same.
          if (current > 0) chip('All dates', from, to),
          for (var i = current; i >= 0 && i > current - 3; i--)
            chip(dayRange(ledger.firstDay(i), ledger.lastDay(i)),
                ledger.firstDay(i), ledger.lastDay(i)),
        ]),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.date_range),
          title: Text('${fullDay(_first)} to ${fullDay(_last)}'),
          subtitle: const Text('Choose other dates'),
          onTap: _pickRange,
        ),
        Divider(color: context.colors.line),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
              state.money(business ? report.profit : report.expenseTotal),
              style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  fontFeatures: figures,
                  color: business && report.profit < 0 ? context.colors.danger : context.colors.ink)),
        ),
        Text(
            '${!business ? words.spent : report.profit < 0 ? 'loss' : 'profit'}$suffix, '
            'from ${report.count} ${report.count == 1 ? 'entry' : 'entries'}',
            style: TextStyle(color: context.colors.muted)),
        const SectionTitle('Every entry, as a spreadsheet',
            subtitle:
                'A CSV file with one row for each entry: date, type, category, note and amount. It opens in Excel and Google Sheets.'),
        _buttons(_Format.csv, enabled: report.count > 0),
        const SectionTitle('Summary, as a PDF',
            subtitle: 'The totals on this screen, to print or send.'),
        _buttons(_Format.pdf, enabled: report.count > 0),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: context.colors.danger)),
          ),
        if (report.expenses.isNotEmpty) ...[
          SectionTitle('$all by category$suffix'),
          _Bars(report.expensesByCategory),
        ],
        if (report.income.isNotEmpty) ...[
          SectionTitle('Income by category$suffix'),
          _Bars(report.incomeByCategory),
          SectionTitle('Income by source$suffix'),
          _Bars(report.incomeBySource),
        ],
        if (months.length > 1) ...[
          SectionTitle('$all by month$suffix'),
          _Bars([for (final m in months) (m.name, m.expenses)]),
          if (business) ...[
            SectionTitle('Profit by month$suffix'),
            _Bars([for (final m in months) (m.name, m.income - m.expenses)]),
          ],
        ],
      ]),
    );
  }

  Widget _buttons(_Format format, {required bool enabled}) {
    VoidCallback? action({required bool save}) =>
        enabled && !_busy ? () => _export(format, save: save) : null;
    return Row(spacing: 10, children: [
      Expanded(
        child: FilledButton(
            onPressed: action(save: true), child: const Text('Save')),
      ),
      Expanded(
        child: OutlinedButton(
            style: outlinedStyle(context),
            onPressed: action(save: false),
            child: const Text('Share')),
      ),
    ]);
  }
}

/// Named amounts with a bar each, to compare them at a glance.
class _Bars extends StatelessWidget {
  const _Bars(this.rows);
  final List<(String, int)> rows;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final largest = rows.fold(1, (m, r) => max(m, r.$2.abs()));
    return Column(children: [
      for (final (name, amount) in rows)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text(name)),
                const SizedBox(width: 8),
                Text(state.money(amount),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontFeatures: figures)),
              ]),
              const SizedBox(height: 5),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                    value: amount.abs() / largest,
                    minHeight: 8,
                    color: amount < 0 ? context.colors.danger : context.colors.chart,
                    backgroundColor: context.colors.surface,
                    borderRadius: BorderRadius.circular(4)),
              ),
            ]),
          ),
        ),
    ]);
  }
}
