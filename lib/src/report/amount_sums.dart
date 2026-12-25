import 'pdf_amount.dart';

/// Exact sums of the columns of a report, for each currency in the order they
/// come.
final class AmountSums {
  final Map<PdfCurrency, Map<int, PdfAmount>> _sums =
      <PdfCurrency, Map<int, PdfAmount>>{};

  /// The sums of one currency each, by the number of their column.
  Iterable<Map<int, PdfAmount>> get byCurrency => _sums.values;

  void add(int column, PdfAmount amount) {
    final PdfAmount(:units, :currency) = amount;
    (_sums[currency] ??= <int, PdfAmount>{}).update(
      column,
      (sum) => PdfAmount.ofUnits(sum.units + units, currency),
      ifAbsent: () => amount,
    );
  }

  void addAll(Map<int, PdfAmount> amounts) => amounts.forEach(add);

  /// Zero for a column with no amount of the [currency].
  PdfAmount of(int column, PdfCurrency currency) =>
      _sums[currency]?[column] ?? PdfAmount.ofUnits(BigInt.zero, currency);
}
