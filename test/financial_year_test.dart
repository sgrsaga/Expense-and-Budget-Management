import 'dart:convert';

import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/ledger.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/core/report.dart';
import 'package:budget_app/core/tax.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/state/app_lock.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_device_auth.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  sqfliteFfiInit();
  final today = dayOf(2027, 1, 12);

  Future<(AppDatabase, AppState)> open() async {
    final db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    final state = AppState(db, clock: () => DateTime(2027, 1, 12, 9));
    await state.load();
    return (db, state);
  }

  group('tax', () {
    const rule = TaxRule(id: 'r', profileId: 'p', fromDay: 0, exempt: 1000, bands: [
      TaxBand(500, 600),
      TaxBand(1500, 1800),
      TaxBand(null, 3600),
    ]);

    test('each rate applies only to its own band', () {
      final t = rule.on(4000);
      expect(t.taxable, 3000);
      expect([for (final s in t.steps) s.amount], [500, 1000, 1500]);
      expect([for (final s in t.steps) s.tax], [30, 180, 540]);
      expect((t.due, t.afterTax), (750, 3250));
    });

    test('nothing is due up to the exempt amount or for a loss', () {
      expect(rule.on(1000).due, 0);
      expect(rule.on(1500).due, 30);
      final loss = rule.on(-700);
      expect((loss.taxable, loss.due, loss.afterTax), (0, 0, -700));
    });

    test('rounds half a cent up', () {
      const r = TaxRule(
          id: 'r', profileId: 'p', fromDay: 0, exempt: 0, bands: [TaxBand(null, 500)]);
      expect(r.on(10).due, 1);
      expect(r.on(9).due, 0);
    });

    test('survives storage', () {
      final r = TaxRule.fromRow(rule.toRow());
      expect([for (final b in r.bands) (b.upTo, b.rate)],
          [(500, 600), (1500, 1800), (null, 3600)]);
    });
  });

  group('a business', () {
    late AppDatabase db;
    late AppState state;
    setUp(() async {
      (db, state) = await open();
      await state.createProfile(
          name: 'Shop',
          kind: ProfileKind.business,
          currency: 'LKR',
          startDay: 1);
    });
    tearDown(() => db.close());

    String category(String name) =>
        state.ledger.incomeCategories.firstWhere((c) => c.name == name).id;
    Future<void> earn(int amount, int day, [String? name]) => state.saveIncome(
        source: '',
        categoryId: name == null ? null : category(name),
        amount: amount,
        day: day,
        note: '');

    test('its usual year follows the currency', () {
      final years = FinancialYears(state.profile);
      final i = years.indexOf(today);
      expect(years[i], (dayOf(2026, 4, 1), dayOf(2027, 3, 31)));
      expect(years[i - 1], (dayOf(2025, 4, 1), dayOf(2026, 3, 31)));
    });

    test('its own dates move the years around them, without gaps', () async {
      final undo =
          await state.saveFinancialYear(dayOf(2026, 2, 10), dayOf(2027, 6, 30));
      final years = FinancialYears(state.profile);
      expect(years[0], (dayOf(2026, 2, 10), dayOf(2027, 6, 30)));
      expect(years[1], (dayOf(2027, 7, 1), dayOf(2028, 6, 30)));
      expect(years[-1], (dayOf(2025, 2, 10), dayOf(2026, 2, 9)));
      await undo();
      expect(state.profile.yearLast, 0);
    });

    test('a year from 29 February has no gaps', () async {
      final first = dayOf(2028, 2, 29);
      await state.saveFinancialYear(first, FinancialYears.usualLast(first));
      final years = FinancialYears(state.profile);
      for (var i = -5; i < 5; i++) {
        expect(years[i].$2 + 1, years[i + 1].$1);
      }
    });

    test('new rates leave earlier years alone', () async {
      final years = FinancialYears(state.profile), i = years.indexOf(today);
      Future<Undo> set(int year, int rate) => state.saveTaxRule(
          first: years[year].$1,
          last: years[year].$2,
          exempt: 0,
          bands: [TaxBand(null, rate)]);
      int rate(int year) =>
          TaxRule.forYear(state.ledger.taxRules, years[year].$2)!.bands.single.rate;
      await set(i - 1, 1000);
      final undo = await set(i, 2000);
      expect([rate(i - 1), rate(i), rate(i + 1)], [1000, 2000, 2000]);
      await set(i, 2500);
      expect(state.ledger.taxRules, hasLength(2));
      expect(rate(i), 2500);
      await undo();
      expect([rate(i - 1), rate(i)], [1000, 1000]);
    });

    test('income is grouped by category, and unsorted income is kept', () async {
      await earn(5000, today, 'Sales');
      await earn(700, today);
      final book = state.ledger.incomeBook, i = book.currentIndex;
      expect(book.month(category('Sales'), i).spent, 5000);
      expect(book.month(Ledger.noCategory, i).spent, 700);
      expect(book.totalSpent(i), 5700);
      final names = [for (final c in state.ledger.categories) c.name];
      expect(names, isNot(contains('Sales')));

      final old = state.ledger.income.firstWhere((e) => e.categoryId == null);
      await state.saveIncome(
          existing: old,
          source: '',
          categoryId: category('Services'),
          amount: 700,
          day: today,
          note: '');
      expect(
          [
            for (final c in state.ledger.incomeBook.categories) c.id
          ],
          isNot(contains(Ledger.noCategory)));
    });

    test('switching profile goes back to expenses', () async {
      state.showIncome(true);
      expect(state.book, same(state.ledger.incomeBook));
      await state.createProfile(
          name: 'Home', kind: ProfileKind.personal, currency: 'LKR', startDay: 1);
      expect(state.showsIncome, isFalse);
    });

    test('a category with income this period stays', () async {
      await earn(100, today, 'Sales');
      Category c(String n) =>
          state.ledger.incomeCategories.firstWhere((c) => c.name == n);
      expect(state.canRemoveCategory(c('Sales')), isFalse);
      expect(state.canRemoveCategory(c('Services')), isTrue);
    });

    test('exports show income categories, and tax for a whole year', () async {
      await earn(1000000, today, 'Sales');
      final (first, last) = (dayOf(2026, 4, 1), dayOf(2027, 3, 31));
      await state.saveTaxRule(
          first: first, last: last, exempt: 0, bands: [const TaxBand(null, 1000)]);
      final year = Report(state.ledger, first, last);
      expect(year.incomeByCategory, [('Sales', 1000000)]);
      expect(year.tax!.due, 100000);
      List<String> headings(Report r) =>
          [for (final (kind, a, _) in r.toLines()) if (kind == 'heading') a];
      expect(headings(year), contains('Income tax for the financial year'));
      expect(headings(Report(state.ledger, first, last - 1)),
          isNot(contains('Income tax for the financial year')));
      expect(utf8.decode(year.toCsv()), contains('Income,Sales'));
    });

    test('a backup keeps the year, tax and categories', () async {
      await earn(900, today, 'Sales');
      await state.saveFinancialYear(dayOf(2026, 1, 1), dayOf(2026, 12, 31));
      await state.saveTaxRule(
          first: dayOf(2026, 1, 1),
          last: dayOf(2026, 12, 31),
          exempt: 50,
          bands: [const TaxBand(null, 1500)]);
      final bytes = await state.backup();
      final (db2, other) = await open();
      await other.restore(AppState.readBackup(bytes));
      expect(other.profile.yearLast, dayOf(2026, 12, 31));
      expect(other.ledger.taxRules.single.exempt, 50);
      expect(other.ledger.incomeBook.totalSpent(other.ledger.currentIndex), 900);
      await db2.close();
    });

    test('a backup from before income categories gains the usual ones', () async {
      await earn(900, today);
      final data =
          jsonDecode(utf8.decode(await state.backup())) as Map<String, Object?>;
      // Drops what an older app did not write, wherever the tables are kept.
      void strip(Object? node) {
        if (node is Map) {
          node.remove('tax_rules');
          for (final e in node.entries.toList()) {
            final rows = e.value;
            if (e.key == 'categories' && rows is List) {
              rows.removeWhere((r) => (r as Map)['is_income'] == 1);
              final kept = {for (final r in rows) (r as Map)['id']};
              final settings = node['budget_settings'];
              if (settings is List) {
                settings.removeWhere(
                    (r) => !kept.contains((r as Map)['category_id']));
              }
              for (final r in rows) {
                (r as Map).remove('is_income');
              }
            }
            if (e.key == 'income' && rows is List) {
              for (final r in rows) {
                (r as Map).remove('category_id');
              }
            }
            if (e.key == 'profiles' && rows is List) {
              for (final r in rows) {
                (r as Map)
                  ..remove('year_first')
                  ..remove('year_last');
              }
            }
          }
          node.values.forEach(strip);
        }
      }

      strip(data);
      final (db2, other) = await open();
      await other
          .restore(AppState.readBackup(utf8.encode(jsonEncode(data))));
      expect([for (final c in other.ledger.incomeCategories) c.name],
          containsAll(['Sales', 'Services']));
      expect(other.ledger.income.single.categoryId, isNull);
      expect(other.ledger.incomeBook.month(Ledger.noCategory,
          other.ledger.currentIndex).spent, 900);
      await db2.close();
    });
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(412, 892), 1.0),
    (const Size(360, 740), 1.5),
  ]) {
    testWidgets('business income and tax at $size, text x$scale', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final (db, state) = (await tester.runAsync(open))!;
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        await state.createProfile(
            name: 'Shop',
            kind: ProfileKind.business,
            currency: 'LKR',
            startDay: 1);
        await state.saveIncome(
            source: 'Old customer', amount: 1000000, day: today, note: '');
      });
      await tester.pumpWidget(
          BudgetApp(state: state, lock: AppLock(db, FakeDeviceAuth())));

      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pumpAndSettle();
        }
      }

      Future<void> show(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(finder, 60,
              scrollable: find.byType(Scrollable).hitTestable().first);
        }
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await show(finder);
        await tester.tap(finder.first);
        await settle();
      }

      Future<void> type(Finder finder, String value) async {
        await show(finder);
        await tester.enterText(finder, value);
        await settle();
      }

      Finder text(String s) => find.text(s);
      Finder field(String label) => find.widgetWithText(TextField, label);
      Finder segment(String s) => find.descendant(
          of: find.byType(SegmentedButton<bool>), matching: find.text(s));
      Future<void> gone() async {
        await tester.pump(const Duration(seconds: 6));
        await settle();
      }

      await settle();
      expect(find.widgetWithText(FloatingActionButton, 'Expense'), findsOneWidget);
      await tap(segment('Income'));

      // Income is refused without a category, and saved with one.
      await tap(find.widgetWithText(FloatingActionButton, 'Income'));
      await type(field('Amount received'), '990000');
      await tap(text('Save income'));
      expect(text('Choose a category for this income.'), findsOneWidget);
      await tap(find.widgetWithText(ChoiceChip, 'Sales'));
      await tap(text('Save income'));
      expect(text('Rs 1,000,000'), findsWidgets);
      await gone();

      // The older entry gets a category, which empties its group.
      await tap(find.bySemanticsLabel(RegExp('^No category')));
      await tap(text('Old customer'));
      await tap(find.widgetWithText(ChoiceChip, 'Services'));
      await tap(text('Save income'));
      expect(text('Nothing received here.'), findsOneWidget);
      await tap(find.byType(BackButton));
      await gone();
      expect(find.bySemanticsLabel(RegExp('^No category')), findsNothing);

      // A target for Sales, through every view.
      await tap(text('Categories'));
      await tap(text('Sales'));
      await type(field('Monthly target'), '500000');
      await tap(text('Save category'));
      await gone();
      await tap(text('Budget'));
      for (final view in BudgetView.values) {
        await tester.runAsync(() => state.setView(view));
        await settle();
        expect(find.textContaining('1,000,000'), findsWidgets);
      }
      await tap(find.bySemanticsLabel(RegExp('^Sales')));
      expect(find.textContaining('received, '), findsOneWidget);
      await tap(find.byType(BackButton));

      // Tax for the financial year.
      await tap(find.byIcon(Icons.storefront_outlined));
      await tap(text('Financial year and tax'));
      expect(text('1 Apr 2026 – 31 Mar 2027'), findsOneWidget);
      expect(text('Rs 1,000,000.00'), findsWidgets);
      await tap(text('Set up tax'));
      await type(field('Tax-exempt amount'), '200000');
      await tap(text('Add band'));
      await tap(text('Save tax'));
      expect(find.textContaining('band 1'), findsOneWidget);
      await type(field('Rate').at(0), '10');
      await type(field('Up to'), '500000');
      await type(field('Rate').at(1), '20');
      await tap(text('Save tax'));
      await gone();
      await show(text('Tax due so far'));
      expect(text('Rs 110,000.00'), findsOneWidget);
      await show(text('Profit after tax'));
      expect(text('Rs 890,000.00'), findsOneWidget);

      await tap(text('Details and export'));
      await show(find.textContaining('Income by category'));
      // A year that ends after the last month must not break the date picker.
      await tester.drag(
          find.byType(Scrollable).hitTestable().first, const Offset(0, 3000));
      await settle();
      // Flutter's own picker overflows slightly with large text.
      if (scale == 1) {
        await tap(text('Choose other dates'));
        expect(find.byType(DateRangePickerDialog), findsOneWidget);
        await tap(find.byType(CloseButton));
      }
      await tap(find.byType(BackButton));

      await tap(text('Change year dates'));
      await tap(text('First day'));
      await tap(text('OK'));
      await tap(text('Save dates'));
      expect(state.profile.yearFirst, dayOf(2026, 4, 1));
      expect(state.profile.yearLast, dayOf(2027, 3, 31));
      await tester.drag(
          find.byType(Scrollable).hitTestable().first, const Offset(0, 3000));
      await settle();
      expect(text('1 Apr 2026 – 31 Mar 2027'), findsOneWidget);
    });
  }
}
