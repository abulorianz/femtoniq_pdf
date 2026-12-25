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
  static const int _multiple = 2;
  static const int _alternate = 3;
  static const int _ligature = 4;
  static const int _context = 5;
  static const int _chainedContext = 6;
  static const int _reverseChained = 8;
  static const int _deepest = 16;

  final LayoutTable _table;
  final GlyphWalker _walker;
  final GlyphDefinitions _definitions;
  var _ligatureCount = 0;

  List<GlyphSlot> get _slots => _walker.slots;

  /// Runs one lookup over the line, at the glyphs [isWanted] allows.
  void apply(int lookupIndex, bool Function(GlyphSlot slot) isWanted) {
    final lookup = _table.lookup(lookupIndex);
    bool isOpen(GlyphSlot slot) =>
        isWanted(slot) &&
        !_walker.isPassedOver(lookup, slot) &&
        lookup.mayStartAt(slot.glyph);
    if (lookup.type == _reverseChained) {
      for (var i = _slots.length - 1; i >= 0; i--) {
        if (isOpen(_slots[i])) _applyAt(lookup, i, 0);
      }
      return;
    }
    var i = 0;
    while (i < _slots.length) {
      final next = isOpen(_slots[i]) ? _applyAt(lookup, i, 0) : -1;
      i = next < 0 ? i + 1 : next;
    }
  }

  /// Tries [lookup] at [index]. Gives where to go on, or -1 for no change.
  int _applyAt(Lookup lookup, int index, int depth) {
    if (depth > _deepest) {
      throw const PdfFontException(PdfFontError.damaged, 'nested contexts');
    }
    for (final rule in lookup.subtables) {
      _walker.spend();
      final next = switch (lookup.type) {
        _single => _replace(rule, index),
        _multiple => _split(rule, index),
        _alternate => _replaceByFirst(rule, index),
        _ligature => _join(lookup, rule, index),
        _context || _chainedContext => _inContext(lookup, rule, index, depth),
        _reverseChained => _replaceInReverse(lookup, rule, index),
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

  /// One glyph becomes several, or none.
  int _split(FontData rule, int index) {
    final slot = _slots[index];
    final covered = coverageIndex(rule.at(rule.u16(2)), slot.glyph);
    if (covered < 0) return -1;
    final sequence = rule.at(rule.u16(6 + covered * 2));
    final count = sequence.u16(0);
    if (count == 0) {
      _giveAway(index);
      return index;
    }
    _walker.spendRoom(count - 1);
    _setGlyph(slot, sequence.u16(2));
    _slots.insertAll(index + 1, <GlyphSlot>[
      for (var i = 1; i < count; i++)
        GlyphSlot.extra(
          slot,
          glyph: sequence.u16(2 + i * 2),
          kind: _definitions.classOfGlyph(sequence.u16(2 + i * 2)),
        ),
    ]);
    return index + count;
  }

  /// Takes a glyph out. A neighbour keeps its characters, so that no text is
  /// lost.
  void _giveAway(int index) {
    final gone = _slots.removeAt(index);
    if (gone.codePoints.isEmpty) return;
    if (_slots.isEmpty) {
      throw const PdfFontException(
        PdfFontError.unsupported,
        'a font that draws nothing for a text',
      );
    }
    final keeper = _slots[index > 0 ? index - 1 : 0];
    keeper.codePoints = index > 0
        ? <int>[...keeper.codePoints, ...gone.codePoints]
        : <int>[...gone.codePoints, ...keeper.codePoints];
    _shareRange(
      gone.start < keeper.start ? gone.start : keeper.start,
      gone.end > keeper.end ? gone.end : keeper.end,
    );
  }

  /// A set of shapes to choose from: the first is the font's own choice.
  int _replaceByFirst(FontData rule, int index) {
    final slot = _slots[index];
    final covered = coverageIndex(rule.at(rule.u16(2)), slot.glyph);
    if (covered < 0) return -1;
    final choices = rule.at(rule.u16(6 + covered * 2));
    if (choices.u16(0) == 0) return -1;
    _setGlyph(slot, choices.u16(2));
    return index + 1;
  }

  /// A context that replaces one glyph and is tried from the end of the line.
  int _replaceInReverse(Lookup lookup, FontData rule, int index) {
    final slot = _slots[index];
    final covered = coverageIndex(rule.at(rule.u16(2)), slot.glyph);
    if (covered < 0) return -1;
    final beforeCount = rule.u16(4);
    final afterAt = 6 + beforeCount * 2;
    final afterCount = rule.u16(afterAt);
    bool surrounds(int at, int count, int step) {
      var edge = index;
      for (var i = 0; i < count; i++) {
        final glyphs = rule.at(rule.u16(at + i * 2));
        edge = _walker.neighbour(
          lookup,
          edge,
          step,
          (slot) => coverageIndex(glyphs, slot.glyph) >= 0,
          passJoiners: true,
        );
        if (edge < 0) return false;
      }
      return true;
    }

    if (!surrounds(6, beforeCount, -1) ||
        !surrounds(afterAt + 2, afterCount, 1)) {
      return -1;
    }
    _setGlyph(slot, rule.u16(afterAt + 4 + (afterCount + covered) * 2));
    return index + 1;
  }

  int _inContext(Lookup lookup, FontData rule, int index, int depth) {
    final match = matchContext(
      _walker,
      lookup,
      rule,
      index,
      isChained: lookup.type == _chainedContext,
      isPositioning: false,
    );
    if (match == null) return -1;
    final places = match.places;
    var end = places.last + 1;
    for (final (:at, lookup: inner) in match.actions) {
      if (at >= places.length || places[at] >= _slots.length) continue;
      final nested = _table.lookup(inner);
      if (at == 0 && identical(nested, lookup)) continue;
      final before = _slots.length;
      _applyAt(nested, places[at], depth + 1);
      final change = _slots.length - before;
      if (change != 0) {
        end += change;
        _shift(places, at, change);
        if (end < places[at]) end = places[at];
      }
    }
    return end;
  }

  /// Keeps the places of a context right after the glyph number [at] became
  /// several, or joined some of those after it.
  static void _shift(List<int> places, int at, int change) {
    final later = places.sublist(at + 1);
    places.length = at + 1;
    if (change > 0) {
      for (var i = 0; i < change; i++) {
        places.add(places.last + 1);
      }
      places.addAll(later.map((place) => place + change));
    } else {
      places.addAll(later.skip(-change).map((place) => place + change));
    }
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
    _shareRange(start, end);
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

  /// Every glyph that shares a character with the range from [from] to [to]
  /// joins it.
  void _shareRange(int from, int to) {
    for (final slot in _slots) {
      if (slot.start < to && slot.end > from) {
        slot
          ..start = from
          ..end = to;
      }
    }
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
