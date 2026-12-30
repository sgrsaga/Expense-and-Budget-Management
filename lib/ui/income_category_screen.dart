import 'package:material_ui/material_ui.dart';

import '../core/day.dart';
import '../core/ledger.dart';
import '../core/models.dart';
import 'category_form.dart';
import 'common.dart';
import 'income_form.dart';
import 'theme.dart';

/// The income in one category for the dates on screen.
class IncomeCategoryScreen extends StatelessWidget {
  const IncomeCategoryScreen({super.key, required this.categoryId});
  final String categoryId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final book = ledger.incomeBook;
    // The group for income without a category goes once it is empty.
    final c = book.categories.where((c) => c.id == categoryId).firstOrNull;
    final none = categoryId == Ledger.noCategory;
    final known = {for (final c in ledger.incomeCategories) c.id};
    final entries = <Income>[
      for (final e in ledger.income.reversed)
        if (e.day >= state.viewFirst &&
            e.day <= state.viewLast &&
            (none ? !known.contains(e.categoryId) : e.categoryId == categoryId))
          e
    ];
    final m = c == null || state.viewingRange
        ? null
        : book.month(c.id, state.viewIndex);
    final muted = TextStyle(color: context.colors.muted);

    return Scaffold(
      appBar: AppBar(
        title: Text(c?.name ?? 'No category'),
        actions: [
          if (c != null && !none && c.removedFrom == null)
            TextButton(
              onPressed: () => openScreen(context, CategoryForm(category: c)),
              child: const Text('Edit'),
            ),
        ],
      ),
      bottomNavigationBar: none
          ? null
          : BottomAction(
              label: 'Add income',
              onPressed: () =>
                  openScreen(context, IncomeForm(categoryId: categoryId))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
              state.money(entries.fold(0, (t, e) => t + e.amount)),
              style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  fontFeatures: figures)),
        ),
        Text('received, ${fullDay(state.viewFirst)} to ${fullDay(state.viewLast)}',
            style: muted),
        if (m != null && !m.trackOnly)
          Text(
              '${state.money(m.remaining.abs())} '
              '${m.isOver ? Words.forIncome.overOf : Words.forIncome.leftOf} ${state.money(m.available)}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (none && entries.isNotEmpty)
          Text('Tap one to give it a category.', style: muted),
        if (entries.isEmpty) Text('Nothing received here.', style: muted),
        for (final e in entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                ledger.party(e.partyId)?.name ?? (e.note.isEmpty ? 'Income' : e.note),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            subtitle: Text(fullDay(e.day)),
            trailing: Text(state.money(e.amount),
                style: const TextStyle(fontSize: 16, fontFeatures: figures)),
            onTap: () => openScreen(context, IncomeForm(income: e)),
          ),
      ]),
    );
  }
}
