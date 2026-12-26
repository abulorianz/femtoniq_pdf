import 'dart:typed_data';

import '../compression/zlib.dart';

/// A PNG file of [dots]: 1, 2, 3 or 4 bytes each, for grey, grey with how solid
/// it is, colour, and colour with how solid it is.
Uint8List writePng(
  Uint8List dots, {
  required int width,
  required int height,
  required int channels,
}) {
  final row = width * channels;
  // Each row starts with the number of its filter, 0 for none.
  final rows = Uint8List((row + 1) * height);
  for (var y = 0; y < height; y++) {
    rows.setRange(y * (row + 1) + 1, (y + 1) * (row + 1), dots, y * row);
  }
  final out = BytesBuilder(copy: false)
    ..add(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void part(String name, Uint8List data) {
    final part = Uint8List(data.length + 12);
    final view = ByteData.sublistView(part)..setUint32(0, data.length);
    part
      ..setAll(4, name.codeUnits)
      ..setAll(8, data);
    view.setUint32(data.length + 8, crc32Of(part, 4, data.length + 8));
    out.add(part);
  }

  final head = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, const <int>[0, 4, 2, 6][channels - 1]);
  part('IHDR', head.buffer.asUint8List());
  part('IDAT', zlibCompress(rows));
  part('IEND', Uint8List(0));
  return out.takeBytes();
}
