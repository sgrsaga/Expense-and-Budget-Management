import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/sheet_file.dart';
import '../core/sheet_import.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'files.dart';
import 'theme.dart';

/// Brings in entries from another app's spreadsheet. Nothing is saved until
/// the user has seen what was read from the file.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  bool _busy = false;
  String? _error;
  String _file = '';
  List<Sheet>? _sheets;
  late Sheet _sheet;
  late SheetColumns _columns;
  bool? _dayFirst;
  bool? _minusIsExpense;
  bool _skipKnown = true;

  /// Categories the user picked for names in the file. A null value means a
  /// new category.
  final _picked = <String, Category?>{};
  ({int count, bool olderMonths, Undo undo})? _done;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = 'The file was not opened: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose() => _run(() async {
        final file = await openFile();
        if (file == null) return;
        final sheets = await compute(readSheets, file.$2);
        if (!mounted) return;
        setState(() {
          _file = file.$1;
          _sheets = sheets;
          // Files often start with a summary, so take the sheet that has the
          // columns.
          _open(sheets.firstWhere((s) => SheetColumns.guess(s).complete,
              orElse: () => sheets.first));
        });
      });

  void _open(Sheet sheet) {
    _sheet = sheet;
    _columns = SheetColumns.guess(sheet);
    _dayFirst = _minusIsExpense = null;
    _picked.clear();
  }

  Category? _targetFor(String name) {
    if (_picked.containsKey(name)) return _picked[name];
    return AppScope.read(context)
        .ledger
        .categories
        .where((c) =>
            c.removedFrom == null && c.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
  }

  Future<void> _import(List<ImportRow> rows) => _run(() async {
        final names = {for (final r in rows) r.category};
        final state = AppScope.read(context);
        final months = state.ledger.monthStarts.length;
        final undo = await state.importRows(rows, {
          for (final n in names)
            n: ?_targetFor(n),
        });
        if (mounted) {
          setState(() => _done = (
                count: rows.length,
                olderMonths: state.ledger.monthStarts.length > months,
                undo: undo
              ));
        }
      });

  @override
  Widget build(BuildContext context) {
    final body = _done != null
        ? _result(_done!)
        : _sheets == null
            ? _start()
            : null;
    return body == null
        ? _preview()
        : Scaffold(appBar: AppBar(title: const Text('Import')), body: body);
  }

  Widget _start() => ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionTitle('Bring your entries from another app'),
            const Text(
                'Export a file from the other app, then choose it here. CSV, Excel (.xlsx) and ODS files work.'),
            const SizedBox(height: 12),
            const Text(
                'The file needs a date and an amount on every row. A category and a note are used when it has them.'),
            const SizedBox(height: 12),
            Text('Entries go into ${AppScope.of(context).profile.name}. '
                'You will see them before anything is saved.'),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: _busy ? null : _choose,
                child: Text(_busy ? 'Reading the file' : 'Choose a file')),
            if (_error != null) _errorText(),
          ]);

  Widget _errorText() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Semantics(
            liveRegion: true,
            child:
                Text(_error!, style: TextStyle(color: context.colors.danger))),
      );

  Widget _result(({int count, bool olderMonths, Undo undo}) done) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            SectionTitle(
                '${done.count} ${done.count == 1 ? 'entry' : 'entries'} imported',
                subtitle: !done.olderMonths
                    ? null
                    : 'Older months have been added. Tap the dates at the top of the Budget screen to open one.'),
            const SizedBox(height: 8),
            FilledButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Done')),
            const SizedBox(height: 10),
            OutlinedButton(
                style: outlinedStyle(context),
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await done.undo();
                          if (mounted) setState(() => _done = null);
                        }),
                child: const Text('Undo this import')),
          ]);

  Widget _preview() {
    final state = AppScope.of(context), ledger = state.ledger;
    final colors = context.colors, business = state.profile.isBusiness;
    final muted = TextStyle(color: colors.muted);
    final preview = _columns.complete
        ? previewImport(_sheet, _columns,
            currency: state.currency,
            today: state.today,
            dayFirst: _dayFirst,
            minusIsExpense: _minusIsExpense)
        : null;
    final read = preview?.rows ?? const <ImportRow>[];
    final usable = [for (final r in read) if (business || !r.isIncome) r];
    final income = read.length - usable.length;
    final targets = {
      for (final r in usable) r.category: null,
    }.map((name, _) => MapEntry(name, _targetFor(name)));
    final fresh = withoutDuplicates(
        usable,
        [...ledger.expenses, ...ledger.income],
        (e) => e is Expense ? e.categoryId : '',
        (r) => targets[r.category]?.id ?? 'new');
    final known = usable.length - fresh.length;
    final rows = _skipKnown ? fresh : usable;
    final expenses = [for (final r in rows) if (!r.isIncome) r];
    final groups = <String, (int, int)>{};
    for (final r in expenses) {
      final (n, total) = groups[r.category] ?? (0, 0);
      groups[r.category] = (n + 1, total + r.amount);
    }
    final names = groups.keys.toList()
      ..sort((a, b) => groups[b]!.$2 - groups[a]!.$2);
    final days = [for (final r in rows) r.day]..sort();
    int total(Iterable<ImportRow> rows) => rows.fold(0, (t, r) => t + r.amount);

    final header = _columns.header < 0 ? null : _sheet.rows[_columns.header];
    final width = _sheet.rows
        .take(50)
        .fold(0, (w, r) => r.cells.length > w ? r.cells.length : w);
    String columnName(int i) {
      final name = header?[i] ?? '';
      if (name.isNotEmpty) return name;
      return 'Column ${i + 1}';
    }

    Widget column(String label, int value, SheetColumns Function(int) change,
            {bool optional = true}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<int>(
            key: ValueKey((label, _sheet.name, value)),
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              if (optional || value < 0)
                DropdownMenuItem(
                    value: -1, child: Text(optional ? 'None' : 'Choose a column')),
              for (var i = 0; i < width; i++)
                DropdownMenuItem(
                    value: i,
                    child: Text(columnName(i), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (i) => setState(() => _columns = change(i!)),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Check the import')),
      bottomNavigationBar: BottomAction(
        label: _busy
            ? 'Importing'
            : 'Import ${rows.length} ${rows.length == 1 ? 'entry' : 'entries'}',
        error: _error,
        onPressed: rows.isEmpty || _busy ? null : () => _import(rows),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.description_outlined),
          title: Text(_file, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: TextButton(
              onPressed: _busy ? null : _choose, child: const Text('Change')),
        ),
        if (_sheets!.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: DropdownButtonFormField<Sheet>(
              initialValue: _sheet,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sheet'),
              items: [
                for (final s in _sheets!)
                  DropdownMenuItem(
                      value: s, child: Text(s.name, overflow: TextOverflow.ellipsis))
              ],
              onChanged: (s) => setState(() => _open(s!)),
            ),
          ),
        if (rows.isNotEmpty) ...[
          Text(
              [
                if (expenses.isNotEmpty)
                  '${expenses.length} ${expenses.length == 1 ? state.profile.words.expense : state.profile.words.expenses}, ${state.money(total(expenses))}',
                if (expenses.length < rows.length)
                  '${rows.length - expenses.length} income, ${state.money(total(rows.where((r) => r.isIncome)))}',
              ].join('\n'),
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text('${fullDay(days.first)} to ${fullDay(days.last)}', style: muted),
        ] else
          Text(
              preview == null
                  ? 'Choose the columns with the date and the amount.'
                  : 'There is nothing to import with these choices.',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        if (known > 0)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Skip $known already in the app'),
            subtitle: const Text('Same date, category, amount and note'),
            value: _skipKnown,
            onChanged: (v) => setState(() => _skipKnown = v),
          ),
        if (income > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                '$income income ${income == 1 ? 'row is' : 'rows are'} left out, because ${state.profile.isInvestment ? 'an investment profile records investments' : 'a personal profile records expenses'} only.',
                style: muted),
          ),
        if (preview != null && preview.problems.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            expandedAlignment: Alignment.centerLeft,
            title: Text(
                '${preview.problems.length} ${preview.problems.length == 1 ? 'row' : 'rows'} left out',
                style: TextStyle(
                    color: colors.danger, fontWeight: FontWeight.w600)),
            subtitle: const Text('Tap to see why'),
            children: [
              for (final (row, reason) in preview.problems.take(50))
                Text('Row $row: $reason'),
              if (preview.problems.length > 50)
                Text('and ${preview.problems.length - 50} more'),
            ],
          ),
        if (preview != null && (preview.orderUnclear || _dayFirst != null)) ...[
          const SectionTitle('How are the dates written?',
              subtitle: 'These dates can be read two ways.'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Day first')),
              ButtonSegment(value: false, label: Text('Month first')),
            ],
            selected: {preview.dayFirst},
            onSelectionChanged: (s) => setState(() => _dayFirst = s.first),
          ),
        ],
        if (preview != null && preview.mixedSigns) ...[
          SectionTitle('Which amounts are ${state.profile.words.expenses}?',
              subtitle: 'Some amounts have a minus. The others are income.'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('With a minus')),
              ButtonSegment(value: false, label: Text('Without')),
            ],
            selected: {preview.minusIsExpense},
            onSelectionChanged: (s) =>
                setState(() => _minusIsExpense = s.first),
          ),
        ],
        const SectionTitle('Columns'),
        column('Date', _columns.date, (i) => _columns.copyWith(date: i),
            optional: false),
        column('Amount', _columns.amount, (i) => _columns.copyWith(amount: i),
            optional: false),
        column('Category', _columns.category,
            (i) => _columns.copyWith(category: i)),
        column('Note', _columns.note, (i) => _columns.copyWith(note: i)),
        if (rows.isNotEmpty) ...[
          const SectionTitle('First rows'),
          for (final r in rows.take(4))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(r.isIncome ? 'Income' : r.category),
              subtitle: Text(
                  '${fullDay(r.day)}${r.note.isEmpty ? '' : ', ${r.note}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              trailing: Text(state.money(r.amount)),
            ),
        ],
        if (names.isNotEmpty)
          const SectionTitle('Categories',
              subtitle:
                  'New ones are created without a budget. You can put a name from the file into a category you already have.'),
        for (final name in names)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              key: ValueKey(('category', name, targets[name]?.id)),
              initialValue: targets[name]?.id ?? '',
              isExpanded: true,
              decoration: InputDecoration(
                labelText: name,
                helperText:
                    '${groups[name]!.$1} ${groups[name]!.$1 == 1 ? state.profile.words.expense : state.profile.words.expenses}, ${state.compact(groups[name]!.$2)}',
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('New category')),
                for (final c in ledger.categories)
                  if (c.removedFrom == null)
                    DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) => setState(() => _picked[name] =
                  ledger.categories.where((c) => c.id == id).firstOrNull),
            ),
          ),
      ]),
    );
  }
}
