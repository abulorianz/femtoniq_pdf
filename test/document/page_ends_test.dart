import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/font/pdf_font.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final style = PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10);
  final font = style.font;
  final lineHeight = 10 * (font.ascent - font.descent) / font.unitsPerEm;
  final format = PdfPageFormat(
    300,
    lineHeight * 10 + 40,
    margins: const PdfInsets.all(20),
  );

  PdfDocumentWriter writerOf(
    Sink<List<int>> sink, {
    PdfPageEndBuilder? header,
    PdfPageEndBuilder? footer,
  }) => PdfDocumentWriter(
    sink,
    style: style,
    format: format,
    header: header,
    footer: footer,
  );

  test('each page has its number, and how many there are', () {
    final bytes = PdfBytes();
    writerOf(
        bytes,
        header: (page) => PdfText('شركة ABC'),
        footer: (page) => PdfText('صفحة ${page.number} من ${page.count}'),
      )
      ..add(PdfText(<String>[for (var i = 0; i < 20; i++) 'l$i'].join('\n')))
      ..close();
    final document = readPdf(bytes.takeBytes());
    // Of the ten lines, the header and the footer take one each.
    expect(
      <List<String>>[
        for (final page in document.pages)
          <String>[for (final line in page.lines) line.text],
      ],
      <List<String>>[
        for (final (number, start, end) in const <(int, int, int)>[
          (1, 0, 8),
          (2, 8, 16),
          (3, 16, 20),
        ])
          <String>[
            'شركة ABC',
            for (var i = start; i < end; i++) 'l$i',
            'صفحة $number من 3',
          ],
      ],
    );
    final baselines = <String, double>{
      for (final line in document.pages.last.lines) line.text: line.baseline,
    };
    final up = 10 * font.ascent / font.unitsPerEm;
    final top = format.height - 20 - up;
    expect(baselines['شركة ABC'], closeTo(top, 0.01));
    expect(baselines['l16'], closeTo(top - lineHeight, 0.01));
    // At the bottom, also of a page that is not full.
    expect(baselines['صفحة 3 من 3'], closeTo(top - lineHeight * 9, 0.01));
  });

  test('may differ from page to page', () {
    final bytes = PdfBytes();
    writerOf(
        bytes,
        header: (page) =>
            page.number == 1 ? PdfText('a\nb\nc') : const PdfSpace(0),
      )
      ..add(PdfText(<String>[for (var i = 0; i < 17; i++) 'l$i'].join('\n')))
      ..close();
    expect(
      <int>[for (final page in textsOf(bytes.takeBytes())) page.length],
      <int>[10, 10],
    );
  });

  test('the pages go out before their number is known', () {
    final sizes = <int>[];
    final sink = _Counter();
    final pdf = writerOf(sink, footer: (page) => PdfText('${page.count}'));
    for (var i = 0; i < 40; i++) {
      pdf.add(PdfText('line $i'));
      sizes.add(sink.length);
    }
    pdf.close();
    expect(sizes.toSet().length, greaterThan(3));
  });

  test('refuses ends that leave no room, or that grow', () {
    expect(
      () => writerOf(
        PdfBytes(),
        header: (_) => const PdfSpace(1000),
      ).add(PdfText('a')),
      throwsA(
        isA<PdfTextException>().having(
          (e) => e.error,
          'error',
          PdfTextError.lineTooHigh,
        ),
      ),
    );
    var isKnown = false;
    final pdf = writerOf(
      PdfBytes(),
      footer: (_) => PdfText(isKnown ? 'a\nb' : 'a'),
    )..add(PdfText('a'));
    isKnown = true;
    expect(pdf.close, throwsStateError);
  });
}

final class _Counter implements Sink<List<int>> {
  int length = 0;

  @override
  void add(List<int> data) => length += data.length;

  @override
  void close() {}
}
