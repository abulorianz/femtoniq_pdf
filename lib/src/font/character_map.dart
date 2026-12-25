import '../errors/pdf_font_exception.dart';
import 'font_data.dart';

/// The `cmap` table: which glyph draws a character on its own.
final class CharacterMap {
  factory CharacterMap(FontData table) {
    final count = table.u16(2);
    FontData? basic;
    FontData? full;
    for (var i = 0; i < count; i++) {
      final record = 4 + i * 8;
      final platform = table.u16(record);
      final encoding = table.u16(record + 2);
      final isUnicode =
          platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
      if (!isUnicode) continue;
      final subtable = table.at(table.u32(record + 4));
      switch (subtable.u16(0)) {
        case 4:
          basic ??= subtable;
        case 12:
          full ??= subtable;
      }
    }
    if (basic == null && full == null) {
      throw const PdfFontException(PdfFontError.unsupported, 'no Unicode cmap');
    }
    return CharacterMap._(basic, full);
  }

  CharacterMap._(this._basic, this._full);

  final FontData? _basic;
  final FontData? _full;

  /// The glyph of [codePoint], or 0 when the font has none.
  int glyphFor(int codePoint) {
    final full = _full;
    if (full != null) return _fromGroups(full, codePoint);
    return codePoint > 0xFFFF ? 0 : _fromSegments(_basic!, codePoint);
  }

  static int _fromSegments(FontData table, int code) {
    final doubled = table.u16(6);
    var low = 0;
    var high = doubled ~/ 2 - 1;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (table.u16(14 + middle * 2) < code) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (high < 0) return 0;
    final end = 14 + low * 2;
    final start = end + doubled + 2;
    if (code > table.u16(end) || code < table.u16(start)) return 0;
    final delta = table.u16(start + doubled);
    final rangeAt = start + doubled * 2;
    final range = table.u16(rangeAt);
    if (range == 0) return (code + delta) & 0xFFFF;
    final glyph = table.u16(rangeAt + range + (code - table.u16(start)) * 2);
    return glyph == 0 ? 0 : (glyph + delta) & 0xFFFF;
  }

  static int _fromGroups(FontData table, int code) {
    var low = 0;
    var high = table.u32(12) - 1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final group = 16 + middle * 12;
      if (code < table.u32(group)) {
        high = middle - 1;
      } else if (code > table.u32(group + 4)) {
        low = middle + 1;
      } else {
        return table.u32(group + 8) + code - table.u32(group);
      }
    }
    return 0;
  }
}
