import '../errors/pdf_font_exception.dart';
import '../font/font_data.dart';
import '../font/layout/glyph_sets.dart';
import '../font/layout/layout_table.dart';
import 'context_rule.dart';
import 'glyph_slot.dart';
import 'glyph_walker.dart';

/// Applies `GPOS` lookups: moves glyphs closer, and puts marks on letters.
final class Positioning {
  Positioning(this._table, this._walker);

  static const int _single = 1;
  static const int _pair = 2;
  static const int _markToBase = 4;
  static const int _markToLigature = 5;
  static const int _markToMark = 6;
  static const int _chainedContext = 8;
  static const int _deepest = 8;

  final LayoutTable _table;
  final GlyphWalker _walker;

  List<GlyphSlot> get _slots => _walker.slots;

  void apply(int lookupIndex) {
    final lookup = _table.lookup(lookupIndex);
    var i = 0;
    while (i < _slots.length) {
      final next = _walker.isPassedOver(lookup, _slots[i])
          ? -1
          : _applyAt(lookup, i, 0);
      i = next < 0 ? i + 1 : next;
    }
  }

  int _applyAt(Lookup lookup, int index, int depth) {
    for (final rule in lookup.subtables) {
      _walker.spend();
      final next = switch (lookup.type) {
        _single => _moveOne(rule, index),
        _pair => _movePair(lookup, rule, index),
        _markToBase => _markOnBase(lookup, rule, index),
        _markToLigature => _markOnLigature(rule, index),
        _markToMark => _markOnMark(lookup, rule, index),
        _chainedContext => _inContext(lookup, rule, index, depth),
        final type => throw PdfFontException(
          PdfFontError.unsupported,
          'GPOS lookup type $type',
        ),
      };
      if (next >= 0) return next;
    }
    return -1;
  }

  int _moveOne(FontData rule, int index) {
    final covered = coverageIndex(rule.at(rule.u16(2)), _slots[index].glyph);
    if (covered < 0) return -1;
    final format = rule.u16(4);
    final at = rule.u16(0) == 1 ? 6 : 8 + covered * _valueSize(format);
    _move(_slots[index], rule, at, format);
    return index + 1;
  }

  int _movePair(Lookup lookup, FontData rule, int index) {
    final first = _slots[index];
    final covered = coverageIndex(rule.at(rule.u16(2)), first.glyph);
    if (covered < 0) return -1;
    final next = _walker.neighbour(
      lookup,
      index,
      1,
      (slot) => !slot.isJoiner && !slot.isNonJoiner,
      passJoiners: true,
    );
    if (next < 0) return -1;
    final second = _slots[next];
    final format1 = rule.u16(4);
    final format2 = rule.u16(6);
    final size1 = _valueSize(format1);
    final size = size1 + _valueSize(format2);
    final FontData values;
    final int at;
    if (rule.u16(0) == 1) {
      values = rule.at(rule.u16(10 + covered * 2));
      at = _findPair(values, second.glyph, size + 2);
      if (at < 0) return -1;
    } else {
      final class1 = classOf(rule.at(rule.u16(8)), first.glyph);
      final class2 = classOf(rule.at(rule.u16(10)), second.glyph);
      if (class1 >= rule.u16(12) || class2 >= rule.u16(14)) return -1;
      values = rule;
      at = 16 + (class1 * rule.u16(14) + class2) * size;
    }
    _move(first, values, at, format1);
    _move(second, values, at + size1, format2);
    return format2 == 0 ? next : next + 1;
  }

  /// Where the values for [glyph] start in a pair set, or -1.
  static int _findPair(FontData set, int glyph, int recordSize) {
    var low = 0;
    var high = set.u16(0) - 1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final at = 2 + middle * recordSize;
      final found = set.u16(at);
      if (found == glyph) return at + 2;
      if (glyph < found) {
        high = middle - 1;
      } else {
        low = middle + 1;
      }
    }
    return -1;
  }

  int _inContext(Lookup lookup, FontData rule, int index, int depth) {
    if (depth >= _deepest) {
      throw const PdfFontException(PdfFontError.damaged, 'nested contexts');
    }
    final match = matchContext(
      _walker,
      lookup,
      rule,
      index,
      isPositioning: true,
    );
    if (match == null) return -1;
    for (final (:at, lookup: inner) in match.actions) {
      final nested = _table.lookup(inner);
      if (!_walker.isPassedOver(nested, _slots[at])) {
        _applyAt(nested, at, depth + 1);
      }
    }
    return match.last + 1;
  }

  int _markOnBase(Lookup lookup, FontData rule, int index) {
    final base = _letterBefore(index);
    if (base < 0) return -1;
    return _attach(rule, index, _slots[base], (covered, classes, markClass) {
      final bases = rule.at(rule.u16(10));
      return _anchor(bases, 2 + (covered * classes + markClass) * 2);
    });
  }

  int _markOnLigature(FontData rule, int index) {
    final base = _letterBefore(index);
    if (base < 0) return -1;
    final mark = _slots[index];
    final letter = _slots[base];
    return _attach(rule, index, letter, (covered, classes, markClass) {
      final all = rule.at(rule.u16(10));
      final ligature = all.at(all.u16(2 + covered * 2));
      final count = ligature.u16(0);
      if (count == 0) return null;
      final isOnPart =
          mark.ligature != 0 &&
          mark.ligature == letter.ligature &&
          mark.ligaturePart > 0 &&
          mark.ligaturePart <= count;
      final part = (isOnPart ? mark.ligaturePart : count) - 1;
      return _anchor(ligature, 2 + (part * classes + markClass) * 2);
    });
  }

  int _markOnMark(Lookup lookup, FontData rule, int index) {
    // The mark below is looked for with the mark filters of the lookup, but
    // without passing over letters.
    final markOnly = Lookup(
      lookup.type,
      lookup.flags & 0xFF10,
      lookup.markSet,
      const <FontData>[],
    );
    final below = _walker.neighbour(
      markOnly,
      index,
      -1,
      _walker.isMark,
      passJoiners: true,
    );
    if (below < 0 || !_standTogether(_slots[index], _slots[below])) return -1;
    return _attach(rule, index, _slots[below], (covered, classes, markClass) {
      final marks = rule.at(rule.u16(10));
      return _anchor(marks, 2 + (covered * classes + markClass) * 2);
    });
  }

  static bool _standTogether(GlyphSlot upper, GlyphSlot lower) {
    if (upper.ligature == lower.ligature) {
      return upper.ligature == 0 || upper.ligaturePart == lower.ligaturePart;
    }
    // One of them is itself a ligature of marks.
    return (upper.ligature > 0 && upper.ligaturePart == 0) ||
        (lower.ligature > 0 && lower.ligaturePart == 0);
  }

  int _letterBefore(int index) {
    for (var i = index - 1; i >= 0; i--) {
      _walker.spend();
      if (!_walker.isMark(_slots[i])) return i;
    }
    return -1;
  }

  /// Puts the mark at [index] on [target], at the point [targetPoint] gives.
  int _attach(
    FontData rule,
    int index,
    GlyphSlot target,
    (int, int)? Function(int covered, int classes, int markClass) targetPoint,
  ) {
    final mark = _slots[index];
    final markIndex = coverageIndex(rule.at(rule.u16(2)), mark.glyph);
    if (markIndex < 0) return -1;
    final covered = coverageIndex(rule.at(rule.u16(4)), target.glyph);
    if (covered < 0) return -1;
    final marks = rule.at(rule.u16(8));
    final markClass = marks.u16(2 + markIndex * 4);
    final classes = rule.u16(6);
    if (markClass >= classes) return -1;
    final markPoint = _anchor(marks, 4 + markIndex * 4);
    final point = targetPoint(covered, classes, markClass);
    if (markPoint == null || point == null) return -1;
    mark
      ..anchor = target
      ..dx = point.$1 - markPoint.$1
      ..dy = point.$2 - markPoint.$2;
    return index + 1;
  }

  /// The point the offset at [at] leads to, or `null` for no point.
  static (int, int)? _anchor(FontData table, int at) {
    final offset = table.u16(at);
    if (offset == 0) return null;
    final anchor = table.at(offset);
    return (anchor.i16(2), anchor.i16(4));
  }

  /// Each of the eight kinds of value takes two bytes.
  static int _valueSize(int format) {
    var size = 0;
    for (var bit = 1; bit <= 0x80; bit <<= 1) {
      if (format & bit != 0) size += 2;
    }
    return size;
  }

  static void _move(GlyphSlot slot, FontData table, int at, int format) {
    var next = at;
    int read(int bit) {
      if (format & bit == 0) return 0;
      final value = table.i16(next);
      next += 2;
      return value;
    }

    slot.dx += read(0x1);
    slot.dy += read(0x2);
    slot.advance += read(0x4);
  }
}
