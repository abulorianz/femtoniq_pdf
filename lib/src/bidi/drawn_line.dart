import 'bidi_class.dart';
import 'logical_order.dart';

/// The text of a line as it was typed, from the pieces seen on the page from
/// left to right. Each piece is a letter with its marks, or letters that are
/// drawn together, and states brackets as they look.
///
/// A line with a letter of a right-to-left script is taken to start at the
/// right.
String typedTextOf(List<String> drawn) {
  final codes = <int>[for (final piece in drawn) piece.runes.first];
  final isRight = codes
      .map(BidiClass.of)
      .any((type) => type == BidiClass.r || type == BidiClass.al);
  final order = logicalOrderOf(codes, paragraph: isRight ? 1 : 0);
  return <String>[
    for (final (i, place) in order.places.indexed)
      order.levels[i].isOdd
          ? String.fromCharCodes(drawn[place].runes.map(mirrorOf))
          : drawn[place],
  ].join();
}

/// The key under which a line states its typed text, where [typedTextOf]
/// would not find it. Names that start with XX are free for private use, and
/// other programs pass over them.
const String typedTextKey = 'XXFemtoniqText';
