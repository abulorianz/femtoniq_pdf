import 'dart:math';

import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../shaping/arabic_joining.dart';
import 'matrix.dart';
import 'pdf_page_text.dart';
import 'reading_order.dart';
import 'text_pieces.dart';

/// Puts the pieces of a page into lines, in reading order, each in the order it
/// was typed.
List<PdfTextLine> linesOf(List<TextPiece> pieces) {
  // Turned text, such as a stamp, has lines of its own.
  final byAngle = <int, List<TextPiece>>{};
  for (final piece in pieces) {
    (byAngle[piece.angle] ??= <TextPiece>[]).add(piece);
  }
  final angles = byAngle.keys.toList()..sort();
  return <PdfTextLine>[
    for (final angle in angles)
      for (final block in inReadingOrder(_blocksIn(_once(byAngle[angle]!))))
        _read(block.pieces),
  ];
}

/// Leaves out letters that are drawn twice at one place to look bold.
List<TextPiece> _once(List<TextPiece> pieces) {
  final seen = <(String, int, int), TextPiece>{};
  bool isAgain(TextPiece piece) {
    if (piece.line != null || piece.right <= piece.left) return false;
    final step = max(piece.size * 0.1, 0.01);
    // Narrow letters may stand close to each other.
    final near = min(step, (piece.right - piece.left) * 0.4);
    final (x, y) = (
      (piece.left / step).round(),
      (piece.baseline / step).round(),
    );
    for (var i = -1; i <= 1; i++) {
      for (var j = -1; j <= 1; j++) {
        final other = seen[(piece.text, x + i, y + j)];
        if (other != null &&
            (other.left - piece.left).abs() < near &&
            (other.baseline - piece.baseline).abs() < near) {
          return true;
        }
      }
    }
    seen[(piece.text, x, y)] = piece;
    return false;
  }

  return <TextPiece>[
    for (final piece in pieces)
      if (!isAgain(piece)) piece,
  ];
}

List<TextBlock> _blocksIn(List<TextPiece> pieces) {
  final ordered = pieces.indexed.toList()
    ..sort((a, b) {
      final byBaseline = b.$2.baseline.compareTo(a.$2.baseline);
      return byBaseline != 0 ? byBaseline : a.$1.compareTo(b.$1);
    });
  final lines = <List<(int, TextPiece)>>[];
  for (final entry in ordered) {
    final piece = entry.$2;
    if (lines.isEmpty ||
        lines.last.first.$2.baseline - piece.baseline > piece.size * 0.3) {
      lines.add(<(int, TextPiece)>[]);
    }
    lines.last.add(entry);
  }
  return <TextBlock>[for (final line in lines) ..._blocksOf(line)];
}

/// Cuts a line where a wide gap is, such as that between two columns. Blocks
/// come in the order they were drawn.
List<TextBlock> _blocksOf(List<(int, TextPiece)> line) {
  final byPlace = line.toList()
    ..sort((a, b) {
      final order = a.$2.left.compareTo(b.$2.left);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  final blocks = <List<(int, TextPiece)>>[];
  var right = double.negativeInfinity;
  for (final (index, piece) in byPlace) {
    if (blocks.isEmpty || piece.left - right > piece.size) {
      blocks.add(<(int, TextPiece)>[]);
    }
    blocks.last.add((index, piece));
    if (piece.right > right) right = piece.right;
  }
  for (final block in blocks) {
    block.sort((a, b) => a.$1.compareTo(b.$1));
  }
  blocks.sort((a, b) => a.first.$1.compareTo(b.first.$1));
  return <TextBlock>[
    for (final block in blocks)
      if (block.any((entry) => entry.$2.text.trim().isNotEmpty))
        TextBlock(<TextPiece>[for (final (_, piece) in block) piece]),
  ];
}

PdfTextLine _read(List<TextPiece> pieces) {
  final units = _unitsOf(pieces);
  final stated = pieces.first.line;
  final isStated =
      stated != null &&
      pieces.every((piece) => identical(piece.line, stated)) &&
      _isSameText(stated.text, units.map((unit) => unit.text).join());
  final spaced = isStated ? units : _withSpaces(units);
  final text = isStated
      ? stated.text
      : typedTextOf(<String>[for (final unit in spaced) unit.text]);
  final first = pieces.first;
  final box = _boxOf(pieces.map(_placeOf), first.angle);
  final start = pieces.map((piece) => piece.left).reduce(min);
  return PdfTextLine(
    text: text,
    left: box.left,
    right: box.right,
    top: box.top,
    bottom: box.bottom,
    baseline: _back(start, first.baseline, first.angle).y,
    size: first.size,
    angle: first.angle,
    findWords: () => _wordsOf(spaced, text, first.angle),
  );
}

/// Where something is while its line goes to the right.
typedef _Place = ({double left, double right, double top, double bottom});

_Place _placeOf(TextPiece piece) => (
  left: min(piece.left, piece.right),
  right: max(piece.left, piece.right),
  top: piece.baseline + piece.top * piece.size,
  bottom: piece.baseline + piece.bottom * piece.size,
);

_Place _around(Iterable<_Place> places) => places.reduce(
  (a, b) => (
    left: min(a.left, b.left),
    right: max(a.right, b.right),
    top: max(a.top, b.top),
    bottom: min(a.bottom, b.bottom),
  ),
);

Point<double> _back(double along, double up, int angle) {
  if (angle == 0) return Point<double>(along, up);
  final (cosine, sine) = turnOf(angle);
  return Point<double>(along * cosine - up * sine, along * sine + up * cosine);
}

/// The box around [places] on the page itself.
_Place _boxOf(Iterable<_Place> places, int angle) {
  final all = _around(places);
  if (angle == 0) return all;
  final corners = <Point<double>>[
    _back(all.left, all.top, angle),
    _back(all.right, all.top, angle),
    _back(all.left, all.bottom, angle),
    _back(all.right, all.bottom, angle),
  ];
  return (
    left: corners.map((corner) => corner.x).reduce(min),
    right: corners.map((corner) => corner.x).reduce(max),
    top: corners.map((corner) => corner.y).reduce(max),
    bottom: corners.map((corner) => corner.y).reduce(min),
  );
}

/// A letter with its marks, or letters that are drawn together.
typedef _Unit = ({String text, _Place place, double size, double after});

/// The units of [pieces] from left to right.
List<_Unit> _unitsOf(List<TextPiece> pieces) {
  final units =
      <
        ({
          String text,
          double left,
          int index,
          _Place place,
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
        place: _placeOf(waiting.first),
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
      place: _placeOf(piece),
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
  return <_Unit>[
    for (final (:text, left: _, index: _, :place, :size, :after) in units)
      (text: text, place: place, size: size, after: after),
  ];
}

bool _isSamePlace(TextPiece piece, double left) =>
    (piece.left - left).abs() < piece.size * 0.001;

String _join(Iterable<TextPiece> pieces) =>
    <String>[for (final piece in pieces) piece.text].join();

/// Many programs draw no spaces, and only leave room between the words.
List<_Unit> _withSpaces(List<_Unit> units) {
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
  final out = <_Unit>[units.first];
  for (final (i, unit) in units.skip(1).indexed) {
    final before = out.last;
    if (gaps[i] > least && !_isBlank(before.text) && !_isBlank(unit.text)) {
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
      ));
    }
    out.add(unit);
  }
  return out;
}

/// The least gap that is a space, for a size of 1. A title may have its letters
/// set apart; numbers never count as such, since joining two would make another
/// one.
double _leastSpace(List<_Unit> units, List<double> gaps) {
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

bool _isBlank(String text) => text.trim().isEmpty;

/// The words of a line, in the order of its [text].
List<PdfTextWord> _wordsOf(List<_Unit> units, String text, int angle) {
  final words = <PdfTextWord>[];
  final letters = StringBuffer();
  var places = <_Place>[];
  void end() {
    if (places.isEmpty) return;
    final box = _boxOf(places, angle);
    words.add(
      PdfTextWord(
        text: '$letters',
        left: box.left,
        right: box.right,
        top: box.top,
        bottom: box.bottom,
      ),
    );
    letters.clear();
    places = <_Place>[];
  }

  final drawn = <String>[for (final unit in units) unit.text];
  for (final (:place, text: typed) in typedOrderOf(drawn)) {
    final parts = typed.split(RegExp(r'\s+'));
    final unit = units[place].place;
    for (final (i, part) in parts.indexed) {
      if (i > 0) end();
      if (part.isEmpty) continue;
      letters.write(part);
      places.add(unit);
    }
  }
  end();
  // A line that states its text knows better how its words are typed.
  final stated = text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
  if (stated.length != words.length) return words;
  final typed = stated.toList();
  return <PdfTextWord>[
    for (final (i, word) in words.indexed)
      if (_isSameText(typed[i], word.text))
        PdfTextWord(
          text: typed[i],
          left: word.left,
          right: word.right,
          top: word.top,
          bottom: word.bottom,
        )
      else
        word,
  ];
}

/// Whether [stated] has the characters of [drawn], in any order. A file cannot
/// state a text that is not on the page.
bool _isSameText(String stated, String drawn) {
  List<int> sorted(String text) => <int>[
    for (final code in text.runes)
      // A bracket and its mirrored partner count as one.
      mirrorOf(code) < code ? mirrorOf(code) : code,
  ]..sort();
  final a = sorted(stated);
  final b = sorted(drawn);
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
