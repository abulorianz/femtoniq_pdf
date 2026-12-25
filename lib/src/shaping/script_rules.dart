import 'arabic_joining.dart';
import 'glyph_slot.dart';

/// What is particular to a script: which characters it takes, and the order
/// of the font's features. One class for each script, so a new script does
/// not change the others.
abstract interface class ScriptRules {
  /// The OpenType tag of the script.
  String get tag;

  bool get isRightToLeft;

  /// The features that replace glyphs, in stages. Those of one stage are
  /// applied together.
  List<List<String>> get stages;

  /// Whether this version lays [codePoint] out right in this script.
  bool accepts(int codePoint);

  /// The form each character takes from its neighbours, for the features
  /// named after forms; `null` for none.
  List<LetterForm?> formsOf(List<int> codePoints);

  /// Puts marks in the order that fonts expect.
  void orderMarks(List<GlyphSlot> slots);
}

/// The features that place glyphs. Some fonts also replace glyphs under these
/// names.
const List<String> positionFeatures = <String>[
  'abvm',
  'blwm',
  'curs',
  'dist',
  'kern',
  'mark',
  'mkmk',
];

/// Characters of no script of their own: spaces, digits, punctuation, currency
/// signs and symbols. They go with the text around them.
bool isCommonCharacter(int codePoint) {
  for (final (first, last) in _common) {
    if (codePoint <= last) return codePoint >= first;
  }
  return false;
}

/// In order.
const List<(int, int)> _common = <(int, int)>[
  (0x0020, 0x0040),
  (0x005B, 0x0060),
  (0x007B, 0x007E),
  (0x00A0, 0x00A9),
  (0x00AB, 0x00AC),
  (0x00AE, 0x00B9),
  (0x00BB, 0x00BF),
  (0x00D7, 0x00D7),
  (0x00F7, 0x00F7),
  (0x060B, 0x060D),
  (0x061B, 0x061B),
  (0x061E, 0x061F),
  (0x0660, 0x066D),
  (0x06D4, 0x06D4),
  (0x06F0, 0x06F9),
  (0x2000, 0x200A),
  (zeroWidthNonJoiner, zeroWidthJoiner),
  (0x2010, 0x2027),
  // Not U+2044, which turns the digits around it into a fraction.
  (0x202F, 0x2043),
  (0x2045, 0x205E),
  (0x20A0, 0x20C1),
  (0x2100, 0x214F),
  (0x2190, 0x23FF),
  (0x2500, 0x27BF),
];
