import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../shaping/arabic_joining.dart';
import 'pdf_text_document.dart';
import 'text_pieces.dart';

/// Puts the pieces of a page into lines, top down, each in the order it was
/// typed.
List<PdfTextLine> linesOf(List<TextPiece> pieces) {
  final ordered = pieces.indexed.toList()
    ..sort((a, b) {
      final byBaseline = b.$2.baseline.compareTo(a.$2.baseline);
      return byBaseline != 0 ? byBaseline : a.$1.compareTo(b.$1);
    });
  final lines = <List<TextPiece>>[];
  for (final (_, piece) in ordered) {
    if (lines.isEmpty ||
        lines.last.first.baseline - piece.baseline > piece.size.abs() * 0.3) {
      lines.add(<TextPiece>[]);
    }
    lines.last.add(piece);
  }
  return <PdfTextLine>[
    for (final line in lines)
      for (final block in _blocksOf(line)) _read(block),
  ];
}

/// Cuts a line where a wide gap is, such as that between two columns. Blocks
/// come in the order they were drawn.
List<List<TextPiece>> _blocksOf(List<TextPiece> line) {
  final byPlace = line.indexed.toList()
    ..sort((a, b) {
      final order = a.$2.left.compareTo(b.$2.left);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  final blocks = <List<(int, TextPiece)>>[];
  var right = double.negativeInfinity;
  for (final (index, piece) in byPlace) {
    if (blocks.isEmpty || piece.left - right > piece.size.abs()) {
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
      <TextPiece>[for (final (_, piece) in block) piece],
  ];
}

PdfTextLine _read(List<TextPiece> pieces) {
  final drawn = _drawnTexts(pieces);
  final stated = pieces.first.line;
  final isStated =
      stated != null &&
      pieces.every((piece) => identical(piece.line, stated)) &&
      _isSameText(stated.text, drawn.join());
  var left = pieces.first.left;
  var right = pieces.first.right;
  for (final piece in pieces) {
    if (piece.left < left) left = piece.left;
    if (piece.right > right) right = piece.right;
  }
  return PdfTextLine(
    text: isStated ? stated.text : typedTextOf(drawn),
    left: left,
    right: right,
    baseline: pieces.first.baseline,
  );
}

/// The texts of [pieces] from left to right, each letter with its marks.
List<String> _drawnTexts(List<TextPiece> pieces) {
  final units = <({String text, double left, int index})>[];
  // Marks that wait for the letter they are drawn in front of.
  final waiting = <TextPiece>[];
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
      _addToLast(units, waiting);
    }
    units.add((
      // From left to right, the last mark comes first.
      text: piece.text + _join(waiting.reversed),
      left: isSamePlace ? before : piece.left,
      index: units.length,
    ));
    waiting.clear();
  }
  if (waiting.isNotEmpty) _addToLast(units, waiting);
  units.sort((a, b) {
    final byPlace = a.left.compareTo(b.left);
    return byPlace != 0 ? byPlace : a.index.compareTo(b.index);
  });
  return <String>[for (final unit in units) unit.text];
}

bool _isSamePlace(TextPiece piece, double left) =>
    (piece.left - left).abs() < piece.size.abs() * 0.001;

String _join(Iterable<TextPiece> pieces) =>
    <String>[for (final piece in pieces) piece.text].join();

/// Marks with no letter at their place go with the one drawn before them, or
/// stand alone at the start.
void _addToLast(
  List<({String text, double left, int index})> units,
  List<TextPiece> marks,
) {
  if (units.isEmpty) {
    units.add((text: _join(marks.reversed), left: marks.first.left, index: 0));
  } else {
    final last = units.removeLast();
    units.add((
      text: last.text + _join(marks),
      left: last.left,
      index: last.index,
    ));
  }
  marks.clear();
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
