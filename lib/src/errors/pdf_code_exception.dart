/// Why a barcode or a QR code cannot be made. The names are fixed: compare them,
/// and show your own message for each.
enum PdfCodeError {
  /// More than the code can hold.
  tooLong,

  /// A letter or a number of digits that the kind of code does not have.
  notAllowed,

  /// The last digit of an EAN-13 does not fit the others: one is typed wrong.
  wrongCheckDigit,

  /// There is no room for lines that a scanner can tell apart.
  tooWide,
}

/// Thrown for a code that cannot be made, or could not be scanned.
final class PdfCodeException implements Exception {
  const PdfCodeException(this.error, this.data);

  final PdfCodeError error;

  /// What the code was to hold.
  final String data;

  @override
  String toString() => 'PdfCodeException(${error.name}): "$data"';
}
