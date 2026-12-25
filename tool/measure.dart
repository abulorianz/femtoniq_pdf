import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';

/// Measures a table of many rows: its time, the memory of the process and the
/// size of the file.
///
///     dart compile exe tool/measure.dart -o build/measure
///     build/measure 10000
///
/// One number of rows for each run, as the memory is the most that the process
/// had. The table has a serial number, an Arabic name with a Latin word, an
/// amount and a date, with a header and right to left.
Future<void> main(List<String> arguments) async {
  final count = int.parse(arguments.firstOrNull ?? '10000');
  final font = PdfFont.parse(
    File('test/fonts/Vazirmatn-Regular.ttf').readAsBytesSync(),
  );
  Directory('build').createSync();
  final file = File('build/measure.pdf');
  final output = _FileSink(file.openSync(mode: FileMode.write));

  final watch = Stopwatch()..start();
  PdfDocumentWriter(
      output,
      style: PdfTextStyle(font: font),
      direction: PdfTextDirection.rightToLeft,
    )
    ..add(_table(count))
    ..close();
  watch.stop();

  final memory = ProcessInfo.maxRss / (1024 * 1024);
  stdout.writeln(
    '$count rows: ${watch.elapsedMilliseconds} ms, '
    '${memory.toStringAsFixed(0)} MB, ${file.lengthSync()} bytes',
  );
}

PdfElement _table(int count) => PdfTable.text(
  columns: const <PdfTableColumn>[
    PdfTableColumn(width: PdfWidth.fit()),
    PdfTableColumn(),
    PdfTableColumn(width: PdfWidth.fit(), align: PdfTextAlign.end),
    PdfTableColumn(width: PdfWidth.fit()),
  ],
  header: const <String>['ت', 'المادة', 'المبلغ', 'التاريخ'],
  rows: _rows(count),
);

Iterable<List<String>> _rows(int count) sync* {
  for (var i = 1; i <= count; i++) {
    final day = '${i % 28 + 1}'.padLeft(2, '0');
    yield <String>['$i', 'مادة رقم $i من ABC', '${i * 5},500', '2026/12/$day'];
  }
}

/// Writes at once, so that no page waits in memory.
final class _FileSink implements Sink<List<int>> {
  _FileSink(this._file);

  final RandomAccessFile _file;

  @override
  void add(List<int> data) => _file.writeFromSync(data);

  @override
  void close() => _file.closeSync();
}
