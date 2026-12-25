import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../compression/zlib.dart';
import '../objects/pdf_object.dart';
import 'pdf_parser.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';

/// Finds the objects of a file through its table of objects. Throws only
/// [ReadStopped].
final class PdfFileReader {
  PdfFileReader(this._bytes, this._limits) {
    if (_bytes.length > _limits.maxFileBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'file size');
    }
    if (_indexOf('%PDF-', 0, 1024) < 0) {
      throw const ReadStopped(PdfReadError.notPdf, 'no PDF header');
    }
    trailer = _readTable();
    if (trailer['Encrypt'] != null) {
      throw const ReadStopped(PdfReadError.passwordNeeded, 'encrypted');
    }
  }

  final Uint8List _bytes;
  final PdfReadLimits _limits;
  final Map<int, int> _offsets = <int, int>{};
  final Map<int, PdfObject> _objects = <int, PdfObject>{};
  final Set<int> _open = <int>{};
  late final PdfDictionary trailer;
  var _unpacked = 0;

  /// [object] itself, or what it points to.
  PdfObject resolve(PdfObject? object) {
    var current = object ?? const PdfNull();
    final seen = <int>{};
    while (current is PdfReference) {
      if (!seen.add(current.number)) {
        throw const ReadStopped.damaged('references in a circle');
      }
      current = _load(current.number);
    }
    return current;
  }

  PdfDictionary dictionary(PdfObject? object) => switch (resolve(object)) {
    final PdfDictionary found => found,
    PdfStream(:final dictionary) => dictionary,
    _ => throw const ReadStopped.damaged('a dictionary is missing'),
  };

  List<PdfObject> array(PdfObject? object) => switch (resolve(object)) {
    PdfArray(:final items) => items,
    _ => throw const ReadStopped.damaged('an array is missing'),
  };

  double number(PdfObject? object) => switch (resolve(object)) {
    PdfNumber(:final value) => value.toDouble(),
    _ => throw const ReadStopped.damaged('a number is missing'),
  };

  /// The unpacked data of a stream.
  Uint8List streamData(PdfObject? object) {
    final stream = resolve(object);
    if (stream is! PdfStream) {
      throw const ReadStopped.damaged('a stream is missing');
    }
    var filter = resolve(stream.dictionary['Filter']);
    if (filter is PdfArray && filter.items.length == 1) {
      filter = resolve(filter.items.single);
    }
    if (stream.dictionary['DecodeParms'] != null) {
      throw const ReadStopped.unsupported('predictors');
    }
    final Uint8List data;
    switch (filter) {
      case PdfNull():
        data = stream.data;
      case PdfName(value: 'FlateDecode'):
        try {
          data = zlibExpand(
            stream.data,
            limit: _limits.maxUnpackedBytes - _unpacked,
          );
        } on ZlibTooLarge {
          throw const ReadStopped(PdfReadError.tooLarge, 'unpacked size');
        } on FormatException catch (error) {
          throw ReadStopped.damaged(error.message);
        }
      default:
        throw const ReadStopped.unsupported('stream filter');
    }
    _unpacked += data.length;
    if (_unpacked > _limits.maxUnpackedBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'unpacked size');
    }
    return data;
  }

  PdfDictionary _readTable() {
    final from = _bytes.length < 1024 ? 0 : _bytes.length - 1024;
    final mark = _indexOf('startxref', from, _bytes.length);
    if (mark < 0) throw const ReadStopped.damaged('no startxref');
    final start = PdfParser(_bytes, mark + 9).takeCount();
    if (start >= _bytes.length) {
      throw const ReadStopped.damaged('startxref past the end');
    }
    final parser = PdfParser(_bytes, start);
    if (parser.takeWord() != 'xref') {
      throw const ReadStopped.unsupported('a compressed table of objects');
    }
    while (true) {
      parser.skipSpace();
      final sectionAt = parser.position;
      if (parser.takeWord() == 'trailer') break;
      parser.position = sectionAt;
      _readSection(parser);
    }
    final trailer = parser.object();
    if (trailer is! PdfDictionary) {
      throw const ReadStopped.damaged('no trailer');
    }
    if (trailer['Prev'] != null || trailer['XRefStm'] != null) {
      throw const ReadStopped.unsupported('a file with later changes');
    }
    return trailer;
  }

  void _readSection(PdfParser parser) {
    final first = parser.takeCount();
    final count = parser.takeCount();
    if (_offsets.length + count > _limits.maxObjects) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of objects');
    }
    for (var i = 0; i < count; i++) {
      final offset = parser.takeCount();
      parser.takeCount();
      switch (parser.takeWord()) {
        case 'n':
          _offsets[first + i] = offset;
        case 'f':
          break;
        default:
          throw const ReadStopped.damaged('table of objects');
      }
    }
  }

  PdfObject _load(int number) {
    final known = _objects[number];
    if (known != null) return known;
    final offset = _offsets[number];
    if (offset == null) return const PdfNull();
    if (offset >= _bytes.length) {
      throw ReadStopped.damaged('object $number is past the end');
    }
    if (!_open.add(number)) {
      throw const ReadStopped.damaged('an object inside itself');
    }
    final parser = PdfParser(_bytes, offset);
    if (parser.takeCount() != number) {
      throw ReadStopped.damaged('object $number is not in its place');
    }
    parser
      ..takeCount()
      ..expectWord('obj');
    var object = parser.object();
    final end = parser.takeWord();
    if (end == 'stream' && object is PdfDictionary) {
      object = _takeStream(parser, object);
    } else if (end != 'endobj') {
      throw ReadStopped.damaged('object $number does not end');
    }
    _open.remove(number);
    return _objects[number] = object;
  }

  PdfStream _takeStream(PdfParser parser, PdfDictionary dictionary) {
    var start = parser.position;
    if (start < _bytes.length && _bytes[start] == 0x0D) start++;
    if (start < _bytes.length && _bytes[start] == 0x0A) start++;
    final length = number(dictionary['Length']);
    if (length < 0 || start + length > _bytes.length) {
      throw const ReadStopped.damaged('stream past the end');
    }
    final end = start + length.toInt();
    PdfParser(_bytes, end).expectWord('endstream');
    return PdfStream(dictionary, Uint8List.sublistView(_bytes, start, end));
  }

  int _indexOf(String text, int from, int to) {
    final wanted = latin1.encode(text);
    final last = (to < _bytes.length ? to : _bytes.length) - wanted.length;
    for (var i = last; i >= from; i--) {
      var j = 0;
      while (j < wanted.length && _bytes[i + j] == wanted[j]) {
        j++;
      }
      if (j == wanted.length) return i;
    }
    return -1;
  }
}
