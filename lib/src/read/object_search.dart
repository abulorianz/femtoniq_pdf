import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'object_table.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';

/// Searches a whole file for its objects, when its table cannot be trusted.
/// Later ones replace earlier ones of the same number.
final class ObjectSearch {
  ObjectSearch(this._bytes, this._maxObjects) {
    for (var at = 0; at < _bytes.length; at++) {
      if (_isWord('obj', at)) {
        _tryObject(at);
      } else if (_isWord('trailer', at)) {
        _tryTrailer(at + 7);
      }
    }
  }

  final Uint8List _bytes;
  final int _maxObjects;

  final Map<int, ObjectPlace> places = <int, ObjectPlace>{};

  /// Streams that hold other objects, in the order they come.
  final List<int> packed = <int>[];

  /// What all trailers say together, the last one first.
  PdfDictionary get trailer =>
      PdfDictionary(<String, PdfObject>{'Root': ?_catalog, ..._trailer});

  /// How much was parsed. A file can be made so that each object seems to go on
  /// to its end, which would take for ever.
  var _looked = 0;

  final Map<String, PdfObject> _trailer = <String, PdfObject>{};
  PdfReference? _catalog;

  bool _isWord(String word, int at) {
    if (at + word.length > _bytes.length) return false;
    for (var i = 0; i < word.length; i++) {
      if (_bytes[at + i] != word.codeUnitAt(i)) return false;
    }
    return true;
  }

  bool _isDigit(int at) => at >= 0 && _bytes[at] >= 0x30 && _bytes[at] <= 0x39;

  bool _isSpace(int at) =>
      at >= 0 && (_bytes[at] <= 0x20 && _bytes[at] != 0x1B);

  /// Goes back over `12 0` in front of the word `obj` at [word].
  void _tryObject(int word) {
    var at = word - 1;
    int? backOver(bool Function(int) test) {
      final from = at;
      while (test(at) && from - at < 12) {
        at--;
      }
      return at == from ? null : at + 1;
    }

    if (backOver(_isSpace) == null && !_isDigit(at)) return;
    if (backOver(_isDigit) == null) return;
    if (backOver(_isSpace) == null) return;
    final start = backOver(_isDigit);
    if (start == null) return;
    final number = PdfParser(_bytes, start).takeCount();
    places[number] = PlaceInFile(start);
    if (places.length > _maxObjects) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of objects');
    }
    packed.remove(number);
    _look(number, word + 3);
  }

  /// Some objects say what they are for.
  void _look(int number, int at) {
    final object = _objectAt(at);
    if (object is! PdfDictionary) return;
    switch (object['Type']) {
      case PdfName(value: 'Catalog'):
        _catalog = PdfReference(number);
      case PdfName(value: 'ObjStm'):
        packed.add(number);
      case PdfName(value: 'XRef'):
        _take(object);
      default:
        break;
    }
  }

  void _tryTrailer(int at) {
    final object = _objectAt(at);
    if (object is PdfDictionary) _take(object);
  }

  void _take(PdfDictionary trailer) {
    for (final key in const <String>['Root', 'Info', 'Encrypt', 'ID']) {
      if (trailer[key] case final value?) _trailer[key] = value;
    }
  }

  PdfObject? _objectAt(int at) {
    if (_looked > _bytes.length * 4 + 1024 * 1024) return null;
    final parser = PdfParser(_bytes, at);
    try {
      return parser.tryObject();
    } on ReadStopped {
      return null;
    } finally {
      _looked += parser.position - at;
    }
  }
}
