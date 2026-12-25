import 'arabic_joining.dart';
import 'glyph_slot.dart';
import 'script_rules.dart';

/// English, Turkish, Kurmanji and the others written with the Latin script,
/// and numbers on their own.
final class LatinRules implements ScriptRules {
  const LatinRules();

  @override
  String get tag => 'latn';

  @override
  bool get isRightToLeft => false;

  @override
  List<List<String>> get stages => const <List<String>>[
    <String>[
      'ltra',
      'ltrm',
      'ccmp',
      'locl',
      'rlig',
      'calt',
      'clig',
      'liga',
      'rclt',
      ...positionFeatures,
    ],
  ];

  /// Letters that hold their marks. Marks typed on their own after a letter
  /// stand outside this version.
  @override
  bool accepts(int codePoint) =>
      isCommonCharacter(codePoint) ||
      (codePoint >= 0x0041 && codePoint <= 0x005A) ||
      (codePoint >= 0x0061 && codePoint <= 0x007A) ||
      codePoint == 0x00AA ||
      codePoint == 0x00BA ||
      (codePoint >= 0x00C0 && codePoint <= 0x02AF) ||
      (codePoint >= 0x1E00 && codePoint <= 0x1EFF);

  @override
  List<LetterForm?> formsOf(List<int> codePoints) =>
      List<LetterForm?>.filled(codePoints.length, null);

  @override
  void orderMarks(List<GlyphSlot> slots) {}
}
