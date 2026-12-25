import 'arabic_joining.dart';

/// A glyph while a line is being shaped. Offsets are in font units.
final class GlyphSlot {
  GlyphSlot({
    required this.glyph,
    required this.kind,
    required this.codePoints,
    required this.start,
    required this.end,
    this.form,
    this.isMark = false,
    this.isMirrored = false,
  }) : isExtra = false;

  /// Another glyph for the same place, which draws no character of its own.
  GlyphSlot.extra(GlyphSlot of, {required this.glyph, required this.kind})
    : isExtra = true,
      codePoints = const <int>[],
      start = of.start,
      end = of.end,
      form = of.form,
      isMark = of.isMark,
      isMirrored = of.isMirrored,
      ligature = of.ligature,
      ligaturePart = of.ligaturePart;

  /// Whether the font added this glyph to the one before it.
  final bool isExtra;

  int glyph;

  /// The class of [glyph] in the font's `GDEF` table.
  int kind;

  /// The characters this glyph draws.
  List<int> codePoints;

  /// The part of the text this glyph shares with the glyphs merged with it,
  /// counted in code points.
  int start;
  int end;

  final LetterForm? form;

  /// Whether [glyph] is already the mirrored partner of the character.
  final bool isMirrored;

  /// Whether the character is a mark, for fonts without glyph classes.
  bool isMark;

  /// Which ligature the glyph is, or stands on; 0 for none.
  int ligature = 0;

  /// The part of [ligature] a mark stands on, from 1; 0 for the ligature
  /// itself.
  int ligaturePart = 0;

  /// How many parts the glyph has when it is a ligature.
  int partCount = 1;

  int advance = 0;
  int dx = 0;
  int dy = 0;

  /// The glyph this mark is placed on, or `null`.
  GlyphSlot? anchor;

  /// The neighbour whose height this letter follows in a slanted line of
  /// letters, or `null`.
  GlyphSlot? leans;

  // Where the glyph stands in its run, once it [isPlaced].
  bool isPlaced = false;
  int left = 0;
  int x = 0;
  int y = 0;

  bool get isNonJoiner =>
      codePoints.length == 1 && codePoints[0] == zeroWidthNonJoiner;

  bool get isJoiner =>
      codePoints.length == 1 && codePoints[0] == zeroWidthJoiner;
}
