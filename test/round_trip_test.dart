import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_document.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_reader.dart';
import 'package:test/test.dart';

import 'fonts/vazirmatn_regular.dart';
import 'shaping/harfbuzz_expected.dart';

const String arabic = 'السلام عليكم، هذا سطر عربي قابل للبحث';
const String kurdish = 'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  PdfTextDocument readBack(List<String> lines, {String? title}) {
    final bytes = encodePdfTextPage(font: font, lines: lines, title: title);
    return switch (readPdfText(bytes)) {
      PdfReadSuccess(:final value) => value,
      final PdfReadFailure<PdfTextDocument> failure => fail('$failure'),
    };
  }

  test('an Arabic and a Kurdish line read back exactly', () {
    final document = readBack(<String>[arabic, kurdish], title: 'سطرین');
    expect(document.title, 'سطرین');
    expect(document.pages, hasLength(1));
    final page = document.pages.single;
    expect(page.lines.map((line) => line.text), <String>[arabic, kurdish]);
  });

  test('the lines stand at the right margin, one below the other', () {
    final lines = readBack(<String>[arabic, kurdish]).pages.single.lines;
    for (final line in lines) {
      expect(line.right, closeTo(595.276 - 56.693, 0.05));
      expect(line.left, greaterThan(56.6));
    }
    expect(lines[0].baseline - lines[1].baseline, closeTo(40, 0.01));
  });

  test('every test line reads back exactly, marks and joiners too', () {
    for (final (text, _, _) in harfbuzzLines) {
      expect(readBack(<String>[text]).pages.single.lines.single.text, text);
    }
  });
}
