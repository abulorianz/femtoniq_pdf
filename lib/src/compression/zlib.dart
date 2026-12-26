import 'dart:typed_data';

import 'package:archive/archive.dart'
    show Deflate, Inflate, OutputMemoryStream, getAdler32, getCrc32;

/// Compresses [data] in pure Dart on every platform. The native compressor of
/// `dart:io` would be faster, but it gives other bytes than the web does.
Uint8List zlibCompress(Uint8List data) {
  final checksum = getAdler32(data);
  return (BytesBuilder(copy: false)
        ..add(const <int>[0x78, 0x9C])
        ..add(Deflate(data).getBytes())
        ..add(<int>[
          checksum >> 24 & 0xFF,
          checksum >> 16 & 0xFF,
          checksum >> 8 & 0xFF,
          checksum & 0xFF,
        ]))
      .takeBytes();
}

/// The checksum that PNG files have, of [data] from [start] to [end].
int crc32Of(Uint8List data, int start, int end) =>
    getCrc32(Uint8List.sublistView(data, start, end));

/// Thrown by [zlibExpand] when the data unpacks to more than is allowed.
final class ZlibTooLarge implements Exception {
  const ZlibTooLarge();
}

/// Unpacks zlib data into at most [limit] bytes. Throws [ZlibTooLarge] as soon
/// as it goes past the limit, and a [FormatException] for broken data.
///
/// With [onDamage], data that breaks off gives what came before, after a call of
/// it.
Uint8List zlibExpand(
  Uint8List data, {
  required int limit,
  void Function()? onDamage,
}) {
  if (data.length < 2 ||
      (data.length < 6 && onDamage == null) ||
      data[0] & 0x0F != 8 ||
      data[1] & 0x20 != 0 ||
      (data[0] << 8 | data[1]) % 31 != 0) {
    throw const FormatException('not zlib data');
  }
  final output = _LimitedOutput(limit);
  Uint8List soFar(String message) {
    if (onDamage == null || output.length == 0) throw FormatException(message);
    onDamage();
    return output.getBytes();
  }

  try {
    return Inflate(Uint8List.sublistView(data, 2), output: output).getBytes();
  } on ZlibTooLarge {
    rethrow;
  } on Exception catch (error) {
    // Whatever the version of `archive` calls it.
    return soFar('broken deflate data: $error');
  } on RangeError {
    return soFar('broken deflate data');
  }
}

final class _LimitedOutput extends OutputMemoryStream {
  _LimitedOutput(this._limit);

  final int _limit;

  void _room(int more) {
    if (length + more > _limit) throw const ZlibTooLarge();
  }

  @override
  void writeByte(int value) {
    _room(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _room(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeBackReference(int distance, int count) {
    _room(count);
    super.writeBackReference(distance, count);
  }
}
