import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import '../objects/pdf_object.dart';
import '../shaping/arabic_shaper.dart';
import 'embedded_font.dart';
import 'pdf_file_writer.dart';
import 'text_content.dart';

/// A file of one A4 page, with each of [lines] on a line of its own, from the
/// right margin.
///
/// This is the first proof of the package, not its final API: it will be
/// replaced before 0.1.0.
///
/// The lines hold letters of the Arabic script, vowel signs, spaces and simple
/// punctuation. Throws a [PdfTextException] for anything it cannot draw right,
/// and a `PdfFontException` for a font it cannot use.
Uint8List encodePdfTextPage({
  required PdfFont font,
  required List<String> lines,
  double fontSize = 20,
  String? title,
}) {
  const pageWidth = 595.276;
  const pageHeight = 841.89;
  const margin = 56.693;
  if (!(fontSize >= 1 && fontSize <= 400)) {
    throw ArgumentError.value(fontSize, 'fontSize', 'must be from 1 to 400');
  }
  final lineHeight = fontSize * 2;
  if (lines.length * lineHeight > pageHeight - 2 * margin) {
    throw ArgumentError.value(lines.length, 'lines', 'too many for one page');
  }

  final shaper = ArabicShaper(font);
  final embedded = EmbeddedFont(font);
  final content = TextContent(embedded, 'F1');
  for (final (i, line) in lines.indexed) {
    final shaped = shaper.shape(line);
    final width = shaped.width * fontSize / font.unitsPerEm;
    if (width > pageWidth - 2 * margin) {
      throw const PdfTextException(PdfTextError.lineTooWide);
    }
    content.addLine(
      shaped,
      x: pageWidth - margin - width,
      y: pageHeight - margin - (i + 1) * lineHeight,
      size: fontSize,
    );
  }

  final bytes = BytesBuilder(copy: false);
  final file = PdfFileWriter(_BytesSink(bytes));
  final pages = file.reserve();
  final fontReference = file.reserve();
  final page = file.add(
    PdfDictionary(<String, PdfObject>{
      'Type': const PdfName('Page'),
      'Parent': pages,
      'MediaBox': const PdfArray(<PdfObject>[
        PdfNumber(0),
        PdfNumber(0),
        PdfNumber(pageWidth),
        PdfNumber(pageHeight),
      ]),
      'Resources': PdfDictionary(<String, PdfObject>{
        'Font': PdfDictionary(<String, PdfObject>{'F1': fontReference}),
      }),
      'Contents': file.addStream(latin1.encode(content.toString())),
    }),
  );
  file.write(
    pages,
    PdfDictionary(<String, PdfObject>{
      'Type': const PdfName('Pages'),
      'Kids': PdfArray(<PdfObject>[page]),
      'Count': const PdfNumber(1),
    }),
  );
  embedded.write(file, fontReference);
  file.close(
    catalog: file.add(
      PdfDictionary(<String, PdfObject>{
        'Type': const PdfName('Catalog'),
        'Pages': pages,
      }),
    ),
    information: title == null
        ? null
        : file.add(
            PdfDictionary(<String, PdfObject>{'Title': PdfString.text(title)}),
          ),
  );
  return bytes.takeBytes();
}

final class _BytesSink implements Sink<List<int>> {
  _BytesSink(this._bytes);

  final BytesBuilder _bytes;

  @override
  void add(List<int> data) => _bytes.add(data);

  @override
  void close() {}
}
