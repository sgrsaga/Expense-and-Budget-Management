import 'vat.dart';

enum ProfileKind { personal, business }

const defaultTheme = 'sunshine';

typedef DbRow = Map<String, Object?>;

/// One budget with its own month dates, categories, expenses and currency.
class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.kind,
    required this.currency,
    required this.startDay,
    required this.nextStart,
    this.vatRegistered = false,
    this.vatRate = defaultVatRate,
    this.theme = defaultTheme,
  });

  final String id;
  final String name;
  final ProfileKind kind;
  final String currency;

  /// Business profiles also have income, suppliers, customers, VAT and reports.
  bool get isBusiness => kind == ProfileKind.business;

  /// 1 to 28, or [lastDayOfMonth].
  final int startDay;

  /// First day of the month after the current one. Stored, not derived, so the
  /// user can move the end of the current month on its own.
  final int nextStart;

  /// Whether this business charges and reclaims VAT. Off hides all VAT fields.
  final bool vatRegistered;

  /// Usual VAT rate in hundredths of a percent.
  final int vatRate;

  /// Key of the colours this profile is shown in.
  final String theme;

  Profile copyWith({String? name, String? currency, int? startDay, int? nextStart, bool? vatRegistered, int? vatRate, String? theme}) =>
      Profile(
        id: id,
        name: name ?? this.name,
        kind: kind,
        currency: currency ?? this.currency,
        startDay: startDay ?? this.startDay,
        nextStart: nextStart ?? this.nextStart,
        vatRegistered: vatRegistered ?? this.vatRegistered,
        vatRate: vatRate ?? this.vatRate,
        theme: theme ?? this.theme,
      );

  DbRow toRow() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'currency': currency,
        'start_day': startDay,
        'next_start': nextStart,
        'vat_registered': vatRegistered ? 1 : 0,
        'vat_rate': vatRate,
        'theme': theme,
      };

  factory Profile.fromRow(DbRow r) => Profile(
        id: r['id'] as String,
        name: r['name'] as String,
        kind: ProfileKind.values.byName(r['kind'] as String),
        currency: r['currency'] as String,
        startDay: r['start_day'] as int,
        nextStart: r['next_start'] as int,
        vatRegistered: r['vat_registered'] == 1,
        vatRate: r['vat_rate'] as int,
        theme: r['theme'] as String,
      );
}

/// A category's budget and carry-over setting from one month onwards. Keeping
/// each change means that editing a budget never rewrites past months.
class BudgetSetting {
  const BudgetSetting({
    required this.id,
    required this.fromStart,
    required this.amount,
    required this.carryOver,
  });

  final String id;

  /// Start day of the first month this applies to.
  final int fromStart;
  final int amount;

  /// Whether what is left at the end of a month moves into the next one.
  final bool carryOver;

  DbRow toRow(String categoryId) => {
        'id': id,
        'category_id': categoryId,
        'from_start': fromStart,
        'amount': amount,
        'carry_over': carryOver ? 1 : 0,
      };

  factory BudgetSetting.fromRow(DbRow r) => BudgetSetting(
        id: r['id'] as String,
        fromStart: r['from_start'] as int,
        amount: r['amount'] as int,
        carryOver: r['carry_over'] == 1,
      );
}

class Category {
  const Category({
    required this.id,
    required this.profileId,
    required this.name,
    required this.icon,
    required this.color,
    required this.position,
    required this.settings,
    this.removedFrom,
  });

  final String id;
  final String profileId;
  final String name;
  final String icon;
  final int color;
  final int position;

  /// Oldest first, never empty.
  final List<BudgetSetting> settings;

  /// Start day of the first month without this category, if it was removed.
  final int? removedFrom;

  bool visibleIn(int monthStart) =>
      settings.first.fromStart <= monthStart &&
      (removedFrom == null || monthStart < removedFrom!);

  BudgetSetting settingFor(int monthStart) => settings.lastWhere(
      (s) => s.fromStart <= monthStart,
      orElse: () => settings.first);

  Category removedAt(int monthStart) => Category(
        id: id,
        profileId: profileId,
        name: name,
        icon: icon,
        color: color,
        position: position,
        settings: settings,
        removedFrom: monthStart,
      );

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'name': name,
        'icon': icon,
        'color': color,
        'position': position,
        'removed_from': removedFrom,
      };

  factory Category.fromRow(DbRow r, List<BudgetSetting> settings) => Category(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        name: r['name'] as String,
        icon: r['icon'] as String,
        color: r['color'] as int,
        position: r['position'] as int,
        settings: settings,
        removedFrom: r['removed_from'] as int?,
      );
}

enum PartyKind { supplier, customer }

/// Someone the business pays or is paid by. A customer can also be a source of
/// income such as "Shop sales".
class Party {
  const Party({
    required this.id,
    required this.profileId,
    required this.kind,
    required this.name,
    this.tin = '',
  });

  final String id;
  final String profileId;
  final PartyKind kind;
  final String name;

  /// Taxpayer identification number, if known.
  final String tin;

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'kind': kind.name,
        'name': name,
        'tin': tin,
      };

  factory Party.fromRow(DbRow r) => Party(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        kind: PartyKind.values.byName(r['kind'] as String),
        name: r['name'] as String,
        tin: r['tin'] as String,
      );
}

/// Money in or out on one day.
sealed class Entry {
  const Entry({
    required this.id,
    required this.profileId,
    required this.amount,
    required this.day,
    this.note = '',
    this.partyId,
    this.vat = Vat.none,
  });

  final String id;
  final String profileId;

  /// The full amount paid or received, including any VAT.
  final int amount;
  final int day;
  final String note;
  final String? partyId;
  final Vat vat;

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'amount': amount,
        'day': day,
        'note': note,
        'party_id': partyId,
        'vat_rate': vat.rate,
        'vat_amount': vat.amount,
      };
}

Vat _vatFrom(DbRow r) =>
    Vat(r['vat_rate'] as int?, r['vat_amount'] as int);

class Expense extends Entry {
  const Expense({
    required super.id,
    required super.profileId,
    required this.categoryId,
    required super.amount,
    required super.day,
    super.note,
    super.partyId,
    super.vat,
  });

  final String categoryId;

  @override
  DbRow toRow() => {...super.toRow(), 'category_id': categoryId};

  factory Expense.fromRow(DbRow r) => Expense(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        categoryId: r['category_id'] as String,
        amount: r['amount'] as int,
        day: r['day'] as int,
        note: r['note'] as String,
        partyId: r['party_id'] as String?,
        vat: _vatFrom(r),
      );
}

/// Money received. It never changes a category's budget.
class Income extends Entry {
  const Income({
    required super.id,
    required super.profileId,
    required super.amount,
    required super.day,
    super.note,
    super.partyId,
    super.vat,
  });

  factory Income.fromRow(DbRow r) => Income(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        amount: r['amount'] as int,
        day: r['day'] as int,
        note: r['note'] as String,
        partyId: r['party_id'] as String?,
        vat: _vatFrom(r),
      );
}
