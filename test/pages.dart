import 'dart:typed_data';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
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

/// The text of a whole file.
typedef PdfTextDocument = ({String? title, List<PdfPageText> pages});

PdfTextDocument readPdf(Uint8List bytes) => switch (readPdfText(bytes)) {
  PdfReadSuccess(:final value) => value,
  final PdfReadFailure<PdfTextDocument> failure => fail('$failure'),
};

/// Reads all pages, up to the first one that fails.
PdfReadResult<PdfTextDocument> readPdfText(
  Uint8List bytes, {
  PdfReadLimits? limits,
}) {
  switch (openPdf(bytes, limits: limits)) {
    case PdfReadFailure(:final error, :final detail):
      return PdfReadFailure<PdfTextDocument>(error, detail);
    case PdfReadSuccess(value: final file):
      final pages = <PdfPageText>[];
      for (var i = 0; i < file.pageCount; i++) {
        switch (file.readPage(i)) {
          case PdfReadFailure(:final error, :final detail):
            return PdfReadFailure<PdfTextDocument>(error, detail);
          case PdfReadSuccess(value: final page):
            pages.add(page.text);
        }
      }
      return PdfReadSuccess<PdfTextDocument>((
        title: file.details.title,
        pages: pages,
      ));
  }
}

/// The lines of each page.
List<List<String>> textsOf(Uint8List bytes) => <List<String>>[
  for (final page in readPdf(bytes).pages)
    <String>[for (final line in page.lines) line.text],
];
