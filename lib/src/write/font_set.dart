import '../font/pdf_font.dart';
import '../objects/pdf_object.dart';
import 'embedded_font.dart';
import 'pdf_file_writer.dart';

/// The fonts of a file, each with the name that pages call it by.
final class FontSet {
  final Map<PdfFont, EmbeddedFont> _fonts =
      Map<PdfFont, EmbeddedFont>.identity();

  EmbeddedFont operator [](PdfFont font) =>
      _fonts[font] ??= EmbeddedFont(font, 'F${_fonts.length + 1}');

  /// Writes the fonts, once all pages are drawn. Gives what the resources of a
  /// page name them by.
  PdfDictionary write(PdfFileWriter file) => PdfDictionary(<String, PdfObject>{
    for (final font in _fonts.values) font.name: font.write(file),
  });
}
