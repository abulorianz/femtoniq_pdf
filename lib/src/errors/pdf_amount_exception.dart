/// Why an amount cannot be written. The names are fixed: compare them, and show
/// your own message for each.
enum PdfAmountError {
  /// Not digits 0-9 with at most one point and a minus before them, such as
  /// `1250000` or `-12.50`.
  notANumber,

  /// More decimals than the currency has. It is never rounded.
  tooManyDecimals,
}

/// Thrown when a total of the app is not the sum of its rows.
final class PdfTotalException implements Exception {
  const PdfTotalException({
    required this.given,
    required this.counted,
    required this.column,
    this.group,
  });

  /// The total of the app, such as `1,250,000 IQD`.
  final String given;

  /// The sum of the rows.
  final String counted;

  /// The title of the column.
  final String column;

  /// The name of the group whose subtotal it is, or `null` for a total of the
  /// report.
  final String? group;

  @override
  String toString() {
    final place = group == null ? '"$column"' : '"$column" of "$group"';
    return 'PdfTotalException: $place is given as $given, '
        'but its rows add up to $counted';
  }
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
