import 'dart:io';
import 'dart:typed_data';

import 'package:femtoniq_pdf/editor.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';

/// Writes `build/gallery/tables.pdf`: a page of another program with the cells
/// that are found on it in the colour of how sure they are, and then the cells
/// as they are read.
///
///     dart run tool/gallery/tables.dart
void main() {
  final source = _open(File('tool/gallery/statement.pdf').readAsBytesSync());
  final tables = source.readTables().tables;

  final editor = PdfEditor()..add(source);
  for (final table in tables) {
    for (final row in table.rows) {
      for (final cell in row.cells) {
        editor.stamp(_markOf(cell), pages: <int>[row.page]);
      }
    }
  }
  editor.add(_open(_listOf(tables)));

  final bytes = PdfBytes();
  editor.write(bytes);
  Directory('build/gallery').createSync(recursive: true);
  File('build/gallery/tables.pdf').writeAsBytesSync(bytes.takeBytes());
}

final PdfTextStyle _normal = _styleOf('Vazirmatn-Regular');
final PdfTextStyle _bold = _styleOf('Vazirmatn-Bold');

PdfTextStyle _styleOf(String name) => PdfTextStyle(
  font: PdfFont.parse(File('test/fonts/$name.ttf').readAsBytesSync()),
  size: 9,
);

PdfColor _colorOf(PdfCellConfidence confidence) => switch (confidence) {
  PdfCellConfidence.certain => const PdfColor(0x2E9E5B),
  PdfCellConfidence.likely => const PdfColor(0xE0A100),
  PdfCellConfidence.weak => const PdfColor(0xD64545),
};

/// A pale ground over the whole cell.
PdfStamp _markOf(PdfFoundCell cell) => PdfStamp(
  PdfBox(
    PdfSpace(cell.top - cell.bottom),
    padding: const PdfInsets.all(0),
    fill: _colorOf(cell.confidence),
  ),
  style: _normal,
  place: PdfStampPlace.bottomLeft,
  margins: PdfInsets(left: cell.left, bottom: cell.bottom),
  width: cell.right - cell.left,
  opacity: 0.28,
);

/// The tables that were read, written again.
Uint8List _listOf(List<PdfFoundTable> tables) {
  final bytes = PdfBytes();
  final pdf = PdfDocumentWriter(
    bytes,
    style: _normal,
    format: PdfPageFormat(
      PdfPageFormat.a5.width,
      PdfPageFormat.a5.height,
      margins: const PdfInsets.symmetric(horizontal: 26, vertical: 34),
    ),
    direction: PdfTextDirection.leftToRight,
  );
  for (final (i, table) in tables.indexed) {
    pdf
      ..add(
        PdfText(
          'tables[$i].texts',
          style: _bold.copyWith(size: 11, color: const PdfColor(0x1F4E79)),
        ),
      )
      ..add(const PdfSpace(5));
    PdfText colored(PdfCellConfidence confidence) => PdfText(
      confidence.name,
      style: _bold.copyWith(color: _colorOf(confidence)),
    );
    PdfCellConfidence weakestOf(PdfFoundRow row) => row.cells
        .map((cell) => cell.confidence)
        .reduce((a, b) => a.index > b.index ? a : b);
    pdf.add(
      PdfTable(
        look: PdfTableLook.lined,
        columns: <PdfTableColumn>[
          for (var column = 0; column < table.columnCount; column++)
            PdfTableColumn(width: PdfWidth.share(column == 1 ? 1.7 : 1)),
          const PdfTableColumn(width: PdfWidth.points(48)),
        ],
        rows: <List<PdfElement>>[
          for (final (r, texts) in table.texts.indexed)
            <PdfElement>[
              for (final text in texts) PdfText(text),
              colored(weakestOf(table.rows[r])),
            ],
        ],
      ),
    );
    pdf.add(const PdfSpace(16));
  }
  pdf.close();
  return bytes.takeBytes();
}

PdfFile _open(Uint8List bytes) => switch (openPdf(bytes)) {
  PdfReadSuccess(:final value) => value,
  final failure => throw StateError('$failure'),
};
