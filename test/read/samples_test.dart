import 'dart:typed_data';

import 'package:femtoniq_pdf/reader.dart';
import 'package:test/test.dart';

import 'pdf_samples.dart';

/// Files that other programs wrote.
void main() {
  PdfFile open(String name, {String? password}) =>
      switch (openPdf(pdfSample(name), password: password)) {
        PdfReadSuccess(:final value) => value,
        final failure => fail('$name: $failure'),
      };

  PdfPage pageOf(PdfFile file, int index) => switch (file.readPage(index)) {
    PdfReadSuccess(:final value) => value,
    final failure => fail('$failure'),
  };

  List<String> linesOf(PdfPage page) => <String>[
    for (final line in page.text.lines) line.text.trimRight(),
  ];

  List<String> invoice(String amount) => <String>[
    'فاتورة رقم INV-1024',
    'المبلغ: $amount',
    'Office affine, naïve café',
    'مادة 100',
  ];

  test('Chrome, LibreOffice and cairo, in Arabic and English', () {
    for (final (name, password) in const <(String, String?)>[
      ('chrome', null),
      ('libreoffice_locked', 'سر'),
      ('cairo_plain', null),
    ]) {
      final file = open(name, password: password);
      expect(file.pageCount, 1);
      final page = pageOf(file, 0);
      // Chrome draws each line from left to right. That leaves no sign of
      // whether the number or the currency was typed first.
      expect(
        linesOf(page),
        invoice(name == 'chrome' ? 'IQD 125,000.50' : '125,000.50 IQD'),
        reason: name,
      );
      expect(page.text.unreadable, isEmpty);
      expect(page.isScanned, isFalse);
      expect(file.repairs, isEmpty);
      final [first, amount, _, table] = page.text.lines;
      expect(
        <String>[for (final word in first.words) word.text],
        <String>['فاتورة', 'رقم', 'INV-1024'],
      );
      // The first word of an Arabic line is at its right.
      expect(first.words.first.right, closeTo(first.right, 0.01));
      expect(first.words.last.left, closeTo(first.left, 0.01));
      expect(<String>[
        for (final word in amount.words) word.text,
      ], amount.text.trimRight().split(' '));
      expect(first.size, greaterThan(table.size));
      expect(first.baseline, greaterThan(amount.top));
    }
  });

  test('every kind of lock, with either password', () {
    void expectFails(String name, String? password, PdfReadError error) =>
        expect(
          openPdf(pdfSample(name), password: password),
          isA<PdfReadFailure<PdfFile>>().having((f) => f.error, 'error', error),
        );
    for (final (name, user) in const <(String, String?)>[
      ('reportlab_rc4', null),
      ('reportlab_aes128', 'user'),
      ('libreoffice_locked', 'سر'),
    ]) {
      for (final password in <String?>[user, 'owner']) {
        final file = open(name, password: password);
        expect(file.details.title, 'كشف حساب');
        expect(linesOf(pageOf(file, 0)), isNotEmpty);
      }
      if (user == null) continue;
      expectFails(name, null, PdfReadError.passwordNeeded);
      expectFails(name, 'wrong', PdfReadError.wrongPassword);
    }
  });

  test('what a file says of itself', () {
    final details = open('reportlab').details;
    expect(details.author, 'anonymous');
    expect(details.producer, contains('ReportLab'));
    expect(details.created, DateTime.utc(2026, 12, 26, 4, 29, 42));
    expect(details.changed, details.created);
  });

  test('a file that another program changed and turned', () {
    final file = open('pypdf_changed');
    expect(file.details.title, 'Changed');
    final page = pageOf(file, 0);
    expect((page.width, page.height), (841.89, 595.276));
    expect(page.text.lines.map((line) => line.angle).toSet(), <int>{270});
    // The letters of this font are pictures with numbers for names.
    final unreadable = page.text.unreadable.single;
    expect(unreadable.reason, PdfUnreadableReason.fontWithoutText);
    expect(unreadable.count, 20);
    expect(page.text.text, contains('\uFFFD' * 4));
    // Those with a table of their own are read.
    expect(page.text.text, contains('E = mc'));
  });

  test('text as a program that draws charts writes it', () {
    final page = pageOf(open('matplotlib'), 0);
    expect(linesOf(page), containsAll(<String>['Sales', '3.00', '0.25']));
  });

  test('a scanned page is said to be one, and gives its picture', () {
    final file = open('scanned');
    final [scan, withText, typed] = <PdfPage>[
      for (var i = 0; i < 3; i++) pageOf(file, i),
    ];
    expect(scan.isScanned, isTrue);
    expect(scan.text.lines, isEmpty);
    final picture = scan.pictures.single;
    expect((picture.left, picture.bottom), (0, 0));
    expect((picture.right, picture.top), (595, 842));
    switch (picture.read()) {
      case PdfReadSuccess(:final value):
        expect(value.format, PdfPictureFormat.jpeg);
        expect(value.bytes.take(3), <int>[0xFF, 0xD8, 0xFF]);
      case final failure:
        fail('$failure');
    }
    // The text that a scanner adds is there, but not drawn.
    expect(withText.isScanned, isTrue);
    expect(linesOf(withText), <String>['Scanned page 1024']);
    expect(typed.isScanned, isFalse);
    expect(typed.pictures, isEmpty);
  });

  group('a damaged file is mended, and says so:', () {
    test('cut short', () {
      final whole = pdfSample('chrome');
      final file = switch (openPdf(
        Uint8List.sublistView(whole, 0, whole.length - 900),
      )) {
        PdfReadSuccess(:final value) => value,
        final failure => fail('$failure'),
      };
      expect(file.repairs, contains(PdfRepair.objectTable));
      expect(file.pageCount, 1);
    });

    test('with a table that points beside the objects', () {
      for (final name in <String>['reportlab', 'reportlab_rc4', 'chrome']) {
        final whole = pdfSample(name);
        // Something more in the middle moves all that follows.
        final bytes = Uint8List.fromList(<int>[
          ...whole.take(20),
          ...'% more\n'.codeUnits,
          ...whole.skip(20),
        ]);
        final file = switch (openPdf(bytes)) {
          PdfReadSuccess(:final value) => value,
          final failure => fail('$name: $failure'),
        };
        expect(file.repairs, contains(PdfRepair.objectTable), reason: name);
        final wanted = linesOf(pageOf(open(name), 0));
        expect(linesOf(pageOf(file, 0)), wanted, reason: name);
      }
    });
  });

  test('an index that is no page is a mistake of the app', () {
    expect(() => open('chrome').readPage(1), throwsRangeError);
    expect(() => open('chrome').readPage(-1), throwsRangeError);
  });
}
