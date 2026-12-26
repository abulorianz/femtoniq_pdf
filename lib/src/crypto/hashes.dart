import 'dart:typed_data';

/// The three hashes that locked PDF files use. All sums are taken in 32 bits, so
/// that they are the same on the web.

const int _low = 0xFFFFFFFF;

/// [data], a 1, zeros, and its length in bits in the last [lengthBytes].
Uint8List _padded(List<int> data, int block, int lengthBytes, Endian order) {
  final size = (data.length + 1 + lengthBytes + block - 1) ~/ block * block;
  final out = Uint8List(size)
    ..setAll(0, data)
    ..[data.length] = 0x80;
  final view = ByteData.sublistView(out);
  final bits = data.length * 8;
  if (order == Endian.big) {
    view
      ..setUint32(size - 8, bits ~/ 0x100000000)
      ..setUint32(size - 4, bits & _low);
  } else {
    view
      ..setUint32(size - 8, bits & _low, order)
      ..setUint32(size - 4, bits ~/ 0x100000000, order);
  }
  return out;
}

const List<int> _md5Shifts = <int>[
  7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21, //
];

/// The whole parts of the sines of 1 to 64, times 2^32 (RFC 1321). Written out,
/// since a sine may differ in its last digit from platform to platform.
const List<int> _md5Sines = <int>[
  0xD76AA478, 0xE8C7B756, 0x242070DB, 0xC1BDCEEE, 0xF57C0FAF, 0x4787C62A, //
  0xA8304613, 0xFD469501, 0x698098D8, 0x8B44F7AF, 0xFFFF5BB1, 0x895CD7BE,
  0x6B901122, 0xFD987193, 0xA679438E, 0x49B40821, 0xF61E2562, 0xC040B340,
  0x265E5A51, 0xE9B6C7AA, 0xD62F105D, 0x02441453, 0xD8A1E681, 0xE7D3FBC8,
  0x21E1CDE6, 0xC33707D6, 0xF4D50D87, 0x455A14ED, 0xA9E3E905, 0xFCEFA3F8,
  0x676F02D9, 0x8D2A4C8A, 0xFFFA3942, 0x8771F681, 0x6D9D6122, 0xFDE5380C,
  0xA4BEEA44, 0x4BDECFA9, 0xF6BB4B60, 0xBEBFBC70, 0x289B7EC6, 0xEAA127FA,
  0xD4EF3085, 0x04881D05, 0xD9D4D039, 0xE6DB99E5, 0x1FA27CF8, 0xC4AC5665,
  0xF4292244, 0x432AFF97, 0xAB9423A7, 0xFC93A039, 0x655B59C3, 0x8F0CCC92,
  0xFFEFF47D, 0x85845DD1, 0x6FA87E4F, 0xFE2CE6E0, 0xA3014314, 0x4E0811A1,
  0xF7537E82, 0xBD3AF235, 0x2AD7D2BB, 0xEB86D391,
];

/// MD5 (RFC 1321).
Uint8List md5Of(List<int> data) {
  final state = Uint32List.fromList(<int>[
    0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, //
  ]);
  final view = ByteData.sublistView(_padded(data, 64, 8, Endian.little));
  for (var at = 0; at < view.lengthInBytes; at += 64) {
    var a = state[0];
    var b = state[1];
    var c = state[2];
    var d = state[3];
    for (var i = 0; i < 64; i++) {
      final (mixed, word) = switch (i >> 4) {
        0 => (b & c | ~b & _low & d, i),
        1 => (d & b | ~d & _low & c, (5 * i + 1) & 15),
        2 => (b ^ c ^ d, (3 * i + 5) & 15),
        _ => (c ^ (b | ~d & _low), 7 * i & 15),
      };
      final sum =
          (a +
              mixed +
              _md5Sines[i] +
              view.getUint32(at + word * 4, Endian.little)) &
          _low;
      final shift = _md5Shifts[(i >> 4) * 4 + (i & 3)];
      a = d;
      d = c;
      c = b;
      b = (b + ((sum << shift & _low) | sum >> (32 - shift))) & _low;
    }
    state[0] += a;
    state[1] += b;
    state[2] += c;
    state[3] += d;
  }
  final out = ByteData(16);
  for (var i = 0; i < 4; i++) {
    out.setUint32(i * 4, state[i], Endian.little);
  }
  return out.buffer.asUint8List();
}

/// The first 64 bits behind the point of the cube roots of the first 80 primes
/// (FIPS 180-4), each in two halves. SHA-256 uses the first half of 64 of them.
const List<int> _roots = <int>[
  0x428A2F98, 0xD728AE22, 0x71374491, 0x23EF65CD, 0xB5C0FBCF, 0xEC4D3B2F, //
  0xE9B5DBA5, 0x8189DBBC, 0x3956C25B, 0xF348B538, 0x59F111F1, 0xB605D019,
  0x923F82A4, 0xAF194F9B, 0xAB1C5ED5, 0xDA6D8118, 0xD807AA98, 0xA3030242,
  0x12835B01, 0x45706FBE, 0x243185BE, 0x4EE4B28C, 0x550C7DC3, 0xD5FFB4E2,
  0x72BE5D74, 0xF27B896F, 0x80DEB1FE, 0x3B1696B1, 0x9BDC06A7, 0x25C71235,
  0xC19BF174, 0xCF692694, 0xE49B69C1, 0x9EF14AD2, 0xEFBE4786, 0x384F25E3,
  0x0FC19DC6, 0x8B8CD5B5, 0x240CA1CC, 0x77AC9C65, 0x2DE92C6F, 0x592B0275,
  0x4A7484AA, 0x6EA6E483, 0x5CB0A9DC, 0xBD41FBD4, 0x76F988DA, 0x831153B5,
  0x983E5152, 0xEE66DFAB, 0xA831C66D, 0x2DB43210, 0xB00327C8, 0x98FB213F,
  0xBF597FC7, 0xBEEF0EE4, 0xC6E00BF3, 0x3DA88FC2, 0xD5A79147, 0x930AA725,
  0x06CA6351, 0xE003826F, 0x14292967, 0x0A0E6E70, 0x27B70A85, 0x46D22FFC,
  0x2E1B2138, 0x5C26C926, 0x4D2C6DFC, 0x5AC42AED, 0x53380D13, 0x9D95B3DF,
  0x650A7354, 0x8BAF63DE, 0x766A0ABB, 0x3C77B2A8, 0x81C2C92E, 0x47EDAEE6,
  0x92722C85, 0x1482353B, 0xA2BFE8A1, 0x4CF10364, 0xA81A664B, 0xBC423001,
  0xC24B8B70, 0xD0F89791, 0xC76C51A3, 0x0654BE30, 0xD192E819, 0xD6EF5218,
  0xD6990624, 0x5565A910, 0xF40E3585, 0x5771202A, 0x106AA070, 0x32BBD1B8,
  0x19A4C116, 0xB8D2D0C8, 0x1E376C08, 0x5141AB53, 0x2748774C, 0xDF8EEB99,
  0x34B0BCB5, 0xE19B48A8, 0x391C0CB3, 0xC5C95A63, 0x4ED8AA4A, 0xE3418ACB,
  0x5B9CCA4F, 0x7763E373, 0x682E6FF3, 0xD6B2B8A3, 0x748F82EE, 0x5DEFB2FC,
  0x78A5636F, 0x43172F60, 0x84C87814, 0xA1F0AB72, 0x8CC70208, 0x1A6439EC,
  0x90BEFFFA, 0x23631E28, 0xA4506CEB, 0xDE82BDE9, 0xBEF9A3F7, 0xB2C67915,
  0xC67178F2, 0xE372532B, 0xCA273ECE, 0xEA26619C, 0xD186B8C7, 0x21C0C207,
  0xEADA7DD6, 0xCDE0EB1E, 0xF57D4F7F, 0xEE6ED178, 0x06F067AA, 0x72176FBA,
  0x0A637DC5, 0xA2C898A6, 0x113F9804, 0xBEF90DAE, 0x1B710B35, 0x131C471B,
  0x28DB77F5, 0x23047D84, 0x32CAAB7B, 0x40C72493, 0x3C9EBE0A, 0x15C9BEBC,
  0x431D67C4, 0x9C100D4C, 0x4CC5D4BE, 0xCB3E42B6, 0x597F299C, 0xFC657E2A,
  0x5FCB6FAB, 0x3AD6FAEC, 0x6C44198C, 0x4A475817,
];

int _turn(int value, int by) => (value >> by | value << (32 - by)) & _low;

/// SHA-256 (FIPS 180-4).
Uint8List sha256Of(List<int> data) {
  final state = Uint32List.fromList(<int>[
    0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A, //
    0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19,
  ]);
  final view = ByteData.sublistView(_padded(data, 64, 8, Endian.big));
  final w = Uint32List(64);
  for (var at = 0; at < view.lengthInBytes; at += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(at + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _turn(w[i - 15], 7) ^ _turn(w[i - 15], 18) ^ w[i - 15] >> 3;
      final s1 = _turn(w[i - 2], 17) ^ _turn(w[i - 2], 19) ^ w[i - 2] >> 10;
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    var [a, b, c, d, e, f, g, h] = state;
    for (var i = 0; i < 64; i++) {
      final s1 = _turn(e, 6) ^ _turn(e, 11) ^ _turn(e, 25);
      final t1 = h + s1 + (e & f ^ ~e & _low & g) + _roots[i * 2] + w[i];
      final s0 = _turn(a, 2) ^ _turn(a, 13) ^ _turn(a, 22);
      final t2 = s0 + (a & b ^ a & c ^ b & c);
      h = g;
      g = f;
      f = e;
      e = (d + t1) & _low;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _low;
    }
    for (final (i, value) in <int>[a, b, c, d, e, f, g, h].indexed) {
      state[i] += value;
    }
  }
  final out = ByteData(32);
  for (var i = 0; i < 8; i++) {
    out.setUint32(i * 4, state[i]);
  }
  return out.buffer.asUint8List();
}

/// SHA-384 (FIPS 180-4).
Uint8List sha384Of(List<int> data) => Uint8List.sublistView(
  _sha512(data, const <int>[
    0xCBBB9D5D, 0xC1059ED8, 0x629A292A, 0x367CD507, 0x9159015A, 0x3070DD17, //
    0x152FECD8, 0xF70E5939, 0x67332667, 0xFFC00B31, 0x8EB44A87, 0x68581511,
    0xDB0C2E0D, 0x64F98FA7, 0x47B5481D, 0xBEFA4FA4,
  ]),
  0,
  48,
);

/// SHA-512 (FIPS 180-4).
Uint8List sha512Of(List<int> data) => _sha512(data, const <int>[
  0x6A09E667, 0xF3BCC908, 0xBB67AE85, 0x84CAA73B, 0x3C6EF372, 0xFE94F82B, //
  0xA54FF53A, 0x5F1D36F1, 0x510E527F, 0xADE682D1, 0x9B05688C, 0x2B3E6C1F,
  0x1F83D9AB, 0xFB41BD6B, 0x5BE0CD19, 0x137E2179,
]);

/// Numbers of 64 bits are two neighbours: the high half, then the low one.
Uint8List _sha512(List<int> data, List<int> start) {
  final state = Uint32List.fromList(start);
  final view = ByteData.sublistView(_padded(data, 128, 16, Endian.big));
  final w = Uint32List(160);
  final v = Uint32List(16);

  // The high half of a number turned or moved right by less than 64.
  int high(int h, int l, int by) => by < 32
      ? (h >> by | l << (32 - by)) & _low
      : by == 32
      ? l
      : (l >> (by - 32) | h << (64 - by)) & _low;
  int low(int h, int l, int by) => high(l, h, by);

  for (var at = 0; at < view.lengthInBytes; at += 128) {
    for (var i = 0; i < 32; i++) {
      w[i] = view.getUint32(at + i * 4);
    }
    for (var i = 32; i < 160; i += 2) {
      final (ah, al) = (w[i - 30], w[i - 29]);
      final (bh, bl) = (w[i - 4], w[i - 3]);
      final s0h = high(ah, al, 1) ^ high(ah, al, 8) ^ ah >> 7;
      final s0l = low(ah, al, 1) ^ low(ah, al, 8) ^ (al >> 7 | ah << 25 & _low);
      final s1h = high(bh, bl, 19) ^ high(bh, bl, 61) ^ bh >> 6;
      final s1l =
          low(bh, bl, 19) ^ low(bh, bl, 61) ^ (bl >> 6 | bh << 26 & _low);
      final sum = w[i - 31] + s0l + w[i - 13] + s1l;
      w[i + 1] = sum;
      w[i] = w[i - 32] + s0h + w[i - 14] + s1h + sum ~/ 0x100000000;
    }
    v.setAll(0, state);
    for (var i = 0; i < 160; i += 2) {
      final (ah, al) = (v[0], v[1]);
      final (eh, el) = (v[8], v[9]);
      final t1l =
          v[15] +
          (low(eh, el, 14) ^ low(eh, el, 18) ^ low(eh, el, 41)) +
          (el & v[11] ^ ~el & _low & v[13]) +
          _roots[i + 1] +
          w[i + 1];
      final t1h =
          v[14] +
          (high(eh, el, 14) ^ high(eh, el, 18) ^ high(eh, el, 41)) +
          (eh & v[10] ^ ~eh & _low & v[12]) +
          _roots[i] +
          w[i] +
          t1l ~/ 0x100000000;
      final t2l =
          (low(ah, al, 28) ^ low(ah, al, 34) ^ low(ah, al, 39)) +
          (al & v[3] ^ al & v[5] ^ v[3] & v[5]);
      final t2h =
          (high(ah, al, 28) ^ high(ah, al, 34) ^ high(ah, al, 39)) +
          (ah & v[2] ^ ah & v[4] ^ v[2] & v[4]);
      for (var j = 15; j > 1; j--) {
        v[j] = v[j - 2];
      }
      final dl = v[9] + (t1l & _low);
      v[8] = v[8] + (t1h & _low) + dl ~/ 0x100000000;
      v[9] = dl;
      final al2 = (t1l & _low) + t2l;
      v[0] = (t1h & _low) + t2h + al2 ~/ 0x100000000;
      v[1] = al2;
    }
    for (var i = 0; i < 16; i += 2) {
      final sum = state[i + 1] + v[i + 1];
      state[i] = state[i] + v[i] + sum ~/ 0x100000000;
      state[i + 1] = sum;
    }
  }
  final out = ByteData(64);
  for (var i = 0; i < 16; i++) {
    out.setUint32(i * 4, state[i]);
  }
  return out.buffer.asUint8List();
}
