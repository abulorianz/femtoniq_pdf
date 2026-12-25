import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_document.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_reader.dart';
import 'package:test/test.dart';

import 'fonts/vazirmatn_regular.dart';
import 'shaping/harfbuzz_expected.dart';

/// A line in each of the five languages, and lines that mix them.
const List<String> lines = <String>[
  'السلام عليكم، هذا سطر عربي قابل للبحث',
  'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ',
  'Invoice for ABC Trading (paid)',
  "İstanbul'da ışık, ğüşöç ĞÜŞÖÇ 1.250,75 ₺",
  'Kurmancî: çêkirin, şîn, êvar, û (ez)',
  'شركة ABC للتجارة، رقم 07701234567',
  'المبلغ: 125,000.50 IQD (مدفوع)',
  'فاتورة رقم 2026/12/25 - INV-1024',
  'الخصم 15% من [السعر] = 1,250',
  'کۆی گشتی: 1,250,000 دینار (Total)',
  'Invoice فاتورة 55 (paid مدفوع)',
  'الهاتف: +964 770 123 4567',
  'ABC شركة',
  '1024-INV فاتورة',
  'مُحَمَّد & ABC لَا',
];

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  PdfTextDocument readBack(
    List<String> lines, {
    PdfTextDirection direction = PdfTextDirection.automatic,
    String? title,
  }) {
    final bytes = encodePdfTextPage(
      font: font,
      lines: lines,
      fontSize: 12,
      direction: direction,
      title: title,
    );
    return switch (readPdfText(bytes)) {
      PdfReadSuccess(:final value) => value,
      final PdfReadFailure<PdfTextDocument> failure => fail('$failure'),
    };
  }

  for (final direction in PdfTextDirection.values) {
    test('every line reads back exactly, ${direction.name}', () {
      final document = readBack(lines, direction: direction, title: 'سطر A');
      expect(document.title, 'سطر A');
      expect(document.pages, hasLength(1));
      final read = document.pages.single.lines.map((line) => line.text);
      expect(read, lines);
    });
  }

  test('a line stands at the margin its direction starts from', () {
    const margin = 56.693;
    const width = 595.276;
    final page = readBack(const <String>['شركة', 'ABC', 'ABC شركة']).pages;
    final [arabic, latin, mixed] = page.single.lines;
    expect(arabic.right, closeTo(width - margin, 0.05));
    expect(latin.left, closeTo(margin, 0.05));
    expect(mixed.left, closeTo(margin, 0.05));
    expect(arabic.baseline - latin.baseline, closeTo(24, 0.01));

    final fixed = readBack(const <String>[
      'ABC شركة',
    ], direction: PdfTextDirection.rightToLeft).pages.single.lines.single;
    expect(fixed.right, closeTo(width - margin, 0.05));
  });

  test('every HarfBuzz line reads back exactly, marks and joiners too', () {
    for (final (text, _, _, _) in <HarfbuzzLine>[
      ...harfbuzzArabicLines,
      ...harfbuzzLatinLines,
    ]) {
      expect(readBack(<String>[text]).pages.single.lines.single.text, text);
    }
  });
}
