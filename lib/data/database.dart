import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/models.dart';
import '../core/portfolio.dart';
import '../core/reminder.dart';
import '../core/tax.dart';

/// SQLite storage on the phone. Every record has a unique ID and a change time,
/// and deleting only marks a record, so that sync can be added later.
class AppDatabase {
  AppDatabase._(this._db);
  final Database _db;

  static Future<AppDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), 'budget.db'),
      options: OpenDatabaseOptions(
          version: _version, onCreate: _create, onUpgrade: _upgrade),
    );
    return AppDatabase._(db);
  }

  static const _theme = "theme TEXT NOT NULL DEFAULT '$defaultTheme'";

  static const _period = 'period_months INTEGER NOT NULL DEFAULT 1';
  static const _firstMonth = 'first_month INTEGER NOT NULL DEFAULT 1';
  static const _months = 'months INTEGER NOT NULL DEFAULT 1';

  static const _custom = [
    'custom_start INTEGER NOT NULL DEFAULT 0',
    'custom_days INTEGER NOT NULL DEFAULT 30',
    "budget_view TEXT NOT NULL DEFAULT 'jars'",
  ];
  static const _meta =
      'updated_at INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0';
  static const _reminders = 'CREATE TABLE reminders (id TEXT PRIMARY KEY, '
      'profile_id TEXT NOT NULL REFERENCES profiles(id), title TEXT NOT NULL, '
      'day INTEGER NOT NULL, minute INTEGER NOT NULL, repeat TEXT NOT NULL, '
      'note TEXT NOT NULL, $_meta)';
  static const _holdings = 'CREATE TABLE holdings (id TEXT PRIMARY KEY, '
      'profile_id TEXT NOT NULL REFERENCES profiles(id), '
      'category_id TEXT NOT NULL REFERENCES categories(id), kind TEXT NOT NULL, '
      'amount INTEGER NOT NULL, day INTEGER NOT NULL, counted INTEGER NOT NULL, '
      'note TEXT NOT NULL, $_meta)';
  static const _isIncome = 'is_income INTEGER NOT NULL DEFAULT 0';
  static const _incomeCategory = 'category_id TEXT REFERENCES categories(id)';
  static const _year = [
    'year_first INTEGER NOT NULL DEFAULT 0',
    'year_last INTEGER NOT NULL DEFAULT 0',
  ];
  static const _taxRules = 'CREATE TABLE tax_rules (id TEXT PRIMARY KEY, '
      'profile_id TEXT NOT NULL REFERENCES profiles(id), '
      'from_day INTEGER NOT NULL, exempt INTEGER NOT NULL, '
      'bands TEXT NOT NULL, $_meta)';
  static const _days = 'days INTEGER NOT NULL DEFAULT 30';

  static Future<void> _upgrade(Database db, int from, int to) async {
    if (from < 2) await db.execute('ALTER TABLE profiles ADD COLUMN $_theme');
    if (from < 3) {
      await db.execute('ALTER TABLE profiles ADD COLUMN $_period');
      await db.execute('ALTER TABLE profiles ADD COLUMN $_firstMonth');
      await db.execute('ALTER TABLE budget_settings ADD COLUMN $_months');
    }
    if (from < 4) {
      for (final column in _custom) {
        await db.execute('ALTER TABLE profiles ADD COLUMN $column');
      }
      await db.execute('ALTER TABLE budget_settings ADD COLUMN $_days');
    }
    if (from < 5) await db.execute(_reminders);
    if (from < 6) await db.execute(_holdings);
    if (from < 7) {
      await db.execute('ALTER TABLE categories ADD COLUMN $_isIncome');
      await db.execute('ALTER TABLE income ADD COLUMN $_incomeCategory');
      for (final column in _year) {
        await db.execute('ALTER TABLE profiles ADD COLUMN $column');
      }
      await db.execute(_taxRules);
    }
  }

  static Future<void> _create(Database db, int version) async {
    const entry = 'amount INTEGER NOT NULL, day INTEGER NOT NULL, note TEXT NOT NULL, '
        'party_id TEXT REFERENCES parties(id), vat_rate INTEGER, vat_amount INTEGER NOT NULL';
    const meta = _meta;
    await db.execute('CREATE TABLE profiles (id TEXT PRIMARY KEY, name TEXT NOT NULL, '
        'kind TEXT NOT NULL, currency TEXT NOT NULL, start_day INTEGER NOT NULL, '
        'next_start INTEGER NOT NULL, vat_registered INTEGER NOT NULL, '
        'vat_rate INTEGER NOT NULL, $_theme, $_period, $_firstMonth, ${_custom.join(', ')}, ${_year.join(', ')}, $meta)');
    await db.execute('CREATE TABLE parties (id TEXT PRIMARY KEY, '
        'profile_id TEXT NOT NULL REFERENCES profiles(id), kind TEXT NOT NULL, '
        'name TEXT NOT NULL, tin TEXT NOT NULL, $meta)');
    await db.execute('CREATE TABLE months (id TEXT PRIMARY KEY, '
        'profile_id TEXT NOT NULL REFERENCES profiles(id), start INTEGER NOT NULL, $meta)');
    await db.execute('CREATE TABLE categories (id TEXT PRIMARY KEY, '
        'profile_id TEXT NOT NULL REFERENCES profiles(id), name TEXT NOT NULL, '
        'icon TEXT NOT NULL, color INTEGER NOT NULL, position INTEGER NOT NULL, '
        'removed_from INTEGER, $_isIncome, $meta)');
    await db.execute('CREATE TABLE budget_settings (id TEXT PRIMARY KEY, '
        'category_id TEXT NOT NULL REFERENCES categories(id), from_start INTEGER NOT NULL, '
        'amount INTEGER NOT NULL, carry_over INTEGER NOT NULL, $_months, $_days, $meta)');
    await db.execute('CREATE TABLE expenses (id TEXT PRIMARY KEY, '
        'profile_id TEXT NOT NULL REFERENCES profiles(id), '
        'category_id TEXT NOT NULL REFERENCES categories(id), $entry, $meta)');
    await db.execute('CREATE TABLE income (id TEXT PRIMARY KEY, '
        'profile_id TEXT NOT NULL REFERENCES profiles(id), $entry, $_incomeCategory, $meta)');
    await db.execute(_reminders);
    await db.execute(_holdings);
    await db.execute(_taxRules);
    await db.execute('CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT)');
    await db.execute('CREATE INDEX expenses_by_day ON expenses (profile_id, day)');
  }

  /// Writes all [rows] (table name and row) together, or none of them.
  Future<void> save(List<(String, DbRow)> rows) => _db.transaction((tx) async {
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final (table, row) in rows) {
          final values = {'deleted': 0, ...row, 'updated_at': now};
          final changed = await tx
              .update(table, values, where: 'id = ?', whereArgs: [row['id']]);
          if (changed == 0) await tx.insert(table, values);
        }
      });

  /// Adds many new [rows] together, or none of them.
  Future<void> insert(List<(String, DbRow)> rows) => _db.transaction((tx) async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final batch = tx.batch();
        for (final (table, row) in rows) {
          batch.insert(table, {'deleted': 0, ...row, 'updated_at': now});
        }
        await batch.commit(noResult: true);
      });

  /// Marks many records as deleted together.
  Future<void> remove(List<(String, String)> ids) => _mark(ids, deleted: 1);

  Future<void> _mark(List<(String, String)> ids, {required int deleted}) =>
      _db.transaction((tx) async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final batch = tx.batch();
        for (final (table, id) in ids) {
          batch.update(table, {'deleted': deleted, 'updated_at': now},
              where: 'id = ?', whereArgs: [id]);
        }
        await batch.commit(noResult: true);
      });

  /// Marks a profile and everything in it as deleted, so that backups leave
  /// it out too. Returns the records, for [bringBack].
  Future<List<(String, String)>> removeProfile(String id) async {
    final ids = <(String, String)>[
      for (final t in _tables)
        for (final r in await _db.query(t,
            columns: ['id'],
            where: 'deleted = 0 AND ${switch (t) {
              'profiles' => 'id = ?',
              'budget_settings' =>
                'category_id IN (SELECT id FROM categories WHERE profile_id = ?)',
              _ => 'profile_id = ?',
            }}',
            whereArgs: [id]))
          (t, r['id'] as String)
    ];
    await remove(ids);
    return ids;
  }

  Future<void> bringBack(List<(String, String)> ids) => _mark(ids, deleted: 0);

  static const _version = 7;
  static const _tables = [
    'profiles', 'parties', 'months', 'categories', 'budget_settings', //
    'expenses', 'income', 'reminders', 'holdings', 'tax_rules',
  ];

  /// Every record that isn't deleted, for a backup file. The app lock stays
  /// out, because a PIN belongs to one phone.
  Future<Map<String, Object?>> dump() => _db.transaction((tx) async => {
        'schema': _version,
        'active_profile': (await tx.query('app_settings',
                where: "key = 'active_profile'"))
            .firstOrNull?['value'],
        'tables': {
          for (final t in _tables) t: await tx.query(t, where: 'deleted = 0')
        },
      });

  /// Replaces every record with those of a [dump], or changes nothing if one
  /// can't be stored.
  Future<void> restore(Map<String, Object?> dump) async {
    if ((dump['schema'] as int) > _version) {
      throw const FormatException(
          'This backup is from a newer version of the app. Update the app first.');
    }
    final tables = dump['tables'] as Map<String, Object?>;
    await _db.transaction((tx) async {
      for (final t in _tables.reversed) {
        await tx.delete(t);
      }
      final batch = tx.batch();
      for (final t in _tables) {
        final columns = {
          for (final c in await tx.rawQuery('PRAGMA table_info($t)')) c['name']
        };
        // Older backups were made before some of the tables.
        final rows = const {'reminders', 'holdings', 'tax_rules'}.contains(t)
            ? tables[t] ?? const []
            : tables[t];
        for (final row in rows as List) {
          batch.insert(t, {
            for (final MapEntry(:key, :value) in (row as Map).entries)
              if (columns.contains(key)) key as String: value
          });
        }
      }
      batch.insert('app_settings',
          {'key': 'active_profile', 'value': dump['active_profile']},
          conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    });
  }

  Future<List<Profile>> profiles() async => [
        for (final r in await _db.query('profiles',
            where: 'deleted = 0', orderBy: 'rowid'))
          Profile.fromRow(r)
      ];

  Future<List<int>> monthStarts(String profileId) async => [
        for (final r in await _db.query('months',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'start'))
          r['start'] as int
      ];

  Future<List<Category>> categories(String profileId) async {
    final settings = <String, List<BudgetSetting>>{};
    for (final r in await _db.rawQuery(
        'SELECT s.* FROM budget_settings s JOIN categories c ON c.id = s.category_id '
        'WHERE s.deleted = 0 AND c.profile_id = ? ORDER BY s.from_start',
        [profileId])) {
      (settings[r['category_id'] as String] ??= []).add(BudgetSetting.fromRow(r));
    }
    return [
      for (final r in await _db.query('categories',
          where: 'deleted = 0 AND profile_id = ?',
          whereArgs: [profileId],
          orderBy: 'position'))
        if (settings[r['id']] case final s?) Category.fromRow(r, s)
    ];
  }

  Future<List<Expense>> expenses(String profileId) async => [
        for (final r in await _db.query('expenses',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'day, rowid'))
          Expense.fromRow(r)
      ];

  Future<List<Income>> income(String profileId) async => [
        for (final r in await _db.query('income',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'day, rowid'))
          Income.fromRow(r)
      ];

  Future<List<HoldingRecord>> holdings(String profileId) async => [
        for (final r in await _db.query('holdings',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'day, rowid'))
          HoldingRecord.fromRow(r)
      ];

  Future<List<TaxRule>> taxRules(String profileId) async => [
        for (final r in await _db.query('tax_rules',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'from_day'))
          TaxRule.fromRow(r)
      ];

  Future<List<Party>> parties(String profileId) async => [
        for (final r in await _db.query('parties',
            where: 'deleted = 0 AND profile_id = ?',
            whereArgs: [profileId],
            orderBy: 'name COLLATE NOCASE'))
          Party.fromRow(r)
      ];

  /// The reminders of every profile.
  Future<List<Reminder>> reminders() async => [
        for (final r in await _db.query('reminders',
            where: 'deleted = 0', orderBy: 'day, minute, rowid'))
          Reminder.fromRow(r)
      ];

  Future<String?> setting(String key) async {
    final rows =
        await _db.query('app_settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String? value) => _db.insert(
      'app_settings', {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> close() => _db.close();
}
