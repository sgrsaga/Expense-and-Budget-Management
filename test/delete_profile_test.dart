import 'dart:convert';

import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/core/reminder.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/main.dart';
import 'package:budget_app/state/app_lock.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:budget_app/state/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_device_auth.dart';

class _Phone extends Notifications {
  List<Notice> notices = [];
  @override
  Future<void> schedule(List<Notice> notices) async => this.notices = notices;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  sqfliteFfiInit();
  final today = dayOf(2027, 1, 12);

  /// Home with one expense, then Shop with an expense, income and a reminder.
  /// Shop is open.
  Future<(AppDatabase, AppState, _Phone)> open() async {
    final db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    final phone = _Phone();
    final state = AppState(db,
        clock: () => DateTime(2027, 1, 12, 9), notifications: phone);
    await state.load();
    for (final (name, kind) in [
      ('Home', ProfileKind.personal),
      ('Shop', ProfileKind.business)
    ]) {
      await state.createProfile(
          name: name, kind: kind, currency: 'LKR', startDay: 1);
      await state.saveExpense(
          categoryId: state.ledger.categories.first.id,
          amount: 500,
          day: today,
          note: name);
    }
    await state.saveIncome(
        source: 'Perera',
        categoryId: state.ledger.incomeCategories.first.id,
        amount: 900,
        day: today,
        note: '');
    await state.saveReminder(
        title: 'Rent', day: today + 5, minute: 600, repeat: Repeat.once, note: '');
    return (db, state, phone);
  }

  test('deletes only the open profile, and undo brings all of it back', () async {
    final (db, state, phone) = await open();
    final before = jsonDecode(utf8.decode(await state.backup())) as Map;
    final undo = await state.deleteProfile();
    expect([for (final p in state.profiles) p.name], ['Home']);
    expect(state.profile.name, 'Home');
    expect(state.ledger.expenses.single.note, 'Home');
    expect(phone.notices, isEmpty);

    // Nothing of it goes into a backup either.
    final after = jsonDecode(utf8.decode(await state.backup())) as Map;
    final home = state.profile.id;
    final tables = after['tables'] as Map;
    final categories = {for (final r in tables['categories'] as List) r['id']};
    for (final MapEntry(key: table, value: rows) in tables.entries) {
      for (final r in rows as List) {
        if (table == 'profiles') {
          expect(r['id'], home);
        } else if (table == 'budget_settings') {
          expect(categories, contains(r['category_id']));
        } else {
          expect(r['profile_id'], home, reason: '$table');
        }
      }
    }
    expect(after['active_profile'], home);

    await undo();
    expect(state.profile.name, 'Shop');
    expect(phone.notices, hasLength(1));
    final restored = jsonDecode(utf8.decode(await state.backup())) as Map;
    List<Set<String>> ids(Map dump) => [
          for (final rows in (dump['tables'] as Map).values)
            {for (final r in rows as List) r['id'] as String}
        ];
    expect(ids(restored), ids(before));
    await db.close();
  });

  test('entries deleted earlier stay deleted after an undo', () async {
    final (db, state, _) = await open();
    await state.deleteEntry(state.ledger.income.single);
    await (await state.deleteProfile())();
    expect(state.ledger.income, isEmpty);
    expect(state.ledger.expenses, hasLength(1));
    await db.close();
  });

  test('without another profile the app starts as new', () async {
    final (db, state, _) = await open();
    await state.deleteProfile();
    final undo = await state.deleteProfile();
    expect(state.hasProfile, isFalse);
    expect(state.profiles, isEmpty);
    await state.refreshDate();
    final again = AppState(db, clock: () => DateTime(2027, 1, 12, 9));
    await again.load();
    expect(again.hasProfile, isFalse);
    await undo();
    expect(state.profile.name, 'Home');
    await db.close();
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(412, 892), 1.0),
    (const Size(360, 740), 1.5),
  ]) {
    testWidgets('delete both profiles at $size, text x$scale', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final (db, state, _) = (await tester.runAsync(open))!;
      addTearDown(() => tester.runAsync(db.close));
      await tester.pumpWidget(
          BudgetApp(state: state, lock: AppLock(db, FakeDeviceAuth())));

      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pumpAndSettle();
        }
      }

      Future<void> tap(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(finder, 60,
              scrollable: find.byType(Scrollable).hitTestable().first);
        }
        await tester.ensureVisible(finder.first);
        await tester.pumpAndSettle();
        await tester.tap(finder.first);
        await settle();
      }

      Future<void> menu(String name) async {
        await tap(find.widgetWithText(TextButton, name));
        await tap(find.text('Delete $name'));
        expect(find.text('Delete $name?'), findsOneWidget);
      }

      await settle();
      await menu('Shop');
      expect(find.textContaining('its 2 entries'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(state.profiles, hasLength(2));
      await tap(find.text('Delete Shop'));
      await tap(find.widgetWithText(TextButton, 'Delete'));
      expect(find.text('Shop deleted.'), findsOneWidget);
      expect(state.profile.name, 'Home');
      await tester.pump(const Duration(seconds: 6));
      await settle();

      // The last one leads to the first screen, and back by Undo.
      await menu('Home');
      expect(find.textContaining('your only profile'), findsOneWidget);
      await tap(find.widgetWithText(TextButton, 'Delete'));
      expect(find.text('Create profile'), findsOneWidget);
      await tap(find.text('Undo'));
      expect(state.profile.name, 'Home');
      expect(find.widgetWithText(TextButton, 'Home'), findsOneWidget);
    });
  }
}
