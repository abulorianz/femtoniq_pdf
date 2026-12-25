/// How a letter joins its neighbours, by the Unicode Standard, section 9.2.
enum JoiningType { none, right, dual, causing, transparent }

/// The shape a letter takes from its neighbours. The names of the enum are
/// the OpenType features that give the shape.
enum LetterForm { isol, fina, medi, init }

const int zeroWidthNonJoiner = 0x200C;
const int zeroWidthJoiner = 0x200D;

/// Letters that join only the letter before them.
const List<(int, int)> _right = <(int, int)>[
  (0x0622, 0x0625),
  (0x0627, 0x0627),
  (0x0629, 0x0629),
  (0x062F, 0x0632),
  (0x0648, 0x0648),
  (0x0671, 0x0673),
  (0x0675, 0x0677),
  (0x0688, 0x0699),
  (0x06C0, 0x06C0),
  (0x06C3, 0x06CB),
  (0x06CD, 0x06CD),
  (0x06CF, 0x06CF),
  (0x06D2, 0x06D3),
  (0x06D5, 0x06D5),
  (0x06EE, 0x06EF),
];

/// Letters that join on both sides.
const List<(int, int)> _dual = <(int, int)>[
  (0x0620, 0x0620),
  (0x0626, 0x0626),
  (0x0628, 0x0628),
  (0x062A, 0x062E),
  (0x0633, 0x063F),
  (0x0641, 0x0647),
  (0x0649, 0x064A),
  (0x066E, 0x066F),
  (0x0678, 0x0687),
  (0x069A, 0x06BF),
  (0x06C1, 0x06C2),
  (0x06CC, 0x06CC),
  (0x06CE, 0x06CE),
  (0x06D0, 0x06D1),
  (0x06FA, 0x06FC),
  (0x06FF, 0x06FF),
];

/// Letters and signs that join nothing: hamza, and the punctuation that takes
/// the direction of the letters around it.
const Set<int> _none = <int>{
  0x0020, 0x0021, 0x002E, 0x003A, // space ! . :
  0x060C, 0x061B, 0x061F, 0x06D4, // Arabic comma, semicolon, question, stop
  0x0621, 0x0674, zeroWidthNonJoiner,
};

const Set<int> _causing = <int>{0x0640, zeroWidthJoiner};

/// The joining type of [codePoint], or `null` when this version cannot lay it
/// out in a right-to-left line.
JoiningType? joiningTypeOf(int codePoint) {
  if (_none.contains(codePoint)) return JoiningType.none;
  if (_causing.contains(codePoint)) return JoiningType.causing;
  if (isArabicMark(codePoint)) return JoiningType.transparent;
  if (_isIn(_dual, codePoint)) return JoiningType.dual;
  if (_isIn(_right, codePoint)) return JoiningType.right;
  return null;
}

/// The vowel signs, shadda, sukun and the small alef above.
bool isArabicMark(int codePoint) =>
    (codePoint >= 0x064B && codePoint <= 0x0652) || codePoint == 0x0670;

/// The form of each letter of [types]; `null` for one that takes no form.
List<LetterForm?> formsOf(List<JoiningType> types) {
  final forms = List<LetterForm?>.filled(types.length, null);
  var previous = -1;
  for (var i = 0; i < types.length; i++) {
    if (types[i] == JoiningType.transparent) continue;
    final joinsBack =
        previous >= 0 && _joinsNext(types[previous]) && _joinsBack(types[i]);
    if (joinsBack) {
      forms[previous] = switch (forms[previous]) {
        LetterForm.isol => LetterForm.init,
        LetterForm.fina => LetterForm.medi,
        final other => other,
      };
    }
    if (types[i] != JoiningType.none) {
      forms[i] = joinsBack ? LetterForm.fina : LetterForm.isol;
    }
    previous = i;
  }
  return forms;
}

bool _joinsNext(JoiningType type) =>
    type == JoiningType.dual || type == JoiningType.causing;

bool _joinsBack(JoiningType type) =>
    _joinsNext(type) || type == JoiningType.right;

bool _isIn(List<(int, int)> ranges, int codePoint) {
  for (final (first, last) in ranges) {
    if (codePoint >= first && codePoint <= last) return true;
  }
  return false;
}
