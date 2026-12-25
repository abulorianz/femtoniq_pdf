import 'dart:convert' show latin1;
import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/compression/zlib.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_limits.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_document.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_reader.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';

void main() {
  final good = writeLines(const <String>[
    'گوڵ و لَا',
    'السلام (ABC) 12',
  ], font: PdfFont.parse(vazirmatnRegular));

  Matcher failsWith(PdfReadError error) =>
      isA<PdfReadFailure<PdfTextDocument>>().having(
        (failure) => failure.error,
        'error',
        error,
      );

  /// A file of [objects], numbered from 1, with a table that fits them.
  Uint8List fileOf(List<String> objects, {String trailer = ''}) {
    final out = StringBuffer('%PDF-1.7\n');
    final offsets = <int>[];
    for (final (i, object) in objects.indexed) {
      offsets.add(out.length);
      out.write('${i + 1} 0 obj\n$object\nendobj\n');
    }
    final start = out.length;
    out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
    for (final offset in offsets) {
      out.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
    }
    out.write(
      'trailer\n<</Size ${objects.length + 1} /Root 1 0 R $trailer>>\n'
      'startxref\n$start\n%%EOF\n',
    );
    return latin1.encode(out.toString());
  }

  String streamOf(List<int> data, [String entries = '']) =>
      '<</Length ${data.length} $entries>>\nstream\n'
      '${latin1.decode(data)}\nendstream';

  test('says why it cannot read a file', () {
    expect(readPdfText(Uint8List(0)), failsWith(PdfReadError.notPdf));
    expect(
      readPdfText(latin1.encode('Hello, this is no PDF')),
      failsWith(PdfReadError.notPdf),
    );
    expect(
      readPdfText(good.sublist(0, good.length ~/ 2)),
      failsWith(PdfReadError.damaged),
    );
    expect(
      readPdfText(fileOf(const <String>['<<>>'], trailer: '/Encrypt 1 0 R')),
      failsWith(PdfReadError.passwordNeeded),
    );
  });

  test('keeps to its limits', () {
    expect(
      readPdfText(good, limits: PdfReadLimits(maxFileBytes: 100)),
      failsWith(PdfReadError.tooLarge),
    );
    expect(
      readPdfText(good, limits: PdfReadLimits(maxUnpackedBytes: 100)),
      failsWith(PdfReadError.tooLarge),
    );
    expect(
      readPdfText(good, limits: PdfReadLimits(maxObjects: 2)),
      failsWith(PdfReadError.tooLarge),
    );
    expect(() => PdfReadLimits(maxPages: 0), throwsArgumentError);
  });

  test('stops at a small stream that unpacks to a huge one', () {
    final bomb = zlibCompress(Uint8List(20 * 1024 * 1024));
    expect(bomb.length, lessThan(100 * 1024));
    final file = fileOf(<String>[
      '<</Pages 2 0 R>>',
      '<</Kids [3 0 R]>>',
      '<</MediaBox [0 0 9 9] /Contents 4 0 R>>',
      streamOf(bomb, '/Filter /FlateDecode'),
    ]);
    expect(
      readPdfText(file, limits: PdfReadLimits(maxUnpackedBytes: 1024 * 1024)),
      failsWith(PdfReadError.tooLarge),
    );
  });

  test('does not go round in circles', () {
    final files = <List<String>>[
      // A reference to itself.
      <String>['1 0 R'],
      // Pages that hold themselves.
      <String>['<</Pages 2 0 R>>', '<</Kids [2 0 R]>>'],
      // A stream whose length is the stream.
      <String>['<</Pages 2 0 R>>', '<</Length 2 0 R>>\nstream\n\nendstream'],
    ];
    for (final objects in files) {
      expect(readPdfText(fileOf(objects)), failsWith(PdfReadError.damaged));
    }
    expect(
      readPdfText(fileOf(<String>['${'[' * 5000}${']' * 5000}'])),
      failsWith(PdfReadError.tooLarge),
    );
  });

  test('says so when a page does what it does not follow yet', () {
    PdfReadResult<PdfTextDocument> read(String content) => readPdfText(
      fileOf(<String>[
        '<</Pages 2 0 R>>',
        '<</Kids [3 0 R]>>',
        '<</MediaBox [0 0 9 9] /Contents 4 0 R '
            '/Resources <</XObject <</I 5 0 R /P 6 0 R>>>>>>',
        streamOf(latin1.encode(content)),
        '<</Subtype /Image /Length 0>>\nstream\n\nendstream',
        '<</Subtype /Form /Length 0>>\nstream\n\nendstream',
      ]),
    );
    expect(read('2 Tc'), failsWith(PdfReadError.unsupported));
    // A picture has no text, whatever its place.
    expect(
      read('q 2 0 0 2 0 0 cm /I Do Q'),
      isA<PdfReadSuccess<PdfTextDocument>>(),
    );
    expect(read('/P Do'), failsWith(PdfReadError.unsupported));
    expect(read('/X Do'), failsWith(PdfReadError.damaged));
    expect(
      read('2 0 0 2 0 0 cm BT (ab) Tj ET'),
      failsWith(PdfReadError.unsupported),
    );
    for (final content in <String>['Q', 'q ' * 65]) {
      expect(read(content), failsWith(PdfReadError.damaged));
    }
  });

  test('does not believe a line that states another text', () {
    final written = latin1.decode(good);
    expect(written, isNot(contains('XXFemtoniqText')));
    String read(String content) {
      final file = fileOf(<String>[
        '<</Pages 2 0 R>>',
        '<</Kids [3 0 R]>>',
        '<</MediaBox [0 0 9 9] /Contents 4 0 R '
            '/Resources <</Font <</F 5 0 R>>>>>>',
        streamOf(latin1.encode(content)),
        '<</Encoding /Identity-H /ToUnicode 6 0 R /DescendantFonts [<<>>]>>',
        streamOf(
          latin1.encode('1 beginbfrange <0041> <005A> <0041> endbfrange'),
        ),
      ]);
      return switch (readPdfText(file)) {
        PdfReadSuccess(:final value) => value.pages.single.lines.single.text,
        final failure => fail('$failure'),
      };
    }

    const drawn = 'BT /F 1 Tf <00410042> Tj ET EMC';
    // The same letters in another order can be true; other letters cannot.
    expect(read('/P <</XXFemtoniqText (BA)>> BDC $drawn'), 'BA');
    expect(read('/P <</XXFemtoniqText (AC)>> BDC $drawn'), 'AB');
    expect(read('/P <</XXFemtoniqText (ABA)>> BDC $drawn'), 'AB');
  });

  test('a damaged file never throws and never hangs', () {
    final random = Random(11);
    var failures = 0;
    for (var round = 0; round < 3000; round++) {
      var bytes = Uint8List.fromList(good);
      if (round.isEven) {
        for (var i = 0; i < 1 + random.nextInt(12); i++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
      } else {
        // Take a piece out, or put one in twice.
        final from = random.nextInt(bytes.length);
        final to = from + random.nextInt(min(200, bytes.length - from));
        bytes = Uint8List.fromList(<int>[
          ...bytes.take(from),
          if (random.nextBool()) ...bytes.getRange(from, to),
          if (random.nextBool()) ...bytes.getRange(from, to),
          ...bytes.skip(to),
        ]);
      }
      if (readPdfText(bytes) is PdfReadFailure) failures++;
    }
    expect(failures, greaterThan(500));
  });
}
