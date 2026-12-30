import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:uuid/uuid.dart';

import '../core/cycle.dart';
import '../core/day.dart';
import '../core/ledger.dart';
import '../core/models.dart';
import '../core/money.dart';
import '../core/portfolio.dart';
import '../core/reminder.dart';
import '../core/tax.dart';
import '../core/sheet_import.dart';
import '../core/starter_categories.dart';
import '../core/vat.dart';
import '../data/database.dart';
import 'notifications.dart';

typedef Undo = Future<void> Function();

/// Holds the open profile and the month on screen, and saves every change.
class AppState extends ChangeNotifier {
  AppState(this._db, {DateTime Function()? clock, Notifications? notifications})
      : _clock = clock ?? DateTime.now,
        notifications = notifications ?? Notifications();

  final AppDatabase _db;
  final DateTime Function() _clock;
  final Notifications notifications;
  static const _uuid = Uuid();

  List<Profile> profiles = [];
  List<Reminder> _reminders = [];
  Ledger? _ledger;
  int _viewIndex = 0;
  (int, int)? _range;

  String newId() => _uuid.v4();

  int get today => dayFromDate(_clock());

  /// Minutes after midnight.
  int get minuteNow => _clock().hour * 60 + _clock().minute;
  bool get hasProfile => _ledger != null;
  Ledger get ledger => _ledger!;
  Profile get profile => ledger.profile;
  Currency get currency => currencyFor(profile.currency);
  String money(int minor) => currency.format(minor);
  String compact(int minor) => currency.compact(minor);

  int get viewIndex => _viewIndex;

  /// What one budget lasts, as in "this month" or "this quarter".
  String get unit => profile.period.unit;
  bool get viewingCurrent =>
      _range == null && _viewIndex == ledger.currentIndex;

  /// Whether the user chose their own dates instead of a budget period.
  bool get viewingRange => _range != null;
  int get viewFirst => _range?.$1 ?? ledger.firstDay(_viewIndex);
  int get viewLast => _range?.$2 ?? ledger.lastDay(_viewIndex);

  /// Shows any dates. A whole budget period opens as that period, with its
  /// budget.
  void viewDates(int first, int last) {
    final i = ledger.monthIndexOf(first);
    if (ledger.firstDay(i) == first && ledger.lastDay(i) == last) {
      return viewMonth(i);
    }
    _range = (first, last);
    notifyListeners();
  }

  void viewMonth(int index) {
    _range = null;
    _viewIndex = index.clamp(0, ledger.currentIndex);
    notifyListeners();
  }

  bool _showIncome = false;

  /// Whether a business is looking at its income instead of its spending.
  bool get showsIncome => profile.isBusiness && _showIncome;
  void showIncome(bool value) {
    _showIncome = value;
    notifyListeners();
  }

  /// The books, words and meaning of a budget on the Budget and Categories
  /// tabs.
  Ledger get book => showsIncome ? ledger.incomeBook : ledger;
  Words get words => showsIncome ? Words.forIncome : profile.words;

  /// Whether a budget is something to reach rather than to stay within.
  bool get hasTargets => showsIncome || profile.isInvestment;

  Future<void> load() async {
    profiles = await _db.profiles();
    if (profiles.isEmpty) _ledger = null;
    if (profiles.isNotEmpty) {
      final saved = await _db.setting('active_profile');
      await _open(profiles.any((p) => p.id == saved) ? saved! : profiles.first.id);
    }
    await _loadReminders();
    notifyListeners();
  }

  /// Opens a new budget month if one has begun, such as when the app returns
  /// to the screen after midnight.
  Future<void> refreshDate() async {
    if (!hasProfile) return;
    if (profile.nextStart <= today || ledger.nextStart <= today) await _open(profile.id);
    await _loadReminders();
    notifyListeners();
  }

  Future<void> switchProfile(String id) async {
    _showIncome = false;
    await _open(id);
    await _db.setSetting('active_profile', id);
    notifyListeners();
  }

  /// Reads a profile from storage. Shows the current month, unless
  /// [keepMonth] asks to stay on the month in view.
  Future<void> _open(String id, {bool keepMonth = false}) async {
    var p = (await _db.profiles()).firstWhere((p) => p.id == id);
    final next = openMonths(
        nextStart: p.nextStart, startDay: p.startDay, today: today);
    if (next.opened.isNotEmpty) {
      p = p.copyWith(nextStart: next.nextStart);
      await _db.save([
        ('profiles', p.toRow()),
        for (final s in next.opened) ('months', _monthRow(p.id, s)),
      ]);
    }
    profiles = await _db.profiles();
    final previous = _viewIndex;
    final starts = await _db.monthStarts(id);
    var categories = await _db.categories(id);
    // A business from before income had categories gets the usual ones.
    if (p.isBusiness && !categories.any((c) => c.isIncome)) {
      await _db.save(_starterIncome(p, starts.first));
      categories = await _db.categories(id);
    }
    _ledger = Ledger(
      profile: p,
      starts: starts,
      categories: [for (final c in categories) if (!c.isIncome) c],
      incomeCategories: [for (final c in categories) if (c.isIncome) c],
      taxRules: await _db.taxRules(id),
      expenses: await _db.expenses(id),
      income: await _db.income(id),
      parties: await _db.parties(id),
      holdings: await _db.holdings(id),
      today: today,
    );
    if (!keepMonth) _range = null;
    _viewIndex = keepMonth
        ? previous.clamp(0, ledger.currentIndex)
        : ledger.currentIndex;
  }

  List<(String, DbRow)> _starterIncome(Profile p, int start) => [
        for (final (i, (name, icon, color)) in starterIncome.indexed) ...() {
          final id = _uuid.v4();
          return [
            (
              'categories',
              Category(
                id: id,
                profileId: p.id,
                name: name,
                icon: icon,
                color: color,
                position: i,
                settings: const [],
                isIncome: true,
              ).toRow()
            ),
            ('budget_settings', _noBudget(start).toRow(id)),
          ];
        }()
      ];

  DbRow _monthRow(String profileId, int start) =>
      {'id': _uuid.v4(), 'profile_id': profileId, 'start': start};

  Future<void> _write(List<(String, DbRow)> rows) async {
    await _db.save(rows);
    await _open(profile.id, keepMonth: true);
    notifyListeners();
  }

  // Profiles

  Future<void> createProfile({
    required String name,
    required ProfileKind kind,
    required String currency,
    required int startDay,
    bool vatRegistered = false,
    int vatRate = defaultVatRate,
    BudgetPeriod period = BudgetPeriod.month,
    int firstMonth = 1,
    int customStart = 0,
    int customDays = 30,
  }) async {
    final start = startOnOrBefore(today, startDay);
    final p = Profile(
      id: _uuid.v4(),
      name: name,
      kind: kind,
      currency: currency,
      startDay: startDay,
      nextStart: nextOccurrence(start, startDay),
      vatRegistered: vatRegistered,
      vatRate: vatRate,
      period: period,
      firstMonth: firstMonth,
      customStart: customStart,
      customDays: customDays,
    );
    final rows = <(String, DbRow)>[
      ('profiles', p.toRow()),
      ('months', _monthRow(p.id, start)),
    ];
    for (final (i, (name, icon, color)) in starterCategories[kind]!.indexed) {
      final c = Category(
        id: _uuid.v4(),
        profileId: p.id,
        name: name,
        icon: icon,
        color: color,
        position: i,
        settings: [
          BudgetSetting(
              id: _uuid.v4(),
              fromStart: start,
              amount: 0,
              carryOver: false,
              period: period,
              days: customDays)
        ],
      );
      rows.add(('categories', c.toRow()));
      rows.add(('budget_settings', c.settings.first.toRow(c.id)));
    }
    await _db.save(rows);
    await switchProfile(p.id);
  }

  /// Amounts are stored in the currency's own units, so the currency is fixed
  /// once the profile holds any.
  bool get currencyLocked =>
      ledger.expenses.isNotEmpty ||
      ledger.income.isNotEmpty ||
      ledger.holdings.isNotEmpty ||
      ledger.taxRules.isNotEmpty ||
      [...ledger.categories, ...ledger.incomeCategories]
          .any((c) => c.settings.any((s) => s.amount != 0));

  Future<void> updateProfile(
      {required String name,
      required String currency,
      bool? vatRegistered,
      int? vatRate,
      BudgetPeriod? period,
      int? firstMonth,
      int? customStart,
      int? customDays}) async {
    final before = profile;
    await _write([
      (
        'profiles',
        before
            .copyWith(
                name: name,
                currency: currencyLocked ? null : currency,
                vatRegistered: vatRegistered,
                vatRate: vatRate,
                period: period,
                firstMonth: firstMonth,
                customStart: customStart,
                customDays: customDays)
            .toRow()
      )
    ]);
    // The period on screen may no longer exist.
    if (profile.period != before.period ||
        profile.firstMonth != before.firstMonth ||
        profile.customStart != before.customStart ||
        profile.customDays != before.customDays) {
      viewMonth(ledger.currentIndex);
    }
  }

  /// Deletes the open profile with everything in it, and opens another one.
  /// Without another, the app starts again as if it were new.
  Future<Undo> deleteProfile() async {
    final id = profile.id;
    final ids = await _db.removeProfile(id);
    _showIncome = false;
    await load();
    if (hasProfile) await _db.setSetting('active_profile', profile.id);
    return () async {
      await _db.bringBack(ids);
      await _db.setSetting('active_profile', id);
      _showIncome = false;
      await load();
    };
  }

  Future<void> setTheme(String theme) =>
      _write([('profiles', profile.copyWith(theme: theme).toRow())]);

  Future<void> setView(BudgetView view) =>
      _write([('profiles', profile.copyWith(view: view).toRow())]);

  Future<Undo> saveMonthDates(
      {required int startDay, required int nextStart}) async {
    final before = profile;
    await _write([
      (
        'profiles',
        before.copyWith(startDay: startDay, nextStart: nextStart).toRow()
      )
    ]);
    viewMonth(ledger.currentIndex);
    return () => _write([('profiles', before.toRow())]);
  }

  // Categories

  /// Adds a category, or changes [existing]. A budget applies from the current
  /// period, and past ones keep theirs.
  Future<Undo> saveCategory({
    Category? existing,
    required String name,
    required String icon,
    required int color,
    required int budget,
    required bool carryOver,
    bool isIncome = false,
  }) async {
    final income = existing?.isIncome ?? isIncome;
    final start = ledger.changeStart(existing);
    final current = existing?.settings.where((s) => s.fromStart == start).firstOrNull;
    final setting = BudgetSetting(
      id: current?.id ?? _uuid.v4(),
      fromStart: start,
      amount: budget,
      carryOver: carryOver,
      period: profile.period,
      days: profile.customDays,
    );
    final c = Category(
      id: existing?.id ?? _uuid.v4(),
      profileId: profile.id,
      name: name,
      icon: icon,
      color: color,
      position: existing?.position ??
          (income ? ledger.incomeCategories : ledger.categories)
              .fold(0, (m, c) => c.position >= m ? c.position + 1 : m),
      settings: [setting],
      isIncome: income,
    );
    await _write([
      ('categories', c.toRow()),
      ('budget_settings', setting.toRow(c.id)),
    ]);
    return () => _write([
          ('categories', existing?.toRow() ?? {...c.toRow(), 'deleted': 1}),
          (
            'budget_settings',
            current?.toRow(c.id) ?? {...setting.toRow(c.id), 'deleted': 1}
          ),
        ]);
  }

  bool canRemoveCategory(Category c) =>
      (c.isIncome ? ledger.incomeBook : ledger)
          .month(c.id, ledger.currentIndex)
          .spent ==
      0;

  /// Removes a category from the current period on. Past ones keep it.
  Future<Undo> removeCategory(Category c) async {
    await _write([('categories', c.removedAt(ledger.changeStart()).toRow())]);
    return () => _write([('categories', c.toRow())]);
  }

  // Suppliers and customers

  /// Finds a supplier or customer by name, or prepares a new one to save along
  /// with the entry that names it.
  (String?, List<(String, DbRow)>) _partyFor(PartyKind kind, String name) {
    if (name.isEmpty) return (null, const []);
    final known = findParty(kind, name);
    if (known != null) return (known.id, const []);
    final p = Party(id: _uuid.v4(), profileId: profile.id, kind: kind, name: name);
    return (p.id, [('parties', p.toRow())]);
  }

  Party? findParty(PartyKind kind, String name) => ledger.parties
      .where((p) => p.kind == kind && p.name.toLowerCase() == name.toLowerCase())
      .firstOrNull;

  Future<void> saveParty(Party party) => _write([('parties', party.toRow())]);

  // Reminders

  /// The open profile's reminders with the day each is next due, soonest first.
  /// Those that have passed come last, without a day.
  List<(Reminder, int?)> get reminders {
    final now = minuteNow;
    final list = [
      for (final r in _reminders)
        if (r.profileId == profile.id) (r, r.nextDay(today, now))
    ];
    int when((Reminder, int?) r) => (r.$2 ?? r.$1.day) * 1440 + r.$1.minute;
    return [
      ...list.where((r) => r.$2 != null).toList()
        ..sort((a, b) => when(a) - when(b)),
      ...list.where((r) => r.$2 == null).toList()
        ..sort((a, b) => when(b) - when(a)),
    ];
  }

  Future<Undo> saveReminder({
    Reminder? existing,
    required String title,
    required int day,
    required int minute,
    required Repeat repeat,
    required String note,
  }) async {
    final r = Reminder(
      id: existing?.id ?? _uuid.v4(),
      profileId: profile.id,
      title: title,
      day: day,
      minute: minute,
      repeat: repeat,
      note: note,
    );
    await _writeReminder(r.toRow());
    return () =>
        _writeReminder(existing?.toRow() ?? {...r.toRow(), 'deleted': 1});
  }

  Future<Undo> deleteReminder(Reminder r) async {
    await _writeReminder({...r.toRow(), 'deleted': 1});
    return () => _writeReminder(r.toRow());
  }

  Future<void> _writeReminder(DbRow row) async {
    await _db.save([('reminders', row)]);
    await _loadReminders();
    notifyListeners();
  }

  /// Reads every profile's reminders and hands the phone what is due in the
  /// next two years. Opening the app moves that on.
  Future<void> _loadReminders() async {
    _reminders = await _db.reminders();
    final now = minuteNow, several = profiles.length > 1;
    await notifications.schedule([
      for (final r in _reminders)
        for (final day in r.daysAfter(today, now, today + 731))
          (
            id: r.id,
            title: r.title,
            text: [
              '${longDay(day)}, ${timeText(r.minute)}',
              if (several)
                ...profiles.where((p) => p.id == r.profileId).map((p) => p.name),
              if (r.note.isNotEmpty) r.note,
            ].join(' · '),
            day: day,
            minute: r.minute,
          )
    ]);
  }

  // Entries. A party created with an entry stays when the entry is undone.

  Future<Undo> saveExpense({
    Expense? existing,
    required String categoryId,
    required int amount,
    required int day,
    required String note,
    String supplier = '',
    Vat vat = Vat.none,
  }) async {
    final (partyId, rows) = _partyFor(PartyKind.supplier, supplier);
    return _saveEntry(
        'expenses',
        existing,
        Expense(
          id: existing?.id ?? _uuid.v4(),
          profileId: profile.id,
          categoryId: categoryId,
          amount: amount,
          day: day,
          note: note,
          partyId: partyId,
          vat: vat,
        ),
        rows);
  }

  Future<Undo> saveIncome({
    Income? existing,
    required String source,
    String? categoryId,
    required int amount,
    required int day,
    required String note,
    Vat vat = Vat.none,
  }) async {
    final (partyId, rows) = _partyFor(PartyKind.customer, source);
    return _saveEntry(
        'income',
        existing,
        Income(
          id: existing?.id ?? _uuid.v4(),
          profileId: profile.id,
          amount: amount,
          day: day,
          note: note,
          partyId: partyId,
          vat: vat,
          categoryId: categoryId,
        ),
        rows);
  }

  Future<Undo> _saveEntry(String table, Entry? existing, Entry entry,
      List<(String, DbRow)> partyRows) async {
    // A period can start before the first stored month.
    final months = monthsBefore(
        firstStart: ledger.monthStarts.first,
        startDay: profile.startDay,
        day: entry.day);
    await _write([
      for (final s in months) ('months', _monthRow(profile.id, s)),
      ...partyRows,
      (table, entry.toRow()),
    ]);
    if (!viewingRange || entry.day < viewFirst || entry.day > viewLast) {
      viewMonth(ledger.monthIndexOf(entry.day));
    }
    return () => _write(
        [(table, existing?.toRow() ?? {...entry.toRow(), 'deleted': 1})]);
  }

  Future<Undo> deleteEntry(Entry e) async {
    final table = switch (e) { Expense() => 'expenses', Income() => 'income' };
    await _write([(table, {...e.toRow(), 'deleted': 1})]);
    return () => _write([(table, e.toRow())]);
  }

  // Financial years

  Future<Undo> saveFinancialYear(int first, int last) async {
    final before = profile;
    await _write([
      ('profiles', before.copyWith(yearFirst: first, yearLast: last).toRow())
    ]);
    return () => _write([('profiles', before.toRow())]);
  }

  /// Sets the tax for the financial year from [first] to [last], and for the
  /// later ones that have no rule of their own.
  Future<Undo> saveTaxRule(
      {required int first,
      required int last,
      required int exempt,
      required List<TaxBand> bands}) async {
    final existing = ledger.taxRules
        .where((r) => r.fromDay >= first && r.fromDay <= last)
        .lastOrNull;
    final rule = TaxRule(
        id: existing?.id ?? _uuid.v4(),
        profileId: profile.id,
        fromDay: first,
        exempt: exempt,
        bands: bands);
    await _write([('tax_rules', rule.toRow())]);
    return () => _write(
        [('tax_rules', existing?.toRow() ?? {...rule.toRow(), 'deleted': 1})]);
  }

  // Investments

  late Portfolio _portfolio;
  Ledger? _portfolioOf;

  /// Worked out again only when the books have changed.
  Portfolio get portfolio {
    if (_portfolioOf != ledger) {
      _portfolio = Portfolio(ledger);
      _portfolioOf = ledger;
    }
    return _portfolio;
  }

  Future<Undo> saveHolding({
    HoldingRecord? existing,
    required String categoryId,
    required HoldingKind kind,
    required int amount,
    required int day,
    required String note,
  }) async {
    // A changed value is a new look at what the investment is worth.
    final same = existing != null &&
        existing.kind == kind &&
        existing.categoryId == categoryId &&
        existing.amount == amount &&
        existing.day == day;
    final r = HoldingRecord(
      id: existing?.id ?? _uuid.v4(),
      profileId: profile.id,
      categoryId: categoryId,
      kind: kind,
      amount: amount,
      day: day,
      counted: same
          ? existing.counted
          : kind == HoldingKind.value
              ? Portfolio.flow(ledger, categoryId, (d) => d == day)
              : 0,
      note: note,
    );
    await _write([('holdings', r.toRow())]);
    return () => _write(
        [('holdings', existing?.toRow() ?? {...r.toRow(), 'deleted': 1})]);
  }

  Future<Undo> deleteHolding(HoldingRecord r) async {
    await _write([('holdings', {...r.toRow(), 'deleted': 1})]);
    return () => _write([('holdings', r.toRow())]);
  }

  // Import

  /// Adds [rows] from another app. [targets] names an existing category for a
  /// category in the file, and the others are created without a budget. Months
  /// are added for older entries. No existing month's budget changes.
  Future<Undo> importRows(
      List<ImportRow> rows, Map<String, Category> targets) async {
    final startDay = profile.startDay;
    final oldest = rows.fold(today, (d, r) => r.day < d ? r.day : d);
    final added = monthsBefore(
        firstStart: ledger.monthStarts.first, startDay: startDay, day: oldest);
    final starts = [...added, ...ledger.monthStarts];
    int monthOf(int day) => starts.lastWhere((s) => s <= day);

    final batch = <(String, DbRow)>[
      for (final s in added) ('months', _monthRow(profile.id, s)),
    ];
    final firstUse = <String, int>{}, ids = <String, String>{};
    for (final r in rows.where((r) => !r.isIncome)) {
      firstUse.update(r.category, (d) => r.day < d ? r.day : d,
          ifAbsent: () => r.day);
    }
    var position = ledger.categories
        .fold(0, (m, c) => c.position >= m ? c.position + 1 : m);
    // Several names in the file can go to one category, which then needs only
    // one start, from its oldest entry.
    final oldestFor = <String, int>{};
    for (final MapEntry(key: name, value: day) in firstUse.entries) {
      final known = targets[name];
      if (known != null) {
        ids[name] = known.id;
        oldestFor.update(known.id, (d) => day < d ? day : d, ifAbsent: () => day);
        continue;
      }
      final id = _uuid.v4();
      ids[name] = id;
      batch.add((
        'categories',
        Category(
          id: id,
          profileId: profile.id,
          name: name,
          icon: iconForName(name),
          color: position % 24,
          position: position++,
          settings: const [],
        ).toRow()
      ));
      batch.add(('budget_settings', _noBudget(monthOf(day)).toRow(id)));
    }
    for (final MapEntry(key: id, value: day) in oldestFor.entries) {
      // Makes the category part of the older months, with no budget there.
      final start = monthOf(day);
      if (start < ledger.category(id).settings.first.fromStart) {
        batch.add(('budget_settings', _noBudget(start).toRow(id)));
      }
    }
    final incomeIds = {
      for (final c in ledger.incomeCategories)
        if (c.removedFrom == null) c.name.toLowerCase(): c.id
    };
    for (final r in rows) {
      final entry = r.isIncome
          ? Income(
              id: _uuid.v4(),
              profileId: profile.id,
              amount: r.amount,
              day: r.day,
              categoryId: incomeIds[r.category.toLowerCase()],
              note: r.note.isEmpty &&
                      r.category != noCategoryName &&
                      !incomeIds.containsKey(r.category.toLowerCase())
                  ? r.category
                  : r.note)
          : Expense(
              id: _uuid.v4(),
              profileId: profile.id,
              categoryId: ids[r.category]!,
              amount: r.amount,
              day: r.day,
              note: r.note);
      batch.add((r.isIncome ? 'income' : 'expenses', entry.toRow()));
    }
    await _db.insert(batch);
    await _open(profile.id);
    notifyListeners();
    return () async {
      await _db.remove(
          [for (final (table, row) in batch) (table, row['id'] as String)]);
      await _open(profile.id);
      notifyListeners();
    };
  }

  BudgetSetting _noBudget(int fromStart) => BudgetSetting(
      id: _uuid.v4(), fromStart: fromStart, amount: 0, carryOver: false);

  // Backup

  static const _backupKind = 'budget-app-backup';

  /// Every profile as one file.
  Future<Uint8List> backup() async => utf8.encode(jsonEncode({
        'kind': _backupKind,
        'created': _clock().toIso8601String(),
        ...await _db.dump(),
      }));

  /// Notes that a backup file has left the app.
  Future<void> backedUp() async {
    await _db.setSetting('last_backup', '$today');
    notifyListeners();
  }

  Future<int?> lastBackup() async =>
      int.tryParse(await _db.setting('last_backup') ?? '');

  /// Checks a backup file, without changing anything.
  static BackupFile readBackup(Uint8List bytes) {
    try {
      final data = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if (data['kind'] != _backupKind) throw const FormatException();
      final tables = data['tables'] as Map<String, Object?>;
      final file = BackupFile(
        data,
        created: dayFromDate(DateTime.parse(data['created'] as String)),
        profiles: [
          for (final p in tables['profiles'] as List) (p as Map)['name'] as String
        ],
        entries: (tables['expenses'] as List).length +
            (tables['income'] as List).length +
            (tables['holdings'] as List? ?? const []).length,
      );
      if (file.profiles.isEmpty) throw const FormatException();
      return file;
    } catch (_) {
      throw const FormatException(
          'This is not a backup from this app, or it is damaged.');
    }
  }

  /// Replaces everything in the app with the backup. If the backup can't be
  /// opened, the app keeps what it had.
  Future<Undo> restore(BackupFile file) async {
    final before = await _db.dump();
    Future<void> replace(Map<String, Object?> data) async {
      await _db.restore(data);
      await load();
    }

    try {
      await replace(file.data);
    } on FormatException {
      rethrow;
    } catch (_) {
      await replace(before);
      throw const FormatException(
          'This backup is damaged. Nothing in the app was changed.');
    }
    return () => replace(before);
  }
}

/// A backup that has been read but not restored.
class BackupFile {
  const BackupFile(this.data,
      {required this.created, required this.profiles, required this.entries});
  final Map<String, Object?> data;
  final int created;
  final List<String> profiles;
  final int entries;
}
