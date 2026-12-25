import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';

/// Writes one page with an Arabic and a Kurdish line:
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
    lines: const <String>[
      'السلام عليكم، هذا سطر عربي قابل للبحث',
      'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ',
    ],
  );
  File(outPath)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  stdout.writeln('$outPath: ${bytes.length} bytes');
}
