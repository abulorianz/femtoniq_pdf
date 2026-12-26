import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/font/font_subsetter.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';
import '../test_fonts.dart';

void main() {
  Uint8List copy() => Uint8List.fromList(vazirmatnRegular);

  /// Where the table [tag] starts.
  int tableAt(Uint8List bytes, String tag) {
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < data.getUint16(4); i++) {
      final record = 12 + i * 16;
      final name = String.fromCharCodes(bytes, record, record + 4);
      if (name == tag) return data.getUint32(record + 8);
    }
    fail('no $tag');
  }

  Matcher failsWith(PdfFontError error) =>
      throwsA(isA<PdfFontException>().having((e) => e.error, 'error', error));

  test('reads the font', () {
    final font = PdfFont.parse(vazirmatnRegular);
    expect(font.postScriptName, 'Vazirmatn-Regular');
    expect(font.unitsPerEm, 2048);
    expect(font.glyphCount, 1333);
  });

  test('refuses a font whose license bits forbid embedding', () {
    // Restricted; no subsetting; bitmaps only.
    for (final bits in <int>[0x0002, 0x0100, 0x0200]) {
      final bytes = copy();
      ByteData.sublistView(bytes).setUint16(tableAt(bytes, 'OS/2') + 8, bits);
      expect(
        () => PdfFont.parse(bytes),
        failsWith(PdfFontError.embeddingForbidden),
      );
    }
  });

  test('refuses what is not a TrueType font', () {
    expect(() => PdfFont.parse(Uint8List(0)), failsWith(PdfFontError.damaged));
    expect(() => PdfFont.parse(Uint8List(99)), failsWith(PdfFontError.damaged));
    final cff = copy()..setAll(0, 'OTTO'.codeUnits);
    expect(() => PdfFont.parse(cff), failsWith(PdfFontError.unsupported));
  });

  test('a subset keeps outlines and widths', () {
    final font = PdfFont.parse(vazirmatnRegular);
    // Lam with a small v is built from other glyphs.
    final glyph = font.glyphFor(0x06B5);
    final wanted = SubsetGlyph(<GlyphPart>[
      (glyph: glyph, dx: 0, dy: 0),
    ], advance: 100);
    const blank = SubsetGlyph(<GlyphPart>[], advance: 7);
    final subset = subsetFont(font, <SubsetGlyph>[wanted, blank]);
    final data = ByteData.sublistView(subset.bytes);
    final metrics = tableAt(subset.bytes, 'hmtx');
    expect(data.getUint16(metrics + subset.newIds[wanted]! * 4), 100);
    expect(data.getUint16(metrics + subset.newIds[blank]! * 4), 7);
    expect(subset.bytes.length, lessThan(8000));
  });

  test('a glyph can be moved inside the subset', () {
    final font = PdfFont.parse(vazirmatnRegular);
    final fatha = font.glyphFor(0x064E);
    final still = SubsetGlyph(<GlyphPart>[
      (glyph: fatha, dx: 0, dy: 0),
    ], advance: 0);
    final moved = SubsetGlyph(<GlyphPart>[
      (glyph: fatha, dx: 300, dy: -40),
    ], advance: 0);
    final both = SubsetGlyph(<GlyphPart>[
      ...still.parts,
      ...moved.parts,
    ], advance: 0);
    final subset = subsetFont(font, <SubsetGlyph>[still, moved, both]);
    final data = ByteData.sublistView(subset.bytes);

    /// The number of contours and the box of a glyph.
    List<int> headOf(SubsetGlyph glyph) {
      final location =
          tableAt(subset.bytes, 'loca') + subset.newIds[glyph]! * 4;
      final outline = tableAt(subset.bytes, 'glyf') + data.getUint32(location);
      return <int>[for (var i = 0; i < 10; i += 2) data.getInt16(outline + i)];
    }

    final [_, left, bottom, right, top] = headOf(still);
    expect(headOf(moved), <int>[
      -1,
      left + 300,
      bottom - 40,
      right + 300,
      top - 40,
    ]);
    expect(headOf(both), <int>[-1, left, bottom - 40, right + 300, top]);
    // Drawing programs line the box up with this number.
    final metrics = tableAt(subset.bytes, 'hmtx');
    expect(
      data.getInt16(metrics + subset.newIds[moved]! * 4 + 2),
      data.getInt16(metrics + subset.newIds[still]! * 4 + 2) + 300,
    );
  });

  for (final (whole, _, _) in testFonts) {
    final name = PdfFont.parse(whole).postScriptName;
    test('a broken $name gives an error, never a hang or a crash', () {
      final random = Random(7);
      var failures = 0;
      for (var round = 0; round < 300; round++) {
        var bytes = Uint8List.fromList(whole);
        if (round % 8 == 0) {
          bytes = bytes.sublist(0, random.nextInt(bytes.length));
        } else {
          // Aim at the tables that are followed, not only at the outlines.
          final tag = const <String>[
            'GSUB', 'GPOS', 'GDEF', 'cmap', 'glyf', 'loca', 'hhea', 'maxp', //
          ][random.nextInt(8)];
          final start = tableAt(bytes, tag);
          final reach = <int>[200, 2000, 60000][random.nextInt(3)];
          for (var i = 0; i < 1 + random.nextInt(30); i++) {
            final at = start + random.nextInt(reach);
            if (at < bytes.length) bytes[at] = random.nextInt(256);
          }
        }
        try {
          writeLines(const <String>[
            'بِسْمِ الله گوڵ',
            'ڕێگا، لَا',
            'AV fi',
          ], font: PdfFont.parse(bytes));
        } on PdfFontException {
          failures++;
        } on PdfTextException {
          failures++;
        }
      }
      expect(failures, greaterThan(50));
    });
  }
}
