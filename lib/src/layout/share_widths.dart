import 'pdf_element.dart';

/// Shares [room] among parts that stand side by side, [spacing] apart.
/// [fitWidthOf] says how wide the part of a number would be on its own.
///
/// Throws an [ArgumentError] for widths that leave no room for a part.
List<double> shareWidths(
  List<PdfWidth> widths,
  double room, {
  required double spacing,
  required double Function(int index) fitWidthOf,
}) {
  // What stays for the shares when the parts that fit ask for all there is.
  const leastForShares = 0.25;

  var free = room - (widths.length - 1) * spacing;
  var shares = 0.0;
  final fitted = <int, double>{};
  for (final (i, width) in widths.indexed) {
    switch (width) {
      case PdfFixedWidth(:final points):
        free -= _checked(points);
      case PdfSharedWidth(:final share):
        shares += _checked(share);
      case PdfFitWidth():
        fitted[i] = fitWidthOf(i);
    }
  }
  if (free < -_tolerance) throw _noRoom(free);
  final cap = _capOf(
    fitted.values,
    shares > 0 ? free * (1 - leastForShares) : free,
  );
  for (final (i, width) in fitted.entries.map((e) => (e.key, e.value))) {
    fitted[i] = width < cap ? width : cap;
  }
  free -= fitted.values.fold(0, (sum, width) => sum + width);
  return <double>[
    for (final (i, width) in widths.indexed)
      _positive(switch (width) {
        PdfFixedWidth(:final points) => points,
        PdfSharedWidth(:final share) => free * share / shares,
        PdfFitWidth() => fitted[i]!,
      }),
  ];
}

/// The most that one of [wanted] may take, for all to fit in [room]. The narrow
/// ones, such as amounts, keep what they want, and only the widest give way.
double _capOf(Iterable<double> wanted, double room) {
  final sorted = wanted.toList()..sort();
  var left = room;
  for (final (i, width) in sorted.indexed) {
    final even = left / (sorted.length - i);
    if (width > even) return even;
    left -= width;
  }
  return double.infinity;
}

double _checked(double value) => value >= 0 && value.isFinite
    ? value
    : throw ArgumentError.value(value, 'widths', 'must be zero or more');

double _positive(double width) => width > 0 ? width : throw _noRoom(width);

ArgumentError _noRoom(double width) =>
    ArgumentError.value(width, 'widths', 'leave no room for a part');

/// Widths are sums of many small numbers. This much is no overflow.
const double _tolerance = 0.001;
