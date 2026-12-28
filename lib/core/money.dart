/// Money is held in whole minor units (cents), never in floating point.
library;

class Currency {
  const Currency(this.code, this.name, this.symbol, [this.decimals = 2]);
  final String code;
  final String name;
  final String symbol;
  final int decimals;

  /// Like [format], but leaves out the cents when there are none.
  String compact(int minor) => decimals > 0 && minor % _pow10(decimals) == 0
      ? format(minor).substring(0, format(minor).length - decimals - 1)
      : format(minor);

  /// The plain number, such as 1250.00, for spreadsheets.
  String plain(int minor) {
    final abs = minor.abs(), scale = _pow10(decimals);
    return '${minor < 0 ? '-' : ''}${abs ~/ scale}'
        '${decimals == 0 ? '' : '.${(abs % scale).toString().padLeft(decimals, '0')}'}';
  }

  String format(int minor) {
    final scale = _pow10(decimals);
    final abs = minor.abs();
    final whole = (abs ~/ scale).toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
    final rest = abs % scale;
    final fraction =
        decimals == 0 ? '' : '.${rest.toString().padLeft(decimals, '0')}';
    return '${minor < 0 ? '−' : ''}$symbol$whole$fraction';
  }

  /// Reads typed text such as "12.5". Returns null when it is not an amount.
  int? parse(String text) {
    final match = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(text.trim());
    if (match == null) return null;
    final whole = match[1]!, fraction = match[2] ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (whole.length > 11 || fraction.length > decimals) return null;
    return int.parse(whole.isEmpty ? '0' : whole) * _pow10(decimals) +
        (decimals == 0 ? 0 : int.parse(fraction.padRight(decimals, '0')));
  }

  /// The amount as plain text for an input field.
  String toInput(int minor) {
    final scale = _pow10(decimals), rest = minor % scale;
    return rest == 0
        ? '${minor ~/ scale}'
        : '${minor ~/ scale}.${rest.toString().padLeft(decimals, '0')}';
  }
}

int _pow10(int n) => n == 0 ? 1 : 10 * _pow10(n - 1);

const currencies = [
  Currency('AED', 'UAE dirham', 'AED '),
  Currency('AUD', 'Australian dollar', r'A$'),
  Currency('CAD', 'Canadian dollar', r'C$'),
  Currency('EUR', 'Euro', '€'),
  Currency('GBP', 'British pound', '£'),
  Currency('INR', 'Indian rupee', '₹'),
  Currency('JPY', 'Japanese yen', '¥', 0),
  Currency('LKR', 'Sri Lankan rupee', 'Rs '),
  Currency('SGD', 'Singapore dollar', r'S$'),
  Currency('USD', 'US dollar', r'$'),
];

/// Preselected for a new profile. The app launches in Sri Lanka first.
const defaultCurrency = 'LKR';

Currency currencyFor(String code) =>
    currencies.firstWhere((c) => c.code == code);
