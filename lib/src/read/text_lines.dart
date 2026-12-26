import 'dart:math';

import '../bidi/bidi_class.dart';
import 'line_units.dart';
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

List<TextBlock> _blocksIn(List<TextPiece> pieces) => <TextBlock>[
  for (final line in blockLinesOf(pieces)) ...line.map(TextBlock.new),
];

/// The [pieces] line by line from the top down, each line cut where a gap is
/// wider than [gap] times the size of its text.
List<List<List<TextPiece>>> blockLinesOf(
  List<TextPiece> pieces, {
  double gap = 1,
}) {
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
  return <List<List<TextPiece>>>[
    for (final line in lines)
      if (_blocksOf(line, gap) case final blocks when blocks.isNotEmpty) blocks,
  ];
}

/// Cuts a line where a wide gap is, such as that between two columns. Blocks
/// come in the order they were drawn.
List<List<TextPiece>> _blocksOf(List<(int, TextPiece)> line, double gap) {
  final byPlace = line.toList()
    ..sort((a, b) {
      final order = a.$2.left.compareTo(b.$2.left);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  final blocks = <List<(int, TextPiece)>>[];
  var right = double.negativeInfinity;
  for (final (index, piece) in byPlace) {
    if (blocks.isEmpty || piece.left - right > piece.size * gap) {
      blocks.add(<(int, TextPiece)>[]);
    }
    blocks.last.add((index, piece));
    if (piece.right > right) right = piece.right;
  }
  for (final block in blocks) {
    block.sort((a, b) => a.$1.compareTo(b.$1));
  }
  blocks.sort((a, b) => a.first.$1.compareTo(b.first.$1));
  return <List<TextPiece>>[
    for (final block in blocks)
      if (block.any((entry) => entry.$2.text.trim().isNotEmpty))
        <TextPiece>[for (final (_, piece) in block) piece],
  ];
}

PdfTextLine _read(List<TextPiece> pieces) {
  final units = unitsOf(pieces);
  final stated = pieces.first.line;
  final isStated =
      stated != null &&
      pieces.every((piece) => identical(piece.line, stated)) &&
      _isSameText(stated.text, units.map((unit) => unit.text).join());
  final spaced = isStated ? units : withSpaces(units);
  final text = isStated
      ? stated.text
      : typedOrder(spaced).map((piece) => piece.text).join();
  final first = pieces.first;
  final box = _boxOf(pieces.map(placeOfPiece), first.angle);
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

Point<double> _back(double along, double up, int angle) {
  if (angle == 0) return Point<double>(along, up);
  final (cosine, sine) = turnOf(angle);
  return Point<double>(along * cosine - up * sine, along * sine + up * cosine);
}

/// The box around [places] on the page itself.
LinePlace _boxOf(Iterable<LinePlace> places, int angle) {
  final all = around(places);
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

/// The words of a line, in the order of its [text].
List<PdfTextWord> _wordsOf(List<LineUnit> units, String text, int angle) {
  final words = <PdfTextWord>[];
  final letters = StringBuffer();
  var places = <LinePlace>[];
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
    places = <LinePlace>[];
  }

  for (final (:place, text: typed) in typedOrder(units)) {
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
