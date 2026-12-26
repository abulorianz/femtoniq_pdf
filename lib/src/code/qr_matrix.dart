import 'dart:math';
import 'dart:typed_data';

import 'qr_data.dart';

/// The dots of a QR code, by ISO 18004.
final class QrMatrix {
  factory QrMatrix(String text, PdfQrCorrection correction) {
    final data = QrData(text, correction);
    final matrix = QrMatrix._(data.version)
      .._drawMarks()
      .._drawBytes(data.bytes);
    // Of the eight masks, the one that looks least like the marks.
    var best = 0;
    var least = 1 << 30;
    for (var mask = 0; mask < 8; mask++) {
      matrix
        .._drawFormat(correction, mask)
        .._applyMask(mask);
      final penalty = matrix._penalty();
      if (penalty < least) {
        least = penalty;
        best = mask;
      }
      matrix._applyMask(mask);
    }
    return matrix
      .._drawFormat(correction, best)
      .._applyMask(best);
  }

  QrMatrix._(this._version) : size = _version * 4 + 17 {
    _dark = Uint8List(size * size);
    _isMark = Uint8List(size * size);
  }

  final int _version;

  /// How many dots it is wide and high.
  final int size;
  late final Uint8List _dark;

  /// The dots that hold no data.
  late final Uint8List _isMark;

  bool isDark(int x, int y) => _dark[y * size + x] != 0;

  void _set(int x, int y, {required bool isDark}) {
    _dark[y * size + x] = isDark ? 1 : 0;
    _isMark[y * size + x] = 1;
  }

  void _drawMarks() {
    for (var i = 0; i < size; i++) {
      _set(6, i, isDark: i.isEven);
      _set(i, 6, isDark: i.isEven);
    }
    _drawCorner(3, 3);
    _drawCorner(size - 4, 3);
    _drawCorner(3, size - 4);
    final places = _placesOfMarks();
    for (final (i, x) in places.indexed) {
      for (final (j, y) in places.indexed) {
        final last = places.length - 1;
        final isCorner =
            i == 0 && j == 0 || i == 0 && j == last || i == last && j == 0;
        if (isCorner) continue;
        for (var down = -2; down <= 2; down++) {
          for (var across = -2; across <= 2; across++) {
            _set(
              x + across,
              y + down,
              isDark: max(across.abs(), down.abs()) != 1,
            );
          }
        }
      }
    }
    _drawFormat(PdfQrCorrection.low, 0);
    _drawVersion();
  }

  void _drawCorner(int x, int y) {
    for (var down = -4; down <= 4; down++) {
      for (var across = -4; across <= 4; across++) {
        final (dx, dy) = (x + across, y + down);
        if (dx < 0 || dx >= size || dy < 0 || dy >= size) continue;
        final far = max(across.abs(), down.abs());
        _set(dx, dy, isDark: far != 2 && far != 4);
      }
    }
  }

  List<int> _placesOfMarks() {
    if (_version == 1) return const <int>[];
    final count = _version ~/ 7 + 2;
    final step = _version == 32
        ? 26
        : (_version * 4 + count * 2 + 1) ~/ (count * 2 - 2) * 2;
    return <int>[6, for (var i = count - 2; i >= 0; i--) size - 7 - i * step];
  }

  /// Says which correction and mask the code has, twice.
  void _drawFormat(PdfQrCorrection correction, int mask) {
    final data = correction.mark << 3 | mask;
    var rest = data;
    for (var i = 0; i < 10; i++) {
      rest = rest << 1 ^ (rest >> 9) * 0x537;
    }
    final bits = (data << 10 | rest) ^ 0x5412;
    bool bit(int i) => bits >> i & 1 != 0;
    for (var i = 0; i <= 5; i++) {
      _set(8, i, isDark: bit(i));
    }
    _set(8, 7, isDark: bit(6));
    _set(8, 8, isDark: bit(7));
    _set(7, 8, isDark: bit(8));
    for (var i = 9; i < 15; i++) {
      _set(14 - i, 8, isDark: bit(i));
    }
    for (var i = 0; i < 8; i++) {
      _set(size - 1 - i, 8, isDark: bit(i));
    }
    for (var i = 8; i < 15; i++) {
      _set(8, size - 15 + i, isDark: bit(i));
    }
    _set(8, size - 8, isDark: true);
  }

  void _drawVersion() {
    if (_version < 7) return;
    var rest = _version;
    for (var i = 0; i < 12; i++) {
      rest = rest << 1 ^ (rest >> 11) * 0x1F25;
    }
    final bits = _version << 12 | rest;
    for (var i = 0; i < 18; i++) {
      final isDark = bits >> i & 1 != 0;
      final (a, b) = (size - 11 + i % 3, i ~/ 3);
      _set(a, b, isDark: isDark);
      _set(b, a, isDark: isDark);
    }
  }

  /// Two dots at a time, up and down the code from its right side.
  void _drawBytes(Uint8List bytes) {
    var i = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var step = 0; step < size; step++) {
        for (var side = 0; side < 2; side++) {
          final x = right - side;
          final isUp = (right + 1) & 2 == 0;
          final y = isUp ? size - 1 - step : step;
          if (_isMark[y * size + x] != 0 || i >= bytes.length * 8) continue;
          _dark[y * size + x] = bytes[i >> 3] >> (7 - (i & 7)) & 1;
          i++;
        }
      }
    }
  }

  void _applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (_isMark[y * size + x] != 0) continue;
        final turns = switch (mask) {
          0 => (x + y) % 2 == 0,
          1 => y.isEven,
          2 => x % 3 == 0,
          3 => (x + y) % 3 == 0,
          4 => (x ~/ 3 + y ~/ 2).isEven,
          5 => x * y % 2 + x * y % 3 == 0,
          6 => (x * y % 2 + x * y % 3).isEven,
          _ => ((x + y) % 2 + x * y % 3).isEven,
        };
        if (turns) _dark[y * size + x] ^= 1;
      }
    }
  }

  /// How hard the code is to read, by the four rules of the standard.
  int _penalty() {
    var penalty = 0;
    for (final isAcross in const <bool>[true, false]) {
      for (var line = 0; line < size; line++) {
        int at(int i) =>
            isAcross ? _dark[line * size + i] : _dark[i * size + line];
        var run = 0;
        var last = -1;
        // The last eleven dots, as the marks in the corners look.
        var seen = 0;
        for (var i = 0; i < size; i++) {
          final dot = at(i);
          run = dot == last ? run + 1 : 1;
          last = dot;
          if (run == 5) penalty += 3;
          if (run > 5) penalty++;
          seen = (seen << 1 | dot) & 0x7FF;
          if (i >= 10 && (seen == 0x5D0 || seen == 0x05D)) penalty += 40;
        }
      }
    }
    var dark = 0;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final dot = _dark[y * size + x];
        dark += dot;
        if (x + 1 < size &&
            y + 1 < size &&
            dot == _dark[y * size + x + 1] &&
            dot == _dark[(y + 1) * size + x] &&
            dot == _dark[(y + 1) * size + x + 1]) {
          penalty += 3;
        }
      }
    }
    final all = size * size;
    return penalty + (dark * 20 - all * 10).abs() ~/ all * 10;
  }
}
