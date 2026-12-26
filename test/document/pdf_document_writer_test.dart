import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_bold.dart';
import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final style = PdfTextStyle(font: font);

  Matcher failsWith(PdfTextError error) =>
      throwsA(isA<PdfTextException>().having((e) => e.error, 'error', error));

  test('the same input gives the same bytes on every platform', () {
    Uint8List write() => writePdf(
      <PdfElement>[
        PdfText('السلام عليكم گوڵ و ژیان ' * 12),
        PdfRow(<PdfElement>[
          PdfText('125,000.50', align: PdfTextAlign.end),
          PdfText.spans(<PdfTextSpan>[
            PdfTextSpan(
              'Total',
              style: PdfTextStyle(
                font: PdfFont.parse(vazirmatnBold),
                size: 13.7,
              ),
            ),
          ]),
        ], spacing: 7),
      ],
      font: PdfFont.parse(vazirmatnRegular),
      title: 'A',
    );
    final first = write();
    expect(write(), first);
    // The same number on the Dart VM and on Node. It changes only when what
    // the package writes changes.
    expect((first.length, getCrc32(first)), (6499, 251358192));
  });

  test('keeps only the letters that are used', () {
    final bytes = writeLines(const <String>['السلام', 'گوڵ'], font: font);
    expect(vazirmatnRegular.length, greaterThan(120000));
    expect(bytes.length, lessThan(8000));
  });

  test('states a text for each letter of a ligature on its own', () {
    // One code with two letters comes out turned around in many readers.
    final line = writeLines(const <String>['لا'], font: font);
    final other = writeLines(const <String>['ل'], font: font);
    expect(latin1.decode(line), isNot(contains('ActualText')));
    expect(line.length, greaterThan(other.length));
  });

  test('a line stands at the margin its direction starts from', () {
    const format = PdfPageFormat(
      400,
      300,
      margins: PdfInsets(left: 30, top: 20, right: 50, bottom: 10),
    );
    final page = readPdf(
      writePdf(
        <PdfElement>[
          for (final align in PdfTextAlign.values)
            for (final text in const <String>['شركة', 'ABC'])
              PdfText(text, align: align),
        ],
        font: font,
        format: format,
      ),
    ).pages.single;
    expect((page.width, page.height), (400, 300));
    final [arabic, latin, arabicMiddle, latinMiddle, arabicEnd, latinEnd] =
        page.lines;
    expect(arabic.right, closeTo(350, 0.05));
    expect(latin.left, closeTo(30, 0.05));
    for (final line in <PdfTextLine>[arabicMiddle, latinMiddle]) {
      expect((line.left + line.right) / 2, closeTo(190, 0.05));
    }
    expect(arabicEnd.left, closeTo(30, 0.05));
    expect(latinEnd.right, closeTo(350, 0.05));
    // The first line stands below the top margin by the height of the font.
    expect(
      300 - arabic.baseline,
      closeTo(20 + 12 * font.ascent / font.unitsPerEm, 0.01),
    );
  });

  group('pages', () {
    // Room for ten lines of 12 points.
    final lineHeight = 12 * (font.ascent - font.descent) / font.unitsPerEm;
    final format = PdfPageFormat(
      300,
      lineHeight * 10 + 40,
      margins: const PdfInsets.all(20),
    );

    test('go on by themselves, with no line lost or repeated', () {
      final lines = <String>[for (var i = 0; i < 37; i++) 'سطر $i'];
      for (final elements in <List<PdfElement>>[
        lines.map(PdfText.new).toList(),
        <PdfElement>[PdfText(lines.join('\n'))],
        <PdfElement>[PdfColumn(lines.map(PdfText.new).toList())],
        <PdfElement>[
          PdfPadding(const PdfInsets.all(0), PdfText(lines.join('\n'))),
        ],
      ]) {
        final pages = textsOf(writePdf(elements, font: font, format: format));
        expect(
          <int>[for (final page in pages) page.length],
          <int>[10, 10, 10, 7],
        );
        expect(pages.expand((page) => page), lines);
      }
    });

    test('a row moves to the next page as a whole', () {
      final pages = textsOf(
        writePdf(
          <PdfElement>[
            PdfText('x\n' * 7 + 'x'),
            PdfRow(<PdfElement>[PdfText('a\nb\nc'), PdfText('d')]),
          ],
          font: font,
          format: format,
        ),
      );
      expect(pages, <List<String>>[
        List<String>.filled(8, 'x'),
        <String>['a', 'd', 'b', 'c'],
      ]);
    });

    test('only a row higher than a page is divided', () {
      final long = <String>[for (var i = 0; i < 25; i++) 'l$i'];
      final pages = textsOf(
        writePdf(
          <PdfElement>[
            PdfText('first'),
            PdfRow(<PdfElement>[PdfText(long.join('\n')), PdfText('side')]),
            PdfText('last'),
          ],
          font: font,
          format: format,
        ),
      );
      expect(pages, hasLength(3));
      expect(pages.first.take(3), <String>['first', 'l0', 'side']);
      expect(pages.last.last, 'last');
      expect(
        pages.expand((page) => page).where((text) => text != 'side'),
        <String>['first', ...long, 'last'],
      );
    });

    test('break where asked, and once', () {
      final bytes = PdfBytes();
      PdfDocumentWriter(bytes, style: style)
        ..addPageBreak()
        ..add(PdfText('a'))
        ..addPageBreak()
        ..addPageBreak()
        ..add(PdfText('b'))
        ..close();
      expect(textsOf(bytes.takeBytes()), <List<String>>[
        <String>['a'],
        <String>['b'],
      ]);
    });

    test('room at the end of a page does not go on to the next', () {
      final pages = readPdf(
        writePdf(
          <PdfElement>[PdfText('a'), const PdfSpace(5000), PdfText('b')],
          font: font,
          format: format,
        ),
      ).pages;
      expect(pages, hasLength(2));
      expect(
        pages.first.lines.single.baseline,
        pages.last.lines.single.baseline,
      );
    });

    test('a full page goes out at once', () {
      final parts = _Parts();
      final pdf = PdfDocumentWriter(parts, style: style, format: format);
      var last = parts.length;
      for (var page = 0; page < 5; page++) {
        for (var line = 0; line < 10; line++) {
          pdf.add(PdfText('line $line'));
        }
        if (page > 0) expect(parts.length, greaterThan(last));
        last = parts.length;
      }
      pdf.close();
      expect(parts.isClosed, isTrue);
    });
  });

  test('a document with nothing in it has one empty page', () {
    expect(textsOf(writePdf(const <PdfElement>[], font: font)), <List<String>>[
      <String>[],
    ]);
  });

  test('an element that fails leaves nothing behind', () {
    final bytes = PdfBytes();
    final pdf = PdfDocumentWriter(bytes, style: style)..add(PdfText('a'));
    expect(
      () => pdf.add(PdfColumn(<PdfElement>[PdfText('b'), PdfText('漢')])),
      failsWith(PdfTextError.unsupportedCharacter),
    );
    expect(
      () => pdf.add(PdfText('c\nA', style: style.copyWith(size: 900))),
      failsWith(PdfTextError.lineTooHigh),
    );
    pdf
      ..add(PdfText('d'))
      ..close();
    expect(textsOf(bytes.takeBytes()).single, <String>['a', 'd']);
  });

  test('refuses wrong arguments', () {
    for (final size in <double>[0, -1, 1001, double.nan]) {
      expect(() => PdfTextStyle(font: font, size: size), throwsArgumentError);
    }
    expect(() => PdfTextStyle(font: font, lineHeight: 0), throwsArgumentError);
    for (final format in const <PdfPageFormat>[
      PdfPageFormat(0, 100),
      PdfPageFormat(100, double.nan),
      PdfPageFormat(20000, 100),
      PdfPageFormat(100, 100, margins: PdfInsets.all(50)),
      PdfPageFormat(100, 100, margins: PdfInsets.all(-1)),
    ]) {
      expect(
        () => writePdf(const <PdfElement>[], font: font, format: format),
        throwsArgumentError,
      );
    }
    final pdf = PdfDocumentWriter(PdfBytes(), style: style)..close();
    expect(pdf.close, throwsStateError);
    expect(() => pdf.add(PdfText('a')), throwsStateError);
  });
}

/// Counts what comes, and when it ends.
final class _Parts implements Sink<List<int>> {
  int length = 0;
  bool isClosed = false;

  @override
  void add(List<int> data) => length += data.length;

  @override
  void close() => isClosed = true;
}
