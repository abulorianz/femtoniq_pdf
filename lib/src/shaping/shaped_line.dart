import '../font/pdf_font.dart';

/// A glyph in its place on a line. Measures are in font units; [x] is counted
/// from the left end of its run, [y] up from the baseline.
final class PlacedGlyph {
  const PlacedGlyph(
    this.glyph,
    this.codePoints,
    this.x,
    this.y, {
    required this.left,
    required this.advance,
    this.isMark = false,
  });

  final int glyph;

  /// The characters the glyph draws. A glyph that a font adds to another one,
  /// such as the dots of a letter, has none of its own.
  final List<int> codePoints;
  final int x;
  final int y;

  /// The room it takes on this line, which the font may set by the letters
  /// around it: from [left], [advance] wide. The glyph may be drawn off it.
  final int left;
  final int advance;

  /// Whether it stands on a letter and takes no room of its own.
  final bool isMark;
}

/// Glyphs that draw a piece of the text together and cannot be told apart by
/// letter, such as a ligature with its marks. Mostly a single glyph.
final class GlyphCluster {
  const GlyphCluster(this.codePoints, this.glyphs);

  /// The piece of the text, in the order it was typed.
  final List<int> codePoints;

  /// The glyphs, letters before their marks.
  final List<PlacedGlyph> glyphs;
}

/// A part of a line in one font, size and colour, one script and one direction.
final class ShapedRun {
  const ShapedRun(
    this.clusters,
    this.width, {
    required this.font,
    required this.size,
    required this.color,
    required this.isRightToLeft,
  });

  /// In reading order.
  final List<GlyphCluster> clusters;

  /// In the units of [font].
  final int width;
  final PdfFont font;

  /// The font size, in points.
  final double size;

  /// Red, green and blue, a byte each.
  final int color;
  final bool isRightToLeft;
}

/// A line of text turned into glyphs.
final class ShapedLine {
  const ShapedLine(
    this.runs, {
    required this.codePoints,
    required this.isRightToLeft,
  });

  /// From left to right, as they stand on the page.
  final List<ShapedRun> runs;

  /// The text of the line, in the order it was typed.
  final List<int> codePoints;

  /// The direction of the line as a whole: where it starts.
  final bool isRightToLeft;

  /// In points.
  double get width => runs.fold(
    0,
    (sum, run) => sum + run.width * run.size / run.font.unitsPerEm,
  );
}
