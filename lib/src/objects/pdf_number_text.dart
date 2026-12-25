/// [value] as a PDF number: plain decimal, at most three places, and the same
/// text on every platform.
String pdfNumberText(num value) {
  final text = value.toStringAsFixed(3);
  var end = text.length;
  while (text.codeUnitAt(end - 1) == 0x30) {
    end--;
  }
  if (text.codeUnitAt(end - 1) == 0x2E) end--;
  final short = text.substring(0, end);
  return short == '-0' ? '0' : short;
}
