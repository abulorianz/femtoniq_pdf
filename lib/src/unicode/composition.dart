import 'composition_data.dart';
import 'step_table.dart';

/// Whether [codePoint] is a mark that some letter can hold.
bool isComposingMark(int codePoint) =>
    codePoint >= 0x0300 && _marks.contains(codePoint);

/// Joins each letter with the marks after it that it can hold, as the
/// normalization form C of Unicode does, and gives it the place of the letter.
///
/// Letters that nothing is joined to stay as they are, and so does the order of
/// the marks that are left.
({List<int> codePoints, List<int> places}) composed(
  List<int> codePoints,
  List<int> places,
) {
  final joined = (codePoints: <int>[], places: <int>[]);
  for (var start = 0; start < codePoints.length;) {
    var end = start + 1;
    while (end < codePoints.length && _classOf(codePoints[end]) != 0) {
      end++;
    }
    final typed = <_Placed>[
      for (var i = start; i < end; i++) (codePoints[i], places[i]),
    ];
    final hasMark = typed.skip(1).any((it) => isComposingMark(it.$1));
    for (final (code, place) in hasMark ? _joined(typed) : typed) {
      joined.codePoints.add(code);
      joined.places.add(place);
    }
    start = end;
  }
  return joined;
}

typedef _Placed = (int codePoint, int place);

/// The letter at the start of [typed] with as many of its marks as it holds.
List<_Placed> _joined(List<_Placed> typed) {
  final (first, place) = typed.first;
  // A letter that holds a mark already may hold another one before it.
  final parts = _partsOf(first);
  final marks = <_Placed>[
    for (final mark in parts.skip(1)) (mark, place),
    ...typed.skip(1),
  ];
  // Marks of a lower class come first; those of one class keep their order.
  final order = List<int>.generate(marks.length, (i) => i)
    ..sort((a, b) {
      final byClass = _classOf(marks[a].$1) - _classOf(marks[b].$1);
      return byClass != 0 ? byClass : a - b;
    });
  var letter = parts.first;
  var lastLeft = 0;
  final left = <int>{};
  for (final i in order) {
    final mark = marks[i].$1;
    // One of the same class that is left stands between the two.
    final whole = _classOf(mark) == lastLeft ? null : _wholes[(letter, mark)];
    if (whole == null) {
      lastLeft = _classOf(mark);
      left.add(i);
    } else {
      letter = whole;
    }
  }
  if (letter == first) return typed;
  return <_Placed>[
    (letter, place),
    for (final (i, mark) in marks.indexed)
      if (left.contains(i)) mark,
  ];
}

/// The letter without its marks, and then the marks.
List<int> _partsOf(int code) => switch (_pairs[code]) {
  null => <int>[code],
  (final letter, final mark) => <int>[..._partsOf(letter), mark],
};

int _classOf(int code) =>
    code < 0x0300 ? 0 : stepValue(combiningClassSteps, code);

final Map<(int, int), int> _wholes = <(int, int), int>{
  for (var i = 0; i < compositionTriples.length; i += 3)
    (compositionTriples[i], compositionTriples[i + 1]):
        compositionTriples[i + 2],
};

final Map<int, (int, int)> _pairs = <int, (int, int)>{
  for (final MapEntry(key: pair, value: whole) in _wholes.entries) whole: pair,
};

final Set<int> _marks = <int>{for (final (_, mark) in _wholes.keys) mark};
