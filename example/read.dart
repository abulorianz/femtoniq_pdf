import 'dart:io';

import 'package:femtoniq_pdf/reader.dart';

/// Shows what is in a PDF file, and saves its pictures into `build/`:
///
///     dart run example/read.dart file.pdf [password]
void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stdout.writeln('dart run example/read.dart file.pdf [password]');
    return;
  }
  final [path, ...rest] = arguments;
  switch (openPdf(File(path).readAsBytesSync(), password: rest.firstOrNull)) {
    case PdfReadSuccess(value: final file):
      _show(file);
    case PdfReadFailure(:final error):
      // The names are fixed. An app shows a message of its own for each.
      stdout.writeln('Not opened: ${error.name}');
  }
}

void _show(PdfFile file) {
  stdout.writeln('${file.pageCount} pages, "${file.details.title ?? ''}"');
  for (var i = 0; i < file.pageCount; i++) {
    switch (file.readPage(i)) {
      case PdfReadSuccess(value: final page):
        _showPage(i, page);
      case PdfReadFailure(:final error):
        stdout.writeln('Page ${i + 1} is not read: ${error.name}');
    }
  }
  if (file.repairs.isNotEmpty) {
    stdout.writeln(
      'The file was damaged, and mended as far as it could be '
      '(${file.repairs.map((repair) => repair.name).join(', ')}).\n'
      'Something may be missing or changed: compare it with the original.',
    );
  }
}

void _showPage(int index, PdfPage page) {
  stdout
    ..writeln('--- Page ${index + 1}${page.isScanned ? ', scanned' : ''}')
    ..writeln(page.text.text);
  for (final PdfUnreadable(:count, :reason, :font) in page.text.unreadable) {
    stdout.writeln('$count letters of "$font" not read: ${reason.name}');
  }
  for (final (i, picture) in page.pictures.indexed) {
    switch (picture.read()) {
      case PdfReadSuccess(value: final file):
        final path = 'build/page${index + 1}_${i + 1}.${file.format.name}';
        Directory('build').createSync();
        File(path).writeAsBytesSync(file.bytes);
        stdout.writeln('A picture: $path');
      case PdfReadFailure(:final detail):
        stdout.writeln('A picture is not read: $detail');
    }
  }
}
