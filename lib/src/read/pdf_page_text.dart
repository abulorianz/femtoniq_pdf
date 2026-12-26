import 'text_font.dart';

/// The text of a page, line by line.
final class PdfPageText {
  const PdfPageText({
    required this.width,
    required this.height,
    required this.lines,
    this.unreadable = const <PdfUnreadable>[],
  });

  /// Of the page as it is seen, in points.
  final double width;
  final double height;

  /// In reading order, from the top down. Two columns of text come one after the
  /// other, and the cells of a table row by row.
  final List<PdfTextLine> lines;

  /// Which letters could not be read, and why. They are U+FFFD in the text.
  final List<PdfUnreadable> unreadable;

  /// All lines, with a line break between them.
  String get text => lines.map((line) => line.text).join('\n');
}

/// Letters of a font that could not be read.
final class PdfUnreadable {
  const PdfUnreadable(this.reason, this.count, this.font);

  final PdfUnreadableReason reason;

  /// How many letters of the page.
  final int count;

  /// The name of the font in the file. It may be empty.
  final String font;

  @override
  String toString() => 'PdfUnreadable: $count letters of "$font", $reason';
}

/// A line of text, or the part of it in one column or cell.
///
/// Places are in points, from the left and the bottom of the page as it is seen.
final class PdfTextLine {
  PdfTextLine({
    required this.text,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.baseline,
    required this.size,
    required this.angle,
    required List<PdfTextWord> Function() findWords,
  }) : _findWords = findWords;

  /// As it was typed, also where it goes from right to left.
  final String text;
  final double left;
  final double right;
  final double top;
  final double bottom;

  /// The height that the letters stand on, where the line starts.
  final double baseline;

  /// Of its first letter, in points.
  final double size;

  /// How far the line is turned to the left, in whole degrees: 0 for almost all,
  /// and 90 for one that goes up.
  final int angle;

  final List<PdfTextWord> Function() _findWords;

  /// The words with their places, in the order of the [text]. They are worked
  /// out when they are first asked for.
  late final List<PdfTextWord> words = _findWords();
}

/// A word, or a number, where it stands on the page.
final class PdfTextWord {
  const PdfTextWord({
    required this.text,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
  });

  final String text;
  final double left;
  final double right;
  final double top;
  final double bottom;

  @override
  String toString() => text;
}
