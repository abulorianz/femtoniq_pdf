import '../shaping/arabic_joining.dart';
import 'pdf_read_result.dart';
import 'pdf_text_document.dart';
import 'text_pieces.dart';

/// Puts the pieces of a page into lines, top down, each in reading order.
///
/// A line is read from the right or from the left. Lines that mix the two
/// need the bidirectional algorithm, which comes later.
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
  return <PdfTextLine>[for (final line in lines) _read(line)];
}

PdfTextLine _read(List<TextPiece> pieces) {
  // Marks have no width of their own; they go with the letter before them.
  final units = <({StringBuffer text, double left, int index})>[];
  var left = pieces.first.left;
  var right = pieces.first.right;
  for (final piece in pieces) {
    if (piece.left < left) left = piece.left;
    if (piece.right > right) right = piece.right;
    if (units.isNotEmpty && piece.text.runes.every(isArabicMark)) {
      units.last.text.write(piece.text);
    } else {
      // Places in a file are rounded. Two pieces at one place, such as a
      // letter and an invisible joiner, keep the order they were drawn in.
      final before = units.isEmpty ? double.nan : units.last.left;
      final isSamePlace =
          (piece.left - before).abs() < piece.size.abs() * 0.001;
      units.add((
        text: StringBuffer(piece.text),
        left: isSamePlace ? before : piece.left,
        index: units.length,
      ));
    }
  }
  final sign = _isRightToLeft(pieces) ? -1 : 1;
  units.sort((a, b) {
    final byPlace = a.left.compareTo(b.left);
    return sign * (byPlace != 0 ? byPlace : a.index.compareTo(b.index));
  });
  return PdfTextLine(
    text: <String>[for (final unit in units) '${unit.text}'].join(),
    left: left,
    right: right,
    baseline: pieces.first.baseline,
  );
}

bool _isRightToLeft(List<TextPiece> pieces) {
  var hasRight = false;
  var hasLeft = false;
  for (final piece in pieces) {
    for (final code in piece.text.runes) {
      if (_isRightLetter(code)) {
        hasRight = true;
      } else if (_isLeftLetterOrDigit(code)) {
        hasLeft = true;
      }
    }
  }
  if (hasRight && hasLeft) {
    throw const ReadStopped.unsupported('a line of mixed directions');
  }
  return hasRight;
}

/// The Hebrew, Arabic and neighbouring blocks, and the older joined forms.
bool _isRightLetter(int code) =>
    (code >= 0x0590 && code <= 0x08FF) ||
    (code >= 0xFB1D && code <= 0xFDFF) ||
    (code >= 0xFE70 && code <= 0xFEFC);

bool _isLeftLetterOrDigit(int code) =>
    (code >= 0x30 && code <= 0x39) ||
    (code >= 0x41 && code <= 0x5A) ||
    (code >= 0x61 && code <= 0x7A) ||
    (code >= 0xC0 && code <= 0x058F);
