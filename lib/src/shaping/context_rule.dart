import '../errors/pdf_font_exception.dart';
import '../font/font_data.dart';
import '../font/layout/glyph_sets.dart';
import '../font/layout/layout_table.dart';
import 'glyph_walker.dart';

/// What a matched context asks for: [lookup] at the matched glyph number [at].
typedef ContextAction = ({int at, int lookup});

/// A context that matched: the places of the glyphs that the rule may change,
/// and the actions in order.
typedef ContextMatch = ({List<int> places, List<ContextAction> actions});

/// Matches a context: glyphs at a place, and in a [isChained] one also those
/// before and after. Gives `null` when [table] has no rule that matches at
/// [index].
ContextMatch? matchContext(
  GlyphWalker walker,
  Lookup lookup,
  FontData table,
  int index, {
  required bool isChained,
  required bool isPositioning,
}) {
  final matcher = _ContextMatcher(
    walker,
    lookup,
    index,
    isChained: isChained,
    isPositioning: isPositioning,
  );
  // Where a table of format 2 names the classes of the glyphs matched, and
  // where its sets start.
  final inputClasses = isChained ? 6 : 4;
  final sets = isChained ? 10 : 6;
  final glyph = walker.slots[index].glyph;
  switch (table.u16(0)) {
    case 1:
      final covered = coverageIndex(table.at(table.u16(2)), glyph);
      if (covered < 0) return null;
      bool same(int value, int glyph) => value == glyph;
      return matcher.matchSet(table, 6 + covered * 2, same, same, same);
    case 2:
      if (coverageIndex(table.at(table.u16(2)), glyph) < 0) return null;
      bool Function(int, int) byClass(int at) {
        final offset = table.u16(at);
        if (offset == 0) return (value, _) => value == 0;
        final classes = table.at(offset);
        return (value, glyph) => value == classOf(classes, glyph);
      }

      final classes = table.u16(inputClasses);
      final ownClass = classes == 0 ? 0 : classOf(table.at(classes), glyph);
      if (ownClass >= table.u16(sets)) return null;
      bool never(int value, int glyph) => false;
      return matcher.matchSet(
        table,
        sets + 2 + ownClass * 2,
        isChained ? byClass(4) : never,
        byClass(inputClasses),
        isChained ? byClass(8) : never,
      );
    case 3:
      bool covers(int offset, int glyph) =>
          coverageIndex(table.at(offset), glyph) >= 0;
      return matcher.matchRule(table, 2, covers, covers, covers);
    default:
      throw const PdfFontException(PdfFontError.damaged, 'context format');
  }
}

/// Whether the number in a rule, which is a glyph, a class or the offset of a
/// coverage table, stands for the glyph.
typedef _Accepts = bool Function(int value, int glyph);

final class _ContextMatcher {
  _ContextMatcher(
    this._walker,
    this._lookup,
    this._index, {
    required bool isChained,
    required bool isPositioning,
  }) : _isChained = isChained,
       _isPositioning = isPositioning;

  final GlyphWalker _walker;
  final Lookup _lookup;
  final int _index;
  final bool _isChained;
  final bool _isPositioning;

  /// Tries the rules of the set whose offset is at [at], in order.
  ContextMatch? matchSet(
    FontData table,
    int at,
    _Accepts before,
    _Accepts input,
    _Accepts after,
  ) {
    final offset = table.u16(at);
    if (offset == 0) return null;
    final set = table.at(offset);
    for (var i = 0; i < set.u16(0); i++) {
      _walker.spend();
      final rule = set.at(set.u16(2 + i * 2));
      final match = matchRule(rule, 0, before, input, after, skipsFirst: true);
      if (match != null) return match;
    }
    return null;
  }

  /// Tries the rule that starts at [at]. With [skipsFirst], the rule does not
  /// repeat the glyph the set was chosen by.
  ContextMatch? matchRule(
    FontData rule,
    int at,
    _Accepts before,
    _Accepts input,
    _Accepts after, {
    bool skipsFirst = false,
  }) {
    final int beforeCount;
    final int inputCount;
    final int inputAt;
    final int afterCount;
    final int afterAt;
    final int actionsAt;
    final beforeAt = at + 2;
    if (_isChained) {
      beforeCount = rule.u16(at);
      inputCount = rule.u16(beforeAt + beforeCount * 2);
      inputAt = beforeAt + beforeCount * 2 + 2;
    } else {
      beforeCount = 0;
      inputCount = rule.u16(at);
      inputAt = at + 4;
    }
    if (inputCount == 0) return null;
    final given = skipsFirst ? inputCount - 1 : inputCount;
    final inputEnd = inputAt + given * 2;
    if (_isChained) {
      afterCount = rule.u16(inputEnd);
      afterAt = inputEnd + 2;
      actionsAt = afterAt + afterCount * 2;
    } else {
      afterCount = 0;
      afterAt = inputEnd;
      actionsAt = inputEnd;
    }
    // A plain context counts its actions before the glyphs.
    final actionCount = rule.u16(_isChained ? actionsAt : at + 2);
    final firstAction = _isChained ? actionsAt + 2 : actionsAt;

    final matched = <int>[_index];
    if (!skipsFirst && !input(rule.u16(inputAt), _walker.slots[_index].glyph)) {
      return null;
    }
    for (var i = skipsFirst ? 0 : 1; i < given; i++) {
      final value = rule.u16(inputAt + i * 2);
      final next = _walker.neighbour(
        _lookup,
        matched.last,
        1,
        (slot) => input(value, slot.glyph),
        passJoiners: _isPositioning,
      );
      if (next < 0) return null;
      matched.add(next);
    }
    if (!_surrounds(rule, beforeAt, beforeCount, _index, -1, before) ||
        !_surrounds(rule, afterAt, afterCount, matched.last, 1, after)) {
      return null;
    }
    return (
      places: matched,
      actions: <ContextAction>[
        for (var i = 0; i < actionCount; i++)
          (
            at: rule.u16(firstAction + i * 4),
            lookup: rule.u16(firstAction + 2 + i * 4),
          ),
      ],
    );
  }

  bool _surrounds(
    FontData rule,
    int at,
    int count,
    int from,
    int step,
    _Accepts accepts,
  ) {
    var edge = from;
    for (var i = 0; i < count; i++) {
      final value = rule.u16(at + i * 2);
      edge = _walker.neighbour(
        _lookup,
        edge,
        step,
        (slot) => accepts(value, slot.glyph),
        passJoiners: true,
      );
      if (edge < 0) return false;
    }
    return true;
  }
}
