import '../errors/pdf_font_exception.dart';
import '../font/layout/glyph_definitions.dart';
import '../font/layout/layout_table.dart';
import 'glyph_slot.dart';

/// Finds the neighbours of a glyph the way a lookup sees them: without the
/// glyphs its flags tell it to pass over.
final class GlyphWalker {
  GlyphWalker(this.slots, this._definitions)
    : _budget = 65536 + slots.length * 4096,
      _room = 1024 + slots.length * 16;

  static const int _ignoreBases = 0x0002;
  static const int _ignoreLigatures = 0x0004;
  static const int _ignoreMarks = 0x0008;

  final List<GlyphSlot> slots;
  final GlyphDefinitions _definitions;
  int _budget;
  int _room;

  /// Counts one step of work. A font made to loop runs out of steps.
  void spend() {
    if (--_budget < 0) {
      throw const PdfFontException(
        PdfFontError.damaged,
        'the layout rules take too many steps',
      );
    }
  }

  /// Counts [more] glyphs that a rule adds. A font made to grow without end
  /// runs out of room.
  void spendRoom(int more) {
    _room -= more;
    if (_room < 0) {
      throw const PdfFontException(
        PdfFontError.damaged,
        'the layout rules add too many glyphs',
      );
    }
  }

  bool isMark(GlyphSlot slot) => _definitions.hasClasses
      ? slot.kind == GlyphDefinitions.mark
      : slot.isMark;

  bool isPassedOver(Lookup lookup, GlyphSlot slot) {
    final flags = lookup.flags;
    if (isMark(slot)) {
      if (flags & _ignoreMarks != 0) return true;
      if (lookup.markSet >= 0) {
        return !_definitions.isInMarkSet(lookup.markSet, slot.glyph);
      }
      final only = flags >> 8;
      return only != 0 && _definitions.markClassOf(slot.glyph) != only;
    }
    return switch (slot.kind) {
      GlyphDefinitions.base => flags & _ignoreBases != 0,
      GlyphDefinitions.ligature => flags & _ignoreLigatures != 0,
      _ => false,
    };
  }

  /// The next glyph from [from] in the direction [step], when [accepts] takes
  /// it; -1 otherwise. [passJoiners] lets a rule see through the invisible
  /// joiner and non-joiner.
  int neighbour(
    Lookup lookup,
    int from,
    int step,
    bool Function(GlyphSlot slot) accepts, {
    bool passJoiners = false,
  }) {
    for (var i = from + step; i >= 0 && i < slots.length; i += step) {
      spend();
      final slot = slots[i];
      if (isPassedOver(lookup, slot)) continue;
      if (accepts(slot)) return i;
      if (passJoiners && (slot.isJoiner || slot.isNonJoiner)) continue;
      return -1;
    }
    return -1;
  }
}
