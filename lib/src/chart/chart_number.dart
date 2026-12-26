import '../report/pdf_amount.dart';

/// A value of a chart: exact in its text, and near enough to draw.
final class ChartNumber {
  /// [text] is as an amount is: digits 0-9, a point, and a minus in front.
  factory ChartNumber(String text) {
    final written = numberText(text);
    final point = text.indexOf('.');
    return ChartNumber._(
      written,
      BigInt.parse(text.replaceFirst('.', '')),
      point < 0 ? 0 : text.length - point - 1,
      double.parse(text),
    );
  }

  const ChartNumber._(this.text, this._digits, this._decimals, this.value);

  /// With commas.
  final String text;
  final BigInt _digits;
  final int _decimals;
  final double value;

  bool get isWhole => _decimals == 0;

  static List<ChartNumber?> all(List<String?> texts) => <ChartNumber?>[
    for (final text in texts) text == null ? null : ChartNumber(text),
  ];
}

/// How many hundredths of the whole each of [numbers] is, none below zero. They
/// are 100 together: the ones that lose the most by rounding get what is left.
List<int> percentsOf(List<ChartNumber?> numbers) {
  final decimals = numbers.fold(
    0,
    (most, number) =>
        number != null && number._decimals > most ? number._decimals : most,
  );
  final units = <BigInt>[
    for (final number in numbers)
      number == null
          ? BigInt.zero
          : number._digits * BigInt.from(10).pow(decimals - number._decimals),
  ];
  final sum = units.fold(BigInt.zero, (sum, unit) => sum + unit);
  if (sum == BigInt.zero) return List<int>.filled(numbers.length, 0);
  final hundred = BigInt.from(100);
  final percents = <int>[
    for (final unit in units) (unit * hundred ~/ sum).toInt(),
  ];
  final byLoss = List<int>.generate(units.length, (i) => i)
    ..sort((a, b) {
      final order = (units[b] * hundred % sum).compareTo(
        units[a] * hundred % sum,
      );
      return order != 0 ? order : a.compareTo(b);
    });
  final left = 100 - percents.fold<int>(0, (sum, percent) => sum + percent);
  for (final i in byLoss.take(left)) {
    percents[i]++;
  }
  return percents;
}

/// [percent] of a part that is there: never a zero.
String percentText(int percent) => percent == 0 ? '<1%' : '$percent%';
