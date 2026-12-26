import 'dart:io';
import 'dart:typed_data';

import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'reports/common.dart';
import 'reports/invoice.dart';
import 'reports/sales.dart';

/// Joins an invoice and a sales report into `build/edited.pdf`, draws on their
/// pages, and prints the tables of the new file:
///
///     dart run example/edit.dart
void main() {
  final editor = PdfEditor(title: 'فاتورة وتقرير')
    ..add(_written(invoice(Language.arabic)))
    ..add(_written(sales(Language.arabic)))
    ..stamp(_paid, pages: <int>[0])
    ..stamp(_draft, pages: <int>[1, 2])
    ..stamp(_logo, pages: <int>[1])
    ..stamp(_number)
    // The page on its side, with what is drawn on it still upright.
    ..rotate(2);

  final bytes = PdfBytes();
  final result = editor.write(bytes);
  final file = bytes.takeBytes();
  Directory('build').createSync();
  File('build/edited.pdf').writeAsBytesSync(file);
  stdout.writeln('build/edited.pdf: ${file.length} bytes');
  for (final loss in result.losses) {
    stdout.writeln('Not kept: ${loss.name}');
  }
  _open(file).readTables().tables.forEach(_show);
}

/// A red word in a frame, turned a little.
final PdfStamp _paid = PdfStamp(
  PdfBox(
    PdfText('مدفوع', style: _red),
    padding: const PdfInsets.symmetric(horizontal: 18, vertical: 2),
    border: const PdfBorder.all(
      PdfLineStyle(width: 3, color: PdfColor(0xC62828)),
    ),
  ),
  style: style.text,
  angle: 20,
  opacity: 0.8,
);

final PdfTextStyle _red = style.strong.copyWith(
  size: 44,
  color: const PdfColor(0xC62828),
);

/// A pale word below all that the page draws.
final PdfStamp _draft = PdfStamp(
  PdfText(
    'مسودة',
    style: style.strong.copyWith(size: 150, color: const PdfColor(0x777777)),
  ),
  style: style.text,
  angle: 50,
  opacity: 0.2,
  isBehind: true,
);

final PdfStamp _logo = PdfStamp(
  PdfPicture(
    PdfImage.parse(File('example/logo.png').readAsBytesSync()),
    width: 36,
  ),
  style: style.text,
  place: PdfStampPlace.bottomLeft,
);

/// Another text on each page.
final PdfStamp _number = PdfStamp.each(
  (page) => PdfText('الملف الجديد: ${page.number} من ${page.count}'),
  style: style.text.copyWith(size: 8),
  place: PdfStampPlace.top,
  margins: const PdfInsets.all(14),
);

PdfFile _written(PdfReport report) {
  final bytes = PdfBytes();
  report.write(bytes);
  return _open(bytes.takeBytes());
}

PdfFile _open(Uint8List bytes) => switch (openPdf(bytes)) {
  PdfReadSuccess(:final value) => value,
  // An app shows a message of its own for each error.
  PdfReadFailure(:final error) => throw StateError(error.name),
};

void _show(PdfFoundTable table) {
  stdout.writeln(
    '--- ${table.rows.length} rows, page ${table.rows.first.page + 1}',
  );
  for (final row in table.rows) {
    stdout.writeln(row.cells.map((cell) => cell.text).join(' | '));
    for (final cell in row.cells) {
      if (cell.confidence == PdfCellConfidence.weak) {
        final doubts = cell.doubts.map((doubt) => doubt.name).join(', ');
        stdout.writeln('  Look at "${cell.text}" on the page: $doubts');
      }
    }
  }
}
