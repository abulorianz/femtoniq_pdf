import 'dart:typed_data';

import '../objects/pdf_object.dart';
import '../unicode/drawn_forms.dart';
import 'code_map.dart';
import 'pdf_file_reader.dart';
import 'pdf_read_result.dart';
import 'simple_codes.dart';
import 'standard_widths.dart';

/// Why letters of a page could not be read. They are U+FFFD in its text.
enum PdfUnreadableReason {
  /// The font is drawn, but says of no letter which one it is. Another program
  /// can only guess from the shapes, too.
  fontWithoutText,

  /// The font uses a table of codes that this package does not know, such as the
  /// old ones for Chinese, Japanese and Korean.
  unknownCodes,

  /// The part of the file that describes the font is damaged.
  damagedFont,
}

/// What one code of a page says.
typedef TextCode = ({
  /// `null` when it is not known.
  String? text,

  /// How far the next letter is, for a size of 1.
  double advance,

  /// Whether it is the code 32 of one byte, which some pages make wider.
  bool isSpace,
});

/// A font of a file, as far as its text is concerned.
sealed class TextFont {
  TextFont._(this.name, this.reason);

  /// Never throws for a damaged font: its letters are then unreadable.
  factory TextFont(PdfFileReader file, PdfObject? reference) {
    var name = '';
    try {
      final font = file.dictionary(reference);
      name = _nameOf(file, font);
      return switch (file.resolve(font['Subtype'])) {
        PdfName(value: 'Type0') => _CompositeFont(file, font, name),
        _ when font['DescendantFonts'] != null => _CompositeFont(
          file,
          font,
          name,
        ),
        _ => _SimpleFont(file, font, name),
      };
    } on ReadStopped catch (stop) {
      if (stop.error == PdfReadError.tooLarge) rethrow;
      return _UnknownFont(name);
    }
  }

  /// Without the letters that stand for a part of a font: `ABCDEF+Arial`.
  final String name;

  /// Why a code has no text, when one has none.
  final PdfUnreadableReason reason;

  /// Whether lines go down.
  bool get isVertical => false;

  /// How far the letters reach above and below their line, for a size of 1.
  double ascent = 0.75;
  double descent = -0.25;

  Iterable<TextCode> codesOf(Uint8List bytes);

  static String _nameOf(PdfFileReader file, PdfDictionary font) {
    final name = file.resolve(font['BaseFont']);
    if (name is! PdfName) return '';
    return name.value.replaceFirst(RegExp(r'^[A-Z]{6}\+'), '');
  }

  void _takeHeights(PdfFileReader file, PdfDictionary? descriptor) {
    double? height(String key) => switch (file.resolve(descriptor?[key])) {
      PdfNumber(:final value) => value / 1000,
      _ => null,
    };
    final up = height('Ascent');
    final down = height('Descent');
    if (up != null && up > 0.3 && up < 1.5) ascent = up;
    if (down != null && down < 0 && down > -0.8) descent = down;
  }

  static PdfDictionary? _descriptorOf(PdfFileReader file, PdfDictionary font) =>
      switch (file.resolve(font['FontDescriptor'])) {
        final PdfDictionary found => found,
        _ => null,
      };

  static CodeMap? _textMap(PdfFileReader file, PdfDictionary font) {
    final map = file.resolve(font['ToUnicode']);
    return map is PdfStream ? CodeMap(file.streamData(map)) : null;
  }
}

/// One byte for each letter.
final class _SimpleFont extends TextFont {
  _SimpleFont(PdfFileReader file, PdfDictionary font, String name)
    : super._(name, PdfUnreadableReason.fontWithoutText) {
    final descriptor = TextFont._descriptorOf(file, font);
    _takeHeights(file, descriptor);
    final stated = TextFont._textMap(file, font);
    final guessed = textsOfSimpleFont(
      file,
      font: font,
      descriptor: descriptor,
      name: name,
    );
    final widths = _widthsOf(file, font, descriptor, name);
    _codes = <TextCode>[
      for (var code = 0; code < 256; code++)
        (
          text: switch (stated?.textOf(code) ?? guessed[code]) {
            null => null,
            final text => withoutDrawnForms(text),
          },
          advance: widths[code] / 1000,
          isSpace: code == 32,
        ),
    ];
  }

  late final List<TextCode> _codes;

  @override
  Iterable<TextCode> codesOf(Uint8List bytes) =>
      bytes.map((byte) => _codes[byte]);

  static List<double> _widthsOf(
    PdfFileReader file,
    PdfDictionary font,
    PdfDictionary? descriptor,
    String name,
  ) {
    final stated = file.resolve(font['Widths']);
    if (stated is! PdfArray) return _standard(name);
    final missing = switch (file.resolve(descriptor?['MissingWidth'])) {
      PdfNumber(:final value) => value.toDouble(),
      _ => 0.0,
    };
    // The letters of a drawn font (Type 3) have a scale of their own.
    final scale = switch (file.resolve(font['FontMatrix'])) {
      PdfArray(:final items) when items.isNotEmpty =>
        file.number(items.first) * 1000,
      _ => 1.0,
    };
    final first = switch (file.resolve(font['FirstChar'])) {
      PdfNumber(:final int value) => value,
      _ => 0,
    };
    final widths = List<double>.filled(256, missing * scale);
    for (final (i, width) in stated.items.indexed) {
      if (first + i < 0 || first + i > 255) break;
      widths[first + i] = file.number(width) * scale;
    }
    return widths;
  }

  /// Files may leave out the widths of the fonts that every reader has.
  static List<double> _standard(String name) {
    if (name.contains('Courier')) return List<double>.filled(256, 600);
    final isBold = name.contains('Bold');
    final isItalic = name.contains('Italic') || name.contains('Oblique');
    final table = name.contains('Times')
        ? standardWidths['Times-${switch ((isBold, isItalic)) {
            (true, true) => 'BoldItalic',
            (true, false) => 'Bold',
            (false, true) => 'Italic',
            _ => 'Roman',
          }}']!
        : standardWidths[isBold ? 'Helvetica-Bold' : 'Helvetica']!;
    return <double>[
      for (var code = 0; code < 256; code++)
        code >= 0x20 && code < 0x7F ? table[code - 0x20].toDouble() : 520,
    ];
  }
}

/// Codes of several bytes, for fonts with many letters.
final class _CompositeFont extends TextFont {
  factory _CompositeFont(PdfFileReader file, PdfDictionary font, String name) {
    final encoding = file.resolve(font['Encoding']);
    final stated = switch (encoding) {
      PdfName(:final value) => value,
      _ => '',
    };
    final isIdentity = stated.startsWith('Identity');
    final isUnicode = stated.contains('UCS2') || stated.contains('UTF16');
    return _CompositeFont._(
      name,
      isIdentity || isUnicode || encoding is PdfStream
          ? PdfUnreadableReason.fontWithoutText
          : PdfUnreadableReason.unknownCodes,
      texts: TextFont._textMap(file, font),
      codes: encoding is PdfStream ? CodeMap(file.streamData(encoding)) : null,
      isUnicode: isUnicode,
      isVertical: stated == 'V' || stated.endsWith('-V'),
    ).._readDescendant(file, font);
  }

  _CompositeFont._(
    super.name,
    super.reason, {
    required CodeMap? texts,
    required CodeMap? codes,
    required bool isUnicode,
    required this.isVertical,
  }) : _texts = texts,
       _codes = codes,
       _isUnicode = isUnicode,
       super._();

  static const int _mostEntries = 4 * 0x10000;

  final CodeMap? _texts;

  /// From codes to glyphs. Without it, they are the same.
  final CodeMap? _codes;

  /// Whether the codes are letters in UTF-16.
  final bool _isUnicode;

  @override
  final bool isVertical;
  final Map<int, double> _widths = <int, double>{};
  var _defaultWidth = 1000.0;
  final Map<int, TextCode> _known = <int, TextCode>{};

  void _readDescendant(PdfFileReader file, PdfDictionary font) {
    final descendants = file.array(font['DescendantFonts']);
    if (descendants.isEmpty) throw const ReadStopped.damaged('font');
    final descendant = file.dictionary(descendants.first);
    _takeHeights(file, TextFont._descriptorOf(file, descendant));
    if (descendant['DW'] != null) _defaultWidth = file.number(descendant['DW']);
    if (descendant['W'] != null) _readWidths(file, file.array(descendant['W']));
  }

  @override
  Iterable<TextCode> codesOf(Uint8List bytes) sync* {
    final lengths = _codes ?? (_texts?.hasLengths ?? false ? _texts : null);
    // The names of the known tables all stand for codes of two bytes.
    final hasTwo =
        _codes == null &&
        (_isUnicode || reason == PdfUnreadableReason.fontWithoutText);
    for (var at = 0; at < bytes.length;) {
      var length = hasTwo || lengths == null || !lengths.hasLengths
          ? 2
          : lengths.lengthAt(bytes, at);
      if (at + length > bytes.length) length = bytes.length - at;
      var code = 0;
      for (var i = 0; i < length; i++) {
        code = code * 256 + bytes[at + i];
      }
      at += length;
      yield _known[code] ??= _read(code, length);
    }
  }

  TextCode _read(int code, int length) {
    final text =
        _texts?.textOf(code) ??
        (_isUnicode && code != 0 ? String.fromCharCode(code) : null);
    final glyph = _codes?.glyphOf(code) ?? code;
    return (
      text: text == null ? null : withoutDrawnForms(text),
      advance: isVertical ? 1 : (_widths[glyph] ?? _defaultWidth) / 1000,
      isSpace: length == 1 && code == 32,
    );
  }

  void _readWidths(PdfFileReader file, List<PdfObject> items) {
    var entries = 0;
    void set(int code, double width) {
      if (++entries > _mostEntries) {
        throw const ReadStopped(PdfReadError.tooLarge, 'font widths');
      }
      _widths[code] = width;
    }

    PdfObject at(int i) => i < items.length
        ? file.resolve(items[i])
        : throw const ReadStopped.damaged('font widths');
    int codeAt(int i) {
      final value = file.number(at(i));
      if (value >= 0 && value <= 0xFFFFFF) return value.toInt();
      throw const ReadStopped.damaged('font code');
    }

    for (var i = 0; i < items.length;) {
      final first = codeAt(i);
      final second = at(i + 1);
      if (second is PdfArray) {
        for (final (j, width) in second.items.indexed) {
          set(first + j, file.number(width));
        }
        i += 2;
      } else {
        final last = codeAt(i + 1);
        final width = file.number(at(i + 2));
        for (var code = first; code <= last; code++) {
          set(code, width);
        }
        i += 3;
      }
    }
  }
}

/// A font that cannot be read at all. Two bytes a letter is as good a guess as
/// one, and gives fewer letters that are not there.
final class _UnknownFont extends TextFont {
  _UnknownFont(String name) : super._(name, PdfUnreadableReason.damagedFont);

  @override
  Iterable<TextCode> codesOf(Uint8List bytes) => Iterable<TextCode>.generate(
    (bytes.length + 1) ~/ 2,
    (_) => (text: null, advance: 0.5, isSpace: false),
  );
}
