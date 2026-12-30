import 'dart:convert';
import 'dart:io';

import 'package:budget_app/core/cycle.dart';
import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/ledger.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/core/reminder.dart';
import 'package:budget_app/core/report.dart';
import 'package:budget_app/core/sheet_import.dart';
import 'package:budget_app/core/trend.dart';
import 'package:budget_app/core/vat.dart';
import 'package:budget_app/data/database.dart';
import 'package:budget_app/state/app_state.dart';
import 'package:budget_app/state/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Phone extends Notifications {
  List<Notice> notices = [];

  @override
  Future<void> schedule(List<Notice> notices) async => this.notices = notices;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late AppState state;
  late DateTime now;

  setUp(() async {
    sqfliteFfiInit();
    now = DateTime(2027, 1, 12, 9);
    db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    state = AppState(db, clock: () => now);
    await state.load();
    await state.createProfile(
        name: 'Home', kind: ProfileKind.personal, currency: 'USD', startDay: 25);
  });
  tearDown(() => db.close());

  Future<Category> food({int budget = 10000, bool carry = true}) async {
    final c = state.ledger.categories.first;
    await state.saveCategory(
        existing: c,
        name: c.name,
        icon: c.icon,
        color: c.color,
        budget: budget,
        carryOver: carry);
    return state.ledger.category(c.id);
  }

  Future<AppState> reopened() async {
    final s = AppState(db, clock: () => now);
    await s.load();
    return s;
  }

  test('balances follow adding, editing, deleting and undoing', () async {
    final c = await food();
    int left() => state.ledger.month(c.id, 0).remaining;

    await state.saveExpense(categoryId: c.id, amount: 2500, day: state.today, note: '');
    expect(left(), 7500);
    final undoEdit = await state.saveExpense(
        existing: state.ledger.expenses.single,
        categoryId: c.id,
        amount: 3000,
        day: state.today,
        note: 'Shop');
    expect(left(), 7000);
    await undoEdit();
    expect(left(), 7500);
    final undoDelete = await state.deleteEntry(state.ledger.expenses.single);
    expect(left(), 10000);
    await undoDelete();
    expect(left(), 7500);
    expect((await reopened()).ledger.month(c.id, 0).remaining, 7500);
  });

  test('a new month opens on its start day and carries the leftover', () async {
    final c = await food();
    await state.saveExpense(categoryId: c.id, amount: 2500, day: state.today, note: '');
    now = DateTime(2027, 1, 24, 23, 59);
    await state.refreshDate();
    expect(state.ledger.starts, hasLength(1));
    now = DateTime(2027, 1, 25);
    await state.refreshDate();
    expect(state.ledger.starts.last, dayOf(2027, 1, 25));
    expect(state.ledger.month(c.id, 1).available, 17500);
    expect((await reopened()).ledger.starts, hasLength(2));
  });

  test('moving the end changes this month only', () async {
    final undo = await state.saveMonthDates(
        startDay: 25, nextStart: dayOf(2027, 1, 22));
    now = DateTime(2027, 1, 22);
    await state.refreshDate();
    expect(state.ledger.lastDay(0), dayOf(2027, 1, 21));
    expect(state.ledger.lastDay(1), dayOf(2027, 2, 24));
    expect(undo, isNotNull);
  });

  test('a new start day applies when it next comes round', () async {
    await state.saveMonthDates(
        startDay: 5, nextStart: state.ledger.usualNextStart(5, state.today));
    expect(state.ledger.lastDay(0), dayOf(2027, 2, 4));
    expect(state.ledger.firstDay(0), dayOf(2026, 12, 25));
  });

  test('profiles keep separate data and currencies', () async {
    final c = await food();
    await state.saveExpense(categoryId: c.id, amount: 2500, day: state.today, note: '');
    final home = state.profile.id;
    await state.createProfile(
        name: 'Shop', kind: ProfileKind.business, currency: 'EUR', startDay: 1);
    expect(state.ledger.expenses, isEmpty);
    expect(state.ledger.starts.single, dayOf(2027, 1, 1));
    expect((await reopened()).profile.name, 'Shop');
    await state.switchProfile(home);
    expect(state.ledger.expenses, hasLength(1));
    expect(state.profiles.map((p) => p.name), ['Home', 'Shop']);
    expect(state.currencyLocked, isTrue);
  });

  test('a VAT-registered business reports profit without VAT', () async {
    await state.createProfile(
        name: 'Shop',
        kind: ProfileKind.business,
        currency: 'LKR',
        startDay: 1,
        vatRegistered: true);
    final c = await food(budget: 1000000);
    await state.saveExpense(
        categoryId: c.id,
        amount: 590000,
        day: state.today,
        note: 'Rice, 5 bags',
        supplier: 'නිමල් වෙළඳසැල',
        vat: Vat.within(590000, 1800));
    final undo = await state.saveIncome(
        source: 'Shop sales',
        amount: 1180000,
        day: state.today,
        note: '',
        vat: Vat.within(1180000, 1800));
    // A known name is reused, whatever its case.
    await state.saveIncome(
        source: 'shop SALES', amount: 5000, day: state.today, note: '');
    expect(state.ledger.parties, hasLength(2));

    Report report() => Report(state.ledger, state.today, state.today);
    expect(report().vatOnIncome, 180000);
    expect(report().vatDifference, 90000);
    expect(report().profit, 1000000 + 5000 - 500000);
    // The budget is charged the full amount paid.
    expect(state.ledger.month(c.id, 0).remaining, 410000);

    final csv = utf8.decode(report().toCsv());
    expect(csv, contains('2027-01-12,2027-01-01,Shop,Expense,Stock,'
        'නිමල් වෙළඳසැල,,"Rice, 5 bags",5000.00,18,900.00,5900.00,LKR'));

    await state.updateProfile(name: 'Shop', currency: 'LKR', vatRegistered: false);
    expect(report().profit, 1185000 - 590000);
    await undo();
    expect(state.ledger.income, hasLength(1));
  });

  test('removing a category and undoing it', () async {
    final c = await food();
    expect(state.canRemoveCategory(c), isTrue);
    final undo = await state.removeCategory(c);
    expect(state.ledger.categoriesIn(0).any((x) => x.id == c.id), isFalse);
    await undo();
    expect(state.ledger.categoriesIn(0).any((x) => x.id == c.id), isTrue);
  });

  test('a personal export holds every entry from every month', () async {
    final c = await food();
    await state.saveExpense(
        categoryId: c.id, amount: 2500, day: state.today, note: 'Say "hi"');
    now = DateTime(2027, 2, 26);
    await state.refreshDate();
    await state.saveExpense(categoryId: c.id, amount: 999, day: state.today, note: '');
    final report = Report.all(state.ledger);
    expect(utf8.decode(report.toCsv()).replaceAll('\uFEFF', '').trim().split('\r\n'), [
      'Date,Budget month,Profile,Type,Category,Note,Amount,Currency',
      '2027-01-12,2026-12-25,Home,Expense,Groceries,"Say ""hi""",25.00,USD',
      '2027-02-26,2027-02-25,Home,Expense,Groceries,,9.99,USD',
    ]);
    expect(report.months.map((m) => m.expenses), [999, 0, 2500]);
    expect(report.toLines().map((l) => l.$2), isNot(contains('Total income')));
  });

  test('changing a budget this month never changes earlier months', () async {
    final c = await food(budget: 10000, carry: false);
    now = DateTime(2027, 1, 25);
    await state.refreshDate();
    await food(budget: 20000, carry: false);
    now = DateTime(2027, 2, 25);
    await state.refreshDate();
    await food(budget: 30000);
    // Also when an earlier month is on screen while the budget is changed.
    state.viewMonth(0);
    await food(budget: 35000);
    List<int> budgets(AppState s) =>
        [for (var i = 0; i < 3; i++) s.ledger.month(c.id, i).budget];
    expect(budgets(state), [10000, 20000, 35000]);
    expect(budgets(await reopened()), [10000, 20000, 35000]);
  });

  List<ImportRow> rows(List<(int, String, int)> entries) => [
        for (final (day, category, amount) in entries)
          ImportRow(
              number: 1,
              day: day,
              category: category,
              amount: amount,
              note: '',
              isIncome: false)
      ];

  test('an import adds older months and keeps every budget', () async {
    final c = await food();
    await state.saveExpense(categoryId: c.id, amount: 2500, day: state.today, note: '');
    final undo = await state.importRows(
        rows([
          (dayOf(2026, 10, 24), 'food', 700),
          (dayOf(2026, 12, 24), 'food', 300),
          (dayOf(2026, 11, 30), 'Clothes', 900),
          (state.today, 'Clothes', 100),
        ]),
        {'food': c});
    final l = state.ledger;
    expect([for (final s in l.starts) isoDay(s)],
        ['2026-09-25', '2026-10-25', '2026-11-25', '2026-12-25']);
    expect([for (var i = 0; i < 4; i++) l.month(c.id, i).spent], [700, 0, 300, 2500]);
    expect([for (var i = 0; i < 4; i++) l.month(c.id, i).available], [0, 0, 0, 10000]);
    final clothes = l.categories.last;
    expect((clothes.name, clothes.icon), ('Clothes', 'shirt'));
    expect(clothes.visibleIn(l.starts[1]), isFalse);
    expect(l.month(clothes.id, 2).spent, 900);
    expect(state.viewIndex, 3);

    final again = withoutDuplicates(
        rows([(state.today, 'x', 100), (state.today, 'x', 100)]),
        l.expenses, (e) => (e as Expense).categoryId, (_) => clothes.id);
    expect(again, hasLength(1));

    await undo();
    expect(state.ledger.starts, hasLength(1));
    expect(state.ledger.expenses, hasLength(1));
    expect(state.ledger.categories.any((x) => x.name == 'Clothes'), isFalse);
    expect(state.ledger.month(c.id, 0).available, 10000);
  });

  test('a trend adds up by month, and by year when it is long', () async {
    final c = await food(carry: false);
    await state.importRows(
        rows([
          (dayOf(2026, 12, 1), 'food', 700),
          (dayOf(2027, 1, 2), 'food', 300),
          (dayOf(2027, 1, 3), 'Clothes', 50),
        ]),
        {'food': c});
    Trend trend(int first) => Trend(state.ledger, first, state.ledger.lastDay(state.ledger.currentIndex));
    final t = trend(state.ledger.firstDay(0));
    expect(t.spent, [700, 350]);
    expect(t.budgetOf(c.id), [null, 10000]);
    expect(t.ranked.map((r) => r.$2), [1000, 50]);
    // Dates that cut a month short have no budget to compare with.
    expect(trend(dayOf(2027, 1, 3)).budgetOf(c.id), [null]);

    await state.importRows(rows([(dayOf(2023, 6, 1), 'food', 5)]), {'food': c});
    final years = trend(state.ledger.firstDay(0));
    expect(years.byYear, isTrue);
    expect(years.periods.map((p) => p.label), ['2023', '2024', '2025', '2026', '2027']);
    expect(years.spent, [5, 0, 0, 700, 350]);
  });

  test('chosen dates stay until a month is picked', () async {
    final c = await food();
    state.viewDates(dayOf(2027, 1, 1), dayOf(2027, 1, 20));
    expect(state.viewingRange, isTrue);
    await state.saveExpense(categoryId: c.id, amount: 1, day: state.today, note: '');
    expect(state.viewingRange, isTrue);
    state.viewDates(state.ledger.firstDay(0), state.ledger.lastDay(0));
    expect(state.viewingRange, isFalse);
  });

  test('each profile keeps its own theme', () async {
    final home = state.profile.id;
    await state.setTheme('ocean');
    await state.createProfile(
        name: 'Shop', kind: ProfileKind.business, currency: 'LKR', startDay: 1);
    expect(state.profile.theme, defaultTheme);
    await state.switchProfile(home);
    expect((await reopened()).profile.theme, 'ocean');
  });

  test('a backup brings everything back, and a bad one changes nothing', () async {
    final c = await food();
    await state.saveExpense(categoryId: c.id, amount: 2500, day: state.today, note: 'නම');
    await state.setTheme('night');
    final bytes = await state.backup();
    await state.deleteEntry(state.ledger.expenses.single);
    await state.createProfile(
        name: 'Shop', kind: ProfileKind.business, currency: 'LKR', startDay: 1);

    final file = AppState.readBackup(bytes);
    expect(file.entries, 1);
    expect(file.profiles, ['Home']);
    final undo = await state.restore(file);
    expect(state.profiles, hasLength(1));
    expect(state.profile.theme, 'night');
    expect(state.ledger.expenses.single.note, 'නම');
    expect(state.ledger.month(c.id, 0).remaining, 7500);
    await undo();
    expect(state.profile.name, 'Shop');

    expect(() => AppState.readBackup(utf8.encode('{"a":1}')), throwsFormatException);
    final broken = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    (broken['tables'] as Map)['months'] = <Object?>[];
    await expectLater(
        state.restore(AppState.readBackup(utf8.encode(jsonEncode(broken)))),
        throwsFormatException);
    expect(state.profile.name, 'Shop');
    expect(state.profiles, hasLength(2));

    // On a new phone.
    final other = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate,
        path: '${Directory.systemTemp.createTempSync().path}/new.db');
    final fresh = AppState(other, clock: () => now);
    await fresh.load();
    await fresh.restore(file);
    expect(fresh.ledger.expenses, hasLength(1));
    await other.close();
  });

  test('budgets are monthly unless another period is chosen', () async {
    expect(state.profile.period, BudgetPeriod.month);
  });

  test('budgets can last a quarter or a year, and go back to months', () async {
    await state.createProfile(
        name: 'Second', kind: ProfileKind.personal, currency: 'USD', startDay: 1);
    now = DateTime(2027, 2, 3);
    await state.refreshDate();
    final c = await food(budget: 10000, carry: true);
    await state.saveExpense(
        categoryId: c.id, amount: 2500, day: state.today, note: '');
    Future<void> use(BudgetPeriod p, [int first = 1]) => state.updateProfile(
        name: 'Second', currency: 'USD', period: p, firstMonth: first);
    CategoryMonth now_() => state.ledger.month(c.id, state.ledger.currentIndex);

    await use(BudgetPeriod.quarter);
    expect(state.ledger.starts, [dayOf(2027, 1, 1)]);
    expect((state.viewFirst, state.viewLast),
        (dayOf(2027, 1, 1), dayOf(2027, 3, 31)));
    expect((now_().available, now_().remaining), (30000, 27500));

    // A new quarterly amount, and what is left moves to the next quarter.
    await food(budget: 60000);
    expect(now_().remaining, 57500);
    now = DateTime(2027, 4, 1);
    await state.refreshDate();
    expect(state.ledger.starts, [dayOf(2027, 1, 1), dayOf(2027, 4, 1)]);
    expect(now_().available, 60000 + 57500);

    await use(BudgetPeriod.year);
    expect(state.viewLast, dayOf(2027, 12, 31));
    expect((now_().available, now_().spent), (240000, 2500));
    expect((await reopened()).profile.period, BudgetPeriod.year);
    // Charts and reports still go by month.
    expect(Report.all(state.ledger).months, hasLength(4));
    final t = Trend(state.ledger, dayOf(2027, 1, 1), dayOf(2027, 4, 30));
    expect(t.spent, [0, 2500, 0, 0]);

    // January was never touched, and February keeps its later amount.
    await use(BudgetPeriod.month);
    expect(state.ledger.starts, hasLength(4));
    expect(state.ledger.month(c.id, 0).budget, 0);
    expect(state.ledger.month(c.id, 1).budget, 20000);
    expect(now_().budget, 20000);
  });

  test('custom dates repeat, and each period keeps its own budget', () async {
    final c = await food(budget: 10000, carry: false);
    Future<void> use(BudgetPeriod p, [int start = 0, int days = 30]) =>
        state.updateProfile(
            name: 'Home', currency: 'USD', period: p, customStart: start, customDays: days);
    CategoryMonth at(int i) => state.ledger.month(c.id, i);

    // Ten days, today being the third.
    await use(BudgetPeriod.custom, dayOf(2027, 1, 10), 10);
    expect((state.viewFirst, state.viewLast),
        (dayOf(2027, 1, 10), dayOf(2027, 1, 19)));
    expect(state.viewingCurrent, isTrue);
    expect(at(state.viewIndex).budget, (10000 * 10 / (365.25 / 12)).round());
    await food(budget: 5000, carry: false);
    await state.saveExpense(categoryId: c.id, amount: 700, day: state.today, note: '');
    final first = state.viewIndex;
    expect(at(first).remaining, 4300);
    expect(at(first - 1).budget, isNot(5000));

    now = DateTime(2027, 1, 20);
    await state.refreshDate();
    expect(state.viewFirst, dayOf(2027, 1, 20));
    await food(budget: 8000, carry: false);
    expect((at(first).budget, at(first + 1).budget), (5000, 8000));
    expect((await reopened()).ledger.starts, state.ledger.starts);

    // Longer dates convert the amount, and a new amount still applies after
    // going back to months.
    await use(BudgetPeriod.custom, dayOf(2027, 1, 10), 20);
    expect(at(state.viewIndex).budget, 16000);
    await use(BudgetPeriod.month);
    expect(state.ledger.starts, hasLength(1));
    await food(budget: 12345, carry: false);
    expect(at(0).budget, 12345);
  });

  test('a reminder reaches the phone at its local day and time', () async {
    final phone = _Phone();
    state = AppState(db, clock: () => now, notifications: phone);
    await state.load();
    final undo = await state.saveReminder(
        title: 'Credit card bill', day: dayOf(2027, 1, 30), minute: 15 * 60 + 30,
        repeat: Repeat.once, note: 'Visa');
    final n = phone.notices.single;
    expect((n.title, n.text, n.day, n.minute),
        ('Credit card bill', 'Sat 30 Jan, 3:30 PM · Visa', dayOf(2027, 1, 30), 930));

    // Other profiles' reminders still come, and say whose they are.
    await state.createProfile(
        name: 'Shop', kind: ProfileKind.business, currency: 'LKR', startDay: 1);
    expect(state.reminders, isEmpty);
    await state.refreshDate();
    expect(phone.notices.single.text, 'Sat 30 Jan, 3:30 PM · Home · Visa');

    final backup = AppState.readBackup(await state.backup());
    await undo();
    expect(phone.notices, isEmpty);
    await state.restore(backup);
    expect(phone.notices, hasLength(1));

    now = DateTime(2027, 1, 30, 15, 30);
    await state.refreshDate();
    expect(phone.notices, isEmpty);
    await state.switchProfile(state.profiles.first.id);
    expect(state.reminders.single.$2, isNull);
  });

  test('each profile keeps its own view', () async {
    expect(state.profile.view, BudgetView.jars);
    await state.setView(BudgetView.pie);
    expect((await reopened()).profile.view, BudgetView.pie);
  });

  test('an expense can go before the first month of a longer period', () async {
    await state.updateProfile(
        name: 'Home', currency: 'USD', period: BudgetPeriod.year, firstMonth: 6);
    final c = await food(budget: 120000);
    expect(state.ledger.starts.single, dayOf(2026, 6, 25));
    await state.saveExpense(
        categoryId: c.id, amount: 500, day: dayOf(2026, 7, 1), note: '');
    expect(state.ledger.month(c.id, 0).remaining, 119500);
    await state.updateProfile(
        name: 'Home', currency: 'USD', period: BudgetPeriod.month);
    expect(state.ledger.starts.first, dayOf(2026, 6, 25));
    // Its category appears in that month, without a budget.
    expect(state.ledger.categoriesIn(0).single.id, c.id);
    expect(state.ledger.month(c.id, 0).spent, 500);
    expect(state.ledger.month(c.id, 0).trackOnly, isTrue);
  });

  test('a backup from before budget periods is restored as monthly', () async {
    final c = await food();
    final data = jsonDecode(utf8.decode(await state.backup())) as Map<String, Object?>;
    data['schema'] = 2;
    final tables = data['tables'] as Map;
    tables.remove('reminders');
    for (final p in tables['profiles'] as List) {
      (p as Map)
        ..remove('period_months')
        ..remove('first_month')
        ..remove('custom_start')
        ..remove('custom_days')
        ..remove('budget_view');
    }
    for (final s in tables['budget_settings'] as List) {
      (s as Map)..remove('months')..remove('days');
    }
    await state.restore(AppState.readBackup(utf8.encode(jsonEncode(data))));
    expect(state.profile.period, BudgetPeriod.month);
    expect(state.ledger.month(c.id, 0).available, 10000);
  });

  test('a database from version 0.2.0 keeps its entries', () async {
    final path = '${Directory.systemTemp.createTempSync().path}/old.db';
    final old = await databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) async {
              await db.execute('CREATE TABLE categories (id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, '
                  'name TEXT NOT NULL, icon TEXT NOT NULL, color INTEGER NOT NULL, '
                  'position INTEGER NOT NULL, removed_from INTEGER, '
                  'updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)');
              await db.execute('CREATE TABLE income (id TEXT PRIMARY KEY, profile_id TEXT NOT NULL, '
                  'amount INTEGER NOT NULL, day INTEGER NOT NULL, note TEXT NOT NULL, '
                  'party_id TEXT, vat_rate INTEGER, vat_amount INTEGER NOT NULL, '
                  'updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)');
              await db.execute('CREATE TABLE budget_settings (id TEXT PRIMARY KEY, '
                  'category_id TEXT NOT NULL, from_start INTEGER NOT NULL, '
                  'amount INTEGER NOT NULL, carry_over INTEGER NOT NULL, '
                  'updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0)');
              await db.execute(
                'CREATE TABLE profiles (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
                'kind TEXT NOT NULL, currency TEXT NOT NULL, start_day INTEGER NOT NULL, '
                'next_start INTEGER NOT NULL, vat_registered INTEGER NOT NULL, '
                'vat_rate INTEGER NOT NULL, updated_at INTEGER NOT NULL, '
                'deleted INTEGER NOT NULL DEFAULT 0)');
            }));
    await old.insert('profiles', {
      'id': 'p', 'name': 'Old', 'kind': 'personal', 'currency': 'LKR', //
      'start_day': 1, 'next_start': 1, 'vat_registered': 0, 'vat_rate': 1800,
      'updated_at': 0,
    });
    await old.close();
    final updated =
        await AppDatabase.open(factory: databaseFactoryFfiNoIsolate, path: path);
    final p = (await updated.profiles()).single;
    expect(await updated.reminders(), isEmpty);
    expect((p.name, p.theme, p.period), ('Old', defaultTheme, BudgetPeriod.month));
    await updated.close();
  });
}
