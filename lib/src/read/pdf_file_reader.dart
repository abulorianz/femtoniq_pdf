import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'object_table.dart';
import 'pdf_parser.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';
import 'stream_filters.dart';

/// Finds the objects of a file through its table of objects. Throws only
/// [ReadStopped].
final class PdfFileReader {
  PdfFileReader(this._bytes, this._limits) {
    if (_bytes.length > _limits.maxFileBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'file size');
    }
    // Some programs put something of their own before the file.
    final base = _firstIndexOf('%PDF-', 1024);
    if (base < 0) throw const ReadStopped(PdfReadError.notPdf, 'no PDF header');
    _table = ObjectTable(
      _bytes,
      start: _startOfTable(),
      base: base,
      maxObjects: _limits.maxObjects,
      streamAt: _streamAt,
      dataOf: streamData,
    );
    if (trailer['Encrypt'] != null) {
      throw const ReadStopped(PdfReadError.passwordNeeded, 'encrypted');
    }
  }

  final Uint8List _bytes;
  final PdfReadLimits _limits;

  /// Not there yet while the table itself is read.
  ObjectTable? _table;
  final Map<int, PdfObject> _objects = <int, PdfObject>{};
  final Map<int, _PackedObjects> _packed = <int, _PackedObjects>{};
  final Set<int> _open = <int>{};
  var _unpacked = 0;

  PdfDictionary get trailer => _table!.trailer;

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
    final PdfStream(:dictionary, :data) = stream;
    final filters = _oneOrMore(dictionary['Filter'] ?? dictionary['F']);
    final settings = _oneOrMore(dictionary['DecodeParms'] ?? dictionary['DP']);
    if (filters.length > _mostFilters) {
      throw const ReadStopped(PdfReadError.tooLarge, 'filters of a stream');
    }
    var unpacked = data;
    for (final (i, filter) in filters.indexed) {
      if (filter is! PdfName) throw const ReadStopped.damaged('stream filter');
      unpacked = undoFilter(
        filter.value,
        unpacked,
        i < settings.length ? _settingsOf(settings[i]) : plainSettings,
        limit: _limits.maxUnpackedBytes - _unpacked,
      );
      _countUnpacked(unpacked.length);
    }
    if (filters.isEmpty) _countUnpacked(unpacked.length);
    return unpacked;
  }

  static const int _mostFilters = 8;

  void _countUnpacked(int count) {
    _unpacked += count;
    if (_unpacked > _limits.maxUnpackedBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'unpacked size');
    }
  }

  List<PdfObject> _oneOrMore(PdfObject? object) => switch (resolve(object)) {
    PdfNull() => const <PdfObject>[],
    PdfArray(:final items) => <PdfObject>[
      for (final item in items) resolve(item),
    ],
    final one => <PdfObject>[one],
  };

  FilterSettings _settingsOf(PdfObject object) {
    if (object is PdfNull) return plainSettings;
    final given = dictionary(object);
    int whole(String key, int otherwise) => switch (resolve(given[key])) {
      PdfNull() => otherwise,
      PdfNumber(:final int value) => value,
      _ => throw const ReadStopped.damaged('settings of a filter'),
    };
    return (
      predictor: whole('Predictor', 1),
      columns: whole('Columns', 1),
      colors: whole('Colors', 1),
      bits: whole('BitsPerComponent', 8),
      earlyChange: whole('EarlyChange', 1),
    );
  }

  int _startOfTable() {
    final from = _bytes.length < 1024 ? 0 : _bytes.length - 1024;
    final mark = _lastIndexOf('startxref', from);
    if (mark < 0) throw const ReadStopped.damaged('no startxref');
    return PdfParser(_bytes, mark + 9).takeCount();
  }

  PdfObject _load(int number) {
    final known = _objects[number];
    if (known != null) return known;
    final place = _table?[number];
    if (place == null || place is NoPlace) return const PdfNull();
    if (!_open.add(number)) {
      throw const ReadStopped.damaged('an object inside itself');
    }
    try {
      return _objects[number] = switch (place) {
        PlaceInFile(:final offset) => _objectAt(offset, number),
        PlaceInStream(:final stream, :final index) => _packedIn(
          stream,
        ).object(number, index),
        NoPlace() => const PdfNull(),
      };
    } finally {
      _open.remove(number);
    }
  }

  _PackedObjects _packedIn(int number) {
    final known = _packed[number];
    if (known != null) return known;
    // Streams are never packed in another stream.
    final place = _table?[number];
    if (place is! PlaceInFile) {
      throw const ReadStopped.damaged('a stream of objects is missing');
    }
    final stream = resolve(PdfReference(number));
    if (stream is! PdfStream) {
      throw const ReadStopped.damaged('a stream of objects is missing');
    }
    return _packed[number] = _PackedObjects(
      streamData(stream),
      count: _count(stream.dictionary['N']),
      first: _count(stream.dictionary['First']),
    );
  }

  int _count(PdfObject? object) {
    final value = number(object);
    if (value >= 0 && value <= _bytes.length * 1032.0) return value.toInt();
    throw const ReadStopped.damaged('a count');
  }

  PdfStream _streamAt(int offset) {
    final object = _objectAt(offset, null);
    if (object is PdfStream) return object;
    throw const ReadStopped.damaged('a stream is missing');
  }

  /// The object at [offset], which must be the one with this [number].
  PdfObject _objectAt(int offset, int? number) {
    if (offset >= _bytes.length) {
      throw const ReadStopped.damaged('an object past the end');
    }
    final parser = PdfParser(_bytes, offset);
    final found = parser.takeCount();
    if (number != null && found != number) {
      throw ReadStopped.damaged('object $number is not in its place');
    }
    parser
      ..takeCount()
      ..expectWord('obj');
    final object = parser.object();
    final end = parser.takeWord();
    if (end == 'stream' && object is PdfDictionary) {
      return _takeStream(parser, object);
    }
    if (end != 'endobj') {
      throw ReadStopped.damaged('object $found does not end');
    }
    return object;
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

  int _firstIndexOf(String text, int to) {
    final wanted = latin1.encode(text);
    for (var i = 0; i < to && i + wanted.length <= _bytes.length; i++) {
      if (_isAt(wanted, i)) return i;
    }
    return -1;
  }

  int _lastIndexOf(String text, int from) {
    final wanted = latin1.encode(text);
    for (var i = _bytes.length - wanted.length; i >= from; i--) {
      if (_isAt(wanted, i)) return i;
    }
    return -1;
  }

  bool _isAt(Uint8List wanted, int at) {
    for (var i = 0; i < wanted.length; i++) {
      if (_bytes[at + i] != wanted[i]) return false;
    }
    return true;
  }
}

/// Objects packed together in one stream: first the number and the place of
/// each, then the objects.
final class _PackedObjects {
  _PackedObjects(this._data, {required int count, required int first})
    : _first = first {
    final parser = PdfParser(_data);
    for (var i = 0; i < count; i++) {
      _places.add((number: parser.takeCount(), offset: parser.takeCount()));
    }
  }

  final Uint8List _data;
  final int _first;
  final List<({int number, int offset})> _places =
      <({int number, int offset})>[];

  PdfObject object(int number, int index) {
    if (index >= _places.length || _places[index].number != number) {
      throw ReadStopped.damaged('object $number is not in its stream');
    }
    final at = _first + _places[index].offset;
    if (at >= _data.length) {
      throw ReadStopped.damaged('object $number is past its stream');
    }
    return PdfParser(_data, at).object();
  }
}
