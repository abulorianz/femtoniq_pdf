import 'dart:typed_data';

import '../errors/pdf_font_exception.dart';
import 'character_map.dart';
import 'font_data.dart';

/// A TrueType font that the caller passes in.
final class PdfFont {
  PdfFont._(this._tables);

  /// Parses the bytes of a `.ttf` file. Throws a [PdfFontException] for bytes
  /// that are not a font this package can use and embed.
  factory PdfFont.parse(Uint8List bytes) {
    final file = FontData(bytes);
    final version = file.u32(0);
    if (version == _cff || version == _collection) {
      throw const PdfFontException(
        PdfFontError.unsupported,
        'only single TrueType fonts (.ttf) are supported',
      );
    }
    if (version != 0x00010000 && version != _appleTrueType) {
      throw const PdfFontException(PdfFontError.damaged, 'not a font');
    }
    final font = PdfFont._(<String, FontData>{
      for (var i = 0; i < file.u16(4); i++)
        file.tag(12 + i * 16): file.at(
          file.u32(12 + i * 16 + 8),
          file.u32(12 + i * 16 + 12),
        ),
    });
    font._check();
    return font;
  }

  static const int _cff = 0x4F54544F;
  static const int _collection = 0x74746366;
  static const int _appleTrueType = 0x74727565;

  final Map<String, FontData> _tables;

  late final FontData _metrics = requiredTable('hmtx');
  late final CharacterMap _characters = CharacterMap(requiredTable('cmap'));

  late final int _unitsPerEm = requiredTable('head').u16(18);
  late final int _glyphCount = requiredTable('maxp').u16(4);
  late final int _ascent = requiredTable('hhea').i16(4);
  late final int _descent = requiredTable('hhea').i16(6);
  late final int _advanceCount = requiredTable('hhea').u16(34);

  /// The PostScript name, with only the characters a PDF name can hold plainly.
  late final String postScriptName = _readPostScriptName();

  void _check() {
    if (_tables.containsKey('fvar')) {
      throw const PdfFontException(PdfFontError.unsupported, 'a variable font');
    }
    if (unitsPerEm < 16 || unitsPerEm > 16384) {
      throw const PdfFontException(PdfFontError.damaged, 'bad unitsPerEm');
    }
    if (glyphCount == 0 || advanceCount == 0 || advanceCount > glyphCount) {
      throw const PdfFontException(PdfFontError.damaged, 'bad glyph counts');
    }
    requiredTable('glyf');
    requiredTable('loca');
    _characters;
    _checkEmbedding();
  }

  /// The `fsType` bits of the OpenType specification.
  void _checkEmbedding() {
    const restricted = 0x0002;
    const previewOrEditable = 0x000C;
    const noSubsetting = 0x0100;
    const bitmapsOnly = 0x0200;
    final bits = table('OS/2')?.u16(8) ?? 0;
    final isRestricted =
        bits & restricted != 0 && bits & previewOrEditable == 0;
    if (isRestricted || bits & (noSubsetting | bitmapsOnly) != 0) {
      throw const PdfFontException(
        PdfFontError.embeddingForbidden,
        'the fsType bits of the font forbid embedding a part of it',
      );
    }
  }

  String _readPostScriptName() {
    final names = table('name');
    if (names == null) return 'Font';
    final texts = names.at(names.u16(4));
    for (var i = 0; i < names.u16(2); i++) {
      final record = 6 + i * 12;
      if (names.u16(record + 6) != 6) continue;
      final text = texts.at(names.u16(record + 10), names.u16(record + 8));
      final name = String.fromCharCodes(
        text.bytes,
      ).replaceAll(RegExp('[^A-Za-z0-9-]'), '');
      if (name.isNotEmpty && name.length <= 63) return name;
    }
    return 'Font';
  }
}

/// The inside of a font, for the parts of this package that build on it. It is
/// not exported.
extension FontInside on PdfFont {
  int get unitsPerEm => _unitsPerEm;
  int get glyphCount => _glyphCount;
  int get ascent => _ascent;
  int get descent => _descent;
  int get advanceCount => _advanceCount;

  FontData? table(String tag) => _tables[tag];

  FontData requiredTable(String tag) {
    final found = _tables[tag];
    if (found == null) {
      throw PdfFontException(PdfFontError.damaged, 'no "$tag" table');
    }
    return found;
  }

  /// The glyph of [codePoint], or 0 when the font has none.
  int glyphFor(int codePoint) {
    final glyph = _characters.glyphFor(codePoint);
    return glyph < _glyphCount ? glyph : 0;
  }

  int advanceOf(int glyph) {
    final index = glyph < _advanceCount ? glyph : _advanceCount - 1;
    return _metrics.u16(index * 4);
  }

  int leftBearingOf(int glyph) => glyph < _advanceCount
      ? _metrics.i16(glyph * 4 + 2)
      : _metrics.i16(_advanceCount * 4 + (glyph - _advanceCount) * 2);
}
