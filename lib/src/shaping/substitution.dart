import '../errors/pdf_font_exception.dart';
import '../font/font_data.dart';
import '../font/layout/glyph_definitions.dart';
import '../font/layout/glyph_sets.dart';
import '../font/layout/layout_table.dart';
import 'context_rule.dart';
import 'glyph_slot.dart';
import 'glyph_walker.dart';

/// Applies `GSUB` lookups: replaces glyphs by their joined forms and
/// ligatures.
final class Substitution {
  Substitution(this._table, this._walker, this._definitions);

  static const int _single = 1;
  static const int _ligature = 4;
  static const int _chainedContext = 6;

  final LayoutTable _table;
  final GlyphWalker _walker;
  final GlyphDefinitions _definitions;
  var _ligatureCount = 0;

  List<GlyphSlot> get _slots => _walker.slots;

  /// Runs one lookup over the line, at the glyphs [isWanted] allows.
  void apply(int lookupIndex, bool Function(GlyphSlot slot) isWanted) {
    final lookup = _table.lookup(lookupIndex);
    var i = 0;
    while (i < _slots.length) {
      final slot = _slots[i];
      final next = isWanted(slot) && !_walker.isPassedOver(lookup, slot)
          ? _applyAt(lookup, i)
          : -1;
      i = next < 0 ? i + 1 : next;
    }
  }

  /// Tries [lookup] at [index]. Gives where to go on, or -1 for no change.
  int _applyAt(Lookup lookup, int index) {
    for (final rule in lookup.subtables) {
      _walker.spend();
      final next = switch (lookup.type) {
        _single => _replace(rule, index),
        _ligature => _join(lookup, rule, index),
        _chainedContext => _inContext(lookup, rule, index),
        final type => throw PdfFontException(
          PdfFontError.unsupported,
          'GSUB lookup type $type',
        ),
      };
      if (next >= 0) return next;
    }
    return -1;
  }

  int _replace(FontData rule, int index) {
    final slot = _slots[index];
    final covered = coverageIndex(rule.at(rule.u16(2)), slot.glyph);
    if (covered < 0) return -1;
    _setGlyph(
      slot,
      rule.u16(0) == 1
          ? (slot.glyph + rule.u16(4)) & 0xFFFF
          : rule.u16(6 + covered * 2),
    );
    return index + 1;
  }

  int _inContext(Lookup lookup, FontData rule, int index) {
    final match = matchContext(
      _walker,
      lookup,
      rule,
      index,
      isPositioning: false,
    );
    if (match == null) return -1;
    for (final (:at, lookup: inner) in match.actions) {
      final nested = _table.lookup(inner);
      if (nested.type != _single) {
        throw const PdfFontException(
          PdfFontError.unsupported,
          'a context that does more than replace single glyphs',
        );
      }
      if (!_walker.isPassedOver(nested, _slots[at])) _applyAt(nested, at);
    }
    return match.last + 1;
  }

  int _join(Lookup lookup, FontData rule, int index) {
    final covered = coverageIndex(rule.at(rule.u16(2)), _slots[index].glyph);
    if (covered < 0) return -1;
    final set = rule.at(rule.u16(6 + covered * 2));
    for (var i = 0; i < set.u16(0); i++) {
      _walker.spend();
      final ligature = set.at(set.u16(2 + i * 2));
      final parts = _matchParts(lookup, ligature, index);
      if (parts == null) continue;
      _merge(parts, ligature.u16(0));
      return index + 1;
    }
    return -1;
  }

  List<int>? _matchParts(Lookup lookup, FontData ligature, int index) {
    final parts = <int>[index];
    final first = _slots[index];
    for (var i = 1; i < ligature.u16(2); i++) {
      final next = _walker.neighbour(
        lookup,
        parts.last,
        1,
        (slot) =>
            slot.glyph == ligature.u16(2 + i * 2) && _canJoin(first, slot),
      );
      if (next < 0) return null;
      parts.add(next);
    }
    return parts;
  }

  /// Marks join only when they stand on the same part of the same ligature.
  bool _canJoin(GlyphSlot first, GlyphSlot other) =>
      (first.ligaturePart == 0 && other.ligaturePart == 0) ||
      (first.ligature == other.ligature &&
          first.ligaturePart == other.ligaturePart);

  void _merge(List<int> parts, int glyph) {
    final slots = _slots;
    final first = slots[parts.first];
    final areMarks = parts.every((i) => _walker.isMark(slots[i]));

    var start = first.start;
    var end = first.end;
    for (var i = parts.first; i <= parts.last; i++) {
      if (slots[i].start < start) start = slots[i].start;
      if (slots[i].end > end) end = slots[i].end;
    }
    // Every glyph that shares a character with the merged range joins it.
    for (final slot in slots) {
      if (slot.start < end && slot.end > start) {
        slot
          ..start = start
          ..end = end;
      }
    }
    final codePoints = <int>[for (final i in parts) ...slots[i].codePoints];
    if (areMarks) {
      // A ligature of marks stands where its first mark stood.
      first.codePoints = codePoints;
      _setGlyph(first, glyph);
      _removeAll(parts.skip(1));
      return;
    }
    _placeMarks(parts, ++_ligatureCount);
    first
      ..codePoints = codePoints
      ..partCount = parts.fold(0, (sum, i) => sum + slots[i].partCount)
      ..ligature = _ligatureCount
      ..ligaturePart = 0
      ..isMark = false;
    _setGlyph(first, glyph);
    _removeAll(parts.skip(1));
  }

  /// Notes, for each mark on a part of a new ligature, which part it is on.
  void _placeMarks(List<int> parts, int ligature) {
    var partsBefore = 0;
    for (var p = 0; p < parts.length; p++) {
      final part = _slots[parts[p]];
      final oldLigature = part.ligature;
      final limit = p + 1 < parts.length ? parts[p + 1] : _slots.length;
      for (var i = parts[p] + 1; i < limit; i++) {
        final mark = _slots[i];
        if (!_walker.isMark(mark)) {
          if (p + 1 == parts.length) break;
          continue;
        }
        final onPart = mark.ligature == oldLigature && mark.ligaturePart > 0
            ? mark.ligaturePart
            : part.partCount;
        mark
          ..ligature = ligature
          ..ligaturePart = partsBefore + onPart;
      }
      partsBefore += part.partCount;
    }
  }

  void _removeAll(Iterable<int> indexes) {
    for (final index in indexes.toList().reversed) {
      _slots.removeAt(index);
    }
  }

  void _setGlyph(GlyphSlot slot, int glyph) {
    slot
      ..glyph = glyph
      ..kind = _definitions.classOfGlyph(glyph);
  }
}
