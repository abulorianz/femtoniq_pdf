import 'dart:math';

import '../report/pdf_amount.dart';

/// The round numbers along an axis.
final class ChartScale {
  /// Takes in [least] and [most], in about [steps] steps. With [isWhole], none
  /// is smaller than 1.
  factory ChartScale(
    double least,
    double most, {
    required int steps,
    bool isWhole = false,
  }) {
    final range = most > least ? most - least : max(1.0, most.abs());
    final wanted = range / max(1, steps);
    for (var power = isWhole ? 0 : -15; power < 300; power++) {
      for (final (digits, down) in const <(int, int)>[
        (1, 0),
        (2, 0),
        (25, 1),
        (5, 0),
      ]) {
        if (isWhole && power - down < 0) continue;
        final step = double.parse('${digits}e${power - down}');
        if (step < wanted) continue;
        final first = (least / step + 1e-9).floor();
        var last = (most / step - 1e-9).ceil();
        if (last <= first) last = first + 1;
        return ChartScale._(first, last, step, digits, power - down);
      }
    }
    throw ArgumentError.value(most, 'values', 'are too large to draw');
  }

  /// From 0 to 100 hundredths.
  const ChartScale.percents()
    : _first = 0,
      _last = 4,
      _step = 25,
      _digits = 25,
      _power = 0;

  const ChartScale._(
    this._first,
    this._last,
    this._step,
    this._digits,
    this._power,
  );

  final int _first;
  final int _last;
  final double _step;
  final int _digits;
  final int _power;

  double get start => _first * _step;
  double get end => _last * _step;

  /// Each round number, and its text.
  List<({double value, String text})> get marks =>
      <({double value, String text})>[
        for (var i = _first; i <= _last; i++)
          (value: i * _step, text: _text(i)),
      ];

  String _text(int count) {
    final digits = '${(count * _digits).abs()}';
    final String text;
    if (_power >= 0) {
      text = digits + (count == 0 ? '' : '0' * _power);
    } else {
      final padded = digits.padLeft(1 - _power, '0');
      final point = padded.length + _power;
      text = '${padded.substring(0, point)}.${padded.substring(point)}';
    }
    return numberText(count < 0 ? '-$text' : text);
  }
}
