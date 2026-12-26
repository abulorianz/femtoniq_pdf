import 'dart:convert';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/layout/element_layout.dart';
import 'package:femtoniq_pdf/src/layout/laid_box.dart';
import 'package:femtoniq_pdf/src/shaping/line_shaper.dart';
import 'package:femtoniq_pdf/src/shaping/shaped_line.dart';
import 'package:femtoniq_pdf/src/write/drawn_shape.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../image/image_samples.dart';

/// Notes what is drawn, each number rounded, with the grounds first as on a
/// page.
final class _Notes implements PageCanvas {
  @override
  void drawShape(DrawnShape shape, double x, double top, ShapeLook look) {}

  @override
  void addLink(
    double x,
    double top,
    double width,
    double height,
    LinkTarget target,
  ) {}

  @override
  void addPlace(double top, PlaceMark mark) {}

  final List<String> _grounds = <String>[];
  final List<String> _others = <String>[];

  List<String> get notes => <String>[..._grounds, ..._others];

  static String _text(Iterable<double> numbers) => numbers
      .map((it) => it.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), ''))
      .join(' ');

  @override
  void drawLine(
    ShapedLine line, {
    required double x,
    required double baseline,
  }) => _others.add(String.fromCharCodes(line.codePoints));

  static String _filled(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) =>
      '${_text(<double>[x, top, width, height])} '
      '${color.rgb.toRadixString(16)}';

  @override
  void fillGround(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) => _grounds.add(_filled(x, top, width, height, color));

  @override
  void fill(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) => _others.add(_filled(x, top, width, height, color));

  @override
  void drawImage(
    PdfImage image,
    double x,
    double top,
    double width,
    double height,
  ) => _others.add('picture ${_text(<double>[x, top, width, height])}');
}

void main() {
  final style = PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10);

  ElementLayout layoutOf(PdfTextDirection direction) =>
      ElementLayout(LineShaper(), style, direction);

  List<String> drawn(LaidBox box) {
    final notes = _Notes();
    box.paint(notes, 0, 0);
    return notes.notes;
  }

  List<String> notesOf(
    PdfElement element, {
    double width = 100,
    PdfTextDirection direction = PdfTextDirection.leftToRight,
  }) => drawn(layoutOf(direction).lay(element, width));

  const red = PdfLineStyle(color: PdfColor(0xFF0000), width: 2);
  const blue = PdfLineStyle(color: PdfColor(0x0000FF), width: 1);
  const ground = PdfColor(0xEEEEEE);

  group('a box', () {
    const box = PdfBox(
      PdfSpace(30),
      padding: PdfInsets.all(5),
      fill: ground,
      border: PdfBorder(left: red, top: blue, right: blue, bottom: red),
    );

    test('has its ground first and its lines inside', () {
      expect(notesOf(box), <String>[
        '0 0 100 40 eeeeee',
        '0 0 2 40 ff0000',
        '99 0 1 40 ff',
        '0 0 100 1 ff',
        '0 38 100 2 ff0000',
      ]);
    });

    test('has them all on each page it goes on over', () {
      final long = PdfBox(
        PdfText('a\nb'),
        padding: const PdfInsets(),
        fill: ground,
      );
      final laid = layoutOf(PdfTextDirection.leftToRight).lay(long, 100);
      final (head, tail) = laid.split(laid.height * 0.6, 1000);
      final half = (laid.height / 2).toStringAsFixed(1);
      expect(drawn(head!), <String>['0 0 100 $half eeeeee', 'a']);
      expect(drawn(tail!), <String>['0 0 100 $half eeeeee', 'b']);
    });

    test('draws nothing that is not asked for', () {
      expect(notesOf(const PdfBox(PdfSpace(30))), isEmpty);
    });
  });

  test('a divider goes across and takes its own height', () {
    expect(
      notesOf(
        const PdfColumn(<PdfElement>[
          PdfDivider(line: red),
          PdfDivider(line: blue),
        ], spacing: 5),
      ),
      <String>['0 0 100 2 ff0000', '0 7 100 1 ff'],
    );
  });

  test('refuses a line without a width', () {
    for (final width in const <double>[0, -1, double.nan, 101]) {
      final line = PdfLineStyle(width: width);
      for (final element in <PdfElement>[
        PdfDivider(line: line),
        PdfBox(const PdfSpace(1), border: PdfBorder(top: line)),
        PdfTable.text(
          columns: const <PdfTableColumn>[PdfTableColumn()],
          rows: const <List<String>>[],
          look: PdfTableLook(rowLine: line),
        ),
      ]) {
        expect(() => notesOf(element), throwsArgumentError);
      }
    }
  });

  group('a table', () {
    PdfTable tableOf(PdfTableLook look, {bool hasHeader = true}) => PdfTable(
      columns: const <PdfTableColumn>[
        PdfTableColumn(width: PdfWidth.points(20)),
        PdfTableColumn(width: PdfWidth.points(40)),
      ],
      header: hasHeader ? const <PdfElement>[PdfSpace(10), PdfSpace(10)] : null,
      rows: <List<PdfElement>>[
        for (var i = 0; i < 3; i++)
          const <PdfElement>[PdfSpace(10), PdfSpace(10)],
      ],
      cellPadding: const PdfInsets(),
      look: look,
    );

    test('is the same in green', () {
      const green = PdfTableLook.greenLedger;
      expect(green.headerFill, const PdfColor(0xBFE0BF));
      expect(green.stripeFill, const PdfColor(0xF1F8F1));
      expect(green.rowLine, same(PdfTableLook.ledger.rowLine));
      expect(green.columnLine, same(PdfTableLook.ledger.columnLine));
    });

    test('has the lines of a grid on blue by default', () {
      const columns = <PdfTableColumn>[PdfTableColumn()];
      for (final table in <PdfTable>[
        PdfTable(columns: columns, rows: const <List<PdfElement>>[]),
        PdfTable.text(columns: columns, rows: const <List<String>>[]),
      ]) {
        expect(table.look, same(PdfTableLook.ledger));
      }
      const look = PdfTableLook.ledger;
      expect(look.headerLine, same(PdfTableLook.grid.headerLine));
      expect(look.rowLine, same(PdfTableLook.grid.rowLine));
      expect(look.columnLine, same(PdfTableLook.grid.columnLine));
      expect(look.headerFill, const PdfColor(0xBDD7F0));
      expect(look.stripeFill, const PdfColor(0xEAF3FB));
    });

    test('takes a look with one thing changed, and draws it', () {
      const ledger = PdfTableLook.ledger;
      final look = ledger.copyWith(headerFill: const PdfColor(0xABCDEF));
      expect(look.stripeFill, ledger.stripeFill);
      expect(look.headerLine, same(ledger.headerLine));
      expect(look.rowLine, same(ledger.rowLine));
      expect(look.columnLine, same(ledger.columnLine));
      expect(notesOf(tableOf(look)).first, '0 0 60 10 abcdef');

      final other = ledger.copyWith(
        stripeFill: ground,
        headerLine: red,
        rowLine: blue,
        columnLine: red,
      );
      expect(other.headerFill, ledger.headerFill);
      expect(other.stripeFill, ground);
      expect(other.headerLine, same(red));
      expect(other.rowLine, same(blue));
      expect(other.columnLine, same(red));
    });

    test('has lines below its rows, and colours behind them all', () {
      const look = PdfTableLook(
        headerFill: PdfColor(0x111111),
        stripeFill: ground,
        headerLine: red,
        rowLine: blue,
      );
      final table = tableOf(look);
      expect(notesOf(table), <String>[
        '0 0 60 10 111111',
        '0 20 60 10 eeeeee',
        '0 8 60 2 ff0000',
        '0 19 60 1 ff',
        '0 29 60 1 ff',
        '0 39 60 1 ff',
      ]);
      // It starts at the right, and so do its lines.
      expect(
        notesOf(table, direction: PdfTextDirection.rightToLeft).first,
        '40 0 60 10 111111',
      );
    });

    test('has lines between its columns where they are', () {
      const look = PdfTableLook(rowLine: blue, columnLine: red);
      final table = tableOf(look, hasHeader: false);
      final leftToRight = notesOf(table);
      expect(leftToRight.take(4), <String>[
        '0 0 2 10 ff0000',
        '19 0 2 10 ff0000',
        '58 0 2 10 ff0000',
        '0 9 60 1 ff',
      ]);
      // A line around it all has a top too.
      expect(leftToRight.last, '0 0 60 1 ff');
      expect(
        notesOf(table, direction: PdfTextDirection.rightToLeft).take(3),
        <String>['40 0 2 10 ff0000', '79 0 2 10 ff0000', '98 0 2 10 ff0000'],
      );
    });

    test('goes on with its stripes and its top on the next page', () {
      const look = PdfTableLook(
        stripeFill: ground,
        rowLine: blue,
        columnLine: blue,
      );
      final laid = layoutOf(
        PdfTextDirection.leftToRight,
      ).lay(tableOf(look, hasHeader: false), 100);
      final (head, tail) = laid.split(10, 1000);
      expect(drawn(head!).where((it) => it.contains('eee')), isEmpty);
      expect(drawn(tail!).first, '0 0 60 10 eeeeee');
      expect(drawn(tail).last, '0 0 60 1 ff');
    });
  });

  group('a picture', () {
    // 48 dots across and 32 down.
    final image = PdfImage.parse(base64.decode(jpegSamples.first.$2));

    test('keeps its shape in the size it is given', () {
      expect(notesOf(PdfPicture(image)), <String>['picture 0 0 36 24']);
      expect(notesOf(PdfPicture(image, width: 60)), <String>[
        'picture 0 0 60 40',
      ]);
      expect(notesOf(PdfPicture(image, height: 16)), <String>[
        'picture 0 0 24 16',
      ]);
      expect(notesOf(PdfPicture(image, width: 90, height: 20)), <String>[
        'picture 0 0 30 20',
      ]);
      // Never wider than its place.
      expect(notesOf(PdfPicture(image, width: 500)), <String>[
        'picture 0 0 100 66.7',
      ]);
    });

    test('stands on its side', () {
      String at(PdfTextAlign? align, PdfTextDirection direction) => notesOf(
        PdfPicture(image, width: 60, align: align),
        direction: direction,
      ).single;
      const left = 'picture 0 0 60 40';
      const right = 'picture 40 0 60 40';
      const ltr = PdfTextDirection.leftToRight;
      const rtl = PdfTextDirection.rightToLeft;
      expect(at(null, ltr), left);
      expect(at(null, rtl), right);
      expect(at(PdfTextAlign.end, ltr), right);
      expect(at(PdfTextAlign.end, rtl), left);
      expect(at(PdfTextAlign.center, rtl), 'picture 20 0 60 40');
    });

    test('says how wide a part of a row is that fits it', () {
      final row = PdfRow(
        <PdfElement>[
          PdfPicture(image, width: 60),
          const PdfDivider(line: blue),
        ],
        widths: const <PdfWidth>[PdfWidth.fit(), PdfWidth.share(1)],
      );
      expect(notesOf(row), <String>['picture 0 0 60 40', '60 0 40 1 ff']);
    });

    test('refuses a size that cannot be', () {
      for (final size in const <double>[0, -5, double.nan, double.infinity]) {
        expect(
          () => notesOf(PdfPicture(image, width: size)),
          throwsArgumentError,
        );
      }
    });
  });
}
