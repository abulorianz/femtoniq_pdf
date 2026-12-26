import 'dart:typed_data';

import '../compression/zlib.dart';
import 'pdf_read_result.dart';

/// The settings of a filter, as they stand in `DecodeParms`.
typedef FilterSettings = ({
  int predictor,
  int columns,
  int colors,
  int bits,
  int earlyChange,
});

const FilterSettings plainSettings = (
  predictor: 1,
  columns: 1,
  colors: 1,
  bits: 8,
  earlyChange: 1,
);

/// Undoes one filter of a stream (ISO 32000-1, section 7.4), into at most
/// [limit] bytes. Throws only [ReadStopped]. With [onDamage], packed data that
/// breaks off gives what came before.
Uint8List undoFilter(
  String name,
  Uint8List data,
  FilterSettings settings, {
  required int limit,
  void Function()? onDamage,
}) {
  final output = _Output(limit);
  switch (name) {
    case 'FlateDecode' || 'Fl':
      return _undoPredictor(_inflate(data, limit, onDamage), settings);
    case 'LZWDecode' || 'LZW':
      _undoLzw(data, settings.earlyChange, output);
      return _undoPredictor(output.take(), settings);
    case 'ASCIIHexDecode' || 'AHx':
      _undoHex(data, output);
    case 'ASCII85Decode' || 'A85':
      _undoAscii85(data, output);
    case 'RunLengthDecode' || 'RL':
      _undoRunLength(data, output);
    default:
      throw ReadStopped.unsupported('the filter $name');
  }
  return output.take();
}

/// Bytes that grow up to a limit.
final class _Output {
  _Output(this._limit);

  final int _limit;
  final BytesBuilder _bytes = BytesBuilder();

  void add(int byte) {
    _checkRoom(1);
    _bytes.addByte(byte);
  }

  void addAll(Uint8List bytes) {
    _checkRoom(bytes.length);
    _bytes.add(bytes);
  }

  void _checkRoom(int more) {
    if (_bytes.length + more > _limit) {
      throw const ReadStopped(PdfReadError.tooLarge, 'unpacked size');
    }
  }

  Uint8List take() => _bytes.takeBytes();
}

Uint8List _inflate(Uint8List data, int limit, void Function()? onDamage) {
  try {
    return zlibExpand(data, limit: limit, onDamage: onDamage);
  } on ZlibTooLarge {
    throw const ReadStopped(PdfReadError.tooLarge, 'unpacked size');
  } on FormatException catch (error) {
    throw ReadStopped.damaged(error.message);
  }
}

void _undoLzw(Uint8List data, int earlyChange, _Output output) {
  const clear = 256;
  const end = 257;
  // Each code is a former one and a byte. Codes below 256 are the byte.
  final before = Uint16List(4096);
  final last = Uint8List(4096);
  final lengths = Uint16List(4096);
  for (var i = 0; i < 256; i++) {
    last[i] = i;
    lengths[i] = 1;
  }
  Uint8List textOf(int code) {
    final text = Uint8List(lengths[code]);
    for (var i = text.length - 1; i >= 0; i--) {
      text[i] = last[code];
      code = before[code];
    }
    return text;
  }

  var next = end + 1;
  var width = 9;
  var former = -1;
  var held = 0;
  var bits = 0;
  for (final byte in data) {
    held = (held << 8 | byte) & 0xFFFFFF;
    bits += 8;
    if (bits < width) continue;
    bits -= width;
    final code = held >> bits & (1 << width) - 1;
    if (code == end) return;
    if (code == clear) {
      next = end + 1;
      width = 9;
      former = -1;
      continue;
    }
    if (code > next || code == next && (former < 0 || next > 4095)) {
      throw const ReadStopped.damaged('LZW code');
    }
    if (former >= 0 && next < 4096) {
      // A code may be the one that is made right now.
      final first = textOf(code == next ? former : code).first;
      before[next] = former;
      last[next] = first;
      lengths[next] = lengths[former] + 1;
      next++;
    }
    output.addAll(textOf(code));
    former = code;
    width = switch (next + earlyChange) {
      < 512 => 9,
      < 1024 => 10,
      < 2048 => 11,
      _ => 12,
    };
  }
}

bool _isSpace(int byte) =>
    byte == 0x20 || byte == 0 || (byte >= 0x09 && byte <= 0x0D);

void _undoHex(Uint8List data, _Output output) {
  int? high;
  for (final byte in data) {
    if (_isSpace(byte)) continue;
    if (byte == 0x3E) break;
    final value = switch (byte) {
      >= 0x30 && <= 0x39 => byte - 0x30,
      >= 0x41 && <= 0x46 => byte - 0x37,
      >= 0x61 && <= 0x66 => byte - 0x57,
      _ => throw const ReadStopped.damaged('hex data'),
    };
    if (high == null) {
      high = value;
    } else {
      output.add(high << 4 | value);
      high = null;
    }
  }
  if (high != null) output.add(high << 4);
}

void _undoAscii85(Uint8List data, _Output output) {
  final group = <int>[];
  void put(int count) {
    // Not in bits, which are only 32 on the web.
    var value = 0;
    for (final digit in group) {
      value = value * 85 + digit;
    }
    if (value > 0xFFFFFFFF) throw const ReadStopped.damaged('base 85 data');
    final high = value ~/ 0x10000;
    final low = value % 0x10000;
    final bytes = <int>[high >> 8, high & 0xFF, low >> 8, low & 0xFF];
    bytes.take(count).forEach(output.add);
    group.clear();
  }

  for (final byte in data) {
    if (_isSpace(byte)) continue;
    if (byte == 0x7E) break;
    if (byte == 0x7A && group.isEmpty) {
      for (var i = 0; i < 4; i++) {
        output.add(0);
      }
    } else if (byte >= 0x21 && byte <= 0x75) {
      group.add(byte - 0x21);
      if (group.length == 5) put(4);
    } else {
      throw const ReadStopped.damaged('base 85 data');
    }
  }
  if (group.isEmpty) return;
  final count = group.length - 1;
  if (count == 0) throw const ReadStopped.damaged('base 85 data');
  while (group.length < 5) {
    group.add(84);
  }
  put(count);
}

void _undoRunLength(Uint8List data, _Output output) {
  for (var i = 0; i < data.length;) {
    final length = data[i++];
    if (length == 128) return;
    if (length < 128) {
      if (i + length + 1 > data.length) {
        throw const ReadStopped.damaged('run length data');
      }
      output.addAll(Uint8List.sublistView(data, i, i + length + 1));
      i += length + 1;
    } else {
      if (i >= data.length) throw const ReadStopped.damaged('run length data');
      output.addAll(
        Uint8List(257 - length)..fillRange(0, 257 - length, data[i++]),
      );
    }
  }
}

/// Before packing, a program may write the difference of each byte to the one
/// at its left or above it, which packs better.
Uint8List _undoPredictor(Uint8List data, FilterSettings settings) {
  final (:predictor, :columns, :colors, :bits, earlyChange: _) = settings;
  if (predictor == 1) return data;
  const sizes = <int>{1, 2, 4, 8, 16};
  if (columns < 1 ||
      columns > 0xFFFFFF ||
      colors < 1 ||
      colors > 32 ||
      !sizes.contains(bits)) {
    throw const ReadStopped.damaged('predictor');
  }
  final pixel = (colors * bits + 7) ~/ 8;
  final row = (columns * colors * bits + 7) ~/ 8;
  if (predictor == 2) return _undoTiff(data, row, colors, bits);
  if (predictor < 10 || predictor > 15) {
    throw const ReadStopped.damaged('predictor');
  }

  final count = (data.length + row) ~/ (row + 1);
  final out = Uint8List(count * row);
  for (var r = 0; r < count; r++) {
    final from = r * (row + 1);
    final to = r * row;
    final kind = data[from];
    // The last row may be cut short.
    final there = data.length - from - 1;
    for (var i = 0; i < row && i < there; i++) {
      final left = i >= pixel ? out[to + i - pixel] : 0;
      final up = r > 0 ? out[to + i - row] : 0;
      final corner = r > 0 && i >= pixel ? out[to + i - row - pixel] : 0;
      out[to + i] =
          data[from + 1 + i] +
          switch (kind) {
            0 => 0,
            1 => left,
            2 => up,
            3 => (left + up) >> 1,
            4 => _paeth(left, up, corner),
            _ => throw const ReadStopped.damaged('predictor'),
          };
    }
  }
  return out;
}

int _paeth(int left, int up, int corner) {
  final toLeft = (up - corner).abs();
  final toUp = (left - corner).abs();
  final toCorner = (left + up - 2 * corner).abs();
  if (toLeft <= toUp && toLeft <= toCorner) return left;
  return toUp <= toCorner ? up : corner;
}

Uint8List _undoTiff(Uint8List data, int row, int colors, int bits) {
  if (bits != 8) {
    throw const ReadStopped.unsupported(
      'a TIFF predictor of other than 8 bits',
    );
  }
  final out = Uint8List.fromList(data);
  for (var from = 0; from < out.length; from += row) {
    for (var i = from + colors; i < from + row && i < out.length; i++) {
      out[i] += out[i - colors];
    }
  }
  return out;
}
