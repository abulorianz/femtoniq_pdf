import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../font/font_subsetter.dart';
import '../font/pdf_font.dart';
import '../objects/pdf_number_text.dart';
import '../objects/pdf_object.dart';
import '../objects/pdf_serializer.dart';
import 'pdf_file_writer.dart';

/// What the commands of a page call a glyph, and the width the file states for
/// it, in thousandths of the font size.
typedef GlyphCode = ({String text, double width});

/// A font inside a file. Each glyph gets a code for each text it draws and
/// each width it is given, so every code leads back to exactly the text it
/// came from, even when one glyph draws different letters.
final class EmbeddedFont {
  EmbeddedFont(this.font, this.name);

  final PdfFont font;

  /// What the commands of a page call it.
  final String name;
  final Map<(SubsetGlyph, String), int> _codes = <(SubsetGlyph, String), int>{};

  /// The codes of one glyph for one character, as most are, under a key that is
  /// quick to look up.
  final Map<(GlyphPart, int, int), GlyphCode> _plainCodes =
      <(GlyphPart, int, int), GlyphCode>{};

  /// The code for [glyph] where it draws [codePoints].
  GlyphCode codeFor(SubsetGlyph glyph, List<int> codePoints) =>
      glyph.parts.length == 1 && codePoints.length == 1
      ? _plainCodes[(glyph.parts.single, glyph.advance, codePoints.single)] ??=
            _newCodeFor(glyph, codePoints)
      : _newCodeFor(glyph, codePoints);

  GlyphCode _newCodeFor(SubsetGlyph glyph, List<int> codePoints) {
    final code = _codes[(glyph, String.fromCharCodes(codePoints))] ??=
        _codes.length + 1;
    // Codes are two bytes. One line cannot reach this; a long report will
    // need a second font object.
    if (code > 0xFFFF) throw StateError('too many glyph codes in one font');
    return (text: '<${_hex16(code)}>', width: pdfNumberValue(widthOf(glyph)));
  }

  /// The width the file states for [glyph], in thousandths of the font size.
  double widthOf(SubsetGlyph glyph) => _scaled(glyph.advance);

  double _scaled(int units) => units * 1000 / font.unitsPerEm;

  /// Writes the font, once all of its codes are known.
  PdfReference write(PdfFileWriter file) {
    final subset = subsetFont(font, <SubsetGlyph>[
      for (final (glyph, _) in _codes.keys) glyph,
    ]);
    final fontName = PdfName('${_tagOf(subset.bytes)}+${font.postScriptName}');
    final program = file.addStream(subset.bytes, <String, PdfObject>{
      'Length1': PdfNumber(subset.bytes.length),
    });
    final descendant = file.add(
      PdfDictionary(<String, PdfObject>{
        'Type': const PdfName('Font'),
        'Subtype': const PdfName('CIDFontType2'),
        'BaseFont': fontName,
        'CIDSystemInfo': PdfDictionary(<String, PdfObject>{
          'Registry': PdfString(latin1.encode('Adobe')),
          'Ordering': PdfString(latin1.encode('Identity')),
          'Supplement': const PdfNumber(0),
        }),
        'FontDescriptor': file.add(_descriptor(fontName, program)),
        'DW': const PdfNumber(0),
        'W': PdfArray(<PdfObject>[
          const PdfNumber(1),
          PdfArray(<PdfObject>[
            for (final (glyph, _) in _codes.keys) PdfNumber(widthOf(glyph)),
          ]),
        ]),
        'CIDToGIDMap': file.addStream(_glyphMap(subset.newIds)),
      }),
    );
    return file.add(
      PdfDictionary(<String, PdfObject>{
        'Type': const PdfName('Font'),
        'Subtype': const PdfName('Type0'),
        'BaseFont': fontName,
        'Encoding': const PdfName('Identity-H'),
        'DescendantFonts': PdfArray(<PdfObject>[descendant]),
        'ToUnicode': file.addStream(latin1.encode(_unicodeMap())),
      }),
    );
  }

  PdfDictionary _descriptor(PdfName name, PdfReference program) {
    const symbolic = 4;
    final head = font.requiredTable('head');
    return PdfDictionary(<String, PdfObject>{
      'Type': const PdfName('FontDescriptor'),
      'FontName': name,
      'Flags': const PdfNumber(symbolic),
      'FontBBox': PdfArray(<PdfObject>[
        for (var at = 36; at < 44; at += 2) PdfNumber(_scaled(head.i16(at))),
      ]),
      'ItalicAngle': const PdfNumber(0),
      'Ascent': PdfNumber(_scaled(font.ascent)),
      'Descent': PdfNumber(_scaled(font.descent)),
      'CapHeight': PdfNumber(_scaled(font.ascent)),
      'StemV': const PdfNumber(80),
      'FontFile2': program,
    });
  }

  Uint8List _glyphMap(Map<SubsetGlyph, int> newIds) {
    final map = ByteData((_codes.length + 1) * 2);
    for (final MapEntry(key: (glyph, _), value: code) in _codes.entries) {
      map.setUint16(code * 2, newIds[glyph]!);
    }
    return map.buffer.asUint8List();
  }

  /// The `ToUnicode` map: the characters of each code.
  String _unicodeMap() {
    const mostInBlock = 100;
    final lines = <String>[
      for (final MapEntry(key: (_, text), value: code) in _codes.entries)
        '<${_hex16(code)}> <${text.codeUnits.map(_hex16).join()}>',
    ];
    final out = StringBuffer('''
/CIDInit /ProcSet findresource begin
12 dict begin
begincmap
/CIDSystemInfo <</Registry (Adobe) /Ordering (UCS) /Supplement 0>> def
/CMapName /Adobe-Identity-UCS def
/CMapType 2 def
1 begincodespacerange
<0000> <FFFF>
endcodespacerange
''');
    for (var i = 0; i < lines.length; i += mostInBlock) {
      final block = lines.skip(i).take(mostInBlock);
      out
        ..writeln('${block.length} beginbfchar')
        ..writeAll(block, '\n')
        ..writeln('\nendbfchar');
    }
    out.write('''
endcmap
CMapName currentdict /CMap defineresource pop
end
end
''');
    return out.toString();
  }

  /// Six letters that name the subset, taken from its bytes, so the same
  /// subset always has the same name.
  static String _tagOf(Uint8List bytes) {
    const letters = 26;
    var hash = 0;
    for (final byte in bytes) {
      hash = (hash * 31 + byte) % 308915776; // 26 to the power of 6.
    }
    final tag = <int>[];
    for (var i = 0; i < 6; i++) {
      tag.add(0x41 + hash % letters);
      hash ~/= letters;
    }
    return String.fromCharCodes(tag);
  }

  static String _hex16(int value) => hexOf(<int>[value >> 8, value & 0xFF]);
}
