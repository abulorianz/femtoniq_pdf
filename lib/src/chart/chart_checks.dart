import 'chart_number.dart';
import 'pdf_chart_series.dart';

/// The numbers of each series. Throws an [ArgumentError] when one has not a
/// value for each label.
List<List<ChartNumber?>> numbersOf(
  List<PdfChartSeries> series,
  List<String> labels,
) => <List<ChartNumber?>>[
  for (final one in series)
    one.values.length == labels.length
        ? ChartNumber.all(one.values)
        : throw ArgumentError.value(
            one.values.length,
            'series',
            '"${one.name}" must have a value for each of the '
                '${labels.length} labels',
          ),
];

/// Parts of a whole cannot be below zero.
void checkNoneBelowZero(Iterable<ChartNumber?> numbers) {
  for (final number in numbers) {
    if (number != null && number.value < 0) {
      throw ArgumentError.value(
        number.text,
        'values',
        'must not be below zero for parts of a whole',
      );
    }
  }
}

void checkHeight(double height) {
  if (height > 0 && height.isFinite) return;
  throw ArgumentError.value(height, 'height', 'must be more than zero');
}
