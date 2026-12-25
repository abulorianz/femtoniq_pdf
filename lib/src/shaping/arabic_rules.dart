import 'arabic_joining.dart';
import 'glyph_slot.dart';
import 'script_rules.dart';

/// Arabic, Central Kurdish, Persian and the others written with the Arabic
/// script.
final class ArabicRules implements ScriptRules {
  const ArabicRules();

  @override
  String get tag => 'arab';

  @override
  bool get isRightToLeft => true;

  @override
  List<List<String>> get stages => const <List<String>>[
    <String>['rtla', 'rtlm'],
    <String>['ccmp', 'locl'],
    <String>['isol'],
    <String>['fina'],
    <String>['medi'],
    <String>['init'],
    <String>['rlig'],
    <String>['calt'],
    <String>['rclt', 'liga', 'clig', 'mset', ...positionFeatures],
  ];

  @override
  bool accepts(int codePoint) =>
      isCommonCharacter(codePoint) ||
      isArabicMark(codePoint) ||
      _isLetter(codePoint);

  /// The letters of the Arabic blocks. The signs of the Quran and the marks
  /// that change a letter stand outside this version.
  static bool _isLetter(int code) {
    final isInBlock =
        (code >= 0x0620 && code <= 0x06D5) ||
        (code >= 0x06EE && code <= 0x06FF) ||
        (code >= 0x0750 && code <= 0x077F) ||
        (code >= 0x08A0 && code <= 0x08C8);
    return isInBlock && JoiningType.of(code) != JoiningType.transparent;
  }

  @override
  List<LetterForm?> formsOf(List<int> codePoints) =>
      joiningFormsOf(codePoints.map(JoiningType.of).toList());

  /// Puts shadda before the vowel signs on the same letter, and the signs in
  /// one order. The text itself keeps its order.
  @override
  void orderMarks(List<GlyphSlot> slots) {
    for (var i = 0; i < slots.length; i++) {
      if (!slots[i].isMark) continue;
      var end = i;
      while (end < slots.length && slots[end].isMark) {
        end++;
      }
      _orderRun(slots, i, end);
      i = end;
    }
  }

  static void _orderRun(List<GlyphSlot> slots, int from, int to) {
    const shadda = 0x0651;
    int rank(GlyphSlot slot) =>
        slot.codePoints[0] == shadda ? 0 : slot.codePoints[0];
    final marks = slots.sublist(from, to);
    var isMoved = false;
    // Insertion sort: runs are short, and equal marks keep their order.
    for (var i = 1; i < marks.length; i++) {
      for (var j = i; j > 0 && rank(marks[j]) < rank(marks[j - 1]); j--) {
        final mark = marks[j];
        marks[j] = marks[j - 1];
        marks[j - 1] = mark;
        isMoved = true;
      }
    }
    if (!isMoved) return;
    final start = slots[from].start;
    for (final mark in marks) {
      mark
        ..start = start
        ..end = start + marks.length;
    }
    slots.setRange(from, to, marks);
  }
}
