import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/report.dart';
import '../core/tax.dart';
import '../core/vat.dart';
import 'common.dart';
import 'export_screen.dart';
import 'theme.dart';

/// The profit of a business for a financial year, and the tax on it.
class FinancialYearScreen extends StatefulWidget {
  const FinancialYearScreen({super.key});

  @override
  State<FinancialYearScreen> createState() => _FinancialYearScreenState();
}

class _FinancialYearScreenState extends State<FinancialYearScreen> {
  /// How many years before the current one.
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final colors = context.colors, muted = TextStyle(color: colors.muted);
    final years = FinancialYears(state.profile);
    final current = years.indexOf(state.today);
    final oldest = years.indexOf(ledger.byMonth.firstDay(0));
    final i = (current - _back).clamp(oldest, current);
    final (first, last) = years[i];
    final report = Report(ledger, first, last);
    final rule = TaxRule.forYear(ledger.taxRules, last);
    final tax = rule?.on(report.profit);
    final open = last >= state.today;
    final vat = state.profile.vatRegistered ? ', excluding VAT' : '';

    return Scaffold(
      appBar: AppBar(title: const Text('Financial year')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Row(children: [
          IconButton(
            tooltip: 'Previous year',
            onPressed:
                i > oldest ? () => setState(() => _back = current - i + 1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text('${fullDay(first)} – ${fullDay(last)}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(
            tooltip: 'Next year',
            onPressed:
                i < current ? () => setState(() => _back = current - i - 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(state.money(report.profit.abs()),
              style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  fontFeatures: figures,
                  color: report.profit < 0 ? colors.danger : colors.ink)),
        ),
        Text(
            '${report.profit < 0 ? 'net loss' : 'net profit before tax'}'
            '${open ? ' so far' : ''}$vat',
            style: muted),
        const SizedBox(height: 12),
        AmountRow('Income', state.money(report.incomeTotal)),
        AmountRow('Expenses', '− ${state.money(report.expenseTotal)}'),
        Divider(color: colors.line),
        AmountRow(report.profit < 0 ? 'Net loss' : 'Net profit before tax',
            state.money(report.profit.abs()),
            strong: true),
        const SectionTitle('Income tax'),
        if (rule == null || tax == null) ...[
          Text(
              'Add your tax-exempt amount and tax bands to see the tax due.',
              style: muted),
          const SizedBox(height: 12),
        ] else ...[
          AmountRow('Tax-exempt amount', state.money(tax.exempt)),
          AmountRow('Taxable income', state.money(tax.taxable)),
          for (final s in tax.steps)
            AmountRow(_band(s.from, s.upTo, state.compact),
                state.money(s.tax),
                detail: '${rateText(s.rate)}% of ${state.money(s.amount)}'),
          Divider(color: colors.line),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                color: colors.hero, borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              AmountRow('Tax due${open ? ' so far' : ''}', state.money(tax.due),
                  strong: true, size: 20),
              AmountRow('Profit after tax', state.money(tax.afterTax)),
            ]),
          ),
          const SizedBox(height: 6),
        ],
        Text(
            'An estimate from what you entered, not a tax return. Leave income '
            'tax payments out of your expenses, or they lower the profit here.',
            style: muted),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => openScreen(
              context, TaxForm(first: first, last: last, rule: rule)),
          child: Text(rule == null ? 'Set up tax' : 'Change tax bands'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: outlinedStyle(context),
          onPressed: () => openScreen(
              context, FinancialYearForm(first: first, last: last)),
          child: const Text('Change year dates'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: outlinedStyle(context),
          onPressed: () =>
              openScreen(context, ExportScreen(first: first, last: last)),
          child: const Text('Details and export'),
        ),
      ]),
    );
  }
}

/// Such as "Rs 500,000 to Rs 1,000,000".
String _band(int from, int? upTo, String Function(int) money) => upTo == null
    ? from == 0
        ? 'All taxable income'
        : 'Above ${money(from)}'
    : from == 0
        ? 'Up to ${money(upTo)}'
        : '${money(from)} to ${money(upTo)}';

/// The first and last day of the financial year on screen.
class FinancialYearForm extends StatefulWidget {
  const FinancialYearForm({super.key, required this.first, required this.last});
  final int first;
  final int last;

  @override
  State<FinancialYearForm> createState() => _FinancialYearFormState();
}

class _FinancialYearFormState extends State<FinancialYearForm> {
  late int _first = widget.first, _last = widget.last;
  bool _saving = false;

  /// A first year can be short or run long, but not by more than this.
  static const _shortest = 28, _longest = 550;

  Future<void> _save() async {
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final undo = await AppScope.read(context).saveFinancialYear(_first, _last);
    navigator.pop();
    showMessage(messenger, 'Financial year saved.', undo);
  }

  Future<int?> _pick(int current, int from, int to) async {
    DateTime local(int day) {
      final d = dateOfDay(day);
      return DateTime(d.year, d.month, d.day);
    }

    final picked = await showDatePicker(
        context: context,
        initialDate: local(current),
        firstDate: local(from),
        lastDate: local(to));
    return picked == null ? null : dayFromDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    final usual = _last == FinancialYears.usualLast(_first);
    final next = FinancialYears.usualLast(_last + 1);
    return Scaffold(
      appBar: AppBar(title: const Text('Financial year dates')),
      bottomNavigationBar: BottomAction(
          label: 'Save dates', onPressed: _saving ? null : _save),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: const Text('First day'),
          subtitle: Text(fullDay(_first)),
          trailing: const Text('Change'),
          onTap: () async {
            final day = await _pick(_first, _first - 3653, _first + 3653);
            if (day == null || !mounted) return;
            setState(() {
              _first = day;
              _last = FinancialYears.usualLast(day);
            });
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: const Text('Last day'),
          subtitle: Text(fullDay(_last)),
          trailing: const Text('Change'),
          onTap: () async {
            final day =
                await _pick(_last, _first + _shortest - 1, _first + _longest - 1);
            if (day != null && mounted) setState(() => _last = day);
          },
        ),
        const SizedBox(height: 8),
        Text(
            '${usual ? '' : 'This year has ${_last - _first + 1} days. '}'
            'The next one runs from ${fullDay(_last + 1)} to ${fullDay(next)}, '
            'and every other year is twelve months too.',
            style: TextStyle(color: context.colors.muted)),
      ]),
    );
  }
}

class _BandFields {
  _BandFields({String upTo = '', String rate = ''})
      : upTo = TextEditingController(text: upTo),
        rate = TextEditingController(text: rate);
  final TextEditingController upTo;
  final TextEditingController rate;

  void dispose() {
    upTo.dispose();
    rate.dispose();
  }
}

/// The exempt amount and the tax bands.
class TaxForm extends StatefulWidget {
  const TaxForm({super.key, required this.first, required this.last, this.rule});
  final int first;
  final int last;
  final TaxRule? rule;

  @override
  State<TaxForm> createState() => _TaxFormState();
}

class _TaxFormState extends State<TaxForm> {
  final _exempt = TextEditingController();
  final _bands = <_BandFields>[];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final currency = AppScope.read(context).currency, rule = widget.rule;
    if (rule != null && rule.exempt > 0) {
      _exempt.text = currency.toInput(rule.exempt);
    }
    for (final b in rule?.bands ?? const [TaxBand(null, 0)]) {
      _bands.add(_BandFields(
          upTo: b.upTo == null ? '' : currency.toInput(b.upTo!),
          rate: rule == null ? '' : rateText(b.rate)));
    }
  }

  @override
  void dispose() {
    _exempt.dispose();
    for (final b in _bands) {
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context), currency = state.currency;
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    void fail(String message) => setState(() => _error = message);

    final exempt =
        _exempt.text.trim().isEmpty ? 0 : currency.parse(_exempt.text);
    if (exempt == null) {
      return fail('Enter the exempt amount as a number, or leave it empty.');
    }
    final bands = <TaxBand>[];
    var from = 0;
    for (final (i, b) in _bands.indexed) {
      final rate = parseRate(b.rate.text);
      if (rate == null) {
        return fail('Enter the rate of band ${i + 1} as a percentage, such as 18.');
      }
      if (i == _bands.length - 1) {
        bands.add(TaxBand(null, rate));
        break;
      }
      final upTo = currency.parse(b.upTo.text);
      if (upTo == null || upTo <= from) {
        return fail(i == 0
            ? 'Enter where band 1 ends, such as 500000.'
            : 'Band ${i + 1} must end above ${state.money(from)}.');
      }
      bands.add(TaxBand(upTo, rate));
      from = upTo;
    }
    setState(() => _saving = true);
    final undo = await state.saveTaxRule(
        first: widget.first, last: widget.last, exempt: exempt, bands: bands);
    navigator.pop();
    showMessage(messenger, 'Tax saved.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), muted = TextStyle(color: context.colors.muted);
    const number = TextInputType.numberWithOptions(decimal: true);
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))];
    return Scaffold(
      appBar: AppBar(title: const Text('Tax bands')),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: BottomAction(
            label: 'Save tax',
            error: _error,
            onPressed: _saving ? null : _save),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        Text(
            'For the year from ${fullDay(widget.first)}, and later years until '
            'you change them there. Earlier years keep theirs.',
            style: muted),
        const SizedBox(height: 16),
        TextField(
          controller: _exempt,
          keyboardType: number,
          inputFormatters: digits,
          decoration: InputDecoration(
              labelText: 'Tax-exempt amount',
              hintText: '0',
              prefixText: state.currency.symbol),
        ),
        const SectionTitle('Bands',
            subtitle: 'For the income above the exempt amount. Each rate '
                'applies only to the part inside its band.'),
        for (final (i, b) in _bands.indexed)
          Padding(
            key: ObjectKey(b),
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Expanded(
                flex: 3,
                child: i == _bands.length - 1
                    ? Text(i == 0 ? 'All taxable income' : 'Anything above that',
                        style: const TextStyle(fontWeight: FontWeight.w600))
                    : TextField(
                        controller: b.upTo,
                        keyboardType: number,
                        inputFormatters: digits,
                        decoration: InputDecoration(
                            labelText: 'Up to',
                            prefixText: state.currency.symbol),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: b.rate,
                  keyboardType: number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(
                      labelText: 'Rate', suffixText: '%'),
                ),
              ),
              if (_bands.length > 1)
                IconButton(
                  tooltip: 'Remove band ${i + 1}',
                  onPressed: () => setState(() {
                    _bands.removeAt(i);
                    _error = null;
                    // The field may still be on screen in this frame.
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => b.dispose());
                  }),
                  icon: const Icon(Icons.close),
                ),
            ]),
          ),
        OutlinedButton.icon(
          style: outlinedStyle(context),
          // Before the last one, which has no upper limit.
          onPressed: _bands.length < 12
              ? () => setState(
                  () => _bands.insert(_bands.length - 1, _BandFields()))
              : null,
          icon: const Icon(Icons.add),
          label: const Text('Add band'),
        ),
      ]),
    );
  }
}
