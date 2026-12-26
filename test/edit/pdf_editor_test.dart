import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/objects/pdf_object.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';
import '../read/file_maker.dart';
import '../read/pdf_samples.dart';
import 'edited.dart';

void main() {
  final font = PdfFont.parse(vazirmatnRegular);

  /// A file with a page for each of [texts].
  PdfFile fileWith(List<String> texts, {String? title}) {
    final bytes = PdfBytes();
    final pdf = PdfDocumentWriter(
      bytes,
      style: PdfTextStyle(font: font),
      title: title,
    );
    for (final text in texts) {
      pdf
        ..add(PdfText(text))
        ..addPageBreak();
    }
    pdf.close();
    return openFile(bytes.takeBytes());
  }

  group('pages', () {
    test('of files are joined, and the first gives the title', () {
      final edited = Edited(
        PdfEditor()
          ..add(fileWith(<String>['فاتورة 1', 'two'], title: 'الأول'))
          ..add(fileWith(<String>['شروط'], title: 'الثاني')),
      );
      expect(edited.texts, <String>['فاتورة 1', 'two', 'شروط']);
      expect(edited.file.details.title, 'الأول');
      expect(edited.result.losses, isEmpty);
      expect(edited.result.repairs, isEmpty);
    });

    test('are chosen, moved, removed and put between', () {
      final file = fileWith(<String>['a', 'b', 'c', 'd']);
      final editor = PdfEditor(title: 'جديد')
        ..add(file, pages: <int>[3, 0, 1])
        ..insert(1, file, pages: <int>[2, 2]);
      expect(editor.pageCount, 5);
      expect(Edited(editor).texts, <String>['d', 'c', 'c', 'a', 'b']);
      editor
        ..move(0, 4)
        ..removeAt(0);
      final edited = Edited(editor);
      expect(edited.texts, <String>['c', 'a', 'b', 'd']);
      expect(edited.file.details.title, 'جديد');
    });

    test('are turned, more than once around and back', () {
      final file = openFile(pageOf('', page: '/Rotate 90'));
      PdfPage turned(int quarters) => Edited(
        PdfEditor()
          ..add(file)
          ..rotate(0, quarters),
      ).pageAt(0);
      expect((turned(0).width, turned(0).height), (100, 200));
      expect((turned(1).width, turned(1).height), (200, 100));
      expect((turned(-1).width, turned(-1).height), (200, 100));
      expect((turned(6).width, turned(6).height), (100, 200));
    });

    test('keep what they take from the branch above them', () {
      final edited = Edited(
        PdfEditor()..add(
          openFile(
            fileOf(<String>[
              '<</Pages 2 0 R>>',
              '<</Kids [3 0 R] /MediaBox [0 0 50 60] /CropBox [5 5 45 45] '
                  '/Rotate 180 /Resources <</Font <</F 4 0 R>>>>>>',
              '<</Type /Page>>',
              '<</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>',
            ]),
          ),
        ),
      );
      final page = edited.pages.single;
      expect(page.size, (width: 40, height: 40));
      expect(page.turns, 2);
      expect(page.resources['Font'], isA<PdfDictionary>());
    });

    test('are turned by the old name too, until 1.0.0', () {
      final editor = PdfEditor()
        ..add(openFile(pageOf('')))
        // ignore: deprecated_member_use_from_same_package
        ..turn(0);
      expect(Edited(editor).pages.single.turns, 1);
    });

    test('are asked for by a wrong index', () {
      final file = fileWith(<String>['a']);
      expect(() => PdfEditor().add(file, pages: <int>[1]), throwsRangeError);
      final editor = PdfEditor()..add(file);
      expect(() => editor.removeAt(1), throwsRangeError);
      expect(() => editor.move(0, 1), throwsRangeError);
      expect(() => editor.rotate(-1), throwsRangeError);
      expect(editor.pageCount, 1);
    });

    test('are needed for a file', () {
      expect(() => PdfEditor().write(PdfBytes()), throwsStateError);
    });

    test('share what they share, and the file is the same each time', () {
      final file = fileWith(List<String>.filled(20, 'نص'));
      final editor = PdfEditor()..add(file);
      final edited = Edited(editor);
      expect(Edited(editor).bytes, edited.bytes);
      expect('FontFile2'.allMatches(latin1.decode(edited.bytes)), hasLength(1));
    });

    test('keep numbers with all of their digits', () {
      final edited = Edited(
        PdfEditor()..add(
          openFile(
            pageOf('', page: '/My [0.0001234 -0.00000025 1234.56789 7 .5]'),
          ),
        ),
      );
      expect(
        <num>[
          for (final item in edited.reader.array(
            edited.pages.single.dictionary['My'],
          ))
            edited.reader.number(item),
        ],
        <num>[0.0001234, -0.00000025, 1234.56789, 7, 0.5],
      );
    });
  });

  group('a locked file', () {
    final file = openFile(pdfSample('libreoffice_locked'), password: 'سر');

    test('needs a yes', () {
      expect(file.isLocked, isTrue);
      expect(
        () => PdfEditor().add(file),
        throwsA(
          isA<PdfEditException>().having(
            (exception) => exception.error,
            'error',
            PdfEditError.lockedFile,
          ),
        ),
      );
    });

    test('comes out without its lock, with its text', () {
      final edited = Edited(PdfEditor(allowsUnlocking: true)..add(file));
      expect(edited.file.isLocked, isFalse);
      expect(edited.texts.single, contains('فاتورة رقم INV-1024'));
    });
  });

  test('a mended file says so', () {
    final whole = pageOf('0 0 10 10 re f');
    final cut = Uint8List.sublistView(whole, 0, whole.length - 60);
    final edited = Edited(PdfEditor()..add(openFile(cut)));
    expect(edited.result.repairs, contains(PdfRepair.objectTable));
    expect(edited.file.repairs, isEmpty);
    expect(edited.commandsOf(0), contains('10 10 re'));
  });

  group('links and bookmarks', () {
    // Three pages; the first has links to the other two, one of them by name.
    final file = openFile(
      fileOf(<String>[
        '<</Pages 2 0 R /Outlines 10 0 R '
            '/Names <</Dests <</Kids [<</Names [(end) [5 0 R /Fit]]>>]>>>>>>',
        '<</Kids [3 0 R 4 0 R 5 0 R] /MediaBox [0 0 100 100]>>',
        '<</Type /Page /Annots [6 0 R 7 0 R 8 0 R 9 0 R]>>',
        '<</Type /Page>>',
        '<</Type /Page>>',
        '<</Subtype /Link /Rect [0 0 9 9] /Dest [4 0 R /XYZ 1 2 null]>>',
        '<</Subtype /Link /Rect [0 0 9 9] /A <</S /GoTo /D (end)>>>>',
        '<</Subtype /Link /Rect [0 0 9 9] /A <</S /URI /URI (http://x.y)>>>>',
        '<</Subtype /Text /Contents (note) /Rect [0 0 9 9] /P 3 0 R>>',
        '<</First 11 0 R /Last 13 0 R>>',
        '<</Title (two) /Dest [4 0 R /Fit] /First 12 0 R /Last 12 0 R '
            '/Count 1 /Next 13 0 R>>',
        '<</Title (three) /Dest (end) /Parent 11 0 R>>',
        // The last one leads back to the first.
        '<</Title (web) /A <</S /URI /URI (http://x.y)>> /Next 11 0 R>>',
      ]),
    );

    List<(String, int?)> bookmarksOf(Edited edited) {
      final found = <(String, int?)>[];
      void visit(PdfObject? first) {
        for (PdfObject? next = first; next != null;) {
          final item = edited.reader.dictionary(next);
          final title = edited.reader.resolve(item['Title']) as PdfString;
          found.add((
            latin1.decode(title.bytes),
            item['Dest'] == null ? null : edited.pageOf(item),
          ));
          visit(item['First']);
          next = item['Next'];
        }
      }

      if (edited.catalog['Outlines'] case final root?) {
        visit(edited.reader.dictionary(root)['First']);
      }
      return found;
    }

    test('lead to the same pages in their new places', () {
      final edited = Edited(
        PdfEditor()
          ..add(fileWith(<String>['before']))
          ..add(file, pages: <int>[2, 0, 1]),
      );
      final notes = edited.notesOf(2);
      expect(notes, hasLength(4));
      expect(edited.pageOf(notes[0]), 3);
      expect(edited.pageOf(notes[1]), 1);
      expect(edited.reader.dictionary(notes[2]['A'])['URI'], isNotNull);
      expect((notes[3]['P']! as PdfReference).number, edited.pages[2].number);
      expect(bookmarksOf(edited), <(String, int?)>[
        ('two', 3),
        ('three', 1),
        ('web', null),
      ]);
      expect(edited.result.losses, isEmpty);
    });

    test('to a page that is not taken are left out, and it says so', () {
      final edited = Edited(PdfEditor()..add(file, pages: <int>[0, 2]));
      expect(edited.notesOf(0), hasLength(3));
      expect(edited.pageOf(edited.notesOf(0).first), 1);
      // The first bookmark stays for the one below it.
      expect(bookmarksOf(edited), <(String, int?)>[
        ('two', null),
        ('three', 1),
        ('web', null),
      ]);
      expect(edited.result.losses, <PdfEditLoss>{PdfEditLoss.links});
    });

    test('of two files stand one after the other', () {
      final edited = Edited(
        PdfEditor()
          ..add(file)
          ..add(openFile(pdfSample('chrome')))
          ..add(openFile(copyOf(file))),
      );
      expect(bookmarksOf(edited).map((one) => one.$1), <String>[
        'two', 'three', 'web', 'two', 'three', 'web', //
      ]);
    });
  });

  group('a form', () {
    PdfFile form(String field, {String more = '', String look = ''}) =>
        openFile(
          fileOf(<String>[
            '<</Pages 2 0 R /AcroForm <</Fields [4 0 R] $more>>>>',
            '<</Kids [3 0 R] /MediaBox [0 0 200 100]>>',
            '<</Type /Page /Annots [4 0 R]>>',
            '<</Subtype /Widget /Rect [10 20 110 40] $field>>',
            streamOf(
              latin1.encode('0 0 50 10 re f'),
              '/BBox [0 0 50 10] $look',
            ),
          ]),
        );

    test('keeps what is filled in as a part of the page', () {
      final edited = Edited(
        PdfEditor()..add(form('/FT /Tx /V (5) /AP <</N 5 0 R>>')),
      );
      expect(edited.result.losses, <PdfEditLoss>{PdfEditLoss.formFields});
      expect(edited.notesOf(0), isEmpty);
      expect(edited.catalog['AcroForm'], isNull);
      // Twice as wide and as high as its own box, at its place.
      expect(edited.commandsOf(0), contains('2 0 0 2 10 20 cm /Added1 Do'));
    });

    test('shows the state that a box is in', () {
      Edited of(String state) => Edited(
        PdfEditor()..add(
          form('/FT /Btn /V /$state /AS /$state /AP <</N <</On 5 0 R>>>>'),
        ),
      );
      expect(of('On').commandsOf(0), contains('Do'));
      expect(of('Off').commandsOf(0), isEmpty);
      expect(of('Off').result.losses, <PdfEditLoss>{PdfEditLoss.formFields});
    });

    test('says when a value is not drawn in the file', () {
      final lost = <PdfEditLoss>{
        PdfEditLoss.formFields,
        PdfEditLoss.fieldValues,
      };
      expect(
        Edited(PdfEditor()..add(form('/FT /Tx /V (5)'))).result.losses,
        lost,
      );
      expect(
        Edited(
          PdfEditor()..add(
            form(
              '/FT /Tx /V (5) /AP <</N 5 0 R>>',
              more: '/NeedAppearances true',
            ),
          ),
        ).result.losses,
        lost,
      );
      expect(
        Edited(PdfEditor()..add(form('/FT /Tx'))).result.losses,
        <PdfEditLoss>{PdfEditLoss.formFields},
      );
    });

    test('hides what is hidden', () {
      final edited = Edited(
        PdfEditor()..add(form('/FT /Tx /F 2 /AP <</N 5 0 R>>')),
      );
      expect(edited.commandsOf(0), isEmpty);
    });

    test('with a signature says that it is lost', () {
      final edited = Edited(
        PdfEditor()
          ..add(form('/FT /Sig /V <</Contents <00>>> /AP <</N 5 0 R>>')),
      );
      expect(edited.result.losses, contains(PdfEditLoss.signature));
      expect(edited.commandsOf(0), contains('Do'));
    });
  });

  test('what the file says of itself is told when it is lost', () {
    final file = openFile(
      fileOf(<String>[
        '<</Pages 2 0 R /StructTreeRoot <<>> /PageLabels <<>> '
            '/OutputIntents [] /OpenAction <</S /JavaScript /JS (x)>> '
            '/Names <</EmbeddedFiles <<>>>>>>',
        '<</Kids [3 0 R] /MediaBox [0 0 200 100]>>',
        '<</Type /Page>>',
        '<</Author (me)>>',
      ], trailer: '/Info 4 0 R'),
    );
    expect(Edited(PdfEditor()..add(file)).result.losses, <PdfEditLoss>{
      PdfEditLoss.attachments,
      PdfEditLoss.scripts,
      PdfEditLoss.structure,
      PdfEditLoss.pageLabels,
      PdfEditLoss.archiving,
      PdfEditLoss.details,
    });
  });

  test('hidden layers stay hidden, whatever way the file says it', () {
    PdfFile layered(String settings) => openFile(
      fileOf(<String>[
        '<</Pages 2 0 R /OCProperties '
            '<</OCGs [4 0 R 5 0 R] /D <<$settings>>>>>>',
        '<</Kids [3 0 R] /MediaBox [0 0 200 100]>>',
        '<</Type /Page /Resources <</Properties <</A 4 0 R /B 5 0 R>>>>>>',
        '<</Type /OCG /Name (a)>>',
        '<</Type /OCG /Name (b)>>',
      ]),
    );
    final edited = Edited(
      PdfEditor()
        ..add(layered('/OFF [4 0 R]'))
        ..add(layered('/BaseState /OFF /ON [4 0 R]')),
    );
    final layers = edited.reader.dictionary(edited.catalog['OCProperties']);
    final settings = edited.reader.dictionary(layers['D']);
    String nameOf(PdfObject layer) => latin1.decode(
      (edited.reader.dictionary(layer)['Name']! as PdfString).bytes,
    );
    expect(edited.reader.array(layers['OCGs']).map(nameOf), <String>[
      'a',
      'b',
      'a',
      'b',
    ]);
    expect(edited.reader.array(settings['OFF']).map(nameOf), <String>[
      'a',
      'b',
    ]);
  });

  test('samples of other programs keep their text', () {
    for (final (name, password) in const <(String, String?)>[
      ('chrome', null),
      ('cairo_plain', null),
      ('matplotlib', null),
      ('pypdf_changed', null),
      ('reportlab', null),
      ('reportlab_aes128', 'user'),
      ('reportlab_rc4', null),
      ('scanned', null),
    ]) {
      final file = openFile(pdfSample(name), password: password);
      final edited = Edited(PdfEditor(allowsUnlocking: true)..add(file));
      for (var i = 0; i < file.pageCount; i++) {
        final before = switch (file.readPage(i)) {
          PdfReadSuccess(:final value) => value,
          final failure => fail('$failure'),
        };
        expect(edited.pageAt(i).text.text, before.text.text, reason: name);
        expect(edited.pageAt(i).pictures.length, before.pictures.length);
      }
    }
  });

  test('damage anywhere gives a file or a typed error, and never hangs', () {
    final whole = writeLines(<String>['نص text'], font: font);
    final form = pageOf(
      'q BT /F 9 Tf (x) Tj ET Q',
      resources: '/Font <</F 5 0 R>>',
      page: '/Annots [6 0 R]',
      more: <String>[
        '<</Type /Font /Subtype /Type1 /BaseFont /Helvetica>>',
        '<</Subtype /Link /Rect [0 0 9 9] /Dest [3 0 R /Fit]>>',
      ],
    );
    for (final bytes in <Uint8List>[whole, form]) {
      final step = bytes.length ~/ 150 + 1;
      for (var at = 0; at < bytes.length; at += step) {
        for (final value in const <int>[0x00, 0x2F, 0x39]) {
          final damaged = Uint8List.fromList(bytes)..[at] = value;
          if (openPdf(damaged) case PdfReadSuccess(value: final file)) {
            try {
              Edited(
                PdfEditor()
                  ..add(file)
                  ..stamp(
                    PdfStamp(PdfText('x'), style: PdfTextStyle(font: font)),
                  ),
              );
            } on PdfEditException {
              // Typed, as it should be.
            }
          }
        }
      }
    }
  });
}

/// A copy of [file], as another file.
Uint8List copyOf(PdfFile file) => Edited(PdfEditor()..add(file)).bytes;
