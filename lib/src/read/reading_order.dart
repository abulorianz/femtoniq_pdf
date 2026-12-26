import 'dart:math';

import '../bidi/bidi_class.dart';
import 'text_pieces.dart';

/// A run of text on one line, with no wide gap in it.
final class TextBlock {
  TextBlock(this.pieces)
    : left = pieces.map((piece) => min(piece.left, piece.right)).reduce(min),
      right = pieces.map((piece) => max(piece.left, piece.right)).reduce(max);

  final List<TextPiece> pieces;
  final double left;
  final double right;

  double get width => right - left;

  /// How many more letters go from right to left than from left to right.
  int get lean => pieces.fold(0, (sum, piece) {
    for (final code in piece.text.runes) {
      switch (BidiClass.of(code)) {
        case BidiClass.r || BidiClass.al:
          return sum + 1;
        case BidiClass.l:
          return sum - 1;
        default:
          break;
      }
    }
    return sum;
  });
}

/// Puts columns of running text one after the other. [blocks] come line by line
/// from the top down, and stay so in a table, whose cells are short.
List<TextBlock> inReadingOrder(List<TextBlock> blocks, [int depth = 0]) {
  if (blocks.length < _least * 2 || depth > 3) return blocks;
  final found = _columnsIn(blocks);
  if (found == null) return blocks;
  final (:from, :to, :gutter) = found;
  final both = blocks.sublist(from, to);
  final left = both.where((block) => block.right <= gutter).toList();
  final right = both.where((block) => block.left >= gutter).toList();
  final startsAtRight = both.fold(0, (sum, block) => sum + block.lean) > 0;
  return <TextBlock>[
    ...inReadingOrder(blocks.sublist(0, from), depth + 1),
    ...inReadingOrder(startsAtRight ? right : left, depth + 1),
    ...inReadingOrder(startsAtRight ? left : right, depth + 1),
    ...inReadingOrder(blocks.sublist(to), depth + 1),
  ];
}

/// Fewer lines than this on a side are no column.
const int _least = 4;

typedef _Columns = ({int from, int to, double gutter});

/// The longest run of lines with a free strip down the middle, and running text
/// at both of its sides.
_Columns? _columnsIn(List<TextBlock> blocks) {
  final left = blocks.map((block) => block.left).reduce(min);
  final right = blocks.map((block) => block.right).reduce(max);
  final width = right - left;
  if (width <= 0) return null;
  _Columns? best;
  const steps = 48;
  for (var step = steps ~/ 5; step <= steps - steps ~/ 5; step++) {
    final gutter = left + width * step / steps;
    var from = 0;
    for (var i = 0; i <= blocks.length; i++) {
      final isCrossed =
          i == blocks.length ||
          (blocks[i].left < gutter && blocks[i].right > gutter);
      if (!isCrossed) continue;
      final length = i - from;
      if (length > (best == null ? 0 : best.to - best.from) &&
          _isRunningText(blocks.sublist(from, i), gutter)) {
        best = (from: from, to: i, gutter: gutter);
      }
      from = i + 1;
    }
  }
  return best;
}

bool _isRunningText(List<TextBlock> blocks, double gutter) {
  if (blocks.length < _least * 2) return false;
  final sides = <List<TextBlock>>[
    blocks.where((block) => block.right <= gutter).toList(),
    blocks.where((block) => block.left >= gutter).toList(),
  ];
  return sides.every((side) {
    if (side.length < _least) return false;
    final left = side.map((block) => block.left).reduce(min);
    final right = side.map((block) => block.right).reduce(max);
    final used = side.fold(0.0, (sum, block) => sum + block.width);
    final size = side.first.pieces.first.size;
    // Lines of text fill their column, and are longer than a word or two.
    return right - left > size * 12 &&
        used / side.length > (right - left) * 0.7;
  });
}
