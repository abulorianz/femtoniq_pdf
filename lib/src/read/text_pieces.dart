import 'text_font.dart';

/// A piece of text where it stands on the page. The page is turned so that the
/// lines of the piece go to the right.
final class TextPiece {
  const TextPiece(
    this.text,
    this.left,
    this.right,
    this.baseline,
    this.size, {
    this.angle = 0,
    this.top = 0.75,
    this.bottom = -0.25,
    this.spaceAfter = 0,
    this.line,
  });

  /// The same, on a page that is turned.
  TextPiece turnedTo(int angle) => TextPiece(
    text,
    left,
    right,
    baseline,
    size,
    angle: angle,
    top: top,
    bottom: bottom,
    spaceAfter: spaceAfter,
    line: line,
  );

  /// U+FFFD when it cannot be read.
  final String text;
  final double left;
  final double right;
  final double baseline;
  final double size;

  /// How far the line is turned to the left, in whole degrees from 0 to 359.
  final int angle;

  /// How far its font reaches above and below the line, for a size of 1.
  final double top;
  final double bottom;

  /// The room that the page leaves after each letter of this text.
  final double spaceAfter;

  /// What the line this piece belongs to says of itself, if it does.
  final StatedLine? line;
}

/// The typed text of a line, stated by the program that wrote it.
final class StatedLine {
  const StatedLine(this.text);

  final String text;
}

/// Letters of one font that could not be read.
final class UnreadLetters {
  UnreadLetters(this.font);

  final TextFont font;
  var count = 0;
}
