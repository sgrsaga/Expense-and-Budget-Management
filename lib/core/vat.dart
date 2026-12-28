/// Sri Lanka's standard VAT rate, in hundredths of a percent. Each business
/// profile can change its own.
const defaultVatRate = 1800;

/// The VAT inside an amount. The rate is saved with every entry, so a later
/// rate change leaves old entries alone.
class Vat {
  const Vat(this.rate, this.amount);
  static const none = Vat(0, 0);

  /// VAT contained in [total], which already includes it.
  factory Vat.within(int total, int rate) =>
      Vat(rate, (total * rate * 2 + 10000 + rate) ~/ (2 * (10000 + rate)));

  /// Hundredths of a percent, or null when only the VAT amount was entered.
  final int? rate;
  final int amount;
}

/// Reads a typed percentage, such as "8" or "2.5".
int? parseRate(String text) {
  final match = RegExp(r'^(\d{1,2})(?:\.(\d{1,2}))?$').firstMatch(text.trim());
  return match == null
      ? null
      : int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
}

/// A rate as typed, such as "18" or "2.5".
String rateText(int rate) => rate % 100 == 0
    ? '${rate ~/ 100}'
    : (rate / 100).toStringAsFixed(rate % 10 == 0 ? 1 : 2);
