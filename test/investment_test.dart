import 'dart:convert';

import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/core/money.dart';
import 'package:budget_app/core/portfolio.dart';
import 'package:budget_app/core/report.dart';
import 'package:budget_app/core/sheet_file.dart';
import 'package:budget_app/core/sheet_import.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/state/app_lock.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:flutter/foundation.dart';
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

  group('portfolio', () {
    late AppDatabase db;
    late AppState state;
    late String gold;

    setUp(() async {
      (db, state) = await open();
      await state.createProfile(
          name: 'Future',
          kind: ProfileKind.investment,
          currency: 'USD',
          startDay: 1);
      gold = state.ledger.categories.firstWhere((c) => c.name == 'Gold').id;
    });
    tearDown(() => db.close());

    Future<void> invest(int amount, int day) => state.saveExpense(
        categoryId: gold, amount: amount, day: day, note: '');
    Future<Future<void> Function()> record(HoldingKind kind, int amount, int day,
            {HoldingRecord? existing, String note = ''}) =>
        state.saveHolding(
            existing: existing,
            categoryId: gold,
            kind: kind,
            amount: amount,
            day: day,
            note: note);
    Holding holding() => state.portfolio.holdings.single;

    test('starts with types of investment and nothing in them', () {
      expect(state.ledger.categories.map((c) => c.name),
          containsAll(['Fixed deposit', 'Gold', 'Unit trust', 'Stocks']));
      expect(state.portfolio.holdings, isEmpty);
      expect(state.portfolio.gain, 0);
    });

    test('counts as what was put in until a value is entered', () async {
      await invest(10000, today - 5);
      expect((holding().paid, holding().worth, holding().gain, holding().valuedOn),
          (10000, 10000, 0, null));
    });

    test('a value changes with what goes in and out after it', () async {
      await invest(10000, today - 9);
      await record(HoldingKind.value, 12000, today - 5);
      expect((holding().worth, holding().gain), (12000, 2000));
      await invest(3000, today - 2);
      await record(HoldingKind.sold, 1000, today - 1);
      expect((holding().worth, holding().gain), (14000, 2000));
      // Entered late, for a day the value already covers.
      await invest(500, today - 7);
      expect((holding().worth, holding().gain), (14000, 1500));
    });

    test('money put in later on the day of a value is added to it', () async {
      await invest(10000, today);
      await record(HoldingKind.value, 12000, today);
      expect(holding().worth, 12000);
      await invest(3000, today);
      expect((holding().worth, holding().gain), (15000, 2000));
      // A new note on the value does not swallow what came after it.
      final value = state.ledger.holdings.single;
      await record(HoldingKind.value, 12000, today,
          existing: value, note: 'From the shop');
      expect(holding().worth, 15000);
      // A new amount is a new look at all of it.
      await record(HoldingKind.value, 14000, today,
          existing: state.ledger.holdings.single);
      expect(holding().worth, 14000);
    });

    test('interest is a gain, and leaves the value alone', () async {
      await invest(10000, today - 5);
      await record(HoldingKind.received, 700, today);
      expect((holding().worth, holding().received, holding().gain),
          (10000, 700, 700));
    });

    test('selling at a profit does not count against a later purchase', () async {
      await invest(10000, today - 9);
      await record(HoldingKind.sold, 10800, today - 5);
      expect((holding().worth, holding().gain), (0, 800));
      await invest(5000, today - 1);
      expect((holding().worth, holding().gain), (5000, 800));
    });

    test('something owned before is not part of the budget', () async {
      await record(HoldingKind.owned, 50000, dayOf(2015, 6, 1));
      expect((holding().paid, holding().worth), (50000, 50000));
      expect(state.ledger.totalSpent(state.ledger.currentIndex), 0);
      expect(state.ledger.monthStarts, hasLength(1));
      expect(state.currencyLocked, isTrue);
    });

    test('undo and delete', () async {
      final undo = await record(HoldingKind.owned, 50000, today);
      await undo();
      expect(state.portfolio.holdings, isEmpty);
      await record(HoldingKind.owned, 50000, today);
      final back = await state.deleteHolding(state.ledger.holdings.single);
      expect(state.portfolio.holdings, isEmpty);
      await back();
      expect(holding().worth, 50000);
    });

    test('a backup keeps it, and older ones without it still restore', () async {
      await record(HoldingKind.value, 12000, today, note: 'Checked');
      final bytes = await state.backup();
      expect(AppState.readBackup(bytes).entries, 1);
      final (db2, state2) = await open();
      await state2.restore(AppState.readBackup(bytes));
      expect(state2.profile.isInvestment, isTrue);
      expect(state2.portfolio.worth, 12000);
      expect(state2.ledger.holdings.single.note, 'Checked');

      final old = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      old['schema'] = 5;
      (old['tables'] as Map).remove('holdings');
      await state2.restore(
          AppState.readBackup(utf8.encode(jsonEncode(old))));
      expect(state2.ledger.holdings, isEmpty);
      await db2.close();
    });

    test('exports say what each row is, and only investments come back',
        () async {
      await invest(10000, today - 5);
      await record(HoldingKind.value, 12000, today);
      final report = Report.all(state.ledger);
      final csv = utf8.decode(report.toCsv());
      expect(csv, contains(',Investment,Gold,,100.00,USD'));
      expect(csv, contains(',Value,Gold,,120.00,USD'));
      expect(report.toLines(), contains(('total', 'Gain', r'$20.00')));

      final sheet = readSheets(utf8.encode(csv)).single;
      final preview = previewImport(sheet, SheetColumns.guess(sheet),
          currency: currencyFor('USD'), today: today);
      expect(preview.rows.single.amount, 10000);
      expect(preview.problems.single.$2, contains('portfolio'));
    });
  });

  test('a database from version 1.0.0 gains the new table', () async {
    final path = 'file:upgrade?mode=memory&cache=shared';
    final keep = await databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(singleInstance: false));
    for (final table in ['categories', 'income', 'profiles']) {
      await keep.execute('CREATE TABLE $table (id TEXT)');
    }
    await keep.setVersion(5);
    final db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: path);
    expect(await db.holdings('any'), isEmpty);
    await db.close();
    await keep.close();
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(412, 892), 1.0),
    (const Size(360, 740), 1.5),
  ]) {
    testWidgets('new investor at $size, text x$scale', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final (db, state) = (await tester.runAsync(open))!;
      addTearDown(() => tester.runAsync(db.close));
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

      Future<void> type(String label, String value) async {
        final field = find.widgetWithText(TextField, label);
        await show(field);
        await tester.enterText(field, value);
        await settle();
      }

      Finder text(String s) => find.text(s);

      Future<void> expectAtTop(String s) async {
        final list = tester
            .state<ScrollableState>(find.byType(Scrollable).hitTestable().first)
            .position;
        // The list shifts once to stay in place if rows above it have grown.
        for (var i = 0; i < 3 && (i == 0 || list.pixels > 0); i++) {
          list.jumpTo(0);
          await settle();
        }
        expect(list.pixels, 0);
        expect(text(s), findsOneWidget);
      }

      await tap(text('Investment'));
      await tap(text('Create profile'));
      expect(state.profile.name, 'Investment');

      await tap(text('Categories'));
      await tap(text('Gold'));
      await type('Monthly target', '10000');
      await tap(text('Save category'));

      // More than the target, which is no reason for a warning.
      await tap(find.widgetWithText(FloatingActionButton, 'Investment'));
      for (final key in ['1', '2', '0', '0', '0']) {
        await tap(find.widgetWithText(TextButton, key));
      }
      await tap(text('Gold'));
      expect(text('Gold goes Rs 2,000.00 above its target'), findsOneWidget);
      await tap(text('Save investment'));
      expect(text('invested'), findsOneWidget);
      expect(text('Rs 2,000 above the target of Rs 10,000'), findsOneWidget);
      expect(text('Rs 2,000 extra'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle();

      for (final view in BudgetView.values) {
        await tester.runAsync(() => state.setView(view));
        await settle();
        await tester.drag(
            find.byType(CustomScrollView).first, const Offset(0, -400));
        await settle();
        expect(find.textContaining('over the budget'), findsNothing);
      }
      await tap(text('Details'));
      expect(find.textContaining('invested'), findsWidgets);
      await tap(text('Reports'));
      await show(text('100% of investing'));

      await tap(text('Portfolio'));
      expect(text('Value not entered yet'), findsOneWidget);
      await tap(text('Gold'));
      await tap(text('Update value'));
      for (final kind in HoldingKind.values.reversed) {
        await tap(text(kind.label));
      }
      await type('Amount', '13500');
      await tap(text('Save record'));
      await expectAtTop('Gain of Rs 1,500.00 (13%)');
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(text('Record money received or sold'));
      await type('Amount', '');
      await tap(text('Save record'));
      expect(text('Enter the amount as a number, such as 250.'), findsOneWidget);
      await type('Amount', '500');
      await tap(text('Save record'));
      await expectAtTop('Gain of Rs 2,000.00 (17%)');
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(text('Value'));
      expect(text('Edit record'), findsOneWidget);
      await tap(text('Delete'));
      await expectAtTop('Gain of Rs 500.00 (4%)');
      await tester.pump(const Duration(seconds: 6));
      await settle();
      await tap(find.byType(BackButton));

      await tap(find.widgetWithText(FloatingActionButton, 'Record'));
      await tap(text('Save record'));
      expect(text('Choose which investment this is for.'), findsOneWidget);
      await tap(find.byType(BackButton));
      await tap(text('Reports and export'));
      await show(text('Investments by category'));
      expect(debugDefaultTargetPlatformOverride, isNull);
    });
  }
}
