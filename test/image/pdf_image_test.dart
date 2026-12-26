import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/image/pdf_image.dart';
import 'package:test/test.dart';

import '../fonts/vazirmatn_regular.dart';
import '../pages.dart';
import 'image_samples.dart';

void main() {
  Matcher failsWith(PdfImageError error) =>
      throwsA(isA<PdfImageException>().having((e) => e.error, 'error', error));

  Uint8List pngNamed(String name) =>
      base64.decode(pngSamples.firstWhere((sample) => sample.$1 == name).$2);
  Uint8List jpegNamed(String name) =>
      base64.decode(jpegSamples.firstWhere((sample) => sample.$1 == name).$2);

  group('a PNG', () {
    for (final (name, file, dots) in pngSamples) {
      test('$name keeps its colours and opacity', () {
        final wanted = base64.decode(dots);
        final image = PdfImage.parse(base64.decode(file));
        expect((image.width, image.height), (13, 11));
        final stored = image.stored;
        final opacity = <int>[
          for (var i = 3; i < wanted.length; i += 4) wanted[i],
        ];
        final isSolid = opacity.every((it) => it == 255);
        expect(stored.opacity, isSolid ? isNull : opacity);
        // One that is packed as it was is checked by image_samples.py.
        if (stored.isPacked) return;
        final channels = stored.data.length ~/ (13 * 11);
        expect(stored.data, <int>[
          for (var i = 0; i < wanted.length; i += 4)
            ...wanted.sublist(i, i + channels),
        ]);
      });
    }

    test('stays packed when nothing is see-through', () {
      for (final kind in const <String>['0 1', '0 16', '2 8', '3 4']) {
        expect(PdfImage.parse(pngNamed('png $kind')).stored.isPacked, isTrue);
      }
    });
  });

  group('a JPEG', () {
    test('goes into the file as it is', () {
      final file = jpegNamed('jpeg');
      final image = PdfImage.parse(file);
      expect((image.width, image.height), (48, 32));
      expect(image.stored.data, file);
    });

    test('is turned the way the camera says', () {
      for (var way = 1; way <= 8; way++) {
        final image = PdfImage.parse(jpegNamed('jpeg way $way'));
        expect(image.stored.orientation, way);
        expect(
          (image.width, image.height),
          way < 5 ? (48, 32) : (32, 48),
          reason: 'way $way',
        );
      }
    });
  });

  test('says what is wrong with a file', () {
    final png = pngNamed('png 2 8');
    final jpeg = jpegNamed('jpeg');
    Uint8List changed(Uint8List bytes, int at, int value) =>
        Uint8List.fromList(bytes)..[at] = value;

    for (final bytes in <List<int>>[
      const <int>[],
      utf8.encode('GIF89a'),
      vazirmatnRegular,
    ]) {
      expect(
        () => PdfImage.parse(Uint8List.fromList(bytes)),
        failsWith(PdfImageError.unknownFormat),
      );
    }
    for (final bytes in <Uint8List>[
      png.sublist(0, 40),
      png.sublist(0, png.length - 13),
      // The checksum finds a dot that was changed.
      changed(png, png.length - 20, png[png.length - 20] ^ 1),
      jpeg.sublist(0, 30),
    ]) {
      expect(() => PdfImage.parse(bytes), failsWith(PdfImageError.damaged));
    }
    // The frame of a lossless JPEG.
    final frame = <int>[
      for (var i = 0; i + 1 < jpeg.length; i++)
        if (jpeg[i] == 0xFF && jpeg[i + 1] == 0xC0) i + 1,
    ].first;
    expect(
      () => PdfImage.parse(changed(jpeg, frame, 0xC3)),
      failsWith(PdfImageError.unsupported),
    );
    // Its height, as large as it can be stated, and its width.
    final huge = Uint8List.fromList(jpeg)
      ..fillRange(frame + 4, frame + 8, 0xFF);
    expect(() => PdfImage.parse(huge), failsWith(PdfImageError.tooLarge));
  });

  test('a broken file gives an error, never a hang or a crash', () {
    final random = Random(4);
    final files = <Uint8List>[
      for (final (_, file, _) in pngSamples) base64.decode(file),
      for (final (_, file) in jpegSamples) base64.decode(file),
    ];
    var failures = 0;
    for (var round = 0; round < 3000; round++) {
      final file = Uint8List.fromList(files[random.nextInt(files.length)]);
      final reach = random.nextBool() ? min(file.length, 64) : file.length;
      for (var i = 0; i < 1 + random.nextInt(4); i++) {
        file[random.nextInt(reach)] = random.nextInt(256);
      }
      final end = random.nextInt(4) == 0
          ? random.nextInt(file.length)
          : file.length;
      try {
        PdfImage.parse(Uint8List.sublistView(file, 0, end));
      } on PdfImageException {
        failures++;
      }
    }
    expect(failures, greaterThan(1000));
  });

  test('is in the file once, however often it is shown', () {
    final font = PdfFont.parse(vazirmatnRegular);
    final image = PdfImage.parse(jpegNamed('jpeg'));
    Uint8List write(int times) => writePdf(<PdfElement>[
      for (var i = 0; i < times; i++) PdfPicture(image),
    ], font: font);
    expect(write(50).length - write(1).length, lessThan(600));
  });
}
