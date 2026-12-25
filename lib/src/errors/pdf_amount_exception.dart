/// Why an amount cannot be written. The names are fixed: compare them, and show
/// your own message for each.
enum PdfAmountError {
  /// Not digits 0-9 with at most one point and a minus before them, such as
  /// `1250000` or `-12.50`.
  notANumber,

  /// More decimals than the currency has. It is never rounded.
  tooManyDecimals,
}

/// Thrown instead of writing a wrong amount.
final class PdfAmountException implements Exception {
  const PdfAmountException(this.error, this.text);

  final PdfAmountError error;

  /// The amount as the app gave it.
  final String text;

  @override
  String toString() => 'PdfAmountException(${error.name}): "$text"';
}
