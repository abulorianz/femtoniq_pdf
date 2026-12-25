import '../shaping/arabic_joining.dart';
import '../shaping/shaped_line.dart';

/// A letter as it was typed, with the glyphs that draw it.
///
/// [base] draws the letter, alone or with the letters of a ligature; it is
/// `null` for marks that stand on nothing. [codePoints] are what [base] draws
/// of this letter. The letter takes [advance] from [x] on, and each of its
/// [marks] comes with the characters it draws.
typedef TypedLetter = ({
  PlacedGlyph? base,
  List<int> codePoints,
  int x,
  int advance,
  List<(PlacedGlyph, List<int>)> marks,
});

/// Splits a cluster into the letters that were typed, each with the glyphs
/// that draw it. Gives `null` when the glyphs do not tell.
List<TypedLetter>? typedLettersOf(
  GlyphCluster cluster, {
  required bool isRightToLeft,
}) {
  final marks = <PlacedGlyph>[];
  PlacedGlyph? base;
  for (final glyph in cluster.glyphs) {
    if (glyph.isMark) {
      marks.add(glyph);
    } else if (base == null) {
      base = glyph;
    } else {
      return null;
    }
  }
  final typed = _groupsOf(cluster.codePoints);
  final drawn = base == null ? const <List<int>>[] : _groupsOf(base.codePoints);
  if (base != null && drawn.length != typed.length) return null;
  if (base == null && typed.length != 1) return null;

  final share = base == null ? 0 : base.advance ~/ typed.length;
  final letters = <TypedLetter>[];
  for (final (i, codes) in typed.indexed) {
    final own = base == null ? const <int>[] : drawn[i];
    if (!_startsWith(codes, 0, own)) return null;
    final standing = <(PlacedGlyph, List<int>)>[];
    for (var at = own.length; at < codes.length;) {
      // The next mark that draws just what was typed next. The text of a
      // mark that draws two signs is kept in the order it was typed.
      final next = marks.indexWhere(
        (mark) => _hasSame(codes, at, mark.codePoints),
      );
      if (next < 0) return null;
      final mark = marks.removeAt(next);
      final end = at + mark.codePoints.length;
      standing.add((mark, codes.sublist(at, end)));
      at = end;
    }
    final place = isRightToLeft ? typed.length - 1 - i : i;
    letters.add((
      base: base,
      codePoints: own,
      x: base == null ? standing.first.$1.x : base.x + place * share,
      advance: share,
      marks: standing,
    ));
  }
  return marks.isEmpty ? letters : null;
}

bool _startsWith(List<int> codes, int at, List<int> part) {
  if (at + part.length > codes.length) return false;
  for (var i = 0; i < part.length; i++) {
    if (codes[at + i] != part[i]) return false;
  }
  return true;
}

bool _hasSame(List<int> codes, int at, List<int> part) {
  final end = at + part.length;
  if (end > codes.length) return false;
  final a = codes.sublist(at, end)..sort();
  return _startsWith(a, 0, List<int>.of(part)..sort());
}

/// Splits [codePoints] into letters, each with the marks after it.
List<List<int>> _groupsOf(List<int> codePoints) {
  final groups = <List<int>>[];
  for (final code in codePoints) {
    if (groups.isNotEmpty && isArabicMark(code)) {
      groups.last.add(code);
    } else {
      groups.add(<int>[code]);
    }
  }
  return groups;
}
