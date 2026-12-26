import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'reports/common.dart';
import 'reports/invoice.dart';
import 'reports/sales.dart';
import 'reports/statement.dart';
import 'reports/stock.dart';

/// Writes four reports into `build/`, each in Arabic and in English:
///
///     dart run example/reports.dart
void main() {
  Directory('build').createSync();
  for (final (language, code) in const <(Language, String)>[
    (Language.arabic, 'ar'),
    (Language.english, 'en'),
  ]) {
    _write('build/invoice_$code.pdf', invoice(language));
    _write('build/statement_$code.pdf', statement(language));
    _write('build/sales_$code.pdf', sales(language));
    _write(
      'build/stock_$code.pdf',
      stock(language),
      PdfPageFormat.a4.landscape,
    );
  }
}

void _write(
  String path,
  PdfReport report, [
  PdfPageFormat format = PdfPageFormat.a4,
]) {
  final bytes = PdfBytes();
  report.write(bytes, format: format);
  final file = File(path)..writeAsBytesSync(bytes.takeBytes());
  stdout.writeln('$path: ${file.lengthSync()} bytes');
}
