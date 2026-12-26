import 'bidi_class.dart';
import 'logical_order.dart';

/// The text of a line as it was typed, from the pieces seen on the page from
/// left to right. Each piece is a letter with its marks, or letters that are
/// drawn together, and states brackets as they look.
///
/// A line with a letter of a right-to-left script is taken to start at the
/// right.
String typedTextOf(List<String> drawn) =>
    typedOrderOf(drawn).map((piece) => piece.text).join();

/// The same piece by piece, each with its number in [drawn].
List<({int place, String text})> typedOrderOf(List<String> drawn) {
  final codes = <int>[for (final piece in drawn) piece.runes.first];
  final types = codes.map(BidiClass.of).toList();
  // With none of these, all levels are zero: it was typed as it is seen.
  final isPlain = types.every(
    (type) => switch (type) {
      BidiClass.r || BidiClass.al || BidiClass.an => false,
      _ => !type.isRemoved && !type.isIsolateStart && type != BidiClass.pdi,
    },
  );
  if (isPlain) {
    return <({int place, String text})>[
      for (final (i, text) in drawn.indexed) (place: i, text: text),
    ];
  }
  final isRight = types.any(
    (type) => type == BidiClass.r || type == BidiClass.al,
  );
  final order = logicalOrderOf(codes, paragraph: isRight ? 1 : 0);
  return <({int place, String text})>[
    for (final (i, place) in order.places.indexed)
      (
        place: place,
        text: order.levels[i].isOdd
            ? String.fromCharCodes(drawn[place].runes.map(mirrorOf))
            : drawn[place],
      ),
  ];
}

/// The key under which a line states its typed text, where [typedTextOf]
/// would not find it. Names that start with XX are free for private use, and
/// other programs pass over them.
const String typedTextKey = 'XXFemtoniqText';
