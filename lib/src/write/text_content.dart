import '../bidi/bidi_class.dart';
import '../bidi/drawn_line.dart';
import '../font/font_subsetter.dart';
import '../objects/pdf_number_text.dart';
import '../objects/pdf_object.dart';
import '../objects/pdf_serializer.dart';
import '../shaping/shaped_line.dart';
import 'embedded_font.dart';
import 'fill_color.dart';
import 'font_set.dart';
import 'typed_letters.dart';

/// Writes shaped lines as the drawing commands of a page.
final class TextContent {
  TextContent(this._fonts, {StringBuffer? out, FillColor? color})
    : _out = out ?? StringBuffer(),
      _color = color ?? FillColor();

  final FontSet _fonts;
  final StringBuffer _out;
  final FillColor _color;
  final StringBuffer _line = StringBuffer();

  /// The pieces of text of the current line, as [typedTextOf] takes them.
  final List<String> _drawn = <String>[];

  /// Whether each piece of the current line starts right of the one before. A
  /// font can tuck a letter so far under the next that they change places.
  var _isInOrder = true;
  var _lastLeft = 0.0;

  // What the current line has written so far.
  final List<String> _run = <String>[];

  // Places are counted in points, from the left end of the line.
  var _pen = 0.0;
  var _runLeft = 0.0;
  late EmbeddedFont _font;
  var _size = 0.0;
  var _isRightToLeft = false;

  @override
  String toString() => _out.toString();

  /// Draws [line] with its left end at ([x], [y]), in points.
  void addLine(ShapedLine line, {required double x, required double y}) {
    if (line.runs.isEmpty) return;
    _pen = 0;
    _isInOrder = true;
    _lastLeft = 0;
    _line
      ..writeln('BT')
      ..writeln('1 0 0 1 ${pdfNumberText(x)} ${pdfNumberText(y)} Tm');
    // From left to right on the page, which is how readers expect to find
    // the glyphs of every script.
    _runLeft = 0;
    _size = 0;
    EmbeddedFont? selected;
    for (final run in line.runs) {
      _font = _fonts[run.font];
      if (!identical(_font, selected) || run.size != _size) {
        _endRun();
        _line.writeln('/${_font.name} ${pdfNumberText(run.size)} Tf');
        selected = _font;
        _size = run.size;
      }
      final change = _color.changeTo(run.color);
      if (change.isNotEmpty) {
        _endRun();
        _line.write(change);
      }
      _isRightToLeft = run.isRightToLeft;
      (run.isRightToLeft ? run.clusters.reversed : run.clusters).forEach(
        _addCluster,
      );
      _runLeft += run.width * _size / run.font.unitsPerEm;
    }
    _endRun();
    _line.writeln('ET');

    // Some mixed lines look the same for two different texts, and in some the
    // letters do not stand in order. Those also say what was typed.
    final typed = String.fromCharCodes(line.codePoints);
    final isClear =
        _drawn.isEmpty || (_isInOrder && typedTextOf(_drawn) == typed);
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
  /// that moves back or up for a new word or line. So each letter gets its own
  /// code, and the place of a mark is put into the small font: the pen stays
  /// where it is.
  void _addCluster(GlyphCluster cluster) {
    final letters = typedLettersOf(cluster, isRightToLeft: _isRightToLeft);
    if (letters == null) {
      _addStated(cluster);
      return;
    }
    // From left to right on the page.
    (_isRightToLeft ? letters.reversed : letters).forEach(_addLetter);
  }

  /// The marks of a right-to-left letter come before it, so that they follow
  /// it once the line is turned around.
  void _addLetter(TypedLetter letter) {
    final (:base, :marks) = letter;
    _drawn.add(
      String.fromCharCodes(<int>[
        if (base != null) ..._asSeen(base.codePoints),
        for (final mark in marks) ...mark.codePoints,
      ]),
    );
    if (!_isRightToLeft && base != null) _addPiece(base);
    final pen = switch (base) {
      null => marks.first.x,
      final base => _isRightToLeft ? base.x : base.x + base.advance,
    };
    for (final mark in _isRightToLeft ? marks.reversed : marks) {
      _show(
        SubsetGlyph(<GlyphPart>[
          for (final (:glyph, :dx, :dy) in mark.parts)
            (glyph: glyph, dx: dx + mark.x - pen, dy: dy),
        ], advance: 0),
        mark.codePoints,
        pen,
      );
    }
    if (_isRightToLeft && base != null) _addPiece(base);
  }

  /// Draws glyphs that cannot be told apart by letter as one, and states their
  /// text.
  void _addStated(GlyphCluster cluster) {
    final text = String.fromCharCodes(cluster.codePoints);
    _drawn.add(text);
    _endRun();
    _line.writeln(
      '/Span <</ActualText <${hexOf(PdfString.text(text).bytes)}>>> BDC',
    );
    _addPiece(
      joinedPieceOf(
        cluster.glyphs,
        cluster.codePoints,
        isRightToLeft: _isRightToLeft,
      ),
    );
    _endRun();
    _line.writeln('EMC');
  }

  void _addPiece(DrawnPiece piece) {
    final left = _runLeft + piece.x * _size / _font.font.unitsPerEm;
    if (left < _lastLeft) _isInOrder = false;
    _lastLeft = left;
    _show(
      SubsetGlyph(piece.parts, advance: piece.advance),
      _asSeen(piece.codePoints),
      piece.x,
    );
  }

  /// A bracket is stated as it looks: readers turn it around themselves when
  /// they turn a right-to-left line around.
  List<int> _asSeen(List<int> codePoints) =>
      _isRightToLeft ? codePoints.map(mirrorOf).toList() : codePoints;

  void _show(SubsetGlyph glyph, List<int> codePoints, int x) {
    final place = _runLeft + x * _size / _font.font.unitsPerEm;
    // The pen moves back by the number, in thousandths of the font size, so
    // that it stands at the glyph.
    final back = pdfNumberText((_pen - place) * 1000 / _size);
    if (back != '0') {
      _run.add(back);
      _pen -= double.parse(back) * _size / 1000;
    }
    final code = _font.codeFor(glyph, codePoints);
    _run.add('<${hexOf(<int>[code >> 8, code & 0xFF])}>');
    _pen += double.parse(pdfNumberText(_font.widthOf(glyph))) * _size / 1000;
  }

  void _endRun() {
    if (_run.isEmpty) return;
    _line.writeln('[${_run.join(' ')}] TJ');
    _run.clear();
  }
}
