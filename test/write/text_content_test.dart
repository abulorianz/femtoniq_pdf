import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:femtoniq_pdf/src/shaping/line_shaper.dart';
import 'package:femtoniq_pdf/src/write/embedded_font.dart';
import 'package:femtoniq_pdf/src/write/text_content.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  String contentOf(List<String> lines) {
    final content = TextContent(EmbeddedFont(font), 'F1');
    for (final line in lines) {
      content.addLine(LineShaper(font).shape(line), x: 0, y: 0, size: 10);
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

  test('a lifted mark does not lift the next line', () {
    // Two signs on a stretched line, of which the font joins the second.
    const lifted = '\u0640\u0670\u064F';
    final content = contentOf(const <String>[lifted, 'ب']);
    expect(content, contains('ActualText'));
    final texts = content.split('ET\n');
    expect(texts[0], contains(' Ts'));
    expect(texts[0].trimRight(), endsWith('0 Ts'));
    expect(texts[1], isNot(contains('Ts')));
  });
}
