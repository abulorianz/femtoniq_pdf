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

  // What the current line has written so far.
  final List<String> _run = <String>[];
  var _pen = 0.0;
  var _rise = 0.0;
  var _size = 0.0;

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
    _out
      ..writeln('BT')
      ..writeln('/$_fontName ${pdfNumberText(size)} Tf')
      ..writeln('1 0 0 1 ${pdfNumberText(x)} ${pdfNumberText(y)} Tm');
    // From left to right on the page, which is how readers expect to find
    // the glyphs of every script.
    for (final cluster in line.clusters.reversed) {
      _addCluster(cluster);
    }
    _endRun();
    _out.writeln('ET');
  }

  void _addCluster(GlyphCluster cluster) {
    if (cluster.readsAsTyped) {
      _addGlyphs(cluster.glyphs);
      return;
    }
    // The glyphs do not come in the order of the letters, so the text is
    // stated for all of them together.
    _endRun();
    final text = PdfString.text(String.fromCharCodes(cluster.codePoints));
    _out.writeln('/Span <</ActualText <${hexOf(text.bytes)}>>> BDC');
    _addGlyphs(cluster.glyphs);
    _endRun();
    _out.writeln('EMC');
  }

  /// Draws a letter, or a ligature of letters, and the marks on it.
  ///
  /// Many readers turn a right-to-left line around code by code, which would
  /// mix up the letters inside one code. So each letter of a ligature gets
  /// its own code and its own share of the width: the last letter, at the
  /// left end, draws the ligature and the others draw nothing.
  void _addGlyphs(List<PlacedGlyph> glyphs) {
    final first = glyphs.first;
    final letters = first.isMark
        ? const <List<int>>[]
        : _lettersOf(first.codePoints);
    final share = letters.isEmpty
        ? 0
        : _font.font.advanceOf(first.glyph) ~/ letters.length;
    for (final (i, letter) in letters.reversed.indexed) {
      _show(
        (glyph: i == 0 ? first.glyph : blankGlyph, advance: share),
        letter,
        first.x + i * share,
        first.y,
      );
      // The marks follow the last letter, which they were typed after.
      if (i == 0) glyphs.skip(1).forEach(_addMark);
    }
    if (letters.isEmpty) glyphs.forEach(_addMark);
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
      _out.writeln('${pdfNumberText(rise)} Ts');
      _rise = rise;
    }
    // The pen moves back by the number, so that it stands at the glyph.
    final back = pdfNumberText(_pen - x * unit);
    if (back != '0') {
      _run.add(back);
      _pen -= double.parse(back);
    }
    final code = _font.codeFor(glyph, codePoints);
    _run.add('<${hexOf(<int>[code >> 8, code & 0xFF])}>');
    _pen += double.parse(pdfNumberText(_font.widthOf(glyph)));
  }

  void _endRun() {
    if (_run.isEmpty) return;
    _out.writeln('[${_run.join(' ')}] TJ');
    _run.clear();
  }
}
