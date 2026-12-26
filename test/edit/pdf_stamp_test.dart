import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../read/file_maker.dart';
import 'edited.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);
  final style = PdfTextStyle(font: font, size: 10);

  Edited stamped(PdfStamp stamp, {String content = '', String page = ''}) =>
      Edited(
        PdfEditor()
          ..add(openFile(pageOf(content, page: page)))
          ..stamp(stamp),
      );

  PdfTextLine lineOf(Edited edited) => edited.pageAt(0).text.lines.single;

  test('stands at each place between its margins', () {
    // The page is 200 by 100.
    for (final (place, x, y) in const <(PdfStampPlace, double, double)>[
      (PdfStampPlace.topLeft, 10, 90),
      (PdfStampPlace.center, 100, 50),
      (PdfStampPlace.bottomRight, 190, 10),
    ]) {
      final line = lineOf(
        stamped(
          PdfStamp(
            PdfText('مدفوع'),
            style: style,
            place: place,
            margins: const PdfInsets.all(10),
          ),
        ),
      );
      expect(line.text, 'مدفوع');
      final (left, right) = (line.left, line.right);
      switch (place.across) {
        case 0:
          expect(left, closeTo(x, 1));
        case 1:
          expect(right, closeTo(x, 1));
        default:
          expect((left + right) / 2, closeTo(x, 1));
      }
      expect(line.baseline, closeTo(y, 12));
    }
  });

  test('stands where its margins put it, far from the edge too', () {
    // The page is 200 by 100.
    final line = lineOf(
      stamped(
        PdfStamp(
          PdfText('Paid'),
          style: style,
          place: PdfStampPlace.bottomLeft,
          margins: const PdfInsets(left: 150, bottom: 70),
        ),
      ),
    );
    expect(line.left, closeTo(150, 1));
    expect(line.baseline, inInclusiveRange(70, 80));
  });

  test('stands upright on a page that is turned, before or after', () {
    final stamp = PdfStamp(
      PdfText('Paid'),
      style: style,
      place: PdfStampPlace.topLeft,
      margins: const PdfInsets.all(10),
    );
    for (var quarters = 0; quarters < 4; quarters++) {
      final edited = Edited(
        PdfEditor()
          ..add(openFile(pageOf('', page: '/Rotate 90')))
          ..stamp(stamp)
          ..rotate(0, quarters),
      );
      final page = edited.pageAt(0);
      final line = page.text.lines.single;
      expect(line.text, 'Paid');
      expect(line.angle, closeTo(0, 0.01));
      expect(line.left, closeTo(10, 1));
      expect(page.height - line.baseline, inInclusiveRange(10, 30));
    }
  });

  test('is turned by its angle', () {
    final line = lineOf(
      stamped(PdfStamp(PdfText('Paid'), style: style, angle: 30)),
    );
    expect(line.angle, closeTo(30, 0.01));
  });

  test('that is too large is drawn smaller, as a whole', () {
    final big = PdfTextStyle(font: font, size: 300);
    for (final angle in const <double>[0, 45, 90, 200]) {
      final edited = stamped(
        PdfStamp(PdfText('Paid today'), style: big, angle: angle),
      );
      final line = lineOf(edited);
      expect(line.text, 'Paid today');
      expect(line.size, lessThan(100));
    }
  });

  test('can be another one for each page', () {
    final edited = Edited(
      PdfEditor()
        ..add(openFile(pageOf('')))
        ..add(openFile(pageOf('')))
        ..stamp(
          PdfStamp.each(
            (page) => PdfText('${page.number} / ${page.count}'),
            style: style,
          ),
        )
        ..stamp(
          PdfStamp(PdfText('last'), style: style, place: PdfStampPlace.bottom),
          pages: <int>[1],
        )
        ..move(1, 0),
    );
    expect(edited.texts.first, contains('1 / 2'));
    expect(edited.texts.first, contains('last'));
    expect(edited.texts.last, '2 / 2');
  });

  test('comes after a page that leaves its state open or closes too much', () {
    const plain = 'q 1 0 0 1 0 0 cm /Added1 Do Q';
    String commandsWith(String content) => stamped(
      PdfStamp(
        const PdfDivider(),
        style: style,
        width: 200,
        margins: const PdfInsets.all(0),
        place: PdfStampPlace.bottomLeft,
      ),
      content: content,
    ).commandsOf(0);
    expect(commandsWith('q q 9 w'), contains('9 w\n\nQ Q Q \n$plain'));
    // The one too many is gone.
    expect(commandsWith('Q 9 w q Q Q'), contains('  9 w q Q  \n\nQ \n$plain'));
    // Letters in a text or in a small picture are no commands.
    expect(
      commandsWith('(Q) Tj BI /W 8 /H 1 /IM true ID Q EI'),
      contains('(Q) Tj BI /W 8 /H 1 /IM true ID Q EI\n\nQ \n$plain'),
    );
  });

  test('is behind or above, and as clear as it is asked to be', () {
    final behind = stamped(
      PdfStamp(PdfText('x'), style: style, isBehind: true, opacity: 0.5),
      content: '1 w',
    ).commandsOf(0);
    expect(behind.indexOf('Do'), lessThan(behind.indexOf('1 w')));
    expect(behind, contains('/Added1 gs'));
    final above = stamped(
      PdfStamp(PdfText('x'), style: style),
      content: '1 w',
    ).commandsOf(0);
    expect(above.indexOf('Do'), greaterThan(above.indexOf('1 w')));
    expect(above, isNot(contains('gs')));
  });

  test('takes no name that the page has', () {
    final bytes = pageOf(
      '/Added1 Do',
      resources: '/XObject <</Added1 5 0 R>>',
      more: <String>[streamOf(<int>[], '/Subtype /Form')],
    );
    final edited = Edited(
      PdfEditor()
        ..add(openFile(bytes))
        ..stamp(PdfStamp(PdfText('x'), style: style)),
    );
    expect(edited.commandsOf(0), contains('/Added1x Do'));
    expect(edited.texts.single, 'x');
  });

  test('that is wrong is told at once', () {
    for (final make in <PdfStamp Function()>[
      () => PdfStamp(PdfText('x'), style: style, opacity: 0),
      () => PdfStamp(PdfText('x'), style: style, opacity: 1.1),
      () => PdfStamp(PdfText('x'), style: style, width: 0),
      () => PdfStamp(PdfText('x'), style: style, angle: double.nan),
    ]) {
      expect(make, throwsArgumentError);
    }
  });

  test('with a letter that the font lacks gives a typed error', () {
    expect(
      () => stamped(PdfStamp(PdfText('漢'), style: style)),
      throwsA(isA<PdfTextException>()),
    );
  });
}
