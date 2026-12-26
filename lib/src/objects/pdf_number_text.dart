/// [value] as a PDF number: plain decimal, at most three places, and the same
/// text on every platform.
String pdfNumberText(num value) {
  final whole = _thousandthsOf(value);
  if (whole != null) return _textOf(whole);
  final text = value.toStringAsFixed(3);
  var end = text.length;
  while (text.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  if (text.codeUnitAt(end - 1) == 0x2E) end--;
  final short = text.substring(0, end);
  return short == '-0' ? '0' : short;
}

/// [value] as a PDF number with all of its digits, for one that comes from
/// another file.
String exactNumberText(num value) {
  if (_thousandthsOf(value) case final whole? when whole / 1000 == value) {
    return _textOf(whole);
  }
  final text = '$value';
  // PDF has no powers of ten.
  if (!text.contains('e')) return text;
  final digits = value.toStringAsFixed(20);
  return digits.contains('e') ? pdfNumberText(0) : digits;
}

/// The number that [pdfNumberText] states for [value].
double pdfNumberValue(num value) {
  final whole = _thousandthsOf(value);
  // Dividing whole numbers gives the double that reading the text gives.
  return whole == null ? double.parse(pdfNumberText(value)) : whole / 1000;
}

/// [value] in thousandths, or `null` when only its exact digits can tell how
/// to round it.
int? _thousandthsOf(num value) {
  final thousandths = value * 1000.0;
  final whole = thousandths.roundToDouble();
  // Far from the middle between two texts, and small enough for the error of
  // the multiplication not to count.
  final isClear =
      thousandths.abs() < 1e9 && (thousandths - whole).abs() < 0.499;
  return isClear ? whole.toInt() : null;
}

String _textOf(int thousandths) {
  final size = thousandths.abs();
  final sign = thousandths < 0 ? '-' : '';
  final rest = size % 1000;
  if (rest == 0) return '$sign${size ~/ 1000}';
  final places = '$rest'.padLeft(3, '0');
  var end = 3;
  while (places.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  return '$sign${size ~/ 1000}.${places.substring(0, end)}';
}
