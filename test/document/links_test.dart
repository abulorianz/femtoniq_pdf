import 'dart:convert' show latin1;

import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/objects/pdf_object.dart';
import 'package:test/test.dart';

import '../edit/edited.dart';
import '../fonts/vazirmatn_regular.dart';

void main() {
  final style = PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10);

  /// The file, read again and written anew: so the links go through both.
  Edited made(
    void Function(PdfDocumentWriter pdf) fill, {
    PdfPageEndBuilder? footer,
  }) {
    final bytes = PdfBytes();
    final pdf = PdfDocumentWriter(bytes, style: style, footer: footer);
    fill(pdf);
    pdf.close();
    return Edited(PdfEditor()..add(openFile(bytes.takeBytes())));
  }

  List<double> rectOf(Edited file, PdfDictionary note) => <double>[
    for (final side in file.reader.array(note['Rect']))
      file.reader.number(side),
  ];

  String addressOf(Edited file, PdfDictionary note) {
    final action = file.reader.dictionary(note['A']);
    return latin1.decode((action['URI']! as PdfString).bytes);
  }

  test('a link is as large as its text, line by line', () {
    final file = made(
      (pdf) => pdf
        ..add(PdfLink('https://example.com', PdfText('short')))
        ..add(PdfLink('tel:+9647701234567', PdfText('a\nlonger line'))),
    );
    final notes = file.notesOf(0);
    expect(notes, hasLength(3));
    expect(addressOf(file, notes.first), 'https://example.com');
    expect(addressOf(file, notes.last), 'tel:+9647701234567');
    final [left, bottom, right, top] = rectOf(file, notes.first);
    expect(right - left, lessThan(40));
    expect(top - bottom, inInclusiveRange(10, 20));
  });

  test('a link on a box is all of it', () {
    final file = made(
      (pdf) => pdf.add(
        PdfLink(
          'https://example.com',
          PdfBox(PdfText('x'), fill: const PdfColor(0xEEEEEE)),
        ),
      ),
    );
    final [left, _, right, _] = rectOf(file, file.notesOf(0).single);
    expect(right - left, closeTo(PdfPageFormat.a4.contentWidth, 0.01));
  });

  test('letters that are not of the web are written with their codes', () {
    final file = made(
      (pdf) => pdf.add(PdfLink('https://example.com/فاتورة', PdfText('x'))),
    );
    expect(
      addressOf(file, file.notesOf(0).single),
      'https://example.com/%D9%81%D8%A7%D8%AA%D9%88%D8%B1%D8%A9',
    );
    for (final wrong in const <String>['', 'example.com', 'a b']) {
      expect(() => PdfLink(wrong, PdfText('x')), throwsArgumentError);
    }
  });

  test('a link leads to a place before it or after it', () {
    final file = made(
      (pdf) => pdf
        ..add(PdfPlace('start', PdfText('start')))
        ..add(PdfLink.toPlace('end', PdfText('to the end')))
        ..addPageBreak()
        ..add(PdfBookmark('End', PdfText('end'), name: 'end'))
        ..add(PdfLink.toPlace('start', PdfText('to the start'))),
    );
    expect(file.pageOf(file.notesOf(0).single), 1);
    expect(file.pageOf(file.notesOf(1).single), 0);
    expect(file.result.losses, isEmpty);
  });

  test('a link that leads nowhere is an error, and so are two places', () {
    expect(
      () => made((pdf) => pdf.add(PdfLink.toPlace('no', PdfText('x')))),
      throwsStateError,
    );
    expect(
      () => made(
        (pdf) => pdf
          ..add(PdfPlace('a', PdfText('x')))
          ..add(PdfPlace('a', PdfText('y'))),
      ),
      throwsStateError,
    );
  });

  test('bookmarks stand below each other by their levels', () {
    final file = made(
      (pdf) => pdf
        ..add(PdfBookmark('الفصل 1', PdfText('1')))
        ..add(PdfBookmark('1.1', PdfText('1.1'), level: 1))
        ..addPageBreak()
        ..add(PdfBookmark('1.2', PdfText('1.2'), level: 1))
        ..add(PdfBookmark('2', PdfText('2'))),
    );
    final found = <(int, int)>[];
    void visit(PdfObject? first, int level) {
      for (PdfObject? next = first; next != null;) {
        final item = file.reader.dictionary(next);
        found.add((level, file.pageOf(item)));
        visit(item['First'], level + 1);
        next = item['Next'];
      }
    }

    visit(file.reader.dictionary(file.catalog['Outlines'])['First'], 0);
    expect(found, <(int, int)>[(0, 0), (1, 0), (1, 1), (0, 1)]);
  });

  test('links work in tables, and in the footer of each page', () {
    final file = made(
      (pdf) => pdf
        ..add(
          PdfTable(
            columns: const <PdfTableColumn>[PdfTableColumn(), PdfTableColumn()],
            rows: <List<PdfElement>>[
              <PdfElement>[
                PdfText('a'),
                PdfLink('https://example.com/a', PdfText('b')),
              ],
            ],
          ),
        )
        ..addPageBreak()
        ..add(PdfText('2')),
      footer: (page) =>
          PdfLink('https://example.com/${page.number}', PdfText('home')),
    );
    expect(
      <List<String>>[
        for (final page in const <int>[0, 1])
          <String>[
            for (final note in file.notesOf(page)) addressOf(file, note),
          ],
      ],
      <List<String>>[
        <String>['https://example.com/a', 'https://example.com/1'],
        <String>['https://example.com/2'],
      ],
    );
  });

  test('a footer is black below a page that ends in colour', () {
    final file = made(
      (pdf) => pdf.add(
        PdfText('red', style: style.copyWith(color: const PdfColor(0xFF0000))),
      ),
      footer: (_) => PdfText('footer'),
    );
    final commands = file.commandsOf(0);
    expect(
      commands.lastIndexOf('0 0 0 rg'),
      greaterThan(commands.indexOf('1 0 0 rg')),
    );
  });

  test('a stamp cannot hold a link', () {
    final file = made((pdf) => pdf.add(PdfText('x'))).file;
    final editor = PdfEditor()
      ..add(file)
      ..stamp(
        PdfStamp(PdfLink('https://example.com', PdfText('x')), style: style),
      );
    expect(() => editor.write(PdfBytes()), throwsArgumentError);
  });
}
