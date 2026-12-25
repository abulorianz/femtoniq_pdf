import '../../errors/pdf_font_exception.dart';
import '../font_data.dart';

/// The place of [glyph] in a coverage table, or -1 when it is not covered.
int coverageIndex(FontData table, int glyph) {
  final format = table.u16(0);
  if (format != 1 && format != 2) {
    throw const PdfFontException(PdfFontError.damaged, 'coverage format');
  }
  final size = format == 1 ? 2 : 6;
  var low = 0;
  var high = table.u16(2) - 1;
  while (low <= high) {
    final middle = (low + high) ~/ 2;
    final at = 4 + middle * size;
    final first = table.u16(at);
    final last = format == 1 ? first : table.u16(at + 2);
    if (glyph < first) {
      high = middle - 1;
    } else if (glyph > last) {
      low = middle + 1;
    } else {
      return format == 1 ? middle : table.u16(at + 4) + glyph - first;
    }
  }
  return -1;
}

/// The class of [glyph] in a class definition table; 0 when it has none.
int classOf(FontData table, int glyph) {
  switch (table.u16(0)) {
    case 1:
      final index = glyph - table.u16(2);
      return index >= 0 && index < table.u16(4) ? table.u16(6 + index * 2) : 0;
    case 2:
      var low = 0;
      var high = table.u16(2) - 1;
      while (low <= high) {
        final middle = (low + high) ~/ 2;
        final at = 4 + middle * 6;
        if (glyph < table.u16(at)) {
          high = middle - 1;
        } else if (glyph > table.u16(at + 2)) {
          low = middle + 1;
        } else {
          return table.u16(at + 4);
        }
      }
      return 0;
    default:
      throw const PdfFontException(PdfFontError.damaged, 'class format');
  }
}
