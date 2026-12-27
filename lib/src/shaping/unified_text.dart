import '../unicode/composition.dart';
import '../unicode/drawn_forms.dart';

/// Characters, each with its place in the text that was typed.
typedef UnifiedText = ({List<int> codePoints, List<int> places});

/// Writes letters that Unicode knows in several ways in the one way that fonts
/// and searches expect:
///
/// - The ready shapes of Arabic letters, U+FB50 to U+FEFC, are the letters
///   themselves.
/// - A letter and a mark after it are the one letter that holds both, if there
///   is one.
/// - A tab is a space.
///
/// All else stays as it was typed, also the order of vowel signs.
UnifiedText unify(List<int> typed) {
  if (!typed.any(_mayChange)) {
    return (
      codePoints: typed,
      places: List<int>.generate(typed.length, (i) => i, growable: false),
    );
  }
  final codePoints = <int>[];
  final places = <int>[];
  for (final (i, code) in typed.indexed) {
    final letters = code == _tab ? ' ' : lettersOfForm(code);
    for (final letter in letters?.runes ?? <int>[code]) {
      codePoints.add(letter);
      places.add(i);
    }
  }
  return composed(codePoints, places);
}

const int _tab = 0x09;

bool _mayChange(int code) =>
    code == _tab || isComposingMark(code) || lettersOfForm(code) != null;
