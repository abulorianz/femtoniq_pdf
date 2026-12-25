import '../font_data.dart';
import 'glyph_sets.dart';

/// The `GDEF` table: what kind of glyph each one is.
final class GlyphDefinitions {
  GlyphDefinitions(FontData? table)
    : _classes = _part(table, 4),
      _markClasses = _part(table, 10),
      _markSets = table != null && table.u16(2) >= 2 ? _part(table, 12) : null;

  static const int base = 1;
  static const int ligature = 2;
  static const int mark = 3;

  final FontData? _classes;
  final FontData? _markClasses;
  final FontData? _markSets;

  static FontData? _part(FontData? table, int at) {
    if (table == null) return null;
    final offset = table.u16(at);
    return offset == 0 ? null : table.at(offset);
  }

  bool get hasClasses => _classes != null;

  int classOfGlyph(int glyph) {
    final classes = _classes;
    return classes == null ? 0 : classOf(classes, glyph);
  }

  int markClassOf(int glyph) {
    final classes = _markClasses;
    return classes == null ? 0 : classOf(classes, glyph);
  }

  bool isInMarkSet(int set, int glyph) {
    final sets = _markSets;
    if (sets == null || set >= sets.u16(2)) return false;
    return coverageIndex(sets.at(sets.u32(4 + set * 4)), glyph) >= 0;
  }
}
