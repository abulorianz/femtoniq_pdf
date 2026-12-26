import 'dart:convert' show utf8;
import 'dart:math';
import 'dart:typed_data';

import '../errors/pdf_code_exception.dart';
import 'qr_correction.dart';

/// How much of a QR code may be hidden or dirty for it still to be read.
enum PdfQrCorrection {
  /// About 7%.
  low(1),

  /// About 15%.
  medium(0),

  /// About 25%.
  quartile(3),

  /// About 30%. For a code with a logo over its middle.
  high(2);

  const PdfQrCorrection(this._mark);

  final int _mark;
}

/// For the package only.
extension QrCorrectionMark on PdfQrCorrection {
  /// How a code says which one it has.
  int get mark => _mark;
}

/// The bytes of a QR code, by ISO 18004: the text, and what mends it.
final class QrData {
  factory QrData(String text, PdfQrCorrection correction) {
    final _Mode mode;
    if (RegExp(r'^[0-9]+$').hasMatch(text)) {
      mode = _Mode.digits;
    } else if (text.isNotEmpty && text.split('').every(_letters.contains)) {
      mode = _Mode.letters;
    } else {
      mode = _Mode.bytes;
    }
    final bytes = utf8.encode(text);
    final length = mode == _Mode.bytes ? bytes.length : text.length;
    final bits = mode.bitsOf(length);
    for (var version = 1; version <= 40; version++) {
      final room = _dataBytes(version, correction) * 8;
      final lengthBits = mode.lengthBits(version);
      if (4 + lengthBits + bits > room) continue;
      final out = _Bits()
        ..add(mode.mark, 4)
        ..add(length, lengthBits);
      switch (mode) {
        case _Mode.digits:
          for (var i = 0; i < text.length; i += 3) {
            final part = text.substring(i, min(i + 3, text.length));
            out.add(int.parse(part), part.length * 3 + 1);
          }
        case _Mode.letters:
          for (var i = 0; i < text.length; i += 2) {
            final first = _letters.indexOf(text[i]);
            if (i + 1 < text.length) {
              out.add(first * 45 + _letters.indexOf(text[i + 1]), 11);
            } else {
              out.add(first, 6);
            }
          }
        case _Mode.bytes:
          for (final byte in bytes) {
            out.add(byte, 8);
          }
      }
      return QrData._(
        version,
        _blocksOf(out.filled(room), version, correction),
      );
    }
    throw PdfCodeException(PdfCodeError.tooLong, text);
  }

  QrData._(this.version, this.bytes);

  /// From 1 to 40: how large it is.
  final int version;
  final Uint8List bytes;

  static const String _letters =
      r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

  static int _dataBytes(int version, PdfQrCorrection correction) =>
      roomOf(version) ~/ 8 -
      _correctionBytes[correction.index][version] *
          _blocks[correction.index][version];

  /// How many dots of a code are left for its bytes.
  static int roomOf(int version) {
    var room = (16 * version + 128) * version + 64;
    if (version >= 2) {
      final marks = version ~/ 7 + 2;
      room -= (25 * marks - 10) * marks - 55;
      if (version >= 7) room -= 36;
    }
    return room;
  }

  /// Cuts [data] into blocks, adds to each what mends it, and mixes them, so
  /// that a stain takes a little of each.
  static Uint8List _blocksOf(
    Uint8List data,
    int version,
    PdfQrCorrection correction,
  ) {
    final count = _blocks[correction.index][version];
    final mending = _correctionBytes[correction.index][version];
    final all = roomOf(version) ~/ 8;
    final short = count - all % count;
    final shortLength = all ~/ count - mending;
    final blocks = <(Uint8List, Uint8List)>[];
    var at = 0;
    for (var i = 0; i < count; i++) {
      final length = shortLength + (i < short ? 0 : 1);
      final block = Uint8List.sublistView(data, at, at + length);
      at += length;
      blocks.add((block, correctionOf(block, mending)));
    }
    final mixed = BytesBuilder();
    for (var i = 0; i <= shortLength; i++) {
      for (final (block, _) in blocks) {
        if (i < block.length) mixed.addByte(block[i]);
      }
    }
    for (var i = 0; i < mending; i++) {
      for (final (_, mender) in blocks) {
        mixed.addByte(mender[i]);
      }
    }
    return mixed.takeBytes();
  }

  // By the correction (low, medium, quartile, high) and the version.
  static const List<List<int>> _correctionBytes = <List<int>>[
    <int>[
      0, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, //
      30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30,
      30, 30, 30, 30, 30,
    ],
    <int>[
      0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, //
      26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
      28, 28, 28, 28, 28,
    ],
    <int>[
      0, 13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, //
      28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30,
      30, 30, 30, 30, 30,
    ],
    <int>[
      0, 17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, //
      28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30,
      30, 30, 30, 30, 30,
    ],
  ];
  static const List<List<int>> _blocks = <List<int>>[
    <int>[
      0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, //
      10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25,
    ],
    <int>[
      0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, //
      17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45,
      47, 49,
    ],
    <int>[
      0, 1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, //
      23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62,
      65, 68,
    ],
    <int>[
      0,
      1,
      1,
      2,
      4,
      4,
      4,
      5,
      6,
      8,
      8,
      11,
      11,
      16,
      16,
      18,
      16,
      19,
      21,
      25,
      25, //
      25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74,
      77, 81,
    ],
  ];
}

/// How the letters of a text are written. The shortest that has them all is
/// taken.
enum _Mode {
  digits(1, <int>[10, 12, 14]),
  letters(2, <int>[9, 11, 13]),
  bytes(4, <int>[8, 16, 16]);

  const _Mode(this.mark, this._lengthBits);

  final int mark;
  final List<int> _lengthBits;

  int lengthBits(int version) => _lengthBits[(version + 7) ~/ 17];

  int bitsOf(int length) => switch (this) {
    digits => length ~/ 3 * 10 + const <int>[0, 4, 7][length % 3],
    letters => length ~/ 2 * 11 + length % 2 * 6,
    bytes => length * 8,
  };
}

final class _Bits {
  final List<bool> _bits = <bool>[];

  void add(int value, int count) {
    for (var bit = count - 1; bit >= 0; bit--) {
      _bits.add(value >> bit & 1 != 0);
    }
  }

  /// The bits and what fills the [room] after them.
  Uint8List filled(int room) {
    add(0, min(4, room - _bits.length));
    add(0, -_bits.length % 8);
    for (var fill = 0xEC; _bits.length < room; fill ^= 0xEC ^ 0x11) {
      add(fill, 8);
    }
    final bytes = Uint8List(room ~/ 8);
    for (final (i, bit) in _bits.indexed) {
      if (bit) bytes[i >> 3] |= 0x80 >> (i & 7);
    }
    return bytes;
  }
}
