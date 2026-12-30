import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/vat.dart';
import 'category_icon.dart';
import 'common.dart';
import 'entry_fields.dart';
import 'theme.dart';

class IncomeForm extends StatefulWidget {
  const IncomeForm({super.key, this.income, this.categoryId});
  final Income? income;

  /// Category to select at the start for new income.
  final String? categoryId;

  @override
  State<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends State<IncomeForm> {
  final _amount = TextEditingController();
  final _source = TextEditingController();
  final _note = TextEditingController();
  late int _day;
  late VatChoice _vat;
  String? _error, _categoryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context), e = widget.income;
    _day = e?.day ?? state.today;
    _categoryId = e == null ? widget.categoryId : e.categoryId;
    _vat = e == null
        ? const VatChoice(VatMode.usual)
        : VatChoice.of(e.vat, state.profile.vatRate, state.currency);
    if (e != null) {
      _amount.text = state.currency.toInput(e.amount);
      _source.text = state.ledger.party(e.partyId)?.name ?? '';
      _note.text = e.note;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _source.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    void fail(String message) => setState(() => _error = message);

    final amount = state.currency.parse(_amount.text) ?? 0;
    if (amount <= 0) return fail('Enter the amount as a number, such as 250.');
    final source = _source.text.trim();
    final category = state.ledger.incomeCategories
        .where((c) => c.id == _categoryId)
        .firstOrNull;
    if (category == null) return fail('Choose a category for this income.');
    final vat = state.profile.vatRegistered
        ? _vat.resolve(amount, state.profile.vatRate, state.currency)
        : widget.income?.vat ?? Vat.none;
    if (vat == null) return fail('Check the VAT.');

    setState(() => _saving = true);
    final undo = await state.saveIncome(
        existing: widget.income,
        source: source,
        categoryId: category.id,
        amount: amount,
        day: _day,
        note: _note.text.trim(),
        vat: vat);
    navigator.pop();
    showMessage(messenger, 'Saved ${state.money(amount)} in ${category.name}.', undo);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final undo = await AppScope.read(context).deleteEntry(widget.income!);
    navigator.pop();
    showMessage(messenger, 'Income deleted.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.income == null ? 'Add income' : 'Edit income'),
        actions: [
          if (widget.income != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: context.colors.danger),
              onPressed: _delete,
              child: const Text('Delete'),
            ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: BottomAction(
            label: 'Save income',
            error: _error,
            onPressed: _saving ? null : _save),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        TextField(
          controller: _amount,
          autofocus: widget.income == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
          decoration: InputDecoration(
              labelText: 'Amount received', prefixText: state.currency.symbol),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        const Text('Category', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Wrap(spacing: 8, children: [
          for (final c in state.ledger.incomeCategories)
            if (c.removedFrom == null || c.id == widget.income?.categoryId)
              ChoiceChip(
                avatar: CategoryIcon(c.icon, size: 18, color: context.colors.ink),
                showCheckmark: false,
                label: Text(c.name),
                selected: c.id == _categoryId,
                onSelected: (_) => setState(() {
                  _categoryId = c.id;
                  _error = null;
                }),
              ),
        ]),
        const SizedBox(height: 16),
        PartyField(
            controller: _source,
            kind: PartyKind.customer,
            label: 'Received from',
            hint: 'Optional, a customer or source'),
        if (state.profile.vatRegistered) ...[
          const SizedBox(height: 16),
          VatField(
              value: _vat,
              total: state.currency.parse(_amount.text) ?? 0,
              onChanged: (v) => setState(() => _vat = v)),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Note', counterText: ''),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(_day == state.today ? 'Today' : longDay(_day)),
          trailing: const Text('Change'),
          onTap: () async {
            final picked = await pickDay(context, _day);
            if (picked != null && mounted) setState(() => _day = picked);
          },
        ),
      ]),
    );
  }
}
