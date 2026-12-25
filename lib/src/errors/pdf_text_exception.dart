/// Why a text cannot be written. The names are fixed: compare them, and show
/// your own message for each.
enum PdfTextError {
  /// The font has no shape for a character. Nothing is drawn in its place.
  missingGlyph,

  /// A character this version cannot lay out correctly yet.
  unsupportedCharacter,

  /// A number, or a text that is to stay whole, does not fit in its place, even at seven tenths of its size. It
  /// is never cut nor broken over two lines.
  numberTooWide,

  /// A line, or a picture, is higher than the room between the margins of the
  /// page, or its header and footer leave none.
  lineTooHigh,
}

/// Thrown instead of writing a text wrongly.
final class PdfTextException implements Exception {
  const PdfTextException(this.error, {this.codePoint, this.index});

  final PdfTextError error;

  /// The Unicode code point at fault, when one is.
  final int? codePoint;

  /// Where [codePoint] is, counted in code points from the start of the text.
  final int? index;

  @override
  String toString() {
    final code = codePoint;
    if (code == null) return 'PdfTextException(${error.name})';
    final hex = code.toRadixString(16).toUpperCase().padLeft(4, '0');
    return 'PdfTextException(${error.name}): U+$hex at $index';
  }
}
