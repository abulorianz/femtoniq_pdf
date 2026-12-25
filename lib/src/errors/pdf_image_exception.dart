/// Why a picture cannot be used. The names are fixed: compare them, and show
/// your own message for each.
enum PdfImageError {
  /// Neither PNG nor JPEG.
  unknownFormat,

  /// Cut short, or broken inside.
  damaged,

  /// A valid picture of a rare kind that PDF has no place for, such as a
  /// lossless JPEG.
  unsupported,

  /// More than 40 million dots.
  tooLarge,
}

/// Thrown when a picture cannot be read.
final class PdfImageException implements Exception {
  const PdfImageException(this.error, this.detail);

  final PdfImageError error;

  /// A short English note for logs. Not stable between versions.
  final String detail;

  @override
  String toString() => 'PdfImageException(${error.name}): $detail';
}
