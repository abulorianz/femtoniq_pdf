/// Why a font cannot be used. The names are fixed: compare them, and show
/// your own message for each.
enum PdfFontError {
  /// Not a font, or a font that is cut short or broken inside.
  damaged,

  /// A valid font that uses something this package does not support yet,
  /// such as CFF outlines or a layout rule of an unsupported kind.
  unsupported,

  /// The font's own licensing bits forbid embedding it, or a part of it.
  embeddingForbidden,
}

/// Thrown when a font cannot be parsed, shaped with or embedded.
final class PdfFontException implements Exception {
  const PdfFontException(this.error, this.detail);

  final PdfFontError error;

  /// A short English note for logs. Not stable between versions.
  final String detail;

  @override
  String toString() => 'PdfFontException(${error.name}): $detail';
}
