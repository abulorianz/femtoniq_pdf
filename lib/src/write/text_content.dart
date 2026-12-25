import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../font/font_subsetter.dart';
import '../objects/pdf_number_text.dart';
import '../objects/pdf_object.dart';
import '../objects/pdf_serializer.dart';
import '../shaping/arabic_joining.dart';
import '../shaping/shaped_line.dart';
import 'embedded_font.dart';

/// Writes shaped lines as the drawing commands of a page.
final class TextContent {
  TextContent(this._font, this._fontName);

  final EmbeddedFont _font;
  final String _fontName;
  final StringBuffer _out = StringBuffer();
  final StringBuffer _line = StringBuffer();

  /// The pieces of text of the current line, as [typedTextOf] takes them.
  final List<String> _drawn = <String>[];

  // What the current line has written so far.
  final List<String> _run = <String>[];
  var _pen = 0.0;
  var _rise = 0.0;
  var _size = 0.0;
  var _runLeft = 0;
  var _isRightToLeft = false;

  @override
  String toString() => _out.toString();

  /// Draws [line] with its left end at ([x], [y]), in points.
  void addLine(
    ShapedLine line, {
    required double x,
    required double y,
    required double size,
  }) {
    _pen = 0;
    _rise = 0;
    _size = size;
    _line
      ..writeln('BT')
      ..writeln('/$_fontName ${pdfNumberText(size)} Tf')
      ..writeln('1 0 0 1 ${pdfNumberText(x)} ${pdfNumberText(y)} Tm');
    // From left to right on the page, which is how readers expect to find
    // the glyphs of every script.
    var left = 0;
    for (final run in line.runs) {
      _runLeft = left;
      _isRightToLeft = run.isRightToLeft;
      (run.isRightToLeft ? run.clusters.reversed : run.clusters).forEach(
        _addCluster,
      );
      left += run.width;
    }
    _endRun();
    _line.writeln('ET');

    // Some mixed lines look the same for two different texts. Those also say
    // which one was typed.
    final typed = String.fromCharCodes(line.codePoints);
    final isClear = _drawn.isEmpty || typedTextOf(_drawn) == typed;
    if (isClear) {
      _out.write(_line);
    } else {
      final text = hexOf(PdfString.text(typed).bytes);
      _out
        ..writeln('/P <</$typedTextKey <$text>>> BDC')
        ..write(_line)
        ..writeln('EMC');
    }
    _line.clear();
    _drawn.clear();
  }

  void _addCluster(GlyphCluster cluster) {
    if (cluster.readsAsTyped) {
      _addGlyphs(cluster.glyphs);
      return;
    }
    // The glyphs do not come in the order of the letters, so the text is
    // stated for all of them together.
    _endRun();
    final text = String.fromCharCodes(cluster.codePoints);
    _line.writeln(
      '/Span <</ActualText <${hexOf(PdfString.text(text).bytes)}>>> BDC',
    );
    final count = _drawn.length;
    _addGlyphs(cluster.glyphs);
    _drawn
      ..length = count
      ..add(text);
    _endRun();
    _line.writeln('EMC');
  }

  /// Draws a letter, or a ligature of letters, and the marks on it.
  ///
  /// Many readers turn a right-to-left line around code by code, which would
  /// mix up the letters inside one code. So each letter of a ligature gets
  /// its own code and its own share of the width: the one at the left end
  /// draws the ligature and the others draw nothing.
  void _addGlyphs(List<PlacedGlyph> glyphs) {
    final first = glyphs.first;
    if (first.isMark) {
      glyphs.forEach(_addMark);
      return;
    }
    final letters = _lettersOf(first.codePoints);
    final share = _font.font.advanceOf(first.glyph) ~/ letters.length;
    for (var i = 0; i < letters.length; i++) {
      final letter = _isRightToLeft ? letters.length - 1 - i : i;
      _show(
        (glyph: i == 0 ? first.glyph : blankGlyph, advance: share),
        letters[letter],
        first.x + i * share,
        first.y,
      );
      // The marks follow the last letter, which they were typed after.
      if (letter == letters.length - 1) glyphs.skip(1).forEach(_addMark);
    }
  }

  /// Splits [codePoints] into letters, each with the marks after it.
  static List<List<int>> _lettersOf(List<int> codePoints) {
    final letters = <List<int>>[];
    for (final code in codePoints) {
      if (letters.isNotEmpty && isArabicMark(code)) {
        letters.last.add(code);
      } else {
        letters.add(<int>[code]);
      }
    }
    return letters;
  }

  void _addMark(PlacedGlyph mark) =>
      _show((glyph: mark.glyph, advance: 0), mark.codePoints, mark.x, mark.y);

  void _show(SubsetGlyph glyph, List<int> codePoints, int x, int y) {
    final unit = 1000 / _font.font.unitsPerEm;
    final rise = y * unit * _size / 1000;
    if (rise != _rise) {
      _endRun();
      _line.writeln('${pdfNumberText(rise)} Ts');
      _rise = rise;
    }
    // The pen moves back by the number, so that it stands at the glyph.
    final back = pdfNumberText(_pen - (_runLeft + x) * unit);
    if (back != '0') {
      _run.add(back);
      _pen -= double.parse(back);
    }
    // A bracket is stated as it looks: readers turn it around themselves
    // when they turn a right-to-left line around.
    final stated = _isRightToLeft
        ? codePoints.map(mirrorOf).toList()
        : codePoints;
    if (_drawn.isNotEmpty && stated.every(isArabicMark)) {
      _drawn.last += String.fromCharCodes(stated);
    } else {
      _drawn.add(String.fromCharCodes(stated));
    }
    final code = _font.codeFor(glyph, stated);
    _run.add('<${hexOf(<int>[code >> 8, code & 0xFF])}>');
    _pen += double.parse(pdfNumberText(_font.widthOf(glyph)));
  }

  void _endRun() {
    if (_run.isEmpty) return;
    _line.writeln('[${_run.join(' ')}] TJ');
    _run.clear();
  }
}
