import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'object_search.dart';
import 'object_table.dart';
import 'pdf_parser.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';
import 'stream_filters.dart';
import 'unlocking.dart';

/// Finds the objects of a file through its table of objects. Throws only
/// [ReadStopped].
///
/// What is damaged is mended where it can be, and [repairs] says so.
final class PdfFileReader {
  PdfFileReader(this._bytes, this._limits, {String? password})
    : _password = password {
    if (_bytes.length > _limits.maxFileBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'file size');
    }
    // Some programs put something of their own before the file.
    final base = _firstIndexOf('%PDF-', 1024);
    if (base < 0) throw const ReadStopped(PdfReadError.notPdf, 'no PDF header');
    try {
      _table = ObjectTable(
        _bytes,
        start: _startOfTable(),
        base: base,
        maxObjects: _limits.maxObjects,
        streamAt: _streamAt,
        dataOf: streamData,
      );
      _unlock();
      _checkPages();
    } on ReadStopped catch (stop) {
      if (stop.error != PdfReadError.damaged || _isSearched) rethrow;
      _search();
      try {
        _checkPages();
      } on ReadStopped catch (stop) {
        if (stop.error != PdfReadError.damaged) rethrow;
        _findPages();
      }
    }
  }

  final Uint8List _bytes;
  final PdfReadLimits _limits;

  final String? _password;

  /// What was mended up to now.
  final Set<PdfRepair> repairs = <PdfRepair>{};
  Unlocking? _unlocking;
  var _isSearched = false;

  /// No stream ends after this place.
  late int _lastEnd = _bytes.length;

  /// Not there yet while the table itself is read.
  ObjectTable? _table;
  final Map<int, PdfObject> _objects = <int, PdfObject>{};
  final Map<int, _PackedObjects> _packed = <int, _PackedObjects>{};
  final Set<int> _open = <int>{};
  var _unpacked = 0;

  bool get isLocked => _unlocking != null;

  PdfDictionary get trailer => _table!.trailer;

  void _checkPages() {
    final catalog = dictionary(trailer['Root']);
    dictionary(catalog['Pages']);
  }

  /// The pages of a file whose list of pages is lost, in the order they were
  /// written. Empty for any other file.
  List<PdfReference> strayPages = const <PdfReference>[];

  void _findPages() {
    repairs.add(PdfRepair.missing);
    final pages = <PdfReference>[];
    for (final number in _table!.numbers) {
      try {
        if (resolve(PdfReference(number)) case PdfDictionary(:final entries)) {
          if (entries['Type'] case PdfName(value: 'Page')) {
            pages.add(PdfReference(number));
          }
        }
      } on ReadStopped catch (stop) {
        if (stop.error != PdfReadError.damaged) rethrow;
      }
    }
    if (pages.isEmpty) throw const ReadStopped.damaged('no pages');
    strayPages = pages;
  }

  /// Makes a new table from all objects that are in the file.
  void _search() {
    _isSearched = true;
    repairs.add(PdfRepair.objectTable);
    final found = ObjectSearch(_bytes, _limits.maxObjects);
    _objects.clear();
    _packed.clear();
    _unlocking = null;
    _table = ObjectTable.of(found.trailer, found.places);
    _unlock();
    final places = <int, ObjectPlace>{...found.places};
    for (final stream in found.packed) {
      try {
        for (final (index, number) in _packedIn(stream).numbers.indexed) {
          places[number] = PlaceInStream(stream, index);
          if (places.length > _limits.maxObjects) {
            throw const ReadStopped(PdfReadError.tooLarge, 'objects');
          }
        }
      } on ReadStopped catch (stop) {
        if (stop.error != PdfReadError.damaged) rethrow;
        repairs.add(PdfRepair.missing);
      }
    }
    _objects.clear();
    _table = ObjectTable.of(_withCatalog(found.trailer, places), places);
  }

  /// The catalog may itself be packed, where the search does not see it.
  PdfDictionary _withCatalog(
    PdfDictionary trailer,
    Map<int, ObjectPlace> places,
  ) {
    if (trailer['Root'] != null) return trailer;
    _table = ObjectTable.of(trailer, places);
    for (final MapEntry(key: number, value: place) in places.entries) {
      if (place is! PlaceInStream) continue;
      final object = resolve(PdfReference(number));
      if (object case PdfDictionary(:final entries)) {
        if (entries['Type'] case PdfName(value: 'Catalog')) {
          return PdfDictionary(<String, PdfObject>{
            ...trailer.entries,
            'Root': PdfReference(number),
          });
        }
      }
    }
    return trailer;
  }

  void _unlock() {
    final encrypt = resolve(trailer['Encrypt']);
    if (encrypt is PdfNull) return;
    if (encrypt is! PdfDictionary) throw const ReadStopped.damaged('the lock');
    final id = resolve(trailer['ID']);
    final first = id is PdfArray ? resolve(id.items.firstOrNull) : null;
    _unlocking = Unlocking(
      _withoutReferences(encrypt, 0) as PdfDictionary,
      first is PdfString ? first.bytes : Uint8List(0),
      _password,
    );
    // Whatever was read up to now is still locked.
    _objects.clear();
    _packed.clear();
  }

  PdfObject _withoutReferences(PdfObject object, int depth) {
    if (depth > 8) throw const ReadStopped.damaged('the lock');
    return switch (resolve(object)) {
      PdfDictionary(:final entries) => PdfDictionary(<String, PdfObject>{
        for (final MapEntry(:key, :value) in entries.entries)
          key: _withoutReferences(value, depth + 1),
      }),
      final other => other,
    };
  }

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

  /// Before the next read, whose limits count anew.
  void startRead() => _unpacked = 0;

  /// What [read] gives, or [otherwise] where the file is damaged. The rest of
  /// the file is still there.
  T attempt<T>(T Function() read, T otherwise) {
    try {
      return read();
    } on ReadStopped catch (stop) {
      if (stop.error == PdfReadError.tooLarge) rethrow;
      repairs.add(PdfRepair.missing);
      return otherwise;
    }
  }

  /// The unpacked data of a stream.
  Uint8List streamData(PdfObject? object) {
    final (data, :pictureFilter, settings: _) = streamParts(object);
    if (pictureFilter == null) return data;
    throw ReadStopped.unsupported('the filter $pictureFilter');
  }

  /// The data of a stream up to the filter that only pictures have, and its
  /// name, if there is one.
  (Uint8List, {String? pictureFilter, PdfObject settings}) streamParts(
    PdfObject? object,
  ) {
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
      if (_pictureFilters.contains(filter.value)) {
        return (
          unpacked,
          pictureFilter: filter.value,
          settings: i < settings.length ? settings[i] : const PdfNull(),
        );
      }
      unpacked = undoFilter(
        filter.value,
        unpacked,
        i < settings.length ? _settingsOf(settings[i]) : plainSettings,
        limit: _limits.maxUnpackedBytes - _unpacked,
        onDamage: () => repairs.add(PdfRepair.cutData),
      );
      _countUnpacked(unpacked.length);
    }
    if (filters.isEmpty) _countUnpacked(unpacked.length);
    return (unpacked, pictureFilter: null, settings: const PdfNull());
  }

  /// Whether something of this many bytes may be made of the file.
  void checkSize(int bytes) {
    if (bytes > _limits.maxUnpackedBytes) {
      throw const ReadStopped(PdfReadError.tooLarge, 'the size of a picture');
    }
  }

  static const int _mostFilters = 8;
  static const Set<String> _pictureFilters = <String>{
    'DCTDecode', 'DCT', 'JPXDecode', 'CCITTFaxDecode', 'CCF', 'JBIG2Decode', //
  };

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
      return _objects[number] = _read(place, number);
    } on ReadStopped catch (stop) {
      // The table may be right for all that was read so far, and wrong here.
      if (stop.error != PdfReadError.damaged || _isSearched || _table == null) {
        rethrow;
      }
      _open.clear();
      _search();
      return _load(number);
    } finally {
      _open.remove(number);
    }
  }

  PdfObject _read(ObjectPlace place, int number) {
    switch (place) {
      case PlaceInFile(:final offset):
        final (object, generation) = _objectAt(offset, number);
        return _unlocking?.object(object, number, generation) ?? object;
      case PlaceInStream(:final stream, :final index):
        return _packedIn(stream).object(number, index);
      case NoPlace():
        return const PdfNull();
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
    final (object, _) = _objectAt(offset, null);
    if (object is PdfStream) return object;
    throw const ReadStopped.damaged('a stream is missing');
  }

  /// The object at [offset], which must be the one with this [number], and its
  /// generation.
  (PdfObject, int) _objectAt(int offset, int? number) {
    if (offset >= _bytes.length) {
      throw const ReadStopped.damaged('an object past the end');
    }
    final parser = PdfParser(_bytes, offset);
    final found = parser.takeCount();
    if (number != null && found != number) {
      throw ReadStopped.damaged('object $number is not in its place');
    }
    final generation = parser.takeCount();
    parser.expectWord('obj');
    final object = parser.object();
    final end = parser.takeWord();
    if (end == 'stream' && object is PdfDictionary) {
      return (_takeStream(parser, object), generation);
    }
    if (end != 'endobj') repairs.add(PdfRepair.length);
    return (object, generation);
  }

  PdfStream _takeStream(PdfParser parser, PdfDictionary dictionary) {
    var start = parser.position;
    if (start < _bytes.length && _bytes[start] == 0x0D) start++;
    if (start < _bytes.length && _bytes[start] == 0x0A) start++;
    final end = _statedEnd(dictionary['Length'], start) ?? _searchedEnd(start);
    return PdfStream(dictionary, Uint8List.sublistView(_bytes, start, end));
  }

  /// Where a stream says it ends, if it does end there.
  int? _statedEnd(PdfObject? stated, int start) {
    final length = resolve(stated);
    if (length is! PdfNumber) return null;
    final end = start + length.value;
    if (length.value < 0 || end > _bytes.length) return null;
    final word = PdfParser(_bytes, end.toInt()).takeWord();
    return word == 'endstream' ? end.toInt() : null;
  }

  int _searchedEnd(int start) {
    repairs.add(PdfRepair.length);
    final wanted = latin1.encode('endstream');
    var end = start;
    if (start >= _lastEnd) return _bytes.length;
    while (end + wanted.length <= _bytes.length && !_isAt(wanted, end)) {
      end++;
    }
    if (end + wanted.length > _bytes.length) {
      _lastEnd = start;
      return _bytes.length;
    }
    if (end > start && _bytes[end - 1] == 0x0A) end--;
    if (end > start && _bytes[end - 1] == 0x0D) end--;
    return end;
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

  Iterable<int> get numbers => _places.map((place) => place.number);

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
