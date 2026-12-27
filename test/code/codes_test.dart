import 'package:femtoniq_pdf/codes.dart';
import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/code/bar_patterns.dart';
import 'package:femtoniq_pdf/src/code/qr_matrix.dart';
import 'package:test/test.dart';

import '../edit/edited.dart';
import '../fonts/vazirmatn_regular.dart';

void main() {
  final style = PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10);

  test('the white ground of a code covers no line of a table above it', () {
    for (final code in <PdfElement>[
      PdfQrCode('INV-1024'),
      PdfBarcode.code128('INV-1024'),
    ]) {
      final bytes = PdfBytes();
      PdfDocumentWriter(bytes, style: style)
        ..add(
          PdfTable.text(
            columns: const <PdfTableColumn>[PdfTableColumn()],
            rows: const <List<String>>[
              <String>['a'],
            ],
          ),
        )
        ..add(code)
        ..close();
      final commands = Edited(
        PdfEditor()..add(openFile(bytes.takeBytes())),
      ).commandsOf(0);
      // Where two boxes share an edge, the later one hides a part of the dots
      // of the screen that the first one drew.
      final line = commands.indexOf('0.604 0.604 0.604 rg');
      final white = commands.lastIndexOf('1 1 1 rg');
      expect(line, isNonNegative);
      expect(white, allOf(isNonNegative, lessThan(line)));
    }
  });

  Matcher throwsCode(PdfCodeError error) => throwsA(
    isA<PdfCodeException>().having((one) => one.error, 'error', error),
  );

  group('a QR code', () {
    // Each was compared dot by dot with the one of ReportLab, and most were read
    // back by OpenCV.
    test('is that of the standard', () {
      final code = QrMatrix('01234567', PdfQrCorrection.medium);
      expect(
        <String>[
          for (var y = 0; y < code.size; y++)
            <String>[
              for (var x = 0; x < code.size; x++) code.isDark(x, y) ? '#' : '.',
            ].join(),
        ].join('\n'),
        '''
#######...###.#######
#.....#.###...#.....#
#.###.#..##...#.###.#
#.###.#..#.##.#.###.#
#.###.#.##.##.#.###.#
#.....#....#..#.....#
#######.#.#.#.#######
.....................
#.#.#.#...#.#...#..#.
##.#....#.##.#.#...#.
...##.###.##.###.###.
##..##.#.#.###.##..#.
..#..###.###.###....#
........#.#...#....#.
#######.....#...#...#
#.....#...#...#..#.##
#.###.#.###.#.#.###.#
#.###.#..#.#.#.#.###.
#.###.#.##.#.###..#.#
#.....#....###.###...
#######.#..#.###..#.#''',
      );
    });

    test('is the same for texts of every kind and length', () {
      var sum = 0;
      final sizes = <int?>[];
      for (final text in <String>[
        'https://example.com/pay/INV-1024',
        'فاتورة رقم 1024 دينار',
        'x1Y-' * 137,
        '1234567890' * 250,
        'AB:C' * 627,
      ]) {
        for (final correction in PdfQrCorrection.values) {
          try {
            final code = QrMatrix(text, correction);
            sizes.add(code.size);
            for (var y = 0; y < code.size; y++) {
              for (var x = 0; x < code.size; x++) {
                sum = (sum * 31 + (code.isDark(x, y) ? 1 : 2)) % 1000003;
              }
            }
          } on PdfCodeException catch (exception) {
            expect(exception.error, PdfCodeError.tooLong);
            sizes.add(null);
          }
        }
      }
      expect(sizes, <int?>[
        25, 29, 29, 33, 29, 29, 33, 37, 81, 89, //
        105, 121, 109, 121, 145, 161, 137, 157, null, null,
      ]);
      expect(sum, 804998);
    });

    test('says when a text is too long', () {
      expect(() => PdfQrCode('a' * 3000), throwsCode(PdfCodeError.tooLong));
    });
  });

  group('a barcode', () {
    test('of Code 128 has pairs of digits, and a sum at its end', () {
      // Start B, then I N V - in it, set C, and 1024 as two pairs.
      expect(
        code128Of('INV-1024').take(8 * 6).join(),
        '211214'
        '231311'
        '113321'
        '311123'
        '122132'
        '113141'
        '221312'
        '311222',
      );
      expect(code128Of('INV-1024'), hasLength(9 * 6 + 7));
      // Pairs only: start, three pairs, the sum, the end.
      expect(code128Of('123456'), hasLength(5 * 6 + 7));
      expect(() => code128Of('فاتورة'), throwsCode(PdfCodeError.notAllowed));
      expect(() => code128Of(''), throwsCode(PdfCodeError.notAllowed));
      expect(() => code128Of('a' * 81), throwsCode(PdfCodeError.tooLong));
    });

    test('of EAN-13 works out its last digit, or checks it', () {
      expect(ean13Of('629104150021').digits, '6291041500213');
      expect(ean13Of('6291041500213').digits, '6291041500213');
      expect(
        ean13Of('6291041500213').pattern.fold(0, (sum, one) => sum + one),
        95,
      );
      expect(
        () => PdfBarcode.ean13('6291041500214'),
        throwsCode(PdfCodeError.wrongCheckDigit),
      );
      expect(
        () => PdfBarcode.ean13('12345'),
        throwsCode(PdfCodeError.notAllowed),
      );
    });

    test('that a scanner could not read is not drawn', () {
      final pdf = PdfDocumentWriter(PdfBytes(), style: style);
      expect(
        () => pdf.add(PdfBarcode.code128('a' * 80)),
        throwsCode(PdfCodeError.tooWide),
      );
    });

    test('has its text below, in one order in any document', () {
      final bytes = PdfBytes();
      PdfDocumentWriter(
          bytes,
          style: style,
          direction: PdfTextDirection.rightToLeft,
        )
        ..add(PdfBarcode.code128('INV-1024'))
        ..add(PdfBarcode.ean13('629104150021', showsText: false))
        ..close();
      final file = openFile(bytes.takeBytes());
      final page = Edited(PdfEditor()..add(file));
      expect(page.texts.single, 'INV-1024');
    });
  });
}
