import '../bidi/bidi_class.dart';
import '../bidi/bidi_levels.dart';
import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import 'arabic_rules.dart';
import 'latin_rules.dart';
import 'run_shaper.dart';
import 'script_rules.dart';
import 'shaped_line.dart';

/// Turns a line of any mix of the supported scripts into glyphs.
final class LineShaper {
  LineShaper(PdfFont font, {String? languageTag})
    : _runs = RunShaper(font, languageTag: languageTag);

  final RunShaper _runs;

  /// Shapes [text]. The line starts at the right when [isRightToLeft] is true,
  /// at the left when it is false, and where its first letter asks for when it
  /// is `null`.
  ///
  /// The invisible characters that only steer direction do so, and are not in
  /// the result. Throws a [PdfTextException] for a text that cannot be drawn
  /// right.
  ShapedLine shape(String text, {bool? isRightToLeft}) {
    final typed = text.runes.toList();
    final classes = typed.map(BidiClass.of).toList();
    for (final (i, type) in classes.indexed) {
      // Text forced against its own direction would need letters turned.
      if (type == BidiClass.lro || type == BidiClass.rlo) {
        throw PdfTextException(
          PdfTextError.unsupportedCharacter,
          codePoint: typed[i],
          index: i,
        );
      }
    }
    final bidi = resolveBidi(
      classes,
      codePoints: typed,
      paragraph: switch (isRightToLeft) {
        null => null,
        true => 1,
        false => 0,
      },
    );
    final parts = _partsOf(typed, bidi.levels);
    return ShapedLine(
      <ShapedRun>[
        for (final i in visualOrder(<int>[
          for (final part in parts) part.level,
        ]))
          _shapePart(parts[i]),
      ],
      codePoints: <int>[for (final part in parts) ...part.codePoints],
      isRightToLeft: bidi.paragraph.isOdd,
    );
  }

  /// The neighbours that share a level, without the direction controls.
  static List<_Part> _partsOf(List<int> typed, List<int> levels) {
    final parts = <_Part>[];
    for (final (i, code) in typed.indexed) {
      if (isDirectionControl(code)) continue;
      if (parts.isEmpty || parts.last.level != levels[i]) {
        parts.add((level: levels[i], indexes: <int>[], codePoints: <int>[]));
      }
      parts.last.indexes.add(i);
      parts.last.codePoints.add(code);
    }
    return parts;
  }

  /// Without overrides, letters of the Arabic script always have odd levels,
  /// and Latin letters and numbers even ones.
  ShapedRun _shapePart(_Part part) {
    final ScriptRules rules = part.level.isOdd
        ? const ArabicRules()
        : const LatinRules();
    return _runs.shape(part.codePoints, rules, indexes: part.indexes);
  }
}

typedef _Part = ({int level, List<int> indexes, List<int> codePoints});

/// Whether [codePoint] is invisible and only steers the direction of a line.
bool isDirectionControl(int codePoint) =>
    codePoint == 0x061C ||
    codePoint == 0x200E ||
    codePoint == 0x200F ||
    (codePoint >= 0x202A && codePoint <= 0x202E) ||
    (codePoint >= 0x2066 && codePoint <= 0x2069);
