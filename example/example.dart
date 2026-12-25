import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';

/// Writes one page with a line in each of five languages, and mixed lines:
///
///     dart run example/example.dart [font.ttf] [out.pdf]
void main(List<String> arguments) {
  final fontPath = arguments.isNotEmpty
      ? arguments[0]
      : 'test/fonts/Vazirmatn-Regular.ttf';
  final outPath = arguments.length > 1 ? arguments[1] : 'build/sample.pdf';

  final bytes = encodePdfTextPage(
    font: PdfFont.parse(File(fontPath).readAsBytesSync()),
    title: 'femtoniq_pdf',
    fontSize: 16,
    lines: const <String>[
      'السلام عليكم، هذا سطر عربي قابل للبحث',
      'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ',
      'Invoice for ABC Trading (paid)',
      "İstanbul'da ışık, ğüşöç ĞÜŞÖÇ 1.250,75 ₺",
      'Kurmancî: çêkirin, şîn, êvar, û (ez)',
      'شركة ABC للتجارة، رقم 07701234567',
      'المبلغ: 125,000.50 IQD (مدفوع)',
      'فاتورة رقم 2026/12/25 - INV-1024',
      'کۆی گشتی: 1,250,000 دینار (Total)',
      'قَالَ مُحَمَّدٌ السَّلَامُ عَلَيْكُمْ',
      // The isolate keeps the groups of the number in their order.
      'الهاتف: \u2066+964 770 123 4567\u2069',
    ],
  );
  File(outPath)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  stdout.writeln('$outPath: ${bytes.length} bytes');
}
