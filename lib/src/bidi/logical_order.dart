import 'bidi_class.dart';
import 'bidi_levels.dart';

/// Characters put back in the order they were typed.
final class LogicalOrder {
  const LogicalOrder(this.places, this.levels);

  /// For each character as typed, its place from left to right on the page.
  final List<int> places;

  /// The level of each character, as typed. Those with an odd level that have
  /// a mirrored partner are drawn as that partner.
  final List<int> levels;
}

/// Finds the typed order of a line that is seen from left to right as [drawn].
/// [paragraph] is 0 when the line starts at the left, 1 when at the right.
///
/// The algorithm for writing a line is not made to be undone. So this looks
/// for an order that the algorithm would draw exactly as seen, starting from
/// a first reading and correcting it. Some lines can be typed in two ways that
/// look the same, such as `INV-10` and `10-INV` in an Arabic line; the more
/// likely one is given. When nothing fits, it gives the first reading.
LogicalOrder logicalOrderOf(List<int> drawn, {required int paragraph}) {
  final reading = _firstReading(drawn, paragraph);
  final plain = List<int>.filled(drawn.length, paragraph);
  return _correct(drawn, reading, paragraph) ??
      _correct(drawn, plain, paragraph) ??
      _orderFrom(reading);
}

/// Turning a drawn line around level by level gives the typed one.
LogicalOrder _orderFrom(List<int> drawnLevels) {
  final places = visualOrder(drawnLevels);
  return LogicalOrder(places, <int>[
    for (final place in places) drawnLevels[place],
  ]);
}

LogicalOrder? _correct(List<int> drawn, List<int> drawnLevels, int paragraph) {
  const mostTries = 16;
  var LogicalOrder(:places, :levels) = _orderFrom(drawnLevels);
  for (var tries = 0; tries < mostTries; tries++) {
    final found = _levelsOf(drawn, places, levels, paragraph);
    if (_isSame(found, levels)) return LogicalOrder(places, levels);
    levels = found;
    places = List<int>.filled(drawn.length, 0);
    for (final (place, typed) in visualOrder(levels).indexed) {
      places[typed] = place;
    }
  }
  return null;
}

/// The levels a person would see in the drawn line: words and numbers that
/// belong together stay together, with the signs between them.
List<int> _firstReading(List<int> drawn, int paragraph) {
  final classes = drawn.map(BidiClass.of).toList();
  final levels = List<int>.filled(drawn.length, paragraph);
  bool isRight(int i) =>
      classes[i] == BidiClass.r || classes[i] == BidiClass.al;
  bool isLeft(int i) => classes[i] == BidiClass.l;
  bool isNumber(int i) =>
      classes[i] == BidiClass.en || classes[i] == BidiClass.an;

  void raise(bool Function(int) starts, bool Function(int) stops, int level) {
    for (var i = 0; i < drawn.length; i++) {
      if (!starts(i)) continue;
      var last = i;
      for (var j = i; j < drawn.length && !stops(j); j++) {
        if (starts(j)) last = j;
      }
      levels.fillRange(i, last + 1, level);
      i = last;
    }
  }

  if (paragraph == 1) {
    raise((i) => isLeft(i) || isNumber(i), isRight, 2);
  } else {
    raise(isRight, isLeft, 1);
    raise((i) => levels[i] == 1 && isNumber(i), (i) => !isNumber(i), 2);
  }
  return levels;
}

List<int> _levelsOf(
  List<int> drawn,
  List<int> places,
  List<int> levels,
  int paragraph,
) {
  final typed = <int>[
    for (final (i, place) in places.indexed)
      levels[i].isOdd ? mirrorOf(drawn[place]) : drawn[place],
  ];
  return resolveBidi(
    typed.map(BidiClass.of).toList(),
    codePoints: typed,
    paragraph: paragraph,
  ).levels;
}

bool _isSame(List<int> a, List<int> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
