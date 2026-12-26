/// Reads PDF files of any program: their text with its places, their pictures,
/// and what they say of themselves.
///
/// Start with `openPdf`. A damaged file never throws; see `PdfReadResult`.
library;

export 'src/read/found_table.dart';
export 'src/read/pdf_details.dart' show PdfFileDetails;
export 'src/read/pdf_file.dart' show PdfFile, PdfPage, PdfTablesResult, openPdf;
export 'src/read/pdf_page_text.dart';
export 'src/read/pdf_picture.dart';
export 'src/read/pdf_read_limits.dart';
export 'src/read/pdf_read_result.dart' hide ReadStopped;
export 'src/read/text_font.dart' show PdfUnreadableReason;
