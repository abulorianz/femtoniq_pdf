import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:test/test.dart';

import 'fonts/amiri_regular.dart';
import 'fonts/vazirmatn_bold.dart';
import 'fonts/vazirmatn_regular.dart';
import 'pages.dart';
import 'shaping/harfbuzz_expected.dart';
import 'test_fonts.dart';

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

  for (final direction in PdfTextDirection.values) {
    test('every line reads back exactly, ${direction.name}', () {
      final document = readPdf(
        writeLines(lines, font: font, direction: direction, title: 'سطر A'),
      );
      expect(document.title, 'سطر A');
      expect(document.pages, hasLength(1));
      final read = document.pages.single.lines.map((line) => line.text);
      expect(read, lines);
    });
  }

  test('spans in several fonts read back as one line', () {
    final normal = PdfTextStyle(font: font);
    final bold = PdfTextStyle(font: PdfFont.parse(vazirmatnBold));
    final amiri = PdfTextStyle(font: PdfFont.parse(amiriRegular), size: 17);
    const total = 'المجموع: 1,250,000 دينار Total';
    final bytes = writePdf(<PdfElement>[
      PdfText.spans(<PdfTextSpan>[
        const PdfTextSpan('المجموع: '),
        PdfTextSpan('1,250,000 ', style: bold),
        PdfTextSpan('دينار ', style: amiri),
        const PdfTextSpan('Total'),
      ]),
      PdfText.spans(<PdfTextSpan>[
        PdfTextSpan('مُحَ', style: normal),
        PdfTextSpan('مَّدٌ', style: bold),
      ]),
      PdfText.spans(<PdfTextSpan>[
        PdfTextSpan('Invoice ', style: amiri),
        PdfTextSpan('INV', style: bold),
        const PdfTextSpan('-1024 (فاتورة)'),
      ]),
      const PdfText.spans(<PdfTextSpan>[]),
      PdfText.spans(<PdfTextSpan>[
        PdfTextSpan('', style: bold),
        const PdfTextSpan('ABC'),
      ]),
    ], font: font);
    expect(textsOf(bytes).single, <String>[
      total,
      'مُحَمَّدٌ',
      'Invoice INV-1024 (فاتورة)',
      'ABC',
    ]);
  });

  for (final (bytes, arabic, latin) in testFonts) {
    final font = PdfFont.parse(bytes);
    test('every line in ${font.postScriptName} reads back exactly', () {
      for (final (text, _, _, _) in <HarfbuzzLine>[...arabic, ...latin]) {
        final bytes = writeLines(<String>[text], font: font, size: 6);
        expect(textsOf(bytes), <List<String>>[
          <String>[text],
        ]);
      }
    });
  }
}
