import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import '../objects/pdf_object.dart';
import '../shaping/line_shaper.dart';
import 'font_set.dart';
import 'language_tag.dart';
import 'pdf_file_writer.dart';
import 'text_content.dart';

/// Which side a line of text starts from.
enum PdfTextDirection {
  /// Each line by its first letter.
  automatic,
  leftToRight,

  /// Also for a line whose first letter is Latin, such as one of an Arabic
  /// invoice that starts with the name of a company.
  rightToLeft,
}

/// A piece of a line and the font it is drawn in, such as a bold word.
final class PdfTextSpan {
  const PdfTextSpan(this.text, this.font);

  final String text;
  final PdfFont font;
}

/// A file of one A4 page, with each of [lines] on a line of its own, all in
/// [font]. See [encodePdfSpansPage].
Uint8List encodePdfTextPage({
  required PdfFont font,
  required List<String> lines,
  double fontSize = 20,
  PdfTextDirection direction = PdfTextDirection.automatic,
  String? language,
  String? title,
}) => encodePdfSpansPage(
  lines: <List<PdfTextSpan>>[
    for (final line in lines) <PdfTextSpan>[PdfTextSpan(line, font)],
  ],
  fontSize: fontSize,
  direction: direction,
  language: language,
  title: title,
);

/// A file of one A4 page, with each of [lines] on a line of its own. The spans
/// of a line follow each other in the order they are typed.
///
/// This is the first stage of the package, not its final API: it will be
/// replaced before 0.1.0.
///
/// A line may mix the Arabic and Latin scripts, numbers and punctuation. It
/// stands at the margin its direction starts from. [language] is a code such
/// as `tr` or `ckb`, for fonts with rules of their own for a language.
///
/// Throws a [PdfTextException] for anything it cannot draw right, and a
/// `PdfFontException` for a font it cannot use.
Uint8List encodePdfSpansPage({
  required List<List<PdfTextSpan>> lines,
  double fontSize = 20,
  PdfTextDirection direction = PdfTextDirection.automatic,
  String? language,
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

  final shaper = LineShaper(languageTag: languageTagOf(language));
  final fonts = FontSet();
  final content = TextContent(fonts);
  for (final (i, line) in lines.indexed) {
    final shaped = shaper.shape(
      <FontSpan>[for (final span in line) (text: span.text, font: span.font)],
      isRightToLeft: switch (direction) {
        PdfTextDirection.automatic => null,
        PdfTextDirection.leftToRight => false,
        PdfTextDirection.rightToLeft => true,
      },
    );
    final width = shaped.widthAt(fontSize);
    if (width > pageWidth - 2 * margin) {
      throw const PdfTextException(PdfTextError.lineTooWide);
    }
    content.addLine(
      shaped,
      x: shaped.isRightToLeft ? pageWidth - margin - width : margin,
      y: pageHeight - margin - (i + 1) * lineHeight,
      size: fontSize,
    );
  }

  final bytes = BytesBuilder(copy: false);
  final file = PdfFileWriter(_BytesSink(bytes));
  final pages = file.reserve();
  final fontNames = fonts.write(file);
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
      'Resources': PdfDictionary(<String, PdfObject>{'Font': fontNames}),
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
