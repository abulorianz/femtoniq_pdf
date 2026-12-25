import 'dart:typed_data';

import '../bidi/drawn_line.dart';
import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';
import 'text_font.dart';

/// A piece of text where it stands on the page, in points.
final class TextPiece {
  const TextPiece(
    this.text,
    this.left,
    this.right,
    this.baseline,
    this.size, {
    this.line,
  });

  final String text;
  final double left;
  final double right;
  final double baseline;
  final double size;

  /// What the line this piece belongs to says of itself, if it does.
  final StatedLine? line;
}

/// The typed text of a line, stated by the program that wrote it.
final class StatedLine {
  const StatedLine(this.text);

  final String text;
}

/// Follows the drawing commands of a page and collects its text.
final class TextPieceReader {
  TextPieceReader(
    this._file, {
    required PdfDictionary fonts,
    required PdfDictionary objects,
  }) : _fonts = fonts,
       _objects = objects;

  /// Commands that move text in ways this version does not follow. Reading on
  /// would give wrong places, so the read stops.
  static const Set<String> _notFollowed = <String>{
    'Tc', 'Tw', 'Tz', 'TL', 'TD', 'T*', "'", '"', 'Tr', 'BI', //
  };

  final PdfFileReader _file;

  /// The fonts of the page by their names, read when they are first used.
  final PdfDictionary _fonts;

  /// The pictures and other parts of the page by their names.
  final PdfDictionary _objects;
  final Map<String, TextFont> _known = <String, TextFont>{};

  final List<TextPiece> _pieces = <TextPiece>[];
  TextFont? _font;
  var _size = 0.0;
  var _scale = 1.0;
  var _x = 0.0;
  var _y = 0.0;
  var _pen = 0.0;

  // One entry for each marked part that is open; the text it states for
  // itself, if it does.
  final List<String?> _marked = <String?>[];
  List<TextPiece>? _covered;

  // Whether the page is moved or turned, now and at each `q` that is open.
  var _isMoved = false;
  final List<bool> _saved = <bool>[];

  // The line that states its text, and how many marked parts were open when
  // it began.
  StatedLine? _line;
  var _lineDepth = 0;

  List<TextPiece> read(Uint8List content) {
    final parser = PdfParser(content);
    var operands = <PdfObject>[];
    while (!parser.isAtEnd) {
      final operand = parser.tryObject(references: false);
      if (operand != null) {
        operands.add(operand);
        if (operands.length > 64) {
          throw const ReadStopped.damaged('too many operands');
        }
        continue;
      }
      final command = parser.takeWord();
      if (command.isEmpty) throw const ReadStopped.damaged('page content');
      _run(command, operands);
      operands = <PdfObject>[];
    }
    return _pieces;
  }

  void _run(String command, List<PdfObject> operands) {
    double number(int i) => _file.number(_operand(operands, i));
    if (_notFollowed.contains(command)) {
      throw ReadStopped.unsupported('the command $command');
    }
    switch (command) {
      case 'q':
        if (_saved.length >= 64) throw const ReadStopped.damaged('depth of q');
        _saved.add(_isMoved);
      case 'Q':
        if (_saved.isEmpty) throw const ReadStopped.damaged('Q without q');
        _isMoved = _saved.removeLast();
      case 'cm':
        _isMoved = true;
      case 'Do':
        _checkPicture(_operand(operands, 0));
      case 'BT':
        _setPlace(1, 0, 0);
      case 'Tf':
        final name = _operand(operands, 0);
        if (name is! PdfName) throw const ReadStopped.damaged('font name');
        _font = _known[name.value] ??= TextFont(
          _file,
          _fonts[name.value] ??
              (throw const ReadStopped.damaged('font is missing')),
        );
        _size = number(1);
      case 'Tm':
        if (number(1) != 0 || number(2) != 0 || number(0) != number(3)) {
          throw const ReadStopped.unsupported('turned or stretched text');
        }
        _setPlace(number(0), number(4), number(5));
      case 'Td':
        _setPlace(_scale, _x + number(0) * _scale, _y + number(1) * _scale);
      case 'Tj':
        _show(_operand(operands, 0));
      case 'TJ':
        for (final item in _file.array(_operand(operands, 0))) {
          if (item is PdfNumber) {
            _pen -= item.value / 1000 * _size * _scale;
          } else {
            _show(item);
          }
        }
      case 'BMC':
        _marked.add(null);
      case 'BDC':
        _openMarked(_operand(operands, 1));
      case 'EMC':
        _closeMarked();
    }
  }

  static PdfObject _operand(List<PdfObject> operands, int i) =>
      i < operands.length
      ? operands[i]
      : throw const ReadStopped.damaged('an operand is missing');

  void _setPlace(double scale, double x, double y) {
    _scale = scale;
    _x = x;
    _y = y;
    _pen = x;
  }

  /// Pictures have no text. Other parts may, and are not followed yet.
  void _checkPicture(PdfObject name) {
    final object = name is PdfName ? _objects[name.value] : null;
    if (object == null) throw const ReadStopped.damaged('a part is missing');
    final part = _file.resolve(object);
    if (part is! PdfStream) throw const ReadStopped.damaged('a part');
    final kind = _file.resolve(part.dictionary['Subtype']);
    if (kind is! PdfName || kind.value != 'Image') {
      throw const ReadStopped.unsupported('a page inside a page');
    }
  }

  void _show(PdfObject string) {
    if (_isMoved) throw const ReadStopped.unsupported('text on a moved page');
    final font = _font;
    if (string is! PdfString || font == null) {
      throw const ReadStopped.damaged('text without a font');
    }
    final bytes = string.bytes;
    if (bytes.length.isOdd) throw const ReadStopped.damaged('half a code');
    for (var i = 0; i < bytes.length; i += 2) {
      final code = bytes[i] << 8 | bytes[i + 1];
      final right = _pen + font.widthOf(code) / 1000 * _size * _scale;
      (_covered ?? _pieces).add(
        TextPiece(
          font.textOf(code),
          _pen,
          right,
          _y,
          _size * _scale,
          line: _line,
        ),
      );
      _pen = right;
    }
  }

  void _openMarked(PdfObject properties) {
    final stated = properties is PdfDictionary
        ? properties['ActualText']
        : null;
    // Inside a part that states its text, other statements are not needed.
    final text = _covered == null && stated is PdfString
        ? decodePdfText(stated.bytes)
        : null;
    final typed = properties is PdfDictionary ? properties[typedTextKey] : null;
    if (_line == null && typed is PdfString) {
      _line = StatedLine(decodePdfText(typed.bytes));
      _lineDepth = _marked.length;
    }
    _marked.add(text);
    if (text != null) _covered = <TextPiece>[];
  }

  void _closeMarked() {
    if (_marked.isEmpty) throw const ReadStopped.damaged('marked content');
    final text = _marked.removeLast();
    if (_marked.length <= _lineDepth) _line = null;
    final covered = _covered;
    if (text == null || covered == null) return;
    _covered = null;
    if (covered.isEmpty) return;
    final widest = covered.reduce(
      (a, b) => b.right - b.left > a.right - a.left ? b : a,
    );
    var left = widest.left;
    var right = widest.right;
    for (final piece in covered) {
      if (piece.right <= piece.left) continue;
      if (piece.left < left) left = piece.left;
      if (piece.right > right) right = piece.right;
    }
    _pieces.add(
      TextPiece(
        text,
        left,
        right,
        widest.baseline,
        widest.size,
        line: widest.line,
      ),
    );
  }
}

/// Text outside the page content: UTF-16 when it says so, else one byte for
/// each character.
String decodePdfText(Uint8List bytes) {
  if (bytes.length < 2 || bytes[0] != 0xFE || bytes[1] != 0xFF) {
    return String.fromCharCodes(bytes);
  }
  return String.fromCharCodes(<int>[
    for (var i = 2; i + 1 < bytes.length; i += 2) bytes[i] << 8 | bytes[i + 1],
  ]);
}
