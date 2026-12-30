import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/models.dart';
import '../core/vat.dart';
import 'category_icon.dart';
import 'common.dart';
import 'entry_fields.dart';
import 'theme.dart';

class ExpenseForm extends StatefulWidget {
  const ExpenseForm({super.key, this.expense, this.categoryId});
  final Expense? expense;

  /// Category to select at the start for a new expense.
  final String? categoryId;

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  final _note = TextEditingController(), _supplier = TextEditingController();
  late VatChoice _vat;
  String _typed = '';
  String? _categoryId;
  late int _day;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context), e = widget.expense;
    _categoryId = e?.categoryId ?? widget.categoryId;
    _day = e?.day ?? state.today;
    _vat = VatChoice.of(e?.vat ?? Vat.none, state.profile.vatRate, state.currency);
    if (e != null) {
      _typed = state.currency.toInput(e.amount);
      _note.text = e.note;
      _supplier.text = state.ledger.party(e.partyId)?.name ?? '';
    }
  }

  @override
  void dispose() {
    _note.dispose();
    _supplier.dispose();
    super.dispose();
  }

  void _press(String key) {
    final next = switch (key) {
      '⌫' => _typed.isEmpty ? '' : _typed.substring(0, _typed.length - 1),
      '.' => _typed.isEmpty ? '0.' : '$_typed.',
      _ => _typed == '0' ? key : '$_typed$key',
    };
    final currency = AppScope.read(context).currency;
    if (key == '.' && currency.decimals == 0) return;
    if (next.isNotEmpty && currency.parse(next) == null) return;
    if (next.split('.').first.length > 9) return;
    setState(() => _typed = next);
  }

  Future<void> _pickDay() async {
    final picked = await pickDay(context, _day);
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _save(int amount, Vat vat) async {
    final state = AppScope.read(context);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final id = _categoryId!;
    final undo = await state.saveExpense(
      existing: widget.expense,
      categoryId: id,
      amount: amount,
      day: _day,
      note: _note.text.trim(),
      supplier: _supplier.text.trim(),
      vat: vat,
    );
    final words = state.profile.words;
    final m = state.ledger.month(id, state.ledger.monthIndexOf(_day));
    final name = state.ledger.category(id).name;
    navigator.pop(true);
    showMessage(
        messenger,
        m.trackOnly
            ? 'Saved. ${state.money(m.spent)} ${words.spent} ${words.on} $name.'
            : m.isOver
                ? state.profile.isInvestment
                    ? 'Saved. $name is ${state.money(-m.remaining)} above its target.'
                    : 'Saved. $name is now ${state.money(-m.remaining)} over.'
                : 'Saved. $name has ${state.money(m.remaining)} ${words.left}.',
        undo);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final state = AppScope.read(context), title = state.profile.words.title;
    final undo = await state.deleteEntry(widget.expense!);
    navigator.pop();
    showMessage(messenger, '$title deleted.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), today = state.today;
    final amount = state.currency.parse(_typed) ?? 0;
    final month = state.ledger.monthIndexOf(_day);
    final inPeriod = state.ledger.categoriesIn(month);
    final categories = [
      for (final c in state.ledger.categories)
        if (inPeriod.contains(c) || c.id == widget.expense?.categoryId) c
    ];
    final selected = categories.where((c) => c.id == _categoryId).firstOrNull;
    // Without registration, an old entry keeps the VAT it was saved with.
    final vat = state.profile.vatRegistered
        ? _vat.resolve(amount, state.profile.vatRate, state.currency)
        : widget.expense?.vat ?? Vat.none;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.expense == null ? 'Add' : 'Edit'} ${state.profile.words.expense}'),
        actions: [
          if (widget.expense != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: context.colors.danger),
              onPressed: _delete,
              child: const Text('Delete'),
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            Semantics(
              liveRegion: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${state.currency.symbol}${_typed.isEmpty ? '0' : _typed}',
                    style: TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        fontFeatures: figures,
                        color: _typed.isEmpty ? context.colors.muted : context.colors.ink)),
              ),
            ),
            const SizedBox(height: 8),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisExtent:
                      50 + MediaQuery.textScalerOf(context).scale(22),
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6),
              children: [
                for (final c in categories)
                  Semantics(
                    button: true,
                    selected: c.id == _categoryId,
                    child: Material(
                      color: c.id == _categoryId
                          ? context.colors.strong(c.color)
                          : context.colors.tint(c.color),
                      shape: RoundedRectangleBorder(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(10), bottom: Radius.circular(18)),
                        side: c.id == _categoryId
                            ? BorderSide(color: context.colors.ink, width: 2)
                            : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => setState(() => _categoryId = c.id),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CategoryIcon(c.icon, size: 26, color: context.colors.ink),
                                Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _Preview(
                category: selected,
                amount: amount,
                month: month,
                ignoring: widget.expense?.id),
            const SizedBox(height: 12),
            Wrap(spacing: 6, children: [
              for (final (label, day) in [('Today', today), ('Yesterday', today - 1)])
                if (day >= state.ledger.starts.first)
                  ChoiceChip(
                    label: Text(label),
                    selected: _day == day,
                    onSelected: (_) => setState(() => _day = day),
                  ),
              ChoiceChip(
                label: Text(_day == today || _day == today - 1
                    ? 'Other day'
                    : longDay(_day)),
                selected: _day != today && _day != today - 1,
                onSelected: (_) => _pickDay(),
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                  labelText: 'Note',
                  hintText: state.profile.isInvestment
                      ? 'Optional, such as the bank or fund'
                      : 'Optional, such as the shop name',
                  counterText: ''),
            ),
            if (state.profile.isBusiness) ...[
              const SizedBox(height: 12),
              PartyField(
                  controller: _supplier,
                  kind: PartyKind.supplier,
                  label: 'Supplier',
                  hint: 'Optional'),
            ],
            if (state.profile.vatRegistered) ...[
              const SizedBox(height: 12),
              VatField(
                  value: _vat,
                  total: amount,
                  onChanged: (v) => setState(() => _vat = v)),
            ],
            const SizedBox(height: 8),
          ]),
        ),
        if (!keyboardOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _Keypad(onPressed: _press),
          ),
        BottomAction(
          label: widget.expense == null ? 'Save ${state.profile.words.expense}' : 'Save changes',
          onPressed: amount > 0 && selected != null && vat != null && !_saving
              ? () => _save(amount, vat)
              : null,
        ),
      ]),
    );
  }
}

/// What the category's balance becomes if this expense is saved.
class _Preview extends StatelessWidget {
  const _Preview(
      {required this.category,
      required this.amount,
      required this.month,
      required this.ignoring});
  final Category? category;
  final int amount;
  final int month;
  final String? ignoring;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), c = category;
    var title = 'Pick a category';
    final words = state.profile.words, investing = state.profile.isInvestment;
    var detail = investing
        ? 'You will see how close you are to the target.'
        : 'You will see what is left before you save.';
    var background = context.colors.surface, color = context.colors.ink;
    if (c != null) {
      final m = state.ledger.without(ignoring).month(c.id, month);
      final after = m.remaining - amount;
      background = context.colors.tint(c.color);
      if (m.trackOnly) {
        title = '${state.money(m.spent + amount)} ${words.spent} ${words.on} ${c.name}';
        detail = 'This category has no ${words.budget}.';
      } else {
        final now = m.isOver
            ? '${state.money(-m.remaining)} ${words.over} now'
            : '${state.money(m.remaining)} ${words.left} now';
        if (investing) {
          title = after > 0
              ? '${state.money(after)} to go for ${c.name}'
              : after == 0
                  ? '${c.name} reaches its target'
                  : '${c.name} goes ${state.money(-after)} above its target';
          detail = '$now, of ${state.money(m.available)}.';
        } else if (after < 0) {
          title = '${c.name} goes ${state.money(-after)} over';
          detail = '$now. You can still save it.';
          background = context.colors.overTint;
          color = context.colors.danger;
        } else {
          title = '${state.money(after)} left in ${c.name}';
          detail = '$now, of ${state.money(m.available)}.';
        }
      }
    }
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: color)),
          Text(detail),
        ]),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onPressed});
  final ValueChanged<String> onPressed;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final row in const ['123', '456', '789', '.0⌫'])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(spacing: 6, children: [
              for (final key in row.split(''))
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: context.colors.surface,
                      foregroundColor: context.colors.ink,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      textStyle: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => onPressed(key),
                    child: key == '⌫'
                        ? const Icon(Icons.backspace_outlined,
                            semanticLabel: 'Delete last digit')
                        : Text(key,
                            semanticsLabel: key == '.' ? 'Decimal point' : key),
                  ),
                ),
            ]),
          ),
      ]);
}
