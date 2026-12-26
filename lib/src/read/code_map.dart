import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';

/// A table of a font from the codes of a page to texts or to glyphs (CMap). It
/// also says how many bytes each code has.
final class CodeMap {
  CodeMap(Uint8List data) {
    final parser = PdfParser(data);
    while (!parser.isAtEnd) {
      if (parser.tryObject(references: false) != null) continue;
      switch (parser.takeWord()) {
        case '':
          // A bracket on its own.
          parser.position++;
        case 'begincodespacerange':
          _readLengths(parser);
        case 'beginbfchar':
          for (final from in _objectsOf(parser)) {
            _setText(_code(from), _bytes(parser.object(references: false)));
          }
        case 'beginbfrange':
          _readTextRanges(parser);
        case 'begincidchar':
          for (final from in _objectsOf(parser)) {
            final code = _code(from);
            _addGlyphs(code, code, parser.object(references: false));
          }
        case 'begincidrange':
          for (final from in _objectsOf(parser)) {
            final last = _code(parser.object(references: false));
            _addGlyphs(_code(from), last, parser.object(references: false));
          }
      }
    }
  }

  /// More entries than there are codes is no honest font.
  static const int _mostEntries = 4 * 0x10000;

  /// In bytes. The specification allows 512 for one code.
  static const int _longestText = 512;

  final Map<int, String> _texts = <int, String>{};
  final List<({int first, int last, int glyph})> _glyphs =
      <({int first, int last, int glyph})>[];
  final List<({int length, int first, int last})> _lengths =
      <({int length, int first, int last})>[];
  var _entries = 0;

  bool get hasLengths => _lengths.isNotEmpty;

  /// `null` when the map says nothing of [code], or that it has no text.
  String? textOf(int code) {
    final text = _texts[code];
    if (text == null || text.isEmpty) return null;
    return text.codeUnits.every((unit) => unit == 0 || unit == 0xFFFD)
        ? null
        : text;
  }

  int? glyphOf(int code) {
    for (final (:first, :last, :glyph) in _glyphs) {
      if (code >= first && code <= last) return glyph + code - first;
    }
    return null;
  }

  /// How many bytes the code at [at] of [bytes] has.
  int lengthAt(Uint8List bytes, int at) {
    var code = 0;
    for (var length = 1; length <= 4 && at + length <= bytes.length; length++) {
      code = code * 256 + bytes[at + length - 1];
      for (final range in _lengths) {
        if (range.length == length && _isInside(code, range, length)) {
          return length;
        }
      }
    }
    return _lengths.fold(4, (least, r) => r.length < least ? r.length : least);
  }

  /// Each byte has a range of its own.
  static bool _isInside(
    int code,
    ({int length, int first, int last}) range,
    int length,
  ) {
    var (value, first, last) = (code, range.first, range.last);
    for (var i = 0; i < length; i++) {
      final byte = value % 256;
      if (byte < first % 256 || byte > last % 256) return false;
      value ~/= 256;
      first ~/= 256;
      last ~/= 256;
    }
    return true;
  }

  /// The objects up to the next word.
  static Iterable<PdfObject> _objectsOf(PdfParser parser) sync* {
    var object = parser.tryObject(references: false);
    while (object != null) {
      yield object;
      object = parser.tryObject(references: false);
    }
  }

  static Uint8List _bytes(PdfObject? object) => object is PdfString
      ? object.bytes
      : throw const ReadStopped.damaged('font text');

  static int _code(PdfObject? object) {
    final bytes = _bytes(object);
    if (bytes.isEmpty || bytes.length > 4) {
      throw const ReadStopped.damaged('a code of a font');
    }
    return bytes.fold(0, (code, byte) => code * 256 + byte);
  }

  void _count() {
    if (++_entries > _mostEntries) {
      throw const ReadStopped(PdfReadError.tooLarge, 'codes of a font');
    }
  }

  void _readLengths(PdfParser parser) {
    for (final from in _objectsOf(parser)) {
      if (_lengths.length >= 256) {
        throw const ReadStopped(PdfReadError.tooLarge, 'codes of a font');
      }
      _lengths.add((
        length: _bytes(from).length,
        first: _code(from),
        last: _code(parser.object(references: false)),
      ));
    }
  }

  void _addGlyphs(int first, int last, PdfObject glyph) {
    _count();
    // Each code goes through all ranges.
    if (_glyphs.length >= 4096) {
      throw const ReadStopped(PdfReadError.tooLarge, 'glyphs of a font');
    }
    if (glyph case PdfNumber(:final int value)) {
      _glyphs.add((first: first, last: last, glyph: value));
    } else {
      throw const ReadStopped.damaged('glyphs of a font');
    }
  }

  void _readTextRanges(PdfParser parser) {
    for (final from in _objectsOf(parser)) {
      final first = _code(from);
      final last = _code(parser.object(references: false));
      final to = parser.object(references: false);
      if (to is PdfArray) {
        for (final (i, item) in to.items.indexed) {
          _setText(first + i, _bytes(item));
        }
      } else {
        for (var i = 0; i <= last - first; i++) {
          _setText(first + i, _bytes(to), i);
        }
      }
    }
  }

  void _setText(int code, Uint8List text, [int plus = 0]) {
    _count();
    if (text.length > _longestText) {
      throw const ReadStopped(PdfReadError.tooLarge, 'font text');
    }
    final units = <int>[
      // One byte alone is the letter with that number.
      if (text.length == 1) text[0],
      for (var i = 0; i + 1 < text.length; i += 2) text[i] << 8 | text[i + 1],
    ];
    if (units.isNotEmpty) units.last = (units.last + plus) & 0xFFFF;
    _texts[code] = String.fromCharCodes(units);
  }
}
