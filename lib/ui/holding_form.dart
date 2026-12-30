import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/portfolio.dart';
import 'common.dart';
import 'theme.dart';

const _help = {
  HoldingKind.value:
      'What it is worth on this day, with everything you have put in so far.',
  HoldingKind.received:
      'Interest, dividends or rent paid out to you. If it stays in the '
          'investment, update the value instead.',
  HoldingKind.sold:
      'What you got for selling some of it, or took out. If you sold it all at '
          'a loss, set the value to 0 as well.',
  HoldingKind.owned:
      'What you paid for it before using this app. It does not count towards '
          'your targets.',
};

/// Records a value, a payout, a sale or something owned before.
class HoldingForm extends StatefulWidget {
  const HoldingForm(
      {super.key,
      this.record,
      this.categoryId,
      this.kind = HoldingKind.value});
  final HoldingRecord? record;

  /// What to select at the start for a new record.
  final String? categoryId;
  final HoldingKind kind;

  @override
  State<HoldingForm> createState() => _HoldingFormState();
}

class _HoldingFormState extends State<HoldingForm> {
  final _amount = TextEditingController(), _note = TextEditingController();
  late HoldingKind _kind;
  late int _day;
  String? _categoryId, _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context), r = widget.record;
    _kind = r?.kind ?? widget.kind;
    _categoryId = r?.categoryId ?? widget.categoryId;
    _day = r?.day ?? state.today;
    if (r != null) {
      _amount.text = r.amount == 0 ? '0' : state.currency.toInput(r.amount);
      _note.text = r.note;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    void fail(String message) => setState(() => _error = message);

    final id = _categoryId;
    if (id == null) return fail('Choose which investment this is for.');
    final amount = state.currency.parse(_amount.text);
    if (amount == null || amount == 0 && _kind != HoldingKind.value) {
      return fail('Enter the amount as a number, such as 250.');
    }
    setState(() => _saving = true);
    final undo = await state.saveHolding(
        existing: widget.record,
        categoryId: id,
        kind: _kind,
        amount: amount,
        day: _day,
        note: _note.text.trim());
    final holding =
        state.portfolio.holdings.firstWhere((h) => h.category.id == id);
    navigator.pop();
    showMessage(
        messenger,
        'Saved. ${holding.category.name} is worth ${state.money(holding.worth)}.',
        undo);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final undo = await AppScope.read(context).deleteHolding(widget.record!);
    navigator.pop();
    showMessage(messenger, 'Record deleted.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.record == null ? 'New record' : 'Edit record'),
        actions: [
          if (widget.record != null)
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
            label: 'Save record',
            error: _error,
            onPressed: _saving ? null : _save),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        Wrap(spacing: 8, children: [
          for (final k in HoldingKind.values)
            ChoiceChip(
              label: Text(k.label),
              selected: _kind == k,
              onSelected: (_) => setState(() {
                _kind = k;
                _error = null;
              }),
            ),
        ]),
        const SizedBox(height: 4),
        Text(_help[_kind]!, style: TextStyle(color: context.colors.muted)),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _categoryId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Investment'),
          items: [
            for (final c in state.ledger.categories)
              if (c.removedFrom == null || c.id == _categoryId)
                DropdownMenuItem(
                    value: c.id,
                    child: Text(c.name, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (id) => setState(() {
            _categoryId = id;
            _error = null;
          }),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
          decoration: InputDecoration(
              labelText: 'Amount', prefixText: state.currency.symbol),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Note', hintText: 'Optional', counterText: ''),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.calendar_today_outlined),
          title: Text(_day == state.today ? 'Today' : fullDay(_day)),
          trailing: const Text('Change'),
          onTap: () async {
            final picked = await pickPastDay(context, _day);
            if (picked != null && mounted) setState(() => _day = picked);
          },
        ),
      ]),
    );
  }
}
