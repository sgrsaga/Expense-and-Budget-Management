import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:budget_app/ui/budget_screen.dart';
import 'package:budget_app/ui/category_icon.dart';
import 'package:budget_app/ui/common.dart';
import 'package:budget_app/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('views run from highest to lowest', (tester) async {
    tester.view
      ..physicalSize = const Size(900, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    sqfliteFfiInit();
    final db = (await tester.runAsync(() => AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath)))!;
    final state = AppState(db, clock: () => DateTime(2027, 1, 12));
    await tester.runAsync(() async {
      await state.load();
      await state.createProfile(
          name: 'Home', kind: ProfileKind.personal, currency: 'USD', startDay: 1);
      // Name: budget and spending.
      final figures = [(100000, 20000), (50000, 60000), (0, 30000), (10000, 9000)];
      final names = ['A', 'B', 'C', 'D'];
      for (final (i, c) in [...state.ledger.categories].indexed) {
        if (i >= names.length) {
          await state.removeCategory(c);
          continue;
        }
        await state.saveCategory(
            existing: c, name: names[i], icon: c.icon, color: c.color,
            budget: figures[i].$1, carryOver: false);
        await state.saveExpense(
            categoryId: c.id, amount: figures[i].$2,
            day: dayOf(2027, 1, 5), note: '');
      }
    });
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(
          theme: buildTheme(defaultTheme),
          home: Material(child: BudgetScreen(onOpenCategory: (_) {}))),
    ));

    Future<String> order(BudgetView view) async {
      await tester.runAsync(() => state.setView(view));
      await tester.pumpAndSettle();
      final found = [
        for (final n in ['A', 'B', 'C', 'D'])
          (n, tester.getTopLeft(find.text(n)))
      ]..sort((a, b) => a.$2.dy != b.$2.dy
          ? a.$2.dy.compareTo(b.$2.dy)
          : a.$2.dx.compareTo(b.$2.dx));
      return found.map((f) => f.$1).join();
    }

    expect(await order(BudgetView.jars), 'BCAD');
    expect(await order(BudgetView.bars), 'BCAD');
    expect(await order(BudgetView.columns), 'BCAD');
    // Used: B 120%, D 90%, A 20%. C has no budget, so it comes last.
    expect(await order(BudgetView.heatMap), 'BDAC');
    expect(find.text(r'$600 spent'), findsOneWidget);
    expect(find.text(r'$100 over'), findsOneWidget);
    expect(find.text(r'of $500'), findsOneWidget);
    expect(await order(BudgetView.pie), 'BCAD');
    // One icon for each row, and one on each slice.
    expect(find.byType(CategoryIcon), findsNWidgets(4 + 4 + 1));

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });
}
