import 'package:material_ui/material_ui.dart';

import '../core/ledger.dart';
import 'category_form.dart';
import 'common.dart';
import 'theme.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.book;
    final income = state.showsIncome;
    final categories = [
      for (final c in ledger.categoriesIn(ledger.currentIndex))
        if (c.id != Ledger.noCategory) c
    ];
    final total = categories.fold(0, (t, c) => t + ledger.currentBudget(c));

    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Categories',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        Text(
            '${state.money(total)} ${income ? 'expected' : state.profile.isInvestment ? 'to invest' : 'budgeted'} a ${state.unit} across ${categories.length} '
            '${categories.length == 1 ? 'category' : 'categories'}',
            style: TextStyle(color: context.colors.muted)),
        const SizedBox(height: 8),
        if (state.profile.isBusiness) ...[
          const IncomeSwitch(),
          const SizedBox(height: 8),
        ],
        for (final c in categories) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CategoryBadge(icon: c.icon, color: c.color, size: 46),
            title: Text(c.name,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(ledger.currentSetting(c).carryOver
                ? 'Carries over'
                : 'Starts fresh each ${state.unit}'),
            trailing: Text(
              ledger.currentBudget(c) == 0
                  ? 'Set ${state.words.budget}'
                  : state.compact(ledger.currentBudget(c)),
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, fontFeatures: figures),
            ),
            onTap: () => openScreen(context, CategoryForm(category: c)),
          ),
          Divider(height: 1, color: context.colors.line),
        ],
        const SizedBox(height: 14),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              side: BorderSide(color: context.colors.ink, width: 2)),
          onPressed: () => openScreen(context, CategoryForm(isIncome: income)),
          child: const Text('Add category'),
        ),
      ]),
    );
  }
}
