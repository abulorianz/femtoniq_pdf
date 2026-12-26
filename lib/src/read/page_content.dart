import 'dart:math';
import 'dart:typed_data';

import '../bidi/drawn_line.dart';
import '../objects/pdf_object.dart';
import 'matrix.dart';
import 'pdf_file_reader.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';
import 'pdf_text_string.dart';
import 'text_font.dart';
import 'text_pieces.dart';

/// A picture where it is drawn on the page.
typedef PlacedPicture = ({
  PdfStream stream,
  PdfDictionary resources,
  Matrix at,
});

/// Follows the drawing commands of a page, and collects its text and pictures.
final class PageContent {
  /// [start] puts the page the way it is seen.
  PageContent(
    this._file, {
    required Uint8List content,
    required PdfDictionary resources,
    required Matrix start,
    required Map<int, TextFont> fonts,
  }) : _fonts = fonts,
       _state = _State(start) {
    _read(content, resources, 0);
  }

  /// Parts of a page can hold parts themselves.
  static const int _deepest = 24;

  /// More than any program nests.
  static const int _mostSaved = 4096;

  final PdfFileReader _file;

  /// The fonts of the file that are read already, by the number of their
  /// object.
  final Map<int, TextFont> _fonts;

  final List<TextPiece> pieces = <TextPiece>[];
  final List<PlacedPicture> pictures = <PlacedPicture>[];
  final Map<TextFont, UnreadLetters> unread = <TextFont, UnreadLetters>{};

  /// Whether some text is drawn, and not only there to be searched.
  var hasVisibleText = false;

  _State _state;
  final List<_State> _saved = <_State>[];
  var _text = Matrix.none;
  var _line = Matrix.none;

  // One entry for each marked part that is open; the text it states for
  // itself, if it does.
  final List<String?> _marked = <String?>[];
  List<TextPiece>? _covered;

  // The line that states its text, and how many marked parts were open when
  // it began.
  StatedLine? _stated;
  var _statedDepth = 0;

  void _read(Uint8List content, PdfDictionary resources, int depth) {
    if (depth > _deepest) {
      throw const ReadStopped(PdfReadError.tooLarge, 'parts inside parts');
    }
    final parser = PdfParser(content);
    var operands = <PdfObject>[];
    while (!parser.isAtEnd) {
      final operand = parser.tryObject(references: false);
      if (operand != null) {
        operands.add(operand);
        if (operands.length > 1024) {
          throw const ReadStopped.damaged('too many operands');
        }
        continue;
      }
      final command = parser.takeWord();
      if (command.isEmpty) throw const ReadStopped.damaged('page content');
      if (command == 'BI') {
        _takeInlinePicture(parser, resources);
      } else {
        _run(command, operands, resources, depth);
      }
      operands = <PdfObject>[];
    }
  }

  void _run(
    String command,
    List<PdfObject> operands,
    PdfDictionary resources,
    int depth,
  ) {
    PdfObject at(int i) => i < operands.length
        ? operands[i]
        : throw ReadStopped.damaged('$command lacks an operand');
    double number(int i) => _file.number(at(i));
    Matrix matrix() {
      final [a, b, c, d, e, f] = <double>[
        for (var i = 0; i < 6; i++) number(i),
      ];
      return Matrix(a, b, c, d, e, f);
    }

    switch (command) {
      case 'q':
        if (_saved.length >= _mostSaved) {
          throw const ReadStopped(PdfReadError.tooLarge, 'depth of q');
        }
        _saved.add(_state.copy());
      case 'Q':
        // One too many is common, and other readers pass over it.
        if (_saved.isNotEmpty) _state = _saved.removeLast();
      case 'cm':
        _state.page = matrix().then(_state.page);
      case 'Do':
        _draw(at(0), resources, depth);
      case 'BT':
        _text = _line = Matrix.none;
      case 'Tf':
        _state
          ..font = _fontOf(at(0), resources)
          ..size = number(1);
      case 'Tc':
        _state.letterSpace = number(0);
      case 'Tw':
        _state.wordSpace = number(0);
      case 'Tz':
        _state.stretch = number(0) / 100;
      case 'TL':
        _state.leading = number(0);
      case 'Ts':
        _state.rise = number(0);
      case 'Tr':
        _state.isVisible = number(0) != 3 && number(0) != 7;
      case 'Tm':
        _text = _line = matrix();
      case 'Td':
        _nextLine(number(0), number(1));
      case 'TD':
        _state.leading = -number(1);
        _nextLine(number(0), number(1));
      case 'T*':
        _nextLine(0, -_state.leading);
      case 'Tj':
        _show(at(0));
      case "'":
        _nextLine(0, -_state.leading);
        _show(at(0));
      case '"':
        _state
          ..wordSpace = number(0)
          ..letterSpace = number(1);
        _nextLine(0, -_state.leading);
        _show(at(2));
      case 'TJ':
        for (final item in _file.array(at(0))) {
          if (item is PdfNumber) {
            _advance(-item.value / 1000 * _state.size);
          } else {
            _show(item);
          }
        }
      case 'BMC':
        _marked.add(null);
      case 'BDC':
        _openMarked(at(1), resources);
      case 'EMC':
        _closeMarked();
    }
  }

  PdfDictionary _named(PdfDictionary resources, String kind) =>
      switch (_file.resolve(resources[kind])) {
        final PdfDictionary found => found,
        _ => const PdfDictionary(<String, PdfObject>{}),
      };

  TextFont _fontOf(PdfObject name, PdfDictionary resources) {
    if (name is! PdfName) throw const ReadStopped.damaged('font name');
    final reference = _named(resources, 'Font')[name.value];
    if (reference is PdfReference) {
      return _fonts[reference.number] ??= TextFont(_file, reference);
    }
    return _state.own[name.value] ??= TextFont(_file, reference);
  }

  void _nextLine(double x, double y) =>
      _text = _line = Matrix.move(x, y).then(_line);

  /// Moves on by [distance] along the line, before it is stretched.
  void _advance(double distance) {
    final isVertical = _state.font?.isVertical ?? false;
    _text = isVertical
        ? Matrix.move(0, distance).then(_text)
        : Matrix.move(distance * _state.stretch, 0).then(_text);
  }

  void _show(PdfObject string) {
    final font = _state.font;
    if (string is! PdfString || font == null) {
      throw const ReadStopped.damaged('text without a font');
    }
    final size = _state.size;
    for (final (:text, :advance, :isSpace) in font.codesOf(string.bytes)) {
      final whole = _text.then(_state.page);
      if (!whole.isFinite) throw const ReadStopped.damaged('a place');
      if (text == null) (unread[font] ??= UnreadLetters(font)).count++;
      _addPiece(font, text ?? '\uFFFD', whole, advance * size);
      _advance(
        (font.isVertical ? -advance * size : advance * size) +
            (font.isVertical ? -1 : 1) *
                (_state.letterSpace + (isSpace ? _state.wordSpace : 0)),
      );
    }
  }

  void _addPiece(TextFont font, String text, Matrix whole, double advance) {
    final isDown = font.isVertical;
    final start = whole.place(0, _state.rise);
    final end = isDown
        ? whole.place(0, _state.rise - advance)
        : whole.place(advance * _state.stretch, _state.rise);
    // The way the line goes, even for a letter with no width.
    final sign = _state.stretch * _state.size < 0 ? -1.0 : 1.0;
    final (dx, dy) = isDown
        ? (-whole.c, -whole.d)
        : (whole.a * sign, whole.b * sign);
    final angle = (atan2(dy, dx) * 180 / pi).round() % 360;
    final size =
        _state.size.abs() * sqrt(whole.c * whole.c + whole.d * whole.d);
    final (cosine, sine) = turnOf(angle);
    double along(Point<double> p) => p.x * cosine + p.y * sine;
    if (_state.isVisible && text.trim().isNotEmpty) hasVisibleText = true;
    (_covered ?? pieces).add(
      TextPiece(
        text,
        along(start),
        along(end),
        start.y * cosine - start.x * sine,
        size,
        angle: angle,
        top: font.ascent,
        bottom: font.descent,
        spaceAfter: isDown
            ? 0
            : _state.letterSpace *
                  _state.stretch *
                  sqrt(whole.a * whole.a + whole.b * whole.b),
        line: _stated,
      ),
    );
  }

  void _draw(PdfObject name, PdfDictionary resources, int depth) {
    final object = name is PdfName
        ? _named(resources, 'XObject')[name.value]
        : null;
    final part = _file.resolve(object);
    // Something that is not in the file cannot be shown by any program.
    if (part is! PdfStream) {
      _file.repairs.add(PdfRepair.missing);
      return;
    }
    switch (_file.resolve(part.dictionary['Subtype'])) {
      case PdfName(value: 'Image'):
        _addPicture(part, resources);
      case PdfName(value: 'Form'):
        _drawPart(part, resources, depth);
      default:
        break;
    }
  }

  void _addPicture(PdfStream stream, PdfDictionary resources) {
    if (pictures.length >= 100000) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of pictures');
    }
    if (!_state.page.isFinite) throw const ReadStopped.damaged('a place');
    pictures.add((stream: stream, resources: resources, at: _state.page));
  }

  /// A page inside the page, with commands and fonts of its own.
  void _drawPart(PdfStream part, PdfDictionary resources, int depth) {
    final (kept, depthOfSaved) = (_state.copy(), _saved.length);
    final (text, line) = (_text, _line);
    _state.own = <String, TextFont>{};
    final own = _file.resolve(part.dictionary['Matrix']);
    if (own is PdfArray && own.items.length == 6) {
      final [a, b, c, d, e, f] = own.items.map(_file.number).toList();
      _state.page = Matrix(a, b, c, d, e, f).then(_state.page);
    }
    final named = _file.resolve(part.dictionary['Resources']);
    _read(
      _file.streamData(part),
      named is PdfDictionary ? named : resources,
      depth + 1,
    );
    if (_saved.length > depthOfSaved) _saved.length = depthOfSaved;
    _state = kept;
    _text = text;
    _line = line;
  }

  /// A small picture between the commands: `BI /W 8 ... ID data EI`.
  void _takeInlinePicture(PdfParser parser, PdfDictionary resources) {
    final entries = <String, PdfObject>{};
    while (true) {
      final key = parser.tryObject(references: false);
      if (key == null) break;
      if (key is! PdfName) throw const ReadStopped.damaged('inline picture');
      entries[_longKeys[key.value] ?? key.value] = parser.object(
        references: false,
      );
    }
    parser.expectWord('ID');
    final bytes = parser.bytes;
    final start = min(parser.position + 1, bytes.length);
    var end = start;
    bool isEnd(int at) =>
        bytes[at] == 0x45 &&
        bytes[at + 1] == 0x49 &&
        (at == start || bytes[at - 1] <= 0x20) &&
        (at + 2 == bytes.length || bytes[at + 2] <= 0x20) &&
        // The data may have these letters by chance. Commands are text.
        bytes
            .skip(at + 2)
            .take(12)
            .every(
              (byte) =>
                  byte >= 0x20 && byte < 0x7F ||
                  byte == 0x0A ||
                  byte == 0x0D ||
                  byte == 0x09,
            );
    while (end + 2 <= bytes.length && !isEnd(end)) {
      end++;
    }
    if (end + 2 > bytes.length) {
      throw const ReadStopped.damaged('inline picture');
    }
    parser.position = end + 2;
    _addPicture(
      PdfStream(
        PdfDictionary(entries),
        Uint8List.sublistView(bytes, start, end),
      ),
      resources,
    );
  }

  static const Map<String, String> _longKeys = <String, String>{
    'W': 'Width',
    'H': 'Height',
    'BPC': 'BitsPerComponent',
    'CS': 'ColorSpace',
    'F': 'Filter',
    'DP': 'DecodeParms',
    'D': 'Decode',
    'IM': 'ImageMask',
    'I': 'Interpolate',
  };

  void _openMarked(PdfObject given, PdfDictionary resources) {
    final properties = given is PdfName
        ? _file.resolve(_named(resources, 'Properties')[given.value])
        : given;
    final stated = properties is PdfDictionary
        ? _file.resolve(properties['ActualText'])
        : null;
    // Inside a part that states its text, other statements are not needed.
    final text = _covered == null && stated is PdfString
        ? decodePdfText(stated.bytes)
        : null;
    final typed = properties is PdfDictionary ? properties[typedTextKey] : null;
    if (_stated == null && typed is PdfString) {
      _stated = StatedLine(decodePdfText(typed.bytes));
      _statedDepth = _marked.length;
    }
    if (_marked.length >= _mostSaved) {
      throw const ReadStopped(PdfReadError.tooLarge, 'marked content');
    }
    _marked.add(text);
    if (text != null) _covered = <TextPiece>[];
  }

  void _closeMarked() {
    // One too many changes nothing.
    if (_marked.isEmpty) return;
    final text = _marked.removeLast();
    if (_marked.length <= _statedDepth) _stated = null;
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
      if (piece.right <= piece.left || piece.angle != widest.angle) continue;
      if (piece.left < left) left = piece.left;
      if (piece.right > right) right = piece.right;
    }
    pieces.add(
      TextPiece(
        text,
        left,
        right,
        widest.baseline,
        widest.size,
        angle: widest.angle,
        top: widest.top,
        bottom: widest.bottom,
        line: widest.line,
      ),
    );
  }
}

/// What `q` keeps and `Q` brings back.
final class _State {
  _State(this.page);

  Matrix page;
  TextFont? font;
  var size = 0.0;
  var letterSpace = 0.0;
  var wordSpace = 0.0;
  var stretch = 1.0;
  var leading = 0.0;
  var rise = 0.0;
  var isVisible = true;

  /// Fonts that stand in the page itself and have no number.
  Map<String, TextFont> own = <String, TextFont>{};

  _State copy() => _State(page)
    ..font = font
    ..size = size
    ..letterSpace = letterSpace
    ..wordSpace = wordSpace
    ..stretch = stretch
    ..leading = leading
    ..rise = rise
    ..isVisible = isVisible
    ..own = own;
}
