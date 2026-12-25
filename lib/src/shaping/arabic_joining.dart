import '../unicode/joining_data.dart';
import '../unicode/step_table.dart';

/// How a letter joins its neighbours, by the Unicode Standard, section 9.2.
/// The order is that of the data table.
enum JoiningType {
  none,
  right,
  dual,
  causing,
  transparent;

  static JoiningType of(int codePoint) =>
      values[stepValue(joiningTypeSteps, codePoint)];
}

/// The shape a letter takes from its neighbours. The names of the enum are
/// the OpenType features that give the shape.
enum LetterForm { isol, fina, medi, init }

const int zeroWidthNonJoiner = 0x200C;
const int zeroWidthJoiner = 0x200D;

/// The vowel signs, shadda, sukun and the small alef above.
bool isArabicMark(int codePoint) =>
    (codePoint >= 0x064B && codePoint <= 0x0652) || codePoint == 0x0670;

/// The form of each letter of [types]; `null` for one that takes no form.
List<LetterForm?> joiningFormsOf(List<JoiningType> types) {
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
