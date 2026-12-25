import '../errors/pdf_amount_exception.dart';

/// A currency, and how many decimals its amounts have.
final class PdfCurrency {
  /// [sign] is what stands after an amount, such as `د.ع`. Without it, that is
  /// the [code].
  const PdfCurrency(this.code, {this.decimals = 2, String? sign})
    : assert(decimals >= 0, 'must not be negative'),
      sign = sign ?? code;

  static const PdfCurrency iqd = PdfCurrency('IQD', decimals: 0);
  static const PdfCurrency usd = PdfCurrency('USD');

  final String code;
  final int decimals;
  final String sign;

  @override
  bool operator ==(Object other) =>
      other is PdfCurrency &&
      other.code == code &&
      other.decimals == decimals &&
      other.sign == sign;

  @override
  int get hashCode => Object.hash(code, decimals, sign);
}

/// An exact amount of money.
///
/// ```dart
/// PdfAmount('1250000', PdfCurrency.iqd).withSign // 1,250,000 IQD
/// PdfAmount('99.5', PdfCurrency.usd).text        // 99.50
/// ```
final class PdfAmount {
  /// [text] has digits 0-9, a point before the decimals, and a minus before
  /// them all if it is below zero. It has no commas.
  ///
  /// Throws a [PdfAmountException] for anything else, and for more decimals
  /// than the [currency] has, unless they are zeros.
  factory PdfAmount(String text, PdfCurrency currency) {
    final (:isNegative, :whole, :decimals) = _partsOf(text);
    final wanted = currency.decimals;
    final kept = decimals.padRight(wanted, '0');
    if (kept.substring(wanted).contains(RegExp('[1-9]'))) {
      throw PdfAmountException(PdfAmountError.tooManyDecimals, text);
    }
    final units = BigInt.parse('$whole${kept.substring(0, wanted)}');
    return PdfAmount.ofUnits(isNegative ? -units : units, currency);
  }

  /// An amount of the smallest units of the [currency]: `1250` is 12.50 USD.
  const PdfAmount.ofUnits(this.units, this.currency);

  final BigInt units;
  final PdfCurrency currency;

  /// With commas and all decimals of the currency.
  String get text {
    final places = currency.decimals;
    final digits = units.abs().toString().padLeft(places + 1, '0');
    final point = digits.length - places;
    return _written(
      isNegative: units.isNegative,
      whole: digits.substring(0, point),
      decimals: digits.substring(point),
    );
  }

  /// The [text], and the sign of the currency after it.
  String get withSign => '$text ${currency.sign}';

  @override
  bool operator ==(Object other) =>
      other is PdfAmount && other.units == units && other.currency == currency;

  @override
  int get hashCode => Object.hash(units, currency);

  @override
  String toString() => withSign;
}

/// A number that is no amount, such as a quantity, with commas and the decimals
/// it came with. Throws a [PdfAmountException] for what is no number.
String numberText(String text) {
  final (:isNegative, :whole, :decimals) = _partsOf(text);
  return _written(isNegative: isNegative, whole: whole, decimals: decimals);
}

final RegExp _number = RegExp(r'^(-?)([0-9]+)(?:\.([0-9]+))?$');

({bool isNegative, String whole, String decimals}) _partsOf(String text) {
  final match = _number.firstMatch(text);
  if (match == null) throw PdfAmountException(PdfAmountError.notANumber, text);
  return (
    isNegative: match[1] == '-' && text.contains(RegExp('[1-9]')),
    whole: match[2]!.replaceFirst(RegExp(r'^0+(?=[0-9])'), ''),
    decimals: match[3] ?? '',
  );
}

String _written({
  required bool isNegative,
  required String whole,
  required String decimals,
}) {
  final grouped = whole.replaceAll(RegExp(r'\B(?=(?:[0-9]{3})+$)'), ',');
  final number = decimals.isEmpty ? grouped : '$grouped.$decimals';
  // Without the marks, the minus would stand at the right in an Arabic line.
  return isNegative ? '\u2066-$number\u2069' : number;
}
