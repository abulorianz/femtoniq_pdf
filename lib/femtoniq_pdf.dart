/// Writes PDF files on every platform, with no native code.
///
/// The package is at its first proof: one page of Arabic and Kurdish lines
/// whose text can be searched and copied. The API will change before 0.1.0.
library;

export 'src/errors/pdf_font_exception.dart';
export 'src/errors/pdf_text_exception.dart';
export 'src/font/pdf_font.dart' show PdfFont;
export 'src/write/pdf_text_page.dart' show encodePdfTextPage;
