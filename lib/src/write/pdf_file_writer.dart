import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../compression/zlib.dart';
import '../objects/pdf_object.dart';
import '../objects/pdf_serializer.dart';

/// Writes a PDF file object by object. What is written goes to the sink at
/// once and is not kept, so a long file needs no more memory than a short one
/// but for the place of each object.
final class PdfFileWriter {
  PdfFileWriter(this._sink) {
    // The second line marks the file as binary for the programs that move it.
    _emit(latin1.encode('%PDF-1.7\n%\xE2\xE3\xCF\xD3\n'));
  }

  final Sink<List<int>> _sink;
  final List<int?> _offsets = <int?>[];
  var _length = 0;

  /// A number for an object that is written later.
  PdfReference reserve() {
    _offsets.add(null);
    return PdfReference(_offsets.length);
  }

  PdfReference add(PdfObject object) {
    final reference = reserve();
    write(reference, object);
    return reference;
  }

  void write(PdfReference reference, PdfObject object) {
    final index = reference.number - 1;
    if (_offsets[index] != null) {
      throw StateError('object ${reference.number} is written twice');
    }
    _offsets[index] = _length;
    _emit(latin1.encode('${reference.number} 0 obj\n'));
    _emit(serializePdfObject(object));
    _emit(latin1.encode('\nendobj\n'));
  }

  /// Compresses [data] into a stream.
  PdfReference addStream(
    Uint8List data, [
    Map<String, PdfObject> entries = const <String, PdfObject>{},
  ]) {
    final reference = reserve();
    writeStream(reference, data, entries);
    return reference;
  }

  void writeStream(
    PdfReference reference,
    Uint8List data, [
    Map<String, PdfObject> entries = const <String, PdfObject>{},
  ]) => write(
    reference,
    PdfStream(
      PdfDictionary(<String, PdfObject>{
        ...entries,
        'Filter': const PdfName('FlateDecode'),
      }),
      zlibCompress(data),
    ),
  );

  /// Writes the table of objects and ends the file.
  void close({required PdfReference catalog, PdfReference? information}) {
    final start = _length;
    final table = StringBuffer('xref\n0 ${_offsets.length + 1}\n')
      ..write('0000000000 65535 f \n');
    for (final (i, offset) in _offsets.indexed) {
      if (offset == null) throw StateError('object ${i + 1} is not written');
      table.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
    }
    _emit(latin1.encode('${table}trailer\n'));
    _emit(
      serializePdfObject(
        PdfDictionary(<String, PdfObject>{
          'Size': PdfNumber(_offsets.length + 1),
          'Root': catalog,
          'Info': ?information,
        }),
      ),
    );
    _emit(latin1.encode('\nstartxref\n$start\n%%EOF\n'));
    _sink.close();
  }

  void _emit(List<int> bytes) {
    _length += bytes.length;
    _sink.add(bytes);
  }
}
