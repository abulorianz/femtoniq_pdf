import 'dart:math' show max;

import '../font/font_subsetter.dart' show GlyphPart;
import '../shaping/arabic_joining.dart';
import '../shaping/shaped_line.dart';

/// Glyphs that are drawn as one, with the pen at [x] on the baseline. [parts]
/// are placed from there. It takes [advance], and draws [codePoints].
typedef DrawnPiece = ({
  List<GlyphPart> parts,
  List<int> codePoints,
  int x,
  int advance,
});

/// A letter as it was typed: what draws it, if it is not a mark on nothing,
/// and the marks on it.
typedef TypedLetter = ({DrawnPiece? base, List<DrawnPiece> marks});

/// Splits a cluster into the letters that were typed, each with the glyphs
/// that draw it. Gives `null` when the glyphs do not tell.
///
/// A ligature is shared out: each of its letters gets a part of the width, and
/// the one at the left end draws it all.
List<TypedLetter>? typedLettersOf(
  GlyphCluster cluster, {
  required bool isRightToLeft,
}) {
  final plain = _plainLetterOf(cluster);
  if (plain != null) return <TypedLetter>[plain];
  final marks = <DrawnPiece>[];
  final bases = <DrawnPiece>[];
  final groups = _withExtras(cluster.glyphs);
  for (final (i, group) in groups.indexed) {
    final codePoints = group.first.codePoints;
    if (group.first.isMark) {
      marks.add(joinedPieceOf(group, codePoints, isRightToLeft: isRightToLeft));
      continue;
    }
    // A font can make room for a mark. The letter takes it, so that the pen
    // makes no jump that a reader would take for a space.
    final itsMarks = groups.skip(i + 1).takeWhile((next) => next.first.isMark);
    final piece = joinedPieceOf(
      group,
      codePoints,
      room: itsMarks.fold(0, (sum, mark) => sum + _advanceOf(mark)),
      isRightToLeft: isRightToLeft,
    );
    bases.addAll(_shared(piece, isRightToLeft: isRightToLeft));
  }

  final typed = _lettersOf(cluster.codePoints);
  final hasBase = bases.isNotEmpty;
  if (typed.length != (hasBase ? bases.length : 1)) return null;

  final letters = <TypedLetter>[];
  for (final (i, codes) in typed.indexed) {
    final base = hasBase ? bases[i] : null;
    final own = base?.codePoints ?? const <int>[];
    if (!_startsWith(codes, 0, own)) return null;
    final standing = <DrawnPiece>[];
    for (var at = own.length; at < codes.length;) {
      // The next mark that draws just what was typed next. The text of a mark
      // that draws two signs is kept in the order it was typed.
      final next = marks.indexWhere(
        (mark) => _hasSame(codes, at, mark.codePoints),
      );
      if (next < 0) return null;
      final (:parts, :codePoints, :x, :advance) = marks.removeAt(next);
      final end = at + codePoints.length;
      standing.add((
        parts: parts,
        codePoints: codes.sublist(at, end),
        x: x,
        advance: advance,
      ));
      at = end;
    }
    letters.add((base: base, marks: standing));
  }
  return marks.isEmpty ? letters : null;
}

/// A letter without marks that one glyph draws, as most are. `null` for any
/// other cluster.
TypedLetter? _plainLetterOf(GlyphCluster cluster) {
  if (cluster.glyphs.length != 1 || cluster.codePoints.length != 1) return null;
  final PlacedGlyph(:glyph, :codePoints, :x, :y, :left, :advance, :isMark) =
      cluster.glyphs.single;
  if (isMark ||
      codePoints.length != 1 ||
      codePoints.single != cluster.codePoints.single) {
    return null;
  }
  return (
    base: (
      parts: <GlyphPart>[(glyph: glyph, dx: x - left, dy: y)],
      codePoints: codePoints,
      x: left,
      advance: max(0, advance),
    ),
    marks: const <DrawnPiece>[],
  );
}

/// Each glyph that draws text, with the extra glyphs that follow it.
List<List<PlacedGlyph>> _withExtras(List<PlacedGlyph> glyphs) {
  final groups = <List<PlacedGlyph>>[];
  for (final glyph in glyphs) {
    if (groups.isEmpty || glyph.codePoints.isNotEmpty) {
      groups.add(<PlacedGlyph>[glyph]);
    } else {
      groups.last.add(glyph);
    }
  }
  return groups;
}

int _advanceOf(List<PlacedGlyph> group) =>
    group.fold(0, (sum, glyph) => sum + glyph.advance);

/// Joins [group] into one piece that draws [codePoints], with [room] added
/// where its line goes on.
DrawnPiece joinedPieceOf(
  List<PlacedGlyph> group,
  List<int> codePoints, {
  required bool isRightToLeft,
  int room = 0,
}) {
  final advance = _advanceOf(group) + room;
  final first = group.first;
  final x = isRightToLeft ? first.left + first.advance - advance : first.left;
  return (
    parts: <GlyphPart>[
      for (final glyph in group)
        (glyph: glyph.glyph, dx: glyph.x - x, dy: glyph.y),
    ],
    codePoints: codePoints,
    x: x,
    // A small font cannot hold a width below zero.
    advance: max(0, advance),
  );
}

List<DrawnPiece> _shared(DrawnPiece piece, {required bool isRightToLeft}) {
  final (:parts, :codePoints, :x, :advance) = piece;
  final letters = _lettersOf(codePoints);
  if (letters.length < 2) return <DrawnPiece>[piece];
  final share = advance ~/ letters.length;
  return <DrawnPiece>[
    for (final (i, letter) in letters.indexed)
      () {
        final place = isRightToLeft ? letters.length - 1 - i : i;
        return (
          parts: place == 0 ? parts : const <GlyphPart>[],
          codePoints: letter,
          x: x + place * share,
          advance: share,
        );
      }(),
  ];
}

/// Splits [codePoints] into letters, each with the marks after it.
List<List<int>> _lettersOf(List<int> codePoints) {
  final letters = <List<int>>[];
  for (final code in codePoints) {
    if (letters.isNotEmpty && isArabicMark(code)) {
      letters.last.add(code);
    } else {
      letters.add(<int>[code]);
    }
  }
  return letters;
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
  if (part.isEmpty || end > codes.length) return false;
  final a = codes.sublist(at, end)..sort();
  return _startsWith(a, 0, List<int>.of(part)..sort());
}
