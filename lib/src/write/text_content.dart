import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../font/font_subsetter.dart';
import '../objects/pdf_number_text.dart';
import '../objects/pdf_object.dart';
import '../objects/pdf_serializer.dart';
import '../shaping/shaped_line.dart';
import 'embedded_font.dart';
import 'typed_letters.dart';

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
    // The rise outlives the text object: the next line must not inherit it.
    if (_rise != 0) _line.writeln('0 Ts');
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

  /// Draws a letter, or a ligature of letters, and the marks on them.
  ///
  /// Readers turn a right-to-left line around code by code, and take a pen
  /// that moves back or up for a new word or line. So each letter of a
  /// ligature gets its own code and its own share of the width, and the place
  /// of a mark is put into the small font: the pen stays where it is.
  void _addCluster(GlyphCluster cluster) {
    final letters = typedLettersOf(cluster, isRightToLeft: _isRightToLeft);
    if (letters == null) {
      _addStated(cluster);
      return;
    }
    // From left to right on the page.
    for (final (i, letter)
        in (_isRightToLeft ? letters.reversed : letters).indexed) {
      _addLetter(letter, isFirst: i == 0);
    }
  }

  /// The marks of a right-to-left letter come before it, so that they follow
  /// it once the line is turned around.
  void _addLetter(TypedLetter letter, {required bool isFirst}) {
    final (:base, :codePoints, :x, :advance, :marks) = letter;
    _drawn.add(
      String.fromCharCodes(<int>[
        ...(_isRightToLeft ? codePoints.map(mirrorOf) : codePoints),
        for (final (_, text) in marks) ...text,
      ]),
    );
    void addMarks(int pen) {
      for (final (mark, text) in _isRightToLeft ? marks.reversed : marks) {
        _show(
          (glyph: mark.glyph, advance: 0, dx: mark.x - pen, dy: mark.y),
          text,
          pen,
          0,
        );
      }
    }

    if (base == null) {
      addMarks(x);
      return;
    }
    if (_isRightToLeft) addMarks(x);
    _show(
      (
        glyph: isFirst ? base.glyph : blankGlyph,
        advance: advance,
        dx: 0,
        dy: 0,
      ),
      codePoints,
      x,
      base.y,
    );
    if (!_isRightToLeft) addMarks(x + advance);
  }

  /// Draws glyphs that cannot be told apart by letter, and states their text
  /// for all of them together.
  void _addStated(GlyphCluster cluster) {
    final text = String.fromCharCodes(cluster.codePoints);
    _drawn.add(text);
    _endRun();
    _line.writeln(
      '/Span <</ActualText <${hexOf(PdfString.text(text).bytes)}>>> BDC',
    );
    for (final PlacedGlyph(:glyph, :codePoints, :x, :y, :advance)
        in cluster.glyphs) {
      _show((glyph: glyph, advance: advance, dx: 0, dy: 0), codePoints, x, y);
    }
    _endRun();
    _line.writeln('EMC');
  }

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
