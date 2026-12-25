import 'dart:typed_data';

import '../errors/pdf_image_exception.dart';
import '../objects/pdf_object.dart';
import 'stored_image.dart';

bool isJpeg(Uint8List bytes) =>
    bytes.length > 3 &&
    bytes[0] == 0xFF &&
    bytes[1] == 0xD8 &&
    bytes[2] == 0xFF;

/// Reads the head of a JPEG file, up to where its dots begin.
StoredImage readJpeg(Uint8List bytes) {
  Never damaged(String detail) =>
      throw PdfImageException(PdfImageError.damaged, detail);

  ({int width, int height, int colours})? frame;
  var orientation = 1;
  var isAdobe = false;
  var at = 2;
  while (true) {
    // Any number of FF may stand before a marker.
    while (at < bytes.length && bytes[at] == 0xFF) {
      at++;
    }
    if (at + 3 > bytes.length) damaged('the head is cut short');
    final marker = bytes[at];
    final length = bytes[at + 1] << 8 | bytes[at + 2];
    final end = at + 1 + length;
    if (length < 2 || end > bytes.length) damaged('a part is cut short');
    final part = Uint8List.sublistView(bytes, at + 3, end);
    switch (marker) {
      case 0xC0 || 0xC1 || 0xC2:
        if (frame != null || part.length < 6) damaged('the frame');
        if (part[0] != 8) {
          throw PdfImageException(
            PdfImageError.unsupported,
            '${part[0]} bits a colour',
          );
        }
        frame = (
          height: part[1] << 8 | part[2],
          width: part[3] << 8 | part[4],
          colours: part[5],
        );
      // Tables, which share the numbers of the frames.
      case 0xC4 || 0xC8 || 0xCC:
        break;
      case >= 0xC3 && <= 0xCF:
        throw const PdfImageException(
          PdfImageError.unsupported,
          'a lossless, layered or arithmetic JPEG',
        );
      case 0xDA:
        if (frame == null) damaged('no frame before the dots');
        return _stored(bytes, frame, orientation, isAdobe: isAdobe);
      case 0xE1:
        orientation = _orientationOf(part) ?? orientation;
      case 0xEE:
        isAdobe = isAdobe || _startsWith(part, 'Adobe');
    }
    at = end;
    if (bytes[at < bytes.length ? at : at - 1] != 0xFF) damaged('no marker');
  }
}

StoredImage _stored(
  Uint8List bytes,
  ({int width, int height, int colours}) frame,
  int orientation, {
  required bool isAdobe,
}) {
  checkImageSize(frame.width, frame.height);
  final space = switch (frame.colours) {
    1 => 'DeviceGray',
    3 => 'DeviceRGB',
    4 => 'DeviceCMYK',
    _ => throw PdfImageException(
      PdfImageError.unsupported,
      '${frame.colours} colours',
    ),
  };
  return StoredImage(
    width: frame.width,
    height: frame.height,
    orientation: orientation,
    data: bytes,
    entries: <String, PdfObject>{
      'ColorSpace': PdfName(space),
      'BitsPerComponent': const PdfNumber(8),
      'Filter': const PdfName('DCTDecode'),
      // Adobe programs write the inks the other way round.
      if (frame.colours == 4 && isAdobe)
        'Decode': PdfArray(<PdfObject>[
          for (var i = 0; i < 8; i++) PdfNumber(i.isEven ? 1 : 0),
        ]),
    },
  );
}

/// The way up that a camera notes in the Exif part, `null` if it does not.
int? _orientationOf(Uint8List part) {
  const start = 6;
  if (!_startsWith(part, 'Exif\x00\x00') || part.length < start + 8) {
    return null;
  }
  final data = ByteData.sublistView(part, start);
  final order = switch (data.getUint16(0)) {
    0x4949 => Endian.little,
    0x4D4D => Endian.big,
    _ => null,
  };
  if (order == null) return null;
  final list = data.getUint32(4, order);
  if (list + 2 > data.lengthInBytes) return null;
  final count = data.getUint16(list, order);
  for (var i = 0; i < count; i++) {
    final entry = list + 2 + i * 12;
    if (entry + 12 > data.lengthInBytes) return null;
    if (data.getUint16(entry, order) == 0x0112) {
      final value = data.getUint16(entry + 8, order);
      return value >= 1 && value <= 8 ? value : null;
    }
  }
  return null;
}

bool _startsWith(Uint8List part, String text) {
  if (part.length < text.length) return false;
  for (var i = 0; i < text.length; i++) {
    if (part[i] != text.codeUnitAt(i)) return false;
  }
  return true;
}
