import '../unicode/bidi_data.dart';
import '../unicode/step_table.dart';

/// How a character takes part in the direction of a line, with the names of
/// the Unicode Bidirectional Algorithm. The order is that of the data table.
enum BidiClass {
  l,
  r,
  al,
  en,
  es,
  et,
  an,
  cs,
  nsm,
  bn,
  b,
  s,
  ws,
  on,
  lre,
  lro,
  rle,
  rlo,
  pdf,
  lri,
  rli,
  fsi,
  pdi;

  static BidiClass of(int codePoint) =>
      values[stepValue(bidiClassSteps, codePoint)];

  bool get isIsolateStart => this == lri || this == rli || this == fsi;

  /// The characters that rule X9 takes out of the line.
  bool get isRemoved => switch (this) {
    lre || lro || rle || rlo || pdf || bn => true,
    _ => false,
  };

  /// What the rules for neutral characters call NI.
  bool get isNeutral => switch (this) {
    b || s || ws || on || lri || rli || fsi || pdi => true,
    _ => false,
  };
}

final Map<int, int> _mirrors = <int, int>{
  for (var i = 0; i < mirrorPairs.length; i += 2)
    mirrorPairs[i]: mirrorPairs[i + 1],
};

final Map<int, ({int partner, bool opens})> _brackets =
    <int, ({int partner, bool opens})>{
      for (var i = 0; i < bracketTriples.length; i += 3)
        bracketTriples[i]: (
          partner: bracketTriples[i + 1],
          opens: bracketTriples[i + 2] == 1,
        ),
    };

/// The character that looks like [codePoint] turned around, or itself.
int mirrorOf(int codePoint) => _mirrors[codePoint] ?? codePoint;

/// The partner of a bracket, and whether it opens; `null` for anything else.
({int partner, bool opens})? bracketOf(int codePoint) => _brackets[codePoint];
