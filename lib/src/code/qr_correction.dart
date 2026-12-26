import 'dart:typed_data';

/// The bytes that let a scanner mend a QR code that is partly hidden (Reed and
/// Solomon, over the field of 256 numbers with the polynomial 0x11D).
Uint8List correctionOf(List<int> data, int count) {
  final divisor = _divisorOf(count);
  final rest = Uint8List(count);
  for (final byte in data) {
    final factor = byte ^ rest[0];
    rest.setRange(0, count - 1, rest, 1);
    rest[count - 1] = 0;
    for (var i = 0; i < count; i++) {
      rest[i] ^= _times(divisor[i], factor);
    }
  }
  return rest;
}

Uint8List _divisorOf(int count) {
  final divisor = Uint8List(count)..[count - 1] = 1;
  var root = 1;
  for (var i = 0; i < count; i++) {
    for (var j = 0; j < count; j++) {
      divisor[j] = _times(divisor[j], root);
      if (j + 1 < count) divisor[j] ^= divisor[j + 1];
    }
    root = _times(root, 2);
  }
  return divisor;
}

int _times(int a, int b) {
  var product = 0;
  for (var bit = 7; bit >= 0; bit--) {
    product = product << 1 ^ (product >> 7) * 0x11D;
    product ^= (b >> bit & 1) * a;
  }
  return product;
}
