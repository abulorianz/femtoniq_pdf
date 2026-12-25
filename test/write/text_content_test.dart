import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/line_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:femtoniq_pdf/src/write/font_set.dart';
import 'package:femtoniq_pdf/src/write/text_content.dart';
import 'package:test/test.dart';

import '../fonts/amiri_regular.dart';
import '../fonts/vazirmatn_regular.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  final shaper = LineShaper();
  ShapedLine shape(List<FontSpan> spans) => shaper.shape(shaper.prepare(spans));

  String contentOf(List<String> lines) {
    final content = TextContent(FontSet());
    for (final line in lines) {
      content.addLine(
        shape(<FontSpan>[(text: line, font: font, size: 10, color: 0)]),
        x: 0,
        y: 0,
      );
    }
    return content.toString();
  }

  test('marks neither lift the pen nor move it back', () {
    // Readers take either for the start of a new word or line.
    final content = contentOf(const <String>['مُحَمَّدٌ بِلَاغٌ']);
    expect(content, isNot(contains('Ts')));
    expect(content, isNot(contains('ActualText')));
    expect('TJ'.allMatches(content), hasLength(1));
    final moves = RegExp(
      '> (-?[0-9.]+) <',
    ).allMatches(content).map((match) => double.parse(match[1]!));
    // Kerning only: a mark on its own would take hundreds.
    expect(moves.every((move) => move.abs() < 100), isTrue);
  });

  test('the room a font makes for a mark goes to its letter', () {
    // Amiri moves the letters around a kasra apart. A jump of the pen there
    // was read by PDFium as a space inside the word.
    final amiri = PdfFont.parse(amiriRegular);
    final content = TextContent(FontSet());
    for (final word in const <String>['سَمِعَ', 'رَاجِعْ', 'نُسِخَ']) {
      content.addLine(
        shape(<FontSpan>[(text: word, font: amiri, size: 10, color: 0)]),
        x: 0,
        y: 0,
      );
    }
    expect('$content', isNot(matches(RegExp('> -?[0-9.]+ <'))));
  });

  test('signs that a font joins are one shape with a stated text', () {
    // Two signs on a stretched line, of which the font joins the second.
    final content = contentOf(const <String>['\u0640\u0670\u064F', 'ب']);
    expect('ActualText'.allMatches(content), hasLength(1));
    expect(content, isNot(contains('Ts')));
    final [stated, letter] = content.trim().split('ET\n');
    expect(RegExp('<....>').allMatches(stated), hasLength(1));
    expect(letter, isNot(contains('ActualText')));
  });

  test('changes the font only where another one starts', () {
    final other = PdfFont.parse(amiriRegular);
    final content = TextContent(FontSet());
    final line = shape(<FontSpan>[
      (text: 'المبلغ: ', font: font, size: 10, color: 0),
      (text: '1,250 دينار ', font: other, size: 10, color: 0),
      (text: 'ABC', font: font, size: 10, color: 0),
      (text: 'D', font: font, size: 12.5, color: 0),
    ]);
    content.addLine(line, x: 0, y: 0);
    // From left to right on the page.
    expect(
      RegExp('/(F.+) Tf').allMatches('$content').map((match) => match[1]),
      <String>['F1 10', 'F1 12.5', 'F2 10', 'F1 10'],
    );
  });

  test('each span has its own colour, and black comes back', () {
    final content = TextContent(FontSet())
      ..addLine(
        shape(<FontSpan>[
          (text: 'A', font: font, size: 10, color: 0),
          (text: 'B', font: font, size: 10, color: 0xFF0000),
          (text: 'C', font: font, size: 10, color: 0xFF0000),
        ]),
        x: 0,
        y: 0,
      )
      ..addLine(
        shape(<FontSpan>[(text: 'D', font: font, size: 10, color: 0)]),
        x: 0,
        y: 0,
      );
    // The letters of each colour are drawn before the next one is set.
    expect(
      RegExp('rg|TJ').allMatches('$content').map((match) => match[0]),
      <String>['TJ', 'rg', 'TJ', 'rg', 'TJ'],
    );
    expect('$content', contains('1 0 0 rg\n'));
    expect('$content', contains('0 0 0 rg\n'));
  });
}
