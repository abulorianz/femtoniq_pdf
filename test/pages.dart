import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_document.dart';
import 'package:femtoniq_pdf/src/read/pdf_text_reader.dart';
import 'package:test/test.dart' show fail;

/// A file with [elements], one below the other.
Uint8List writePdf(
  List<PdfElement> elements, {
  required PdfFont font,
  double size = 12,
  PdfPageFormat format = PdfPageFormat.a4,
  PdfTextDirection direction = PdfTextDirection.automatic,
  String? title,
}) {
  final bytes = PdfBytes();
  final pdf = PdfDocumentWriter(
    bytes,
    style: PdfTextStyle(font: font, size: size),
    format: format,
    direction: direction,
    title: title,
  );
  elements.forEach(pdf.add);
  pdf.close();
  return bytes.takeBytes();
}

/// A file with each of [lines] as a text of its own.
Uint8List writeLines(
  List<String> lines, {
  required PdfFont font,
  double size = 12,
  PdfTextDirection direction = PdfTextDirection.automatic,
  String? title,
}) => writePdf(
  lines.map(PdfText.new).toList(),
  font: font,
  size: size,
  direction: direction,
  title: title,
);

PdfTextDocument readPdf(Uint8List bytes) => switch (readPdfText(bytes)) {
  PdfReadSuccess(:final value) => value,
  final PdfReadFailure<PdfTextDocument> failure => fail('$failure'),
};

/// The lines of each page.
List<List<String>> textsOf(Uint8List bytes) => <List<String>>[
  for (final page in readPdf(bytes).pages)
    <String>[for (final line in page.lines) line.text],
];
