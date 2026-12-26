/// Why a file could not be changed. The names are fixed: compare them, and show
/// your own message for each.
enum PdfEditError {
  /// The file is locked, and the app has not agreed to write it without its
  /// lock.
  lockedFile,

  /// A page is made of more than the limits of the read allow.
  tooLarge,
}

/// Thrown when a file cannot be changed as asked.
final class PdfEditException implements Exception {
  const PdfEditException(this.error, this.detail);

  final PdfEditError error;

  /// A short English note for logs. Not stable between versions.
  final String detail;

  @override
  String toString() => 'PdfEditException(${error.name}): $detail';
}
