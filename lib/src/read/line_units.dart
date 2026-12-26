import 'dart:math';

import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../shaping/arabic_joining.dart';
import 'text_pieces.dart';

/// Where something is while its line goes to the right.
typedef LinePlace = ({double left, double right, double top, double bottom});

LinePlace placeOfPiece(TextPiece piece) => (
  left: min(piece.left, piece.right),
  right: max(piece.left, piece.right),
  top: piece.baseline + piece.top * piece.size,
  bottom: piece.baseline + piece.bottom * piece.size,
);

LinePlace around(Iterable<LinePlace> places) => places.reduce(
  (a, b) => (
    left: min(a.left, b.left),
    right: max(a.right, b.right),
    top: max(a.top, b.top),
    bottom: min(a.bottom, b.bottom),
  ),
);

/// A letter with its marks, or letters that are drawn together.
typedef LineUnit = ({
  String text,
  LinePlace place,
  double size,
  double after,

  /// When it was drawn. A space that was not drawn has the time of the letter
  /// after it.
  int time,
});

/// The units of [pieces] from left to right.
List<LineUnit> unitsOf(List<TextPiece> pieces) {
  final units =
      <
        ({
          String text,
          double left,
          int index,
          LinePlace place,
          double size,
          double after,
        })
      >[];
  // Marks that wait for the letter they are drawn in front of.
  final waiting = <TextPiece>[];
  // Marks with no letter at their place go with the one drawn before them, or
  // stand alone at the start.
  void addToLast() {
    if (units.isEmpty) {
      units.add((
        text: _join(waiting.reversed),
        left: waiting.first.left,
        index: 0,
        place: placeOfPiece(waiting.first),
        size: waiting.first.size,
        after: 0,
      ));
    } else {
      final last = units.removeLast();
      units.add((
        text: last.text + _join(waiting),
        left: last.left,
        index: last.index,
        place: last.place,
        size: last.size,
        after: last.after,
      ));
    }
    waiting.clear();
  }

  for (final piece in pieces) {
    if (piece.text.isEmpty) continue;
    if (piece.text.runes.every(isArabicMark)) {
      waiting.add(piece);
      continue;
    }
    // Places in a file are rounded. Two pieces at one place, such as a letter
    // and an invisible joiner, keep the order they were drawn in.
    final before = units.isEmpty ? double.nan : units.last.left;
    final isSamePlace = _isSamePlace(piece, before);
    if (waiting.isNotEmpty && !_isSamePlace(piece, waiting.last.left)) {
      addToLast();
    }
    units.add((
      // From left to right, the last mark comes first.
      text: piece.text + _join(waiting.reversed),
      left: isSamePlace ? before : piece.left,
      index: units.length,
      place: placeOfPiece(piece),
      size: piece.size,
      after: piece.spaceAfter,
    ));
    waiting.clear();
  }
  if (waiting.isNotEmpty) addToLast();
  units.sort((a, b) {
    final byPlace = a.left.compareTo(b.left);
    return byPlace != 0 ? byPlace : a.index.compareTo(b.index);
  });
  return <LineUnit>[
    for (final (:text, left: _, index: time, :place, :size, :after) in units)
      (text: text, place: place, size: size, after: after, time: time),
  ];
}

bool _isSamePlace(TextPiece piece, double left) =>
    (piece.left - left).abs() < piece.size * 0.001;

String _join(Iterable<TextPiece> pieces) =>
    <String>[for (final piece in pieces) piece.text].join();

/// The [units] in the order they were typed.
///
/// `125 IQD` and `IQD 125` look the same inside an Arabic line. Most programs
/// draw what was typed first before the rest, so a number that was drawn before
/// the letters at its left was typed before them.
List<({int place, String text})> typedOrder(List<LineUnit> units) {
  final order = typedOrderOf(<String>[for (final unit in units) unit.text]);
  BidiClass classAt(int i) => BidiClass.of(order[i].text.runes.first);
  bool isLeftward(int i) => switch (classAt(i)) {
    BidiClass.r || BidiClass.al || BidiClass.an => true,
    _ => false,
  };
  bool isNumber(int i) => switch (classAt(i)) {
    BidiClass.en || BidiClass.es || BidiClass.cs || BidiClass.et => true,
    _ => false,
  };
  bool isBlank(int i) => isBlankText(order[i].text);
  int timeOf(int i) => units[order[i].place].time;
  if (!Iterable<int>.generate(order.length).any(isLeftward)) return order;

  for (var gap = 1; gap + 1 < order.length; gap++) {
    if (!isBlank(gap) || !isNumber(gap + 1)) continue;
    var end = gap + 1;
    while (end < order.length && isNumber(end)) {
      end++;
    }
    if (end < order.length && !isBlank(end) && !isLeftward(end)) continue;
    final drawn = <int>[for (var i = gap + 1; i < end; i++) timeOf(i)];
    final last = drawn.reduce(max);
    // The words before it that were drawn later.
    var start = gap;
    for (var i = gap - 1; i >= 0 && !isLeftward(i); i--) {
      if (!isBlank(i) && timeOf(i) < last) break;
      if (!isBlank(i) && (i == 0 || isBlank(i - 1) || isLeftward(i - 1))) {
        start = i;
      }
    }
    final hasLetter = Iterable<int>.generate(
      gap - start,
      (i) => start + i,
    ).any((i) => classAt(i) == BidiClass.l);
    if (!hasLetter) continue;
    order.setRange(start, end, <({int place, String text})>[
      ...order.sublist(gap + 1, end),
      order[gap],
      ...order.sublist(start, gap),
    ]);
    gap = end;
  }
  return order;
}

/// Many programs draw no spaces, and only leave room between the words.
List<LineUnit> withSpaces(List<LineUnit> units) {
  if (units.length < 2) return units;
  final gaps = <double>[];
  var right = units.first.place.right;
  var after = units.first.after;
  for (final unit in units.skip(1)) {
    gaps.add((unit.place.left - right - after) / max(unit.size, 0.01));
    right = max(right, unit.place.right);
    after = unit.after;
  }
  final least = _leastSpace(units, gaps);
  final out = <LineUnit>[units.first];
  for (final (i, unit) in units.skip(1).indexed) {
    final before = out.last;
    if (gaps[i] > least &&
        !isBlankText(before.text) &&
        !isBlankText(unit.text)) {
      out.add((
        text: ' ',
        place: (
          left: before.place.right,
          right: unit.place.left,
          top: unit.place.top,
          bottom: unit.place.bottom,
        ),
        size: unit.size,
        after: 0,
        time: unit.time,
      ));
    }
    out.add(unit);
  }
  return out;
}

/// The least gap that is a space, for a size of 1. A title may have its letters
/// set apart; numbers never count as such, since joining two would make another
/// one.
double _leastSpace(List<LineUnit> units, List<double> gaps) {
  const usual = 0.17;
  if (units.length < 8) return usual;
  final isApart =
      units.every(
        (unit) => unit.text.runes.every(
          (code) => BidiClass.of(code) == BidiClass.l || code == 0x20,
        ),
      ) &&
      gaps.where((gap) => gap > usual).length > gaps.length * 0.7;
  if (!isApart) return usual;
  final sorted = gaps.toList()..sort();
  return sorted[sorted.length ~/ 2] + usual;
}

bool isBlankText(String text) => text.trim().isEmpty;
