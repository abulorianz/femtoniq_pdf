import '../errors/pdf_font_exception.dart';
import '../font/font_data.dart';
import '../font/layout/glyph_sets.dart';
import '../font/layout/layout_table.dart';
import 'glyph_walker.dart';

/// What a matched context asks for: [lookup] at the glyph [at].
typedef ContextAction = ({int at, int lookup});

/// Matches a chained context of format 3, which lists the glyphs before, at
/// and after a place. Gives the last glyph matched and the actions in order,
/// or `null` when the context does not match at [index].
({int last, List<ContextAction> actions})? matchContext(
  GlyphWalker walker,
  Lookup lookup,
  FontData rule,
  int index, {
  required bool isPositioning,
}) {
  if (rule.u16(0) != 3) {
    throw const PdfFontException(
      PdfFontError.unsupported,
      'chained context of format 1 or 2',
    );
  }
  final beforeCount = rule.u16(2);
  final inputAt = 4 + beforeCount * 2;
  final inputCount = rule.u16(inputAt);
  final afterAt = inputAt + 2 + inputCount * 2;
  final afterCount = rule.u16(afterAt);
  final actionsAt = afterAt + 2 + afterCount * 2;

  bool covers(int at, int glyph) =>
      coverageIndex(rule.at(rule.u16(at)), glyph) >= 0;

  if (inputCount == 0) return null;
  if (!covers(inputAt + 2, walker.slots[index].glyph)) return null;

  final matched = <int>[index];
  for (var i = 1; i < inputCount; i++) {
    final next = walker.neighbour(
      lookup,
      matched.last,
      1,
      (slot) => covers(inputAt + 2 + i * 2, slot.glyph),
      passJoiners: isPositioning,
    );
    if (next < 0) return null;
    matched.add(next);
  }
  var edge = index;
  for (var i = 0; i < beforeCount; i++) {
    edge = walker.neighbour(
      lookup,
      edge,
      -1,
      (slot) => covers(4 + i * 2, slot.glyph),
      passJoiners: true,
    );
    if (edge < 0) return null;
  }
  edge = matched.last;
  for (var i = 0; i < afterCount; i++) {
    edge = walker.neighbour(
      lookup,
      edge,
      1,
      (slot) => covers(afterAt + 2 + i * 2, slot.glyph),
      passJoiners: true,
    );
    if (edge < 0) return null;
  }
  return (
    last: matched.last,
    actions: <ContextAction>[
      for (var i = 0; i < rule.u16(actionsAt); i++)
        if (rule.u16(actionsAt + 2 + i * 4) < matched.length)
          (
            at: matched[rule.u16(actionsAt + 2 + i * 4)],
            lookup: rule.u16(actionsAt + 4 + i * 4),
          ),
    ],
  );
}
