import 'dart:math';

import 'package:femtoniq_pdf/src/objects/pdf_number_text.dart';
import 'package:test/test.dart';

void main() {
  test('a number has at most three places, and no zeros at its end', () {
    for (final (value, text) in const <(num, String)>[
      (0, '0'),
      (-0.0, '0'),
      (-0.0004, '0'),
      (12, '12'),
      (100, '100'),
      (-1.5, '-1.5'),
      (0.05, '0.05'),
      (0.0006, '0.001'),
      (3.14159, '3.142'),
      (1234567.891, '1234567.891'),
      (98765432109, '98765432109'),
    ]) {
      expect(pdfNumberText(value), text);
      expect(pdfNumberValue(value), double.parse(text));
    }
  });

  test('a number is rounded as its exact digits say', () {
    final random = Random(1);
    for (var i = 0; i < 20000; i++) {
      final wide =
          (random.nextDouble() - 0.5) * const <int>[1, 1000, 9999999][i % 3];
      // Every fourth one is in the middle between two texts, or next to it.
      final value = i % 4 == 0 ? (wide * 2000).roundToDouble() / 2000 : wide;
      final stated = double.parse(value.toStringAsFixed(3));
      expect(double.parse(pdfNumberText(value)), stated, reason: '$value');
      expect(pdfNumberValue(value), stated, reason: '$value');
    }
  });
}
