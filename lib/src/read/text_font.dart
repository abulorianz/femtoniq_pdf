import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';

/// A font of a file, as far as its text is concerned: what each two-byte code
/// says and how wide it is.
final class TextFont {
  factory TextFont(PdfFileReader file, PdfObject reference) {
    final font = file.dictionary(reference);
    final encoding = file.resolve(font['Encoding']);
    if (encoding is! PdfName || encoding.value != 'Identity-H') {
      throw const ReadStopped.unsupported('font encoding');
    }
    if (font['ToUnicode'] == null) {
      throw const ReadStopped.unsupported('a font that does not say its text');
    }
    final descendants = file.array(font['DescendantFonts']);
    if (descendants.isEmpty) throw const ReadStopped.damaged('font');
    final descendant = file.dictionary(descendants.first);
    return TextFont._(
      _readTexts(file.streamData(font['ToUnicode'])),
      _readWidths(file, descendant['W']),
      descendant['DW'] == null ? 1000 : file.number(descendant['DW']),
    );
  }

  TextFont._(this._texts, this._widths, this._defaultWidth);

  /// More entries than there are codes is no honest font.
  static const int _mostEntries = 4 * 0x10000;

  /// In bytes. The specification allows 512 for one code.
  static const int _longestText = 512;

  final Map<int, String> _texts;
  final Map<int, double> _widths;
  final double _defaultWidth;

  /// The text of [code]. A code the font says nothing of reads as U+FFFD, so
  /// that nothing is left out silently.
  String textOf(int code) => _texts[code] ?? '\uFFFD';

  /// In thousandths of the font size.
  double widthOf(int code) => _widths[code] ?? _defaultWidth;

  static Map<int, double> _readWidths(PdfFileReader file, PdfObject? object) {
    final widths = <int, double>{};
    if (object == null) return widths;
    final items = file.array(object);
    var entries = 0;
    void set(int code, double width) {
      if (++entries > _mostEntries) {
        throw const ReadStopped(PdfReadError.tooLarge, 'font widths');
      }
      widths[code] = width;
    }

    PdfObject at(int i) => i < items.length
        ? file.resolve(items[i])
        : throw const ReadStopped.damaged('font widths');
    int codeAt(int i) => _code(file.number(at(i)));

    for (var i = 0; i < items.length;) {
      final first = codeAt(i);
      final second = at(i + 1);
      if (second is PdfArray) {
        for (final (j, width) in second.items.indexed) {
          set(first + j, file.number(width));
        }
        i += 2;
      } else {
        final width = file.number(at(i + 2));
        for (var code = first; code <= codeAt(i + 1); code++) {
          set(code, width);
        }
        i += 3;
      }
    }
    return widths;
  }

  /// The objects up to the next word.
  static Iterable<PdfObject> _objectsOf(PdfParser parser) sync* {
    var object = parser.tryObject(references: false);
    while (object != null) {
      yield object;
      object = parser.tryObject(references: false);
    }
  }

  static int _code(double value) => value >= 0 && value <= 0xFFFF
      ? value.toInt()
      : throw const ReadStopped.damaged('font code');

  static Map<int, String> _readTexts(Uint8List map) {
    final texts = <int, String>{};
    final parser = PdfParser(map);
    var entries = 0;
    void set(int code, Uint8List text, [int plus = 0]) {
      if (++entries > _mostEntries || text.length > _longestText) {
        throw const ReadStopped(PdfReadError.tooLarge, 'font text');
      }
      final units = <int>[
        for (var i = 0; i + 1 < text.length; i += 2) text[i] << 8 | text[i + 1],
      ];
      if (units.isNotEmpty) units.last = (units.last + plus) & 0xFFFF;
      texts[code] = String.fromCharCodes(units);
    }

    Uint8List string(PdfObject? object) => object is PdfString
        ? object.bytes
        : throw const ReadStopped.damaged('font text');
    int code(PdfObject? object) {
      final bytes = string(object);
      if (bytes.length != 2) {
        throw const ReadStopped.unsupported('codes that are not two bytes');
      }
      return bytes[0] << 8 | bytes[1];
    }

    while (!parser.isAtEnd) {
      if (parser.tryObject(references: false) != null) continue;
      switch (parser.takeWord()) {
        case '':
          // A bracket on its own.
          parser.position++;
        case 'beginbfchar':
          for (final from in _objectsOf(parser)) {
            set(code(from), string(parser.object(references: false)));
          }
        case 'beginbfrange':
          for (final from in _objectsOf(parser)) {
            final first = code(from);
            final last = code(parser.object(references: false));
            final to = parser.object(references: false);
            if (to is PdfArray) {
              for (final (i, item) in to.items.indexed) {
                set(first + i, string(item));
              }
            } else {
              for (var i = 0; i <= last - first; i++) {
                set(first + i, string(to), i);
              }
            }
          }
      }
    }
    return texts;
  }
}
