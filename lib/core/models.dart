import 'cycle.dart';
import 'vat.dart';

/// The names are stored, so never rename one.
enum ProfileKind { personal, business, investment }

const defaultTheme = 'sunshine';

/// Ways to show the categories on the Budget screen. The names are stored, so
/// never rename one.
enum BudgetView { jars, bars, columns, heatMap, pie }

typedef DbRow = Map<String, Object?>;

/// What a profile calls its amounts. An investment budget is a target to
/// reach, so its words differ from those for a limit on spending.
class Words {
  const Words._({
    required this.expense,
    required this.expenses,
    required this.title,
    required this.spent,
    required this.on,
    required this.spending,
    required this.left,
    required this.leftOf,
    required this.over,
    required this.overOf,
    required this.budget,
  });

  static const forSpending = Words._(
    expense: 'expense',
    expenses: 'expenses',
    title: 'Expense',
    spent: 'spent',
    on: 'on',
    spending: 'spending',
    left: 'left',
    leftOf: 'left of',
    over: 'over',
    overOf: 'over the budget of',
    budget: 'budget',
  );
  static const forInvesting = Words._(
    expense: 'investment',
    expenses: 'investments',
    title: 'Investment',
    spent: 'invested',
    on: 'in',
    spending: 'investing',
    left: 'to go',
    leftOf: 'to go of',
    over: 'extra',
    overOf: 'above the target of',
    budget: 'target',
  );

  static const forIncome = Words._(
    expense: 'income',
    expenses: 'income',
    title: 'Income',
    spent: 'received',
    on: 'from',
    spending: 'income',
    left: 'to go',
    leftOf: 'to go of',
    over: 'extra',
    overOf: 'above the target of',
    budget: 'target',
  );

  final String expense;
  final String expenses;
  final String title;
  final String spent;

  /// As in "spent on" and "invested in".
  final String on;
  final String spending;
  final String left;
  final String leftOf;
  final String over;
  final String overOf;
  final String budget;

  static String capital(String s) => s[0].toUpperCase() + s.substring(1);
}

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
    this.period = BudgetPeriod.month,
    this.firstMonth = 1,
    this.customStart = 0,
    this.customDays = 30,
    this.view = BudgetView.jars,
    this.yearFirst = 0,
    this.yearLast = 0,
  });

  final String id;
  final String name;
  final ProfileKind kind;
  final String currency;

  /// Business profiles also have income, suppliers, customers, VAT and reports.
  bool get isBusiness => kind == ProfileKind.business;
  bool get isInvestment => kind == ProfileKind.investment;
  Words get words => isInvestment ? Words.forInvesting : Words.forSpending;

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

  /// How long each budget lasts.
  final BudgetPeriod period;

  /// The calendar month, 1 to 12, in which a period longer than a month starts.
  final int firstMonth;

  /// First day and length of the custom dates the user chose. Periods of the
  /// same length follow, and come before.
  final int customStart;
  final int customDays;

  /// How the Budget screen shows the categories.
  final BudgetView view;

  /// The dates the user set for one financial year, or 0 for the usual ones.
  final int yearFirst;
  final int yearLast;

  /// First day of the custom period that [day] is in.
  int customStartOf(int day) =>
      customStart + ((day - customStart) / customDays).floor() * customDays;

  Cycle get cycle => Cycle(period, firstMonth, startDay);

  Profile copyWith({String? name, String? currency, int? startDay, int? nextStart, bool? vatRegistered, int? vatRate, String? theme, BudgetPeriod? period, int? firstMonth, int? customStart, int? customDays, BudgetView? view, int? yearFirst, int? yearLast}) =>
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
        period: period ?? this.period,
        firstMonth: firstMonth ?? this.firstMonth,
        customStart: customStart ?? this.customStart,
        customDays: customDays ?? this.customDays,
        view: view ?? this.view,
        yearFirst: yearFirst ?? this.yearFirst,
        yearLast: yearLast ?? this.yearLast,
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
        'period_months': period.months,
        'first_month': firstMonth,
        'custom_start': customStart,
        'custom_days': customDays,
        'budget_view': view.name,
        'year_first': yearFirst,
        'year_last': yearLast,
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
        period: BudgetPeriod.of(r['period_months'] as int),
        firstMonth: r['first_month'] as int,
        customStart: r['custom_start'] as int,
        customDays: r['custom_days'] as int,
        view: BudgetView.values.asNameMap()[r['budget_view']] ??
            BudgetView.jars,
        yearFirst: r['year_first'] as int,
        yearLast: r['year_last'] as int,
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
    this.period = BudgetPeriod.month,
    this.days = 30,
  });

  final String id;

  /// Start day of the first month or custom period this applies to.
  final int fromStart;
  final int amount;

  /// What the amount was entered for. It is converted if the profile's budgets
  /// now last longer or shorter.
  final BudgetPeriod period;

  /// Length of the custom period that the amount was entered for.
  final int days;

  /// The amount for one budget period of [p].
  int amountFor(Profile p) {
    final from = period.span(days), to = p.period.span(p.customDays);
    return from == to ? amount : (amount * to / from).round();
  }

  /// Whether what is left at the end of a period moves into the next one.
  final bool carryOver;

  DbRow toRow(String categoryId) => {
        'id': id,
        'category_id': categoryId,
        'from_start': fromStart,
        'amount': amount,
        'carry_over': carryOver ? 1 : 0,
        'months': period.months,
        'days': days,
      };

  factory BudgetSetting.fromRow(DbRow r) => BudgetSetting(
        id: r['id'] as String,
        fromStart: r['from_start'] as int,
        amount: r['amount'] as int,
        carryOver: r['carry_over'] == 1,
        period: BudgetPeriod.of(r['months'] as int),
        days: r['days'] as int,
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
    this.isIncome = false,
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

  /// Whether it groups money that comes in, such as Sales.
  final bool isIncome;

  bool visibleIn(int monthStart) =>
      settings.first.fromStart <= monthStart &&
      (removedFrom == null || monthStart < removedFrom!);

  BudgetSetting settingFor(int monthStart) => settings.lastWhere(
      (s) => s.fromStart <= monthStart,
      orElse: () => settings.first);

  /// The last day in use between two days, or null if there is none.
  int? lastUseIn(int first, int last) {
    final removed = removedFrom;
    final day = removed != null && removed <= last ? removed - 1 : last;
    return day < first || day < settings.first.fromStart ? null : day;
  }

  Category removedAt(int monthStart) => Category(
        id: id,
        profileId: profileId,
        name: name,
        icon: icon,
        color: color,
        position: position,
        settings: settings,
        removedFrom: monthStart,
        isIncome: isIncome,
      );

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'name': name,
        'icon': icon,
        'color': color,
        'position': position,
        'removed_from': removedFrom,
        'is_income': isIncome ? 1 : 0,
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
        isIncome: r['is_income'] == 1,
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

/// Money received. It never changes the budget of a category for spending.
class Income extends Entry {
  const Income({
    required super.id,
    required super.profileId,
    required super.amount,
    required super.day,
    super.note,
    super.partyId,
    super.vat,
    this.categoryId,
  });

  /// Null for income from before there were income categories.
  final String? categoryId;

  @override
  DbRow toRow() => {...super.toRow(), 'category_id': categoryId};

  factory Income.fromRow(DbRow r) => Income(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        amount: r['amount'] as int,
        day: r['day'] as int,
        note: r['note'] as String,
        partyId: r['party_id'] as String?,
        vat: _vatFrom(r),
        categoryId: r['category_id'] as String?,
      );
}
