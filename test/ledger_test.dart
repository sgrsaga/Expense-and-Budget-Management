import 'package:budget_app/core/day.dart';
import 'package:budget_app/core/ledger.dart';
import 'package:budget_app/core/models.dart';
import 'package:budget_app/core/money.dart';
import 'package:budget_app/core/vat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('month dates', () {
    test('a start on the 25th runs to the 24th', () {
      final start = startOnOrBefore(dayOf(2027, 1, 12), 25);
      expect(start, dayOf(2026, 12, 25));
      expect(nextOccurrence(start, 25) - 1, dayOf(2027, 1, 24));
    });

    test('last day of the month follows month lengths and leap years', () {
      expect(nextOccurrence(dayOf(2027, 1, 31), lastDayOfMonth), dayOf(2027, 2, 28));
      expect(nextOccurrence(dayOf(2028, 1, 31), lastDayOfMonth), dayOf(2028, 2, 29));
    });

    test('a month that starts a few days early still runs to the usual end', () {
      expect(followingStart(dayOf(2027, 1, 22), 25), dayOf(2027, 2, 25));
      expect(followingStart(dayOf(2027, 1, 28), 25), dayOf(2027, 2, 25));
    });

    test('every missed month is opened after a long break', () {
      final r = openMonths(
          nextStart: dayOf(2027, 1, 25), startDay: 25, today: dayOf(2027, 3, 25));
      expect(r.opened,
          [dayOf(2027, 1, 25), dayOf(2027, 2, 25), dayOf(2027, 3, 25)]);
      expect(r.nextStart, dayOf(2027, 4, 25));
    });
  });

  group('budgets', () {
    final jan = dayOf(2027, 1, 1), feb = dayOf(2027, 2, 1), mar = dayOf(2027, 3, 1);
    const profileId = 'p';

    Ledger ledger(List<BudgetSetting> settings, List<(int, int)> spending,
            {int? removedFrom}) =>
        Ledger(
          profile: Profile(
              id: profileId,
              name: 'Test',
              kind: ProfileKind.personal,
              currency: 'USD',
              startDay: 1,
              nextStart: dayOf(2027, 4, 1)),
          starts: [jan, feb, mar],
          categories: [
            Category(
                id: 'c',
                profileId: profileId,
                name: 'Food',
                icon: 'basket',
                color: 0,
                position: 0,
                settings: settings,
                removedFrom: removedFrom)
          ],
          expenses: [
            for (final (day, amount) in spending)
              Expense(
                  id: '$day/$amount',
                  profileId: profileId,
                  categoryId: 'c',
                  amount: amount,
                  day: day)
          ],
        );
    BudgetSetting setting(int from, int amount, {bool carry = false}) =>
        BudgetSetting(id: '$from', fromStart: from, amount: amount, carryOver: carry);

    test('expenses are deducted, including on the first and last day', () {
      final l = ledger([setting(jan, 10000)], [(jan, 1000), (feb - 1, 500), (feb, 250)]);
      expect(l.month('c', 0).remaining, 8500);
      expect(l.month('c', 1).remaining, 9750);
    });

    test('without carry-over each month starts fresh', () {
      final l = ledger([setting(jan, 10000)], [(jan, 11500)]);
      expect(l.month('c', 0).remaining, -1500);
      expect(l.month('c', 1).available, 10000);
    });

    test('carry-over moves leftovers and overspending', () {
      final saved = ledger([setting(jan, 10000, carry: true)], [(jan, 8000)]);
      expect(saved.month('c', 1).available, 12000);
      final over = ledger([setting(jan, 10000, carry: true)], [(jan, 11500)]);
      expect(over.month('c', 1).available, 8500);
      expect(over.month('c', 2).available, 18500);
    });

    test('a budget change leaves earlier months alone', () {
      final l = ledger([setting(jan, 10000), setting(mar, 20000, carry: true)], [(feb, 1)]);
      expect(l.month('c', 1).available, 10000);
      expect(l.month('c', 2).available, 20000);
    });

    test('a zero budget only tracks spending', () {
      final m = ledger([setting(jan, 0, carry: true)], [(jan, 700)]);
      expect(m.month('c', 0).isOver, isFalse);
      expect(m.month('c', 1).carried, 0);
      expect(m.totalRemaining(0), 0);
    });

    test('a removed category stays in past months only', () {
      final l = ledger([setting(jan, 10000)], [(jan, 1)], removedFrom: feb);
      expect(l.categoriesIn(0), hasLength(1));
      expect(l.categoriesIn(1), isEmpty);
    });
  });

  test('money is parsed and shown exactly', () {
    final usd = currencyFor('USD'), jpy = currencyFor('JPY');
    expect(usd.parse('0.29'), 29);
    expect(usd.parse('1234.5'), 123450);
    expect(usd.parse('1.234'), isNull);
    expect(usd.parse('.'), isNull);
    expect(usd.format(-123456789), r'−$1,234,567.89');
    expect(usd.format(100000), r'$1,000.00');
    expect(usd.compact(100000), r'$1,000');
    expect(usd.compact(100050), r'$1,000.50');
    expect(currencyFor('LKR').format(125000), 'Rs 1,250.00');
    expect(usd.plain(-5), '-0.05');
    expect(jpy.parse('500'), 500);
    expect(jpy.format(1500), '¥1,500');
  });

  test('VAT is taken out of a total that includes it', () {
    expect(Vat.within(1180000, 1800).amount, 180000);
    expect(Vat.within(100, 1800).amount, 15);
    expect(Vat.within(999, 0).amount, 0);
    expect(parseRate('2.5'), 250);
    expect(parseRate('abc'), isNull);
    expect(rateText(250), '2.5');
    expect(rateText(1800), '18');
  });
}
