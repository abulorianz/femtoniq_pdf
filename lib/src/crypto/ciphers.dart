import 'dart:typed_data';

/// RC4, which locks and unlocks in the same way.
Uint8List rc4(List<int> key, Uint8List data) {
  final box = Uint8List(256);
  for (var i = 0; i < 256; i++) {
    box[i] = i;
  }
  var j = 0;
  void swap(int a, int b) {
    final kept = box[a];
    box[a] = box[b];
    box[b] = kept;
  }

  for (var i = 0; i < 256; i++) {
    j = (j + box[i] + key[i % key.length]) & 0xFF;
    swap(i, j);
  }
  final out = Uint8List(data.length);
  var i = 0;
  j = 0;
  for (var at = 0; at < data.length; at++) {
    i = (i + 1) & 0xFF;
    j = (j + box[i]) & 0xFF;
    swap(i, j);
    out[at] = data[at] ^ box[(box[i] + box[j]) & 0xFF];
  }
  return out;
}

/// AES (FIPS 197) with a key of 16 or 32 bytes, in blocks that depend on each
/// other (CBC).
final class Aes {
  Aes(Uint8List key) : _rounds = key.length ~/ 4 + 6 {
    assert(key.length == 16 || key.length == 32, 'a key of 16 or 32 bytes');
    _keys = Uint8List(16 * (_rounds + 1))..setAll(0, key);
    var power = 1;
    for (var i = key.length; i < _keys.length; i += 4) {
      final last = _keys.sublist(i - 4, i);
      if (i % key.length == 0) {
        last.setAll(0, <int>[
          _box[last[1]] ^ power,
          _box[last[2]],
          _box[last[3]],
          _box[last[0]],
        ]);
        power = _double(power);
      } else if (key.length == 32 && i % 32 == 16) {
        for (var j = 0; j < 4; j++) {
          last[j] = _box[last[j]];
        }
      }
      for (var j = 0; j < 4; j++) {
        _keys[i + j] = _keys[i + j - key.length] ^ last[j];
      }
    }
  }

  final int _rounds;
  late final Uint8List _keys;

  static int _double(int value) =>
      (value << 1 ^ (value & 0x80 == 0 ? 0 : 0x1B)) & 0xFF;

  static int _times(int a, int b) {
    var product = 0;
    for (; b > 0; b >>= 1) {
      if (b.isOdd) product ^= a;
      a = _double(a);
    }
    return product;
  }

  /// The table that each byte is changed with, worked out from its definition.
  static final Uint8List _box = () {
    final box = Uint8List(256)..[0] = 0x63;
    var p = 1;
    var q = 1;
    do {
      // p goes through all numbers, and q is always 1 / p.
      p = p ^ _double(p);
      q ^= q << 1;
      q ^= q << 2;
      q ^= q << 4;
      q &= 0xFF;
      if (q & 0x80 != 0) q ^= 0x09;
      int turned(int by) => (q << by | q >> (8 - by)) & 0xFF;
      box[p] = q ^ turned(1) ^ turned(2) ^ turned(3) ^ turned(4) ^ 0x63;
    } while (p != 1);
    return box;
  }();

  static final Uint8List _back = () {
    final back = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      back[_box[i]] = i;
    }
    return back;
  }();

  static Uint8List _table(int factor) => Uint8List.fromList(<int>[
    for (var i = 0; i < 256; i++) _times(i, factor),
  ]);

  static final Uint8List _by9 = _table(9);
  static final Uint8List _by11 = _table(11);
  static final Uint8List _by13 = _table(13);
  static final Uint8List _by14 = _table(14);

  /// Unlocks whole blocks of [data]. What is left over at the end is left out.
  Uint8List open(Uint8List data, Uint8List start) {
    final out = Uint8List(data.length ~/ 16 * 16);
    final block = Uint8List(16);
    final moved = Uint8List(16);
    for (var at = 0; at < out.length; at += 16) {
      for (var i = 0; i < 16; i++) {
        block[i] = data[at + i] ^ _keys[_rounds * 16 + i];
      }
      for (var round = _rounds - 1; round >= 0; round--) {
        for (var i = 0; i < 16; i++) {
          // Rows move right by their number.
          moved[(i + 4 * (i & 3)) & 15] = _back[block[i]];
        }
        for (var i = 0; i < 16; i++) {
          moved[i] ^= _keys[round * 16 + i];
        }
        if (round == 0) {
          block.setAll(0, moved);
          break;
        }
        for (var i = 0; i < 16; i += 4) {
          final (a, b) = (moved[i], moved[i + 1]);
          final (c, d) = (moved[i + 2], moved[i + 3]);
          block[i] = _by14[a] ^ _by11[b] ^ _by13[c] ^ _by9[d];
          block[i + 1] = _by9[a] ^ _by14[b] ^ _by11[c] ^ _by13[d];
          block[i + 2] = _by13[a] ^ _by9[b] ^ _by14[c] ^ _by11[d];
          block[i + 3] = _by11[a] ^ _by13[b] ^ _by9[c] ^ _by14[d];
        }
      }
      for (var i = 0; i < 16; i++) {
        out[at + i] = block[i] ^ (at == 0 ? start[i] : data[at - 16 + i]);
      }
    }
    return out;
  }

  /// Locks [data], which is whole blocks.
  Uint8List lock(Uint8List data, Uint8List start) {
    final out = Uint8List(data.length);
    final block = Uint8List.fromList(start);
    final moved = Uint8List(16);
    for (var at = 0; at < data.length; at += 16) {
      for (var i = 0; i < 16; i++) {
        block[i] ^= data[at + i] ^ _keys[i];
      }
      for (var round = 1; round <= _rounds; round++) {
        for (var i = 0; i < 16; i++) {
          // Rows move left by their number.
          moved[i] = _box[block[(i + 4 * (i & 3)) & 15]];
        }
        for (var i = 0; i < 16; i += 4) {
          final all = moved[i] ^ moved[i + 1] ^ moved[i + 2] ^ moved[i + 3];
          for (var j = 0; j < 4; j++) {
            block[i + j] = round == _rounds
                ? moved[i + j]
                : moved[i + j] ^
                      all ^
                      _double(moved[i + j] ^ moved[i + (j + 1 & 3)]);
          }
        }
        for (var i = 0; i < 16; i++) {
          block[i] ^= _keys[round * 16 + i];
        }
      }
      out.setAll(at, block);
    }
    return out;
  }
}
