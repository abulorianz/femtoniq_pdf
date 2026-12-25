/// The value for [codePoint] in a table of pairs: a code point, and the value
/// from there on. The first pair starts at 0.
int stepValue(List<int> steps, int codePoint) {
  var low = 0;
  var high = steps.length ~/ 2 - 1;
  while (low < high) {
    final middle = (low + high + 1) ~/ 2;
    if (steps[middle * 2] <= codePoint) {
      low = middle;
    } else {
      high = middle - 1;
    }
  }
  return steps[low * 2 + 1];
}
