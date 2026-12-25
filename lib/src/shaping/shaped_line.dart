/// A glyph in its place on a line. Measures are in font units; [x] is counted
/// from the left end of its run, [y] up from the baseline.
final class PlacedGlyph {
  const PlacedGlyph(
    this.glyph,
    this.codePoints,
    this.x,
    this.y, {
    this.isMark = false,
  });

  final int glyph;

  /// The characters the glyph draws.
  final List<int> codePoints;
  final int x;
  final int y;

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

  /// Whether the glyphs, read one after the other, give [codePoints].
  bool get readsAsTyped {
    var i = 0;
    for (final glyph in glyphs) {
      for (final codePoint in glyph.codePoints) {
        if (i >= codePoints.length || codePoints[i++] != codePoint) {
          return false;
        }
      }
    }
    return i == codePoints.length;
  }
}

/// A part of a line in one script and one direction.
final class ShapedRun {
  const ShapedRun(this.clusters, this.width, {required this.isRightToLeft});

  /// In reading order.
  final List<GlyphCluster> clusters;

  /// In font units.
  final int width;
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

  /// In font units.
  int get width => runs.fold(0, (sum, run) => sum + run.width);
}
