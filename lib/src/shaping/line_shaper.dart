import '../bidi/bidi_class.dart';
import '../bidi/bidi_levels.dart';
import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import 'arabic_rules.dart';
import 'latin_rules.dart';
import 'run_shaper.dart';
import 'script_rules.dart';
import 'shaped_line.dart';

/// A piece of a line and the font it is drawn in.
typedef FontSpan = ({String text, PdfFont font});

/// Turns a line of any mix of the supported scripts into glyphs.
final class LineShaper {
  LineShaper({String? languageTag}) : _languageTag = languageTag;

  final String? _languageTag;

  /// A shaper for each font, made when it is first used.
  final Map<PdfFont, RunShaper> _shapers = Map<PdfFont, RunShaper>.identity();

  /// Shapes [spans], one after the other in the order they are typed. The line
  /// starts at the right when [isRightToLeft] is true, at the left when it is
  /// false, and where its first letter asks for when it is `null`.
  ///
  /// A mark at the start of a span is drawn in the font of the letter before
  /// it. The invisible characters that only steer direction do so, and are not in
  /// the result. Throws a [PdfTextException] for a text that cannot be drawn
  /// right.
  ShapedLine shape(List<FontSpan> spans, {bool? isRightToLeft}) {
    final typed = <int>[];
    final classes = <BidiClass>[];
    final fonts = <PdfFont>[];
    for (final (:text, :font) in spans) {
      for (final code in text.runes) {
        final type = BidiClass.of(code);
        // Only the font of a letter knows where its marks go.
        final isMark = type == BidiClass.nsm && fonts.isNotEmpty;
        typed.add(code);
        classes.add(type);
        fonts.add(isMark ? fonts.last : font);
      }
    }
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
          ..._shapePart(parts[i], fonts),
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

  /// Shapes a part, font by font, and gives the runs from left to right.
  ///
  /// Without overrides, letters of the Arabic script always have odd levels,
  /// and Latin letters and numbers even ones.
  List<ShapedRun> _shapePart(_Part part, List<PdfFont> fonts) {
    final (:level, :indexes, :codePoints) = part;
    final ScriptRules rules = level.isOdd
        ? const ArabicRules()
        : const LatinRules();
    // Letters join over the border of two fonts too.
    final forms = rules.formsOf(codePoints);
    final runs = <ShapedRun>[];
    for (var i = 0; i < codePoints.length;) {
      final font = fonts[indexes[i]];
      var end = i + 1;
      while (end < codePoints.length && identical(fonts[indexes[end]], font)) {
        end++;
      }
      final shaper = _shapers[font] ??= RunShaper(
        font,
        languageTag: _languageTag,
      );
      runs.add(
        shaper.shape(
          codePoints.sublist(i, end),
          rules,
          indexes: indexes.sublist(i, end),
          forms: forms.sublist(i, end),
        ),
      );
      i = end;
    }
    return level.isOdd ? runs.reversed.toList() : runs;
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
