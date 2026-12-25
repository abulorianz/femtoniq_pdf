import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_read_result.dart';

/// Reads the objects and the commands written in [bytes], from [position] on.
final class PdfParser {
  PdfParser(this.bytes, [this.position = 0]);

  static const int _deepest = 64;

  final Uint8List bytes;
  int position;

  /// The next object, or `null` at the end of the bytes or at a word that is
  /// not an object, such as a command. [takeWord] reads that word.
  ///
  /// With [references], `5 0 R` is read as a reference.
  PdfObject? tryObject({bool references = true, int depth = 0}) {
    if (depth > _deepest) {
      throw const ReadStopped(PdfReadError.tooLarge, 'nested too deep');
    }
    skipSpace();
    final byte = _peek();
    switch (byte) {
      case -1 || 0x5D || 0x7B || 0x7D || 0x29: // end ] { } )
        return null;
      case 0x2F:
        return PdfName(_takeName());
      case 0x28:
        return PdfString(_takeLiteralString());
      case 0x5B:
        position++;
        return PdfArray(_takeItems(references, depth));
      case 0x3C when _peek(1) == 0x3C:
        position += 2;
        return _takeDictionary(references, depth);
      case 0x3C:
        return PdfString(_takeHexString());
      case 0x3E:
        return null;
    }
    if (_isNumberStart(byte)) {
      final number = _takeNumber();
      return (references ? _tryReference(number) : null) ?? PdfNumber(number);
    }
    final start = position;
    switch (takeWord()) {
      case 'true':
        return const PdfBool(true);
      case 'false':
        return const PdfBool(false);
      case 'null':
        return const PdfNull();
    }
    position = start;
    return null;
  }

  PdfObject object({bool references = true, int depth = 0}) =>
      tryObject(references: references, depth: depth) ??
      (throw ReadStopped.damaged('no object at $position'));

  /// The next run of regular characters; empty when there is none.
  String takeWord() {
    skipSpace();
    final start = position;
    while (_isRegular(_peek())) {
      position++;
    }
    return latin1.decode(Uint8List.sublistView(bytes, start, position));
  }

  void expectWord(String word) {
    final found = takeWord();
    if (found != word) throw ReadStopped.damaged('"$word" is missing');
  }

  /// The next whole number that is not negative.
  int takeCount() {
    skipSpace();
    final object = tryObject(references: false);
    if (object case PdfNumber(
      :final int value,
    ) when value >= 0 && value <= 0xFFFFFFFFFF) {
      return value;
    }
    throw ReadStopped.damaged('no number at $position');
  }

  bool get isAtEnd {
    skipSpace();
    return position >= bytes.length;
  }

  void skipSpace() {
    while (position < bytes.length) {
      final byte = bytes[position];
      if (byte == 0x25) {
        while (position < bytes.length && !_isLineEnd(bytes[position])) {
          position++;
        }
      } else if (_isSpace(byte)) {
        position++;
      } else {
        return;
      }
    }
  }

  int _peek([int ahead = 0]) =>
      position + ahead < bytes.length ? bytes[position + ahead] : -1;

  PdfReference? _tryReference(num number) {
    if (number is! int || number < 0) return null;
    final start = position;
    skipSpace();
    final generationStart = position;
    while (_isDigit(_peek())) {
      position++;
    }
    if (position > generationStart && position - generationStart <= 5) {
      final generation = int.parse(
        latin1.decode(Uint8List.sublistView(bytes, generationStart, position)),
      );
      skipSpace();
      if (_peek() == 0x52 && !_isRegular(_peek(1))) {
        position++;
        return PdfReference(number, generation);
      }
    }
    position = start;
    return null;
  }

  num _takeNumber() {
    final start = position;
    if (_peek() == 0x2B || _peek() == 0x2D) position++;
    var points = 0;
    while (_isDigit(_peek()) || _peek() == 0x2E) {
      if (_peek() == 0x2E) points++;
      position++;
    }
    final text = latin1.decode(Uint8List.sublistView(bytes, start, position));
    final isPlain =
        points <= 1 && text.length <= 32 && text.contains(RegExp('[0-9]'));
    if (!isPlain) throw ReadStopped.damaged('bad number at $start');
    if (points == 0 && text.length <= 15) return int.parse(text);
    // `.5` and `5.` are numbers in PDF, but not in Dart.
    final sign = text.startsWith('-') ? -1.0 : 1.0;
    final digits = text.replaceFirst(RegExp('^[+-]'), '');
    return sign * double.parse('0${digits}0');
  }

  String _takeName() {
    position++;
    final out = <int>[];
    while (_isRegular(_peek())) {
      final high = _peek() == 0x23 ? _hexValue(_peek(1)) : -1;
      final low = high < 0 ? -1 : _hexValue(_peek(2));
      if (low < 0) {
        out.add(bytes[position++]);
      } else {
        out.add(high * 16 + low);
        position += 3;
      }
    }
    return latin1.decode(out);
  }

  Uint8List _takeHexString() {
    position++;
    final digits = <int>[];
    while (_peek() != 0x3E) {
      final byte = _peek();
      final value = _hexValue(byte);
      if (value >= 0) {
        digits.add(value);
      } else if (byte < 0 || !_isSpace(byte)) {
        throw ReadStopped.damaged('bad hex string at $position');
      }
      position++;
    }
    position++;
    if (digits.length.isOdd) digits.add(0);
    return Uint8List.fromList(<int>[
      for (var i = 0; i < digits.length; i += 2) digits[i] * 16 + digits[i + 1],
    ]);
  }

  Uint8List _takeLiteralString() {
    final start = position++;
    final out = BytesBuilder();
    var open = 1;
    while (true) {
      final byte = _peek();
      if (byte < 0) throw ReadStopped.damaged('open string at $start');
      position++;
      if (byte == 0x5C) {
        _takeEscape(out);
        continue;
      }
      if (byte == 0x28) open++;
      if (byte == 0x29 && --open == 0) return out.takeBytes();
      if (byte == 0x0D) {
        if (_peek() == 0x0A) position++;
        out.addByte(0x0A);
      } else {
        out.addByte(byte);
      }
    }
  }

  void _takeEscape(BytesBuilder out) {
    final byte = _peek();
    if (byte < 0) return;
    if (byte >= 0x30 && byte <= 0x37) {
      var value = 0;
      for (var i = 0; i < 3 && _peek() >= 0x30 && _peek() <= 0x37; i++) {
        value = value * 8 + bytes[position++] - 0x30;
      }
      out.addByte(value & 0xFF);
      return;
    }
    position++;
    switch (byte) {
      case 0x6E:
        out.addByte(0x0A);
      case 0x72:
        out.addByte(0x0D);
      case 0x74:
        out.addByte(0x09);
      case 0x62:
        out.addByte(0x08);
      case 0x66:
        out.addByte(0x0C);
      case 0x0D:
        if (_peek() == 0x0A) position++;
      case 0x0A:
        break;
      default:
        out.addByte(byte);
    }
  }

  List<PdfObject> _takeItems(bool references, int depth) {
    final items = <PdfObject>[];
    while (true) {
      final item = tryObject(references: references, depth: depth + 1);
      if (item != null) {
        items.add(item);
      } else if (_peek() == 0x5D) {
        position++;
        return items;
      } else {
        throw ReadStopped.damaged('open array at $position');
      }
    }
  }

  PdfDictionary _takeDictionary(bool references, int depth) {
    final entries = <String, PdfObject>{};
    while (true) {
      skipSpace();
      if (_peek() == 0x3E && _peek(1) == 0x3E) {
        position += 2;
        return PdfDictionary(entries);
      }
      if (_peek() != 0x2F) {
        throw ReadStopped.damaged('open dictionary at $position');
      }
      final key = _takeName();
      entries[key] = object(references: references, depth: depth + 1);
    }
  }

  static bool _isNumberStart(int byte) =>
      _isDigit(byte) || byte == 0x2B || byte == 0x2D || byte == 0x2E;

  static bool _isDigit(int byte) => byte >= 0x30 && byte <= 0x39;

  static bool _isLineEnd(int byte) => byte == 0x0A || byte == 0x0D;

  static bool _isSpace(int byte) =>
      byte == 0x20 ||
      byte == 0x00 ||
      byte == 0x09 ||
      byte == 0x0C ||
      _isLineEnd(byte);

  static bool _isRegular(int byte) =>
      byte >= 0 && !_isSpace(byte) && !'()<>[]{}/%'.codeUnits.contains(byte);

  static int _hexValue(int byte) => switch (byte) {
    >= 0x30 && <= 0x39 => byte - 0x30,
    >= 0x41 && <= 0x46 => byte - 0x37,
    >= 0x61 && <= 0x66 => byte - 0x57,
    _ => -1,
  };
}
