import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';

/// Where an object of a file is.
sealed class ObjectPlace {
  const ObjectPlace();
}

/// At [offset] in the file.
final class PlaceInFile extends ObjectPlace {
  const PlaceInFile(this.offset);

  final int offset;
}

/// The object number [index] of those packed in the stream [stream].
final class PlaceInStream extends ObjectPlace {
  const PlaceInStream(this.stream, this.index);

  final int stream;
  final int index;
}

/// Deleted by a later change of the file.
final class NoPlace extends ObjectPlace {
  const NoPlace();
}

/// The table that says where each object is. A file that was changed has a table
/// for each change, and each points to the one before it. Tables are written as
/// text, or packed in a stream since PDF 1.5; some files have both.
final class ObjectTable {
  /// [streamAt] reads the stream at an offset, and [dataOf] unpacks it.
  ObjectTable(
    this._bytes, {
    required int start,
    required int base,
    required int maxObjects,
    required PdfStream Function(int offset) streamAt,
    required Uint8List Function(PdfStream stream) dataOf,
  }) : _base = base,
       _maxObjects = maxObjects,
       _streamAt = streamAt,
       _dataOf = dataOf {
    PdfDictionary? newest;
    final seen = <int>{};
    int? next = start;
    while (next != null) {
      if (!seen.add(next)) {
        throw const ReadStopped.damaged('tables of objects in a circle');
      }
      final PdfDictionary trailer;
      (trailer, next) = _readAt(next);
      newest ??= trailer;
    }
    trailer = newest!;
  }

  /// A table made anew from what was found in the file.
  ObjectTable.of(this.trailer, Map<int, ObjectPlace> places)
    : _bytes = Uint8List(0),
      _base = 0,
      _maxObjects = places.length,
      _streamAt = _noStream,
      _dataOf = _noData {
    _places.addAll(places);
  }

  static PdfStream _noStream(int _) => throw StateError('all is read');
  static Uint8List _noData(PdfStream _) => throw StateError('all is read');

  final Uint8List _bytes;

  /// Where the file starts, when something stands before it.
  final int _base;
  final int _maxObjects;
  final PdfStream Function(int offset) _streamAt;
  final Uint8List Function(PdfStream stream) _dataOf;

  /// The first place found for an object is that of its latest change.
  final Map<int, ObjectPlace> _places = <int, ObjectPlace>{};

  /// What the file says of itself, after its latest change.
  late final PdfDictionary trailer;

  Iterable<int> get numbers => _places.keys;

  ObjectPlace? operator [](int number) => _places[number];

  /// The trailer at [offset], and where the table before it is.
  (PdfDictionary, int?) _readAt(int offset) {
    if (offset + _base >= _bytes.length) {
      throw const ReadStopped.damaged('a table of objects past the end');
    }
    final parser = PdfParser(_bytes, offset + _base);
    final PdfDictionary trailer;
    if (parser.takeWord() == 'xref') {
      trailer = _readText(parser);
      final packed = _offsetIn(trailer, 'XRefStm');
      if (packed != null) _readPacked(packed);
    } else {
      trailer = _readPacked(offset);
    }
    return (trailer, _offsetIn(trailer, 'Prev'));
  }

  static int? _offsetIn(PdfDictionary trailer, String key) =>
      switch (trailer[key]) {
        null => null,
        PdfNumber(:final value) when value >= 0 && value <= 0xFFFFFFFFFF =>
          value.toInt(),
        _ => throw ReadStopped.damaged('$key of the table of objects'),
      };

  void _set(int number, ObjectPlace place) {
    _places.putIfAbsent(number, () => place);
    if (_places.length > _maxObjects) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of objects');
    }
  }

  PdfDictionary _readText(PdfParser parser) {
    while (true) {
      parser.skipSpace();
      final sectionAt = parser.position;
      if (parser.takeWord() == 'trailer') break;
      parser.position = sectionAt;
      final first = parser.takeCount();
      final count = parser.takeCount();
      for (var i = 0; i < count; i++) {
        final offset = parser.takeCount();
        parser.takeCount();
        switch (parser.takeWord()) {
          case 'n':
            _set(first + i, PlaceInFile(offset + _base));
          case 'f':
            _set(first + i, const NoPlace());
          default:
            throw const ReadStopped.damaged('table of objects');
        }
      }
    }
    final trailer = parser.object();
    if (trailer is PdfDictionary) return trailer;
    throw const ReadStopped.damaged('no trailer');
  }

  /// A row for each object, of three numbers with a fixed count of bytes each.
  PdfDictionary _readPacked(int offset) {
    final stream = _streamAt(offset + _base);
    final dictionary = stream.dictionary;
    if (dictionary['Type'] case PdfName(value: 'XRef')) {
      final widths = _counts(dictionary['W']);
      if (widths.length < 3 || widths.any((width) => width > 8)) {
        throw const ReadStopped.damaged('widths of the table of objects');
      }
      final sections = dictionary['Index'] == null
          ? <int>[
              0,
              ..._counts(PdfArray(<PdfObject>[?dictionary['Size']])),
            ]
          : _counts(dictionary['Index']);
      if (sections.length.isOdd) {
        throw const ReadStopped.damaged('sections of the table of objects');
      }
      _readRows(_dataOf(stream), widths, sections);
      return dictionary;
    }
    throw const ReadStopped.damaged('no table of objects');
  }

  static List<int> _counts(PdfObject? object) => switch (object) {
    PdfArray(:final items) => <int>[
      for (final item in items)
        if (item case PdfNumber(
          :final int value,
        ) when value >= 0 && value <= 0xFFFFFFFFFF)
          value
        else
          throw const ReadStopped.damaged('a number of the table of objects'),
    ],
    _ => throw const ReadStopped.damaged('an array of the table of objects'),
  };

  void _readRows(Uint8List data, List<int> widths, List<int> sections) {
    final width = widths.fold(0, (sum, width) => sum + width);
    if (width == 0) throw const ReadStopped.damaged('empty table of objects');
    var at = 0;
    int take(int count) {
      var value = 0;
      for (var i = 0; i < count; i++) {
        // Not in bits, which are only 32 on the web.
        value = value * 256 + data[at++];
      }
      if (value > 0xFFFFFFFFFF) {
        throw const ReadStopped.damaged('a place past the end');
      }
      return value;
    }

    for (var s = 0; s < sections.length; s += 2) {
      for (var i = 0; i < sections[s + 1]; i++) {
        if (at + width > data.length) {
          throw const ReadStopped.damaged('table of objects cut short');
        }
        final kind = widths[0] == 0 ? 1 : take(widths[0]);
        final second = take(widths[1]);
        final third = take(widths[2]);
        for (final more in widths.skip(3)) {
          at += more;
        }
        // Other kinds are for later versions, and mean no object.
        _set(sections[s] + i, switch (kind) {
          1 => PlaceInFile(second + _base),
          2 => PlaceInStream(second, third),
          _ => const NoPlace(),
        });
      }
    }
  }
}
