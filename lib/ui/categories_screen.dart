import 'package:material_ui/material_ui.dart';

import 'category_form.dart';
import 'common.dart';
import 'theme.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context), ledger = state.ledger;
    final start = ledger.starts.last;
    final categories = ledger.categoriesIn(ledger.currentIndex);
    final total = categories.fold(0, (t, c) => t + c.settingFor(start).amount);

    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Categories',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        Text(
            '${state.money(total)} budgeted a month across ${categories.length} '
            '${categories.length == 1 ? 'category' : 'categories'}',
            style: TextStyle(color: context.colors.muted)),
        const SizedBox(height: 8),
        for (final c in categories) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CategoryBadge(icon: c.icon, color: c.color, size: 46),
            title: Text(c.name,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(c.settingFor(start).carryOver
                ? 'Carries over'
                : 'Starts fresh each month'),
            trailing: Text(
              c.settingFor(start).amount == 0
                  ? 'Set budget'
                  : state.compact(c.settingFor(start).amount),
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
          onPressed: () => openScreen(context, const CategoryForm()),
          child: const Text('Add category'),
        ),
      ]),
    );
  }
}
