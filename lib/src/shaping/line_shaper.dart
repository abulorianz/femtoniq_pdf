import '../bidi/bidi_class.dart';
import '../bidi/bidi_levels.dart';
import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import 'arabic_rules.dart';
import 'latin_rules.dart';
import 'run_shaper.dart';
import 'script_rules.dart';
import 'shaped_line.dart';
import 'unified_text.dart';

/// A piece of a text, and the font and size it is drawn in.
///
/// The [color] is red, green and blue, a byte each.
typedef FontSpan = ({String text, PdfFont font, double size, int color});

/// A paragraph whose directions are known, ready to be cut into lines.
final class Paragraph {
  Paragraph._(
    this.codePoints,
    this.classes,
    this._styles,
    this._bidi,
    this._places,
    this.typedLength,
  );

  /// What is drawn: the text as it was typed, or as [unify] writes it.
  final List<int> codePoints;
  final List<BidiClass> classes;
  final List<_Style> _styles;
  final BidiLevels _bidi;

  /// Where each of [codePoints] was typed.
  final List<int> _places;

  /// How many characters were typed.
  final int typedLength;

  /// Whether its lines start at the right.
  bool get isRightToLeft => _bidi.paragraph.isOdd;
}

/// Turns lines of any mix of the supported scripts into glyphs.
final class LineShaper {
  /// [onFault] is told of each character that cannot be drawn. Without it, the
  /// first one is thrown.
  LineShaper({String? languageTag, void Function(PdfTextException)? onFault})
    : _languageTag = languageTag,
      _onFault = onFault;

  final String? _languageTag;
  final void Function(PdfTextException)? _onFault;

  /// A shaper for each font, made when it is first used.
  final Map<PdfFont, RunShaper> _shapers = Map<PdfFont, RunShaper>.identity();

  /// Finds the directions in [spans], which follow each other in the order
  /// they are typed. The lines start at the right when [isRightToLeft] is
  /// true, at the left when it is false, and where the first letter asks for
  /// when it is `null`.
  ///
  /// A mark at the start of a span is drawn in the font of the letter before
  /// it. Places in exceptions are counted from [offset].
  Paragraph prepare(
    List<FontSpan> spans, {
    bool? isRightToLeft,
    int offset = 0,
  }) {
    final typed = <int>[];
    final typedStyles = <_Style>[];
    for (final (:text, :font, :size, :color) in spans) {
      final style = _Style(font, size, color);
      for (final code in text.runes) {
        typed.add(code);
        typedStyles.add(style);
      }
    }
    final (:codePoints, :places) = unify(typed);
    final classes = <BidiClass>[];
    final styles = <_Style>[];
    for (final (i, code) in codePoints.indexed) {
      final type = BidiClass.of(code);
      // Text forced against its own direction would need letters turned.
      final isForced = type == BidiClass.lro || type == BidiClass.rlo;
      if (isForced) {
        _report(
          PdfTextException(
            PdfTextError.unsupportedCharacter,
            codePoint: code,
            index: offset + places[i],
          ),
        );
      }
      // Only the font of a letter knows where its marks go.
      final isMark = type == BidiClass.nsm && styles.isNotEmpty;
      // Once it is reported, the letters after it are not at fault.
      classes.add(isForced ? BidiClass.bn : type);
      styles.add(isMark ? styles.last : typedStyles[places[i]]);
    }
    final bidi = resolveBidi(
      classes,
      codePoints: codePoints,
      paragraph: switch (isRightToLeft) {
        null => null,
        true => 1,
        false => 0,
      },
    );
    return Paragraph._(
      codePoints,
      classes,
      styles,
      bidi,
      offset == 0 ? places : <int>[for (final place in places) offset + place],
      typed.length,
    );
  }

  void _report(PdfTextException fault) =>
      _onFault == null ? throw fault : _onFault(fault);

  /// Shapes the characters of [paragraph] from [start] to [end] as a line.
  ///
  /// The invisible characters that only steer direction do so, and are not in
  /// the result. Throws a [PdfTextException] for a text that cannot be drawn
  /// right.
  ShapedLine shape(Paragraph paragraph, [int start = 0, int? end]) {
    final parts = _partsOf(
      paragraph,
      start,
      end ?? paragraph.codePoints.length,
    );
    return ShapedLine(
      <ShapedRun>[
        for (final i in visualOrder(<int>[
          for (final part in parts) part.level,
        ]))
          ..._shapePart(parts[i], paragraph),
      ],
      codePoints: <int>[for (final part in parts) ...part.codePoints],
      isRightToLeft: paragraph.isRightToLeft,
    );
  }

  /// The neighbours that share a level, without the direction controls.
  static List<_Part> _partsOf(Paragraph paragraph, int start, int end) {
    final levels = paragraph._bidi.levels;
    final parts = <_Part>[];
    for (var i = start; i < end; i++) {
      final code = paragraph.codePoints[i];
      if (isDirectionControl(code)) continue;
      if (parts.isEmpty || parts.last.level != levels[i]) {
        parts.add((level: levels[i], indexes: <int>[], codePoints: <int>[]));
      }
      parts.last.indexes.add(i);
      parts.last.codePoints.add(code);
    }
    return parts;
  }

  /// Shapes a part, style by style, and gives the runs from left to right.
  ///
  /// Without overrides, letters of the Arabic script always have odd levels,
  /// and Latin letters and numbers even ones.
  List<ShapedRun> _shapePart(_Part part, Paragraph paragraph) {
    final (:level, :indexes, :codePoints) = part;
    final ScriptRules rules = level.isOdd
        ? const ArabicRules()
        : const LatinRules();
    // Letters join over the border of two fonts too.
    final forms = rules.formsOf(codePoints);
    final runs = <ShapedRun>[];
    for (var i = 0; i < codePoints.length;) {
      final style = paragraph._styles[indexes[i]];
      var end = i + 1;
      while (end < codePoints.length &&
          paragraph._styles[indexes[end]].isSame(style)) {
        end++;
      }
      final shaper = _shapers[style.font] ??= RunShaper(
        style.font,
        languageTag: _languageTag,
        onFault: _onFault,
      );
      runs.add(
        shaper.shape(
          codePoints.sublist(i, end),
          rules,
          size: style.size,
          color: style.color,
          indexes: <int>[
            for (final index in indexes.sublist(i, end))
              paragraph._places[index],
          ],
          forms: forms.sublist(i, end),
        ),
      );
      i = end;
    }
    return level.isOdd ? runs.reversed.toList() : runs;
  }
}

final class _Style {
  const _Style(this.font, this.size, this.color);

  final PdfFont font;
  final double size;
  final int color;

  bool isSame(_Style other) =>
      identical(font, other.font) && size == other.size && color == other.color;
}

typedef _Part = ({int level, List<int> indexes, List<int> codePoints});

/// Whether [codePoint] is invisible and only steers the direction of a line.
bool isDirectionControl(int codePoint) =>
    codePoint == 0x061C ||
    codePoint == 0x200E ||
    codePoint == 0x200F ||
    (codePoint >= 0x202A && codePoint <= 0x202E) ||
    (codePoint >= 0x2066 && codePoint <= 0x2069);
