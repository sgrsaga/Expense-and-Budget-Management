import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../state/app_state.dart';
import 'category_icon.dart';
import 'common.dart';
import 'theme.dart';

class CategoryForm extends StatefulWidget {
  const CategoryForm({super.key, this.category, this.isIncome = false});
  final Category? category;

  /// Whether a new category is for income.
  final bool isIncome;

  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  final _name = TextEditingController(), _budget = TextEditingController();
  String _icon = 'coin';
  int _color = 6;
  bool _carryOver = false;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    if (c == null) return;
    final state = AppScope.read(context);
    final book = c.isIncome ? state.ledger.incomeBook : state.ledger;
    final budget = book.currentBudget(c);
    _name.text = c.name;
    if (budget > 0) {
      _budget.text = state.currency.toInput(budget);
    }
    _icon = c.icon;
    _color = c.color;
    _carryOver = book.currentSetting(c).carryOver;
  }

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  bool get _income => widget.category?.isIncome ?? widget.isIncome;
  Words _words(AppState state) =>
      _income ? Words.forIncome : state.profile.words;

  void _fail(String message) => setState(() => _error = message);

  Future<void> _save() async {
    final state = AppScope.read(context);
    final ledger = _income ? state.ledger.incomeBook : state.ledger;
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) return _fail('Give the category a name.');
    if (ledger.categoriesIn(ledger.currentIndex).any((c) =>
        c.id != widget.category?.id &&
        c.name.toLowerCase() == name.toLowerCase())) {
      return _fail('You already have a category called $name.');
    }
    final budget =
        _budget.text.trim().isEmpty ? 0 : state.currency.parse(_budget.text);
    if (budget == null) return _fail('Enter the ${_words(state).budget} as a number, such as 250.');
    setState(() => _saving = true);
    final undo = await state.saveCategory(
      existing: widget.category,
      name: name,
      icon: _icon,
      color: _color,
      budget: budget,
      carryOver: _carryOver,
      isIncome: _income,
    );
    navigator.pop();
    showMessage(
        messenger,
        budget == 0
            ? '$name saved without a ${_words(state).budget}.'
            : '$name saved with ${state.money(budget)} a ${state.unit}.',
        undo);
  }

  Future<void> _remove() async {
    final state = AppScope.read(context), c = widget.category!;
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context);
    if (!state.canRemoveCategory(c)) {
      return _fail(
          '${c.name} has ${_words(state).expenses} this ${state.unit}. Move or delete them first.');
    }
    final undo = await state.removeCategory(c);
    navigator.pop();
    showMessage(messenger, '${c.name} removed. Past ${state.unit}s keep it.', undo);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
          title: Text('${widget.category == null ? 'New' : 'Edit'} ${_income ? 'income ' : ''}category')),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: BottomAction(
            label: 'Save category',
            error: _error,
            onPressed: _saving ? null : _save),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        Row(children: [
          CategoryBadge(icon: _icon, color: _color, size: 96),
          const SizedBox(width: 16),
          Expanded(
            child: Column(children: [
              TextField(
                controller: _name,
                maxLength: 18,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(labelText: 'Name', counterText: ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _budget,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))
                ],
                decoration: InputDecoration(
                    labelText: '${state.profile.period.adjective} ${_words(state).budget}',
                    prefixText: state.currency.symbol,
                    hintText: '0'),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Carry over to next ${state.unit}'),
          subtitle: Text(
              '${_income ? 'What you miss, or receive in extra,' : state.profile.isInvestment ? 'What you miss, or put in extra,' : 'What is left, or overspent,'} moves into next ${state.unit}. Off means a fresh start.'),
          value: _carryOver,
          onChanged: (v) => setState(() => _carryOver = v),
        ),
        const SectionTitle('Colour'),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8, mainAxisExtent: 46),
          children: [
            for (final i in paletteOrder)
              Semantics(
                button: true,
                selected: _color == i,
                label: palette[i].$1,
                child: InkResponse(
                  onTap: () => setState(() => _color = i),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: context.colors.strong(i),
                      shape: BoxShape.circle,
                      border: _color == i ? Border.all(color: context.colors.ink, width: 3) : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SectionTitle('Icon'),
        for (final MapEntry(key: group, value: icons)
            in categoryIconGroups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Text(group, style: TextStyle(color: context.colors.muted)),
          ),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                mainAxisExtent: 52,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6),
            children: [
              for (final icon in icons)
                Semantics(
                  button: true,
                  selected: _icon == icon,
                  label: iconLabel(icon),
                  child: Material(
                    color: _icon == icon ? context.colors.strong(_color) : context.colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: _icon == icon
                          ? BorderSide(color: context.colors.ink, width: 2)
                          : BorderSide.none,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _icon = icon),
                      child:
                          Center(child: CategoryIcon(icon, size: 28, color: context.colors.ink)),
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (widget.category != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: context.colors.danger),
              onPressed: _remove,
              child: const Text('Remove category'),
            ),
          ),
      ]),
    );
  }
}
