import 'dart:convert' show latin1;
import 'dart:typed_data';

import 'pdf_number_text.dart';
import 'pdf_object.dart';

/// The bytes of [object] as they stand in a file.
Uint8List serializePdfObject(PdfObject object) {
  final out = BytesBuilder(copy: false);
  _write(object, out);
  return out.takeBytes();
}

void _write(PdfObject object, BytesBuilder out) {
  void text(String text) => out.add(latin1.encode(text));
  switch (object) {
    case PdfNull():
      text('null');
    case PdfBool(:final value):
      text('$value');
    case PdfNumber(:final value, :final isExact):
      text(isExact ? exactNumberText(value) : pdfNumberText(value));
    case PdfName(:final value):
      text(_nameText(value));
    case PdfString(:final bytes):
      text('<${hexOf(bytes)}>');
    case PdfReference(:final number, :final generation):
      text('$number $generation R');
    case PdfArray(:final items):
      text('[');
      for (final (i, item) in items.indexed) {
        if (i > 0) text(' ');
        _write(item, out);
      }
      text(']');
    case PdfDictionary(:final entries):
      text('<<');
      for (final MapEntry(:key, :value) in entries.entries) {
        text('${_nameText(key)} ');
        _write(value, out);
        text('\n');
      }
      text('>>');
    case PdfStream(:final dictionary, :final data):
      _write(
        PdfDictionary(<String, PdfObject>{
          ...dictionary.entries,
          'Length': PdfNumber(data.length),
        }),
        out,
      );
      text('\nstream\n');
      out.add(data);
      text('\nendstream');
  }
}

String hexOf(Iterable<int> bytes) => <String>[
  for (final byte in bytes)
    byte.toRadixString(16).toUpperCase().padLeft(2, '0'),
].join();

String _nameText(String name) {
  const special = '()<>[]{}/%#';
  final out = StringBuffer('/');
  for (final byte in latin1.encode(name)) {
    if (byte < 0x21 || byte > 0x7E || special.codeUnits.contains(byte)) {
      out.write('#${hexOf(<int>[byte])}');
    } else {
      out.writeCharCode(byte);
    }
  }
  return out.toString();
}
