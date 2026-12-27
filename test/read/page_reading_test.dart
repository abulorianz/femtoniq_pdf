import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/compression/zlib.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../image/image_samples.dart';
import 'file_maker.dart';
import 'pdf_samples.dart';

void main() {
  PdfPage read(Uint8List bytes) => switch (openPdf(bytes)) {
    PdfReadSuccess(value: final file) => switch (file.readPage(0)) {
      PdfReadSuccess(:final value) => value,
      final failure => fail('$failure'),
    },
    final failure => fail('$failure'),
  };

  const helvetica =
      '/Font <</F <</Type /Font /Subtype /Type1 '
      '/BaseFont /Helvetica /Encoding /WinAnsiEncoding>>>>';

  List<String> linesIn(String content, {String page = ''}) => <String>[
    for (final line in read(
      pageOf(content, resources: helvetica, page: page),
    ).text.lines)
      line.text,
  ];

  group('text commands', () {
    test('that go to the next line', () {
      expect(
        linesIn(
          'BT /F 10 Tf 12 TL 10 80 Td (one) Tj T* (two) Tj '
          "(three) ' 1 2 (four) \" 0 -20 TD (five) Tj ET",
        ),
        <String>['one', 'two', 'three', 'four', 'five'],
      );
    });

    test('that set letters and words apart', () {
      double widthOf(String commands) {
        final line = read(
          pageOf(
            'BT /F 10 Tf $commands 10 50 Td (ab cd) Tj ET',
            resources: helvetica,
          ),
        ).text.lines.single;
        expect(line.text, 'ab cd');
        return line.right - line.left;
      }

      final plain = widthOf('');
      // a, b, c and d are 556, 556, 500 and 556 wide, and a space 278.
      expect(plain, closeTo(24.46, 0.01));
      expect(widthOf('1 Tc'), closeTo(plain + 4, 0.01));
      expect(widthOf('3 Tw'), closeTo(plain + 3, 0.01));
      expect(widthOf('50 Tz'), closeTo(plain / 2, 0.01));
    });

    test('a wide gap between two letters is a space', () {
      expect(
        linesIn('BT /F 10 Tf 10 50 Td [(two)-300(words)-20(!)] TJ ET'),
        <String>['two words!'],
      );
      // Numbers are never joined, however even their gaps are.
      expect(
        linesIn(
          'BT /F 10 Tf 5 50 Td [(1)-300(2)-300(3)-300(4)-300(5)-300(6)'
          '-300(7)-300(8)-300(9)] TJ ET',
        ),
        <String>['1 2 3 4 5 6 7 8 9'],
      );
      expect(linesIn('BT /F 10 Tf 2.5 Tc 5 50 Td (Invoices) Tj ET'), <String>[
        'Invoices',
      ]);
    });

    test('letters drawn twice to look bold are there once', () {
      expect(
        linesIn(
          'BT /F 10 Tf 10 50 Td (Total) Tj ET '
          'BT /F 10 Tf 10.3 50 Td (Total) Tj ET',
        ),
        <String>['Total'],
      );
    });

    test('a page and a text that are turned and stretched', () {
      const content =
          'q 2 0 0 2 10 10 cm BT /F 10 Tf 0 1 -1 0 20 5 Tm '
          '(up) Tj ET Q BT /F 10 Tf 5 5 Td (flat) Tj ET';
      final [flat, up] = read(pageOf(content, resources: helvetica)).text.lines;
      expect((flat.text, flat.angle, flat.size), ('flat', 0, 10));
      expect((up.text, up.angle, up.size), ('up', 90, 20));
      expect((up.bottom, up.baseline), (20, 20));
      // The letters stand to the left of the line that goes up.
      expect(up.left, lessThan(50));
      expect(up.right, closeTo(55, 0.01));
      expect(up.words.single.top, up.top);
    });

    test('the page as it is seen', () {
      for (final (turn, angle, width) in const <(int, int, double)>[
        (0, 0, 200),
        (90, 270, 100),
        (180, 180, 200),
        (270, 90, 100),
        (-90, 90, 100),
      ]) {
        final page = read(
          pageOf(
            'BT /F 10 Tf 20 30 Td (x) Tj ET',
            resources: helvetica,
            page: '/Rotate $turn',
          ),
        );
        expect(page.width, width);
        expect(page.text.lines.single.angle, angle, reason: '$turn');
      }
      final cut = read(
        pageOf(
          'BT /F 10 Tf 20 30 Td (x) Tj ET',
          resources: helvetica,
          page: '/CropBox [10 20 500 90] /UserUnit 2',
        ),
      );
      expect((cut.width, cut.height), (380, 140));
      expect(cut.text.lines.single.left, 20);
      expect(cut.text.lines.single.baseline, 20);
    });

    test('a part inside the page, with fonts and a place of its own', () {
      final page = read(
        pageOf(
          'q 1 0 0 1 50 0 cm /P Do Q BT /F 10 Tf 5 10 Td (out) Tj ET',
          resources: '$helvetica /XObject <</P 5 0 R>>',
          more: <String>[
            streamOf(
              latin1.encode('BT /G 10 Tf 0 50 Td (AB) Tj ET /P Do'),
              '/Subtype /Form /Matrix [1 0 0 1 7 0] /Resources <</Font '
              '<</G <</Subtype /Type1 /BaseFont /Courier /Encoding '
              '<</Differences [65 /afii57415 /uni0628]>>>>>> '
              '/XObject <</P 6 0 R>>>>',
            ),
            streamOf(latin1.encode('BT ET'), '/Subtype /Form'),
          ],
        ),
      );
      expect(page.text.lines.first.left, 57);
      // alef at the left of beh: read from the right.
      expect(page.text.text, 'با\nout');
    });

    test('parts that hold themselves stop', () {
      final bytes = pageOf(
        '/P Do',
        resources: '/XObject <</P 5 0 R>>',
        more: <String>[
          streamOf(
            latin1.encode('/P Do'),
            '/Subtype /Form /Resources <</XObject <</P 5 0 R>>>>',
          ),
        ],
      );
      final file = (openPdf(bytes) as PdfReadSuccess<PdfFile>).value;
      expect(
        file.readPage(0),
        isA<PdfReadFailure<PdfPage>>().having(
          (f) => f.error,
          'error',
          PdfReadError.tooLarge,
        ),
      );
    });
  });

  group('fonts', () {
    PdfPageText textWith(String font, String codes, [List<String>? more]) =>
        read(
          pageOf(
            'BT /F 10 Tf 10 50 Td $codes Tj ET',
            resources: '/Font <</F $font>>',
            more: more ?? const <String>[],
          ),
        ).text;

    test('with each of the old codes', () {
      for (final (encoding, codes, wanted) in const <(String, String, String)>[
        ('WinAnsiEncoding', r'(caf\351 \200\226)', 'café €–'),
        ('MacRomanEncoding', r'(caf\216 \333)', 'café ¤'),
        ('StandardEncoding', r"(it's \256\261)", 'it’s fi–'),
      ]) {
        final text = textWith(
          '<</Subtype /Type1 /BaseFont /Times-Roman /Encoding /$encoding>>',
          codes,
        );
        expect(text.text, wanted);
      }
      expect(
        textWith('<</Subtype /Type1 /BaseFont /Symbol>>', '(ab)').text,
        'αβ',
      );
      expect(
        textWith('<</Subtype /Type1 /BaseFont /ZapfDingbats>>', '(3)').text,
        '✓',
      );
    });

    test('that name their letters in the font itself', () {
      final text = textWith(
        '<</Subtype /Type1 /BaseFont /ABCDEF+Own /FontDescriptor 5 0 R>>',
        '(AB)',
        <String>[
          '<</Flags 4 /FontFile 6 0 R>>',
          streamOf(
            latin1.encode(
              '%!FontType1\n/Encoding 256 array\n'
              'dup 65 /eacute put\ndup 66 /g27 put\nreadonly def\n'
              'currentfile eexec dup 65 /B put',
            ),
          ),
        ],
      );
      expect(text.text, 'é\uFFFD');
      expect(text.unreadable.single.font, 'Own');
      expect(text.unreadable.single.count, 1);
    });

    test('that say nothing, are damaged or use unknown codes', () {
      for (final (font, reason) in const <(String, PdfUnreadableReason)>[
        (
          '<</Subtype /TrueType /FontDescriptor <</Flags 4>>>>',
          PdfUnreadableReason.fontWithoutText,
        ),
        (
          '<</Subtype /Type0 /Encoding /Identity-H '
              '/DescendantFonts [<<>>]>>',
          PdfUnreadableReason.fontWithoutText,
        ),
        (
          '<</Subtype /Type0 /Encoding /GBK-EUC-H /DescendantFonts [<<>>]>>',
          PdfUnreadableReason.unknownCodes,
        ),
        ('<</Subtype /Type0>>', PdfUnreadableReason.damagedFont),
        ('null', PdfUnreadableReason.damagedFont),
      ]) {
        final text = textWith(font, '(abcd)');
        expect(text.unreadable.single.reason, reason, reason: font);
        expect(text.text.replaceAll('\uFFFD', ''), isEmpty, reason: font);
      }
    });

    test('with codes of one and of two bytes, and shapes for letters', () {
      final map = streamOf(
        latin1.encode(
          'begincmap 2 begincodespacerange <00> <7F> <8000> <FFFF> '
          'endcodespacerange 4 beginbfchar <41> <0041> '
          // Four words drawn as one.
          '<8003> <FDFA> '
          // Lam and alef drawn as one, and beh as it stands at the start.
          '<8001> <FEFB> <8002> <FE91> endbfchar endcmap',
        ),
      );
      final text = textWith(
        '<</Subtype /Type0 /Encoding 5 0 R /ToUnicode 5 0 R '
            '/DescendantFonts [<</DW 500>>]>>',
        '<800180024141>',
        <String>[map],
      );
      expect(text.text, 'AAبلا');
      final phrase = textWith(
        '<</Subtype /Type0 /Encoding 5 0 R /ToUnicode 5 0 R '
            '/DescendantFonts [<</DW 500>>]>>',
        '<8003>',
        <String>[map],
      );
      expect(phrase.text, 'صلى الله عليه وسلم');
      expect(text.unreadable, isEmpty);
    });
  });

  group('reading order', () {
    String line(double x, double y, String text) =>
        'BT /F 5 Tf $x $y Td ($text) Tj ET ';

    test('two columns of text come one after the other', () {
      final content = StringBuffer(line(5, 95, 'The title of the page'));
      for (var i = 0; i < 6; i++) {
        content
          ..write(line(5, 85 - i * 10, 'left column number $i of them'))
          ..write(line(110, 85 - i * 10, 'right column number $i of them'));
      }
      final lines = linesIn('$content');
      expect(lines, <String>[
        'The title of the page',
        for (final side in <String>['left', 'right'])
          for (var i = 0; i < 6; i++) '$side column number $i of them',
      ]);
    });

    test('the cells of a table stay row by row', () {
      final content = StringBuffer();
      for (var i = 0; i < 8; i++) {
        content
          ..write(line(5, 90 - i * 10, 'Item $i'))
          ..write(line(110, 90 - i * 10, '${i * 100}'))
          ..write(line(160, 90 - i * 10, '${i * 900}'));
      }
      expect(linesIn('$content').take(6), <String>[
        'Item 0', '0', '0', 'Item 1', '100', '900', //
      ]);
    });
  });

  group('pictures', () {
    (PdfPagePicture, PngDots) pictureOf(Uint8List bytes) {
      final picture = read(bytes).pictures.single;
      return switch (picture.read()) {
        PdfReadSuccess(:final value) => (picture, _dotsOf(value.bytes)),
        final failure => fail('$failure'),
      };
    }

    test('of every kind come out with the same dots', () {
      final font = PdfFont.parse(vazirmatnRegular);
      for (final (name, file, dots) in pngSamples) {
        final bytes = PdfBytes();
        PdfDocumentWriter(bytes, style: PdfTextStyle(font: font))
          ..add(PdfPicture(PdfImage.parse(base64.decode(file)), width: 100))
          ..close();
        final (_, found) = pictureOf(bytes.takeBytes());
        expect((found.width, found.height), (13, 11), reason: name);
        // Of 16 bits, one byte is left, and there are two ways to round it.
        final isLong = name.contains(' 16');
        for (final (i, value) in base64.decode(dots).indexed) {
          expect(found.rgba[i], closeTo(value, isLong ? 1 : 0), reason: name);
        }
      }
    });

    test('with other colours, a table, and dots left out', () {
      PngDots dots(String entries, List<int> data, [String more = '']) =>
          pictureOf(
            pageOf(
              'q 100 0 0 50 20 10 cm /I Do Q',
              resources: '/XObject <</I 5 0 R>> $more',
              more: <String>[
                streamOf(data, '/Subtype /Image /Width 2 /Height 1 $entries'),
              ],
            ),
          ).$2;
      expect(
        dots('/BitsPerComponent 8 /ColorSpace /DeviceCMYK', <int>[
          0, 255, 255, 0, 0, 0, 0, 255, //
        ]).rgba,
        <int>[255, 0, 0, 255, 0, 0, 0, 255],
      );
      expect(
        dots('/BitsPerComponent 1 /ColorSpace /Own', <int>[
          0x40,
        ], '/ColorSpace <</Own [/Indexed /DeviceRGB 1 <010203 FF8000>]>>').rgba,
        <int>[1, 2, 3, 255, 255, 128, 0, 255],
      );
      expect(
        dots(
          '/BitsPerComponent 8 /ColorSpace /DeviceGray /Decode [1 0] '
          '/Mask [9 9]',
          <int>[0, 9],
        ).rgba,
        <int>[255, 255, 255, 255, 246, 246, 246, 0],
      );
      expect(dots('/ImageMask true', <int>[0x40]).rgba, <int>[
        0,
        0,
        0,
        255,
        0,
        0,
        0,
        0,
      ]);
    });

    test('between the commands, and where they stand', () {
      final (picture, dots) = pictureOf(
        pageOf(
          'q 0 40 -20 0 50 10 cm BI /W 2 /H 1 /BPC 8 /CS /G ID \x07EI EI Q',
        ),
      );
      expect((picture.left, picture.right), (30, 50));
      expect((picture.bottom, picture.top), (10, 50));
      expect(dots.width, 2);
    });

    test('that cannot be read say why', () {
      for (final filter in <String>[
        'CCITTFaxDecode',
        'JBIG2Decode',
        'JPXDecode',
      ]) {
        final page = read(
          pageOf(
            '/I Do',
            resources: '/XObject <</I 5 0 R>>',
            more: <String>[
              streamOf(<int>[
                1,
                2,
              ], '/Subtype /Image /Width 2 /Height 1 /Filter /$filter'),
            ],
          ),
        );
        expect(
          page.pictures.single.read(),
          isA<PdfReadFailure<PdfPictureFile>>().having(
            (f) => f.error,
            'error',
            PdfReadError.unsupported,
          ),
        );
      }
    });

    test('that claim a huge size are not made', () {
      final page = read(
        pageOf(
          '/I Do',
          resources: '/XObject <</I 5 0 R>>',
          more: <String>[
            streamOf(
              <int>[1],
              '/Subtype /Image /Width 900000 /Height 900000 '
              '/BitsPerComponent 8 /ColorSpace /DeviceGray',
            ),
          ],
        ),
      );
      expect(
        page.pictures.single.read(),
        isA<PdfReadFailure<PdfPictureFile>>(),
      );
    });
  });

  test('damage to the files of other programs never throws', () {
    final random = Random(21);
    for (final name in <String>[
      'chrome',
      'reportlab',
      'pypdf_changed',
      'reportlab_rc4',
      'scanned',
    ]) {
      final good = pdfSample(name);
      for (var round = 0; round < 60; round++) {
        var bytes = Uint8List.fromList(good);
        if (round % 3 == 0) {
          bytes = Uint8List.sublistView(bytes, 0, random.nextInt(good.length));
        }
        for (var i = 0; i < random.nextInt(30) && bytes.isNotEmpty; i++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
        if (openPdf(bytes) case PdfReadSuccess(value: final file)) {
          for (var i = 0; i < file.pageCount; i++) {
            if (file.readPage(i) case PdfReadSuccess(value: final page)) {
              for (final line in page.text.lines) {
                line.words;
              }
              for (final picture in page.pictures) {
                picture.read();
              }
            }
          }
        }
      }
    }
  });
}

typedef PngDots = ({int width, int height, List<int> rgba});

/// Reads the PNG files that the reader writes.
PngDots _dotsOf(Uint8List file) {
  final view = ByteData.sublistView(file);
  final (width, height) = (view.getUint32(16), view.getUint32(20));
  final channels = const <int, int>{0: 1, 4: 2, 2: 3, 6: 4}[file[25]]!;
  final length = view.getUint32(33);
  final rows = zlibExpand(
    Uint8List.sublistView(file, 41, 41 + length),
    limit: 1 << 24,
  );
  final rgba = <int>[];
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final at = y * (width * channels + 1) + 1 + x * channels;
      final dot = rows.sublist(at, at + channels);
      rgba.addAll(switch (channels) {
        1 => <int>[dot[0], dot[0], dot[0], 255],
        2 => <int>[dot[0], dot[0], dot[0], dot[1]],
        3 => <int>[...dot, 255],
        _ => dot,
      });
    }
  }
  return (width: width, height: height, rgba: rgba);
}
