import 'dart:convert';
import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';

import '../test/image/image_samples.dart';

/// Shows each picture of the tests on a page of its own size, ten points to a
/// dot, for `image_samples.py` to check.
void main() {
  Directory('build').createSync();
  final images = <PdfImage>[
    for (final (_, file, _) in pngSamples) PdfImage.parse(base64.decode(file)),
    for (final (_, file) in jpegSamples) PdfImage.parse(base64.decode(file)),
  ];
  final font = File('test/fonts/Vazirmatn-Regular.ttf').readAsBytesSync();
  final style = PdfTextStyle(font: PdfFont.parse(font));
  final parts = <String>[];
  for (final (i, image) in images.indexed) {
    final bytes = PdfBytes();
    final (width, height) = (image.width * 10.0, image.height * 10.0);
    PdfDocumentWriter(
        bytes,
        style: style,
        format: PdfPageFormat(width, height, margins: const PdfInsets()),
      )
      ..add(PdfPicture(image, width: width))
      ..close();
    final path = 'build/picture_$i.pdf';
    File(path).writeAsBytesSync(bytes.takeBytes());
    parts.add(path);
  }
  final joined = Process.runSync('qpdf', <String>[
    '--empty',
    '--pages',
    ...parts,
    '--',
    'build/pictures.pdf',
  ]);
  for (final path in parts) {
    File(path).deleteSync();
  }
  if (joined.exitCode != 0) throw StateError('${joined.stderr}');
  stdout.writeln('build/pictures.pdf: ${images.length} pictures');
}
