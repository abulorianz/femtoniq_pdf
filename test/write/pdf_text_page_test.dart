import 'dart:convert' show latin1;

import 'package:archive/archive.dart' show getCrc32;
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  const lines = <String>['السلام عليكم', 'گوڵ و ژیان'];

  test('the same input gives the same bytes on every platform', () {
    final first = encodePdfTextPage(font: font, lines: lines, title: 'A');
    final second = encodePdfTextPage(
      font: PdfFont.parse(vazirmatnRegular),
      lines: lines,
      title: 'A',
    );
    expect(second, first);
    // The same number on the Dart VM and on Node. It changes only when what
    // the package writes changes.
    expect((first.length, getCrc32(first)), (4014, 2456351357));
  });

  test('keeps only the letters that are used', () {
    final bytes = encodePdfTextPage(font: font, lines: lines);
    expect(vazirmatnRegular.length, greaterThan(120000));
    expect(bytes.length, lessThan(8000));
  });

  test('states a text for each letter of a ligature on its own', () {
    // One code with two letters comes out turned around in many readers.
    final line = encodePdfTextPage(font: font, lines: const <String>['لا']);
    final other = encodePdfTextPage(font: font, lines: const <String>['ل']);
    expect(latin1.decode(line), isNot(contains('ActualText')));
    expect(line.length, greaterThan(other.length));
  });

  test('refuses a line that is too wide', () {
    expect(
      () => encodePdfTextPage(font: font, lines: <String>['سلام ' * 40]),
      throwsA(
        isA<PdfTextException>().having(
          (e) => e.error,
          'error',
          PdfTextError.lineTooWide,
        ),
      ),
    );
  });

  test('refuses wrong arguments', () {
    for (final size in <double>[0, -1, 401, double.nan]) {
      expect(
        () => encodePdfTextPage(font: font, lines: lines, fontSize: size),
        throwsArgumentError,
      );
    }
    expect(
      () => encodePdfTextPage(font: font, lines: List.filled(100, 'ا')),
      throwsArgumentError,
    );
  });
}
