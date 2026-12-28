import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:uuid/uuid.dart';

import '../core/day.dart';
import '../core/ledger.dart';
import '../core/models.dart';
import '../core/money.dart';
import '../core/sheet_import.dart';
import '../core/starter_categories.dart';
import '../core/vat.dart';
import '../data/database.dart';

typedef Undo = Future<void> Function();

/// Holds the open profile and the month on screen, and saves every change.
class AppState extends ChangeNotifier {
  AppState(this._db, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  List<Profile> profiles = [];
  Ledger? _ledger;
  int _viewIndex = 0;
  (int, int)? _range;

  String newId() => _uuid.v4();

  int get today => dayFromDate(_clock());
  bool get hasProfile => _ledger != null;
  Ledger get ledger => _ledger!;
  Profile get profile => ledger.profile;
  Currency get currency => currencyFor(profile.currency);
  String money(int minor) => currency.format(minor);
  String compact(int minor) => currency.compact(minor);

  int get viewIndex => _viewIndex;
  bool get viewingCurrent =>
      _range == null && _viewIndex == ledger.currentIndex;

  /// Whether the user chose their own dates instead of a budget month.
  bool get viewingRange => _range != null;
  int get viewFirst => _range?.$1 ?? ledger.firstDay(_viewIndex);
  int get viewLast => _range?.$2 ?? ledger.lastDay(_viewIndex);

  /// Shows any dates. A whole budget month opens as that month, with its budget.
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

  Future<void> load() async {
    profiles = await _db.profiles();
    if (profiles.isEmpty) _ledger = null;
    if (profiles.isNotEmpty) {
      final saved = await _db.setting('active_profile');
      await _open(profiles.any((p) => p.id == saved) ? saved! : profiles.first.id);
    }
    notifyListeners();
  }

  /// Opens a new budget month if one has begun, such as when the app returns
  /// to the screen after midnight.
  Future<void> refreshDate() async {
    if (!hasProfile) return;
    if (profile.nextStart <= today) await _open(profile.id);
    notifyListeners();
  }

  Future<void> switchProfile(String id) async {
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
    _ledger = Ledger(
      profile: p,
      starts: await _db.monthStarts(id),
      categories: await _db.categories(id),
      expenses: await _db.expenses(id),
      income: await _db.income(id),
      parties: await _db.parties(id),
    );
    if (!keepMonth) _range = null;
    _viewIndex = keepMonth
        ? previous.clamp(0, ledger.currentIndex)
        : ledger.currentIndex;
  }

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
              id: _uuid.v4(), fromStart: start, amount: 0, carryOver: false)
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
      ledger.categories.any((c) => c.settings.any((s) => s.amount != 0));

  Future<void> updateProfile(
          {required String name,
          required String currency,
          bool? vatRegistered,
          int? vatRate}) =>
      _write([
        (
          'profiles',
          profile
              .copyWith(
                  name: name,
                  currency: currencyLocked ? null : currency,
                  vatRegistered: vatRegistered,
                  vatRate: vatRate)
              .toRow()
        )
      ]);

  Future<void> setTheme(String theme) =>
      _write([('profiles', profile.copyWith(theme: theme).toRow())]);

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
  /// month, and past months keep theirs.
  Future<Undo> saveCategory({
    Category? existing,
    required String name,
    required String icon,
    required int color,
    required int budget,
    required bool carryOver,
  }) async {
    final start = ledger.starts.last;
    final current = existing?.settings.where((s) => s.fromStart == start).firstOrNull;
    final setting = BudgetSetting(
      id: current?.id ?? _uuid.v4(),
      fromStart: start,
      amount: budget,
      carryOver: carryOver,
    );
    final c = Category(
      id: existing?.id ?? _uuid.v4(),
      profileId: profile.id,
      name: name,
      icon: icon,
      color: color,
      position: existing?.position ??
          ledger.categories.fold(0, (m, c) => c.position >= m ? c.position + 1 : m),
      settings: [setting],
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
      ledger.month(c.id, ledger.currentIndex).spent == 0;

  /// Removes a category from the current month on. Past months keep it.
  Future<Undo> removeCategory(Category c) async {
    await _write([('categories', c.removedAt(ledger.starts.last).toRow())]);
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
        ),
        rows);
  }

  Future<Undo> _saveEntry(String table, Entry? existing, Entry entry,
      List<(String, DbRow)> partyRows) async {
    await _write([...partyRows, (table, entry.toRow())]);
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

  // Import

  /// Adds [rows] from another app. [targets] names an existing category for a
  /// category in the file, and the others are created without a budget. Months
  /// are added for older entries. No existing month's budget changes.
  Future<Undo> importRows(
      List<ImportRow> rows, Map<String, Category> targets) async {
    final startDay = profile.startDay;
    final oldest = rows.fold(today, (d, r) => r.day < d ? r.day : d);
    final added = monthsBefore(
        firstStart: ledger.starts.first, startDay: startDay, day: oldest);
    final starts = [...added, ...ledger.starts];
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
    for (final r in rows) {
      final entry = r.isIncome
          ? Income(
              id: _uuid.v4(),
              profileId: profile.id,
              amount: r.amount,
              day: r.day,
              note: r.note.isEmpty && r.category != noCategoryName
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
            (tables['income'] as List).length,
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
