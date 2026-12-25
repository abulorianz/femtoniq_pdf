import 'dart:typed_data';

import '../compression/zlib.dart';
import '../errors/pdf_image_exception.dart';
import '../objects/pdf_object.dart';
import 'png_rows.dart';
import 'stored_image.dart';

const List<int> _signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

bool isPng(Uint8List bytes) {
  if (bytes.length < _signature.length) return false;
  for (final (i, byte) in _signature.indexed) {
    if (bytes[i] != byte) return false;
  }
  return true;
}

/// Reads a PNG file (W3C recommendation, third edition).
///
/// A picture with nothing see-through keeps its packed dots, which PDF can read
/// as they are. Any other is taken apart into colours and opacity.
StoredImage readPng(Uint8List bytes) {
  final parts = _PngParts.of(bytes);
  final head = parts.head;
  final Uint8List rows;
  try {
    rows = zlibExpand(parts.dots, limit: head.unpackedLength);
  } on ZlibTooLarge {
    throw _damaged('more dots than the size says');
  } on FormatException catch (error) {
    throw _damaged(error.message);
  }
  if (rows.length != head.unpackedLength) throw _damaged('dots are missing');

  final samples = readPngRows(rows, head);
  final palette = parts.palette;
  if (head.hasPalette) {
    if (palette == null) throw _damaged('no palette');
    for (final sample in samples) {
      if (sample * 3 >= palette.length) throw _damaged('a colour off the list');
    }
  }
  final split = _Split(head, samples, palette, parts.transparent);
  if (split.opacity == null && !head.isInterlaced && !head.hasAlpha) {
    return StoredImage(
      width: head.width,
      height: head.height,
      data: parts.dots,
      entries: <String, PdfObject>{
        'ColorSpace': head.hasPalette
            ? PdfArray(<PdfObject>[
                const PdfName('Indexed'),
                const PdfName('DeviceRGB'),
                PdfNumber(palette!.length ~/ 3 - 1),
                PdfString(palette),
              ])
            : PdfName(head.isGrey ? 'DeviceGray' : 'DeviceRGB'),
        'BitsPerComponent': PdfNumber(head.bits),
        'Filter': const PdfName('FlateDecode'),
        'DecodeParms': PdfDictionary(<String, PdfObject>{
          'Predictor': const PdfNumber(15),
          'Colors': PdfNumber(head.channels),
          'BitsPerComponent': PdfNumber(head.bits),
          'Columns': PdfNumber(head.width),
        }),
      },
    );
  }
  return StoredImage(
    width: head.width,
    height: head.height,
    data: split.colours,
    isPacked: false,
    opacity: split.opacity,
    entries: <String, PdfObject>{
      'ColorSpace': PdfName(head.isGrey ? 'DeviceGray' : 'DeviceRGB'),
      'BitsPerComponent': const PdfNumber(8),
    },
  );
}

PdfImageException _damaged(String detail) =>
    PdfImageException(PdfImageError.damaged, detail);

/// The parts of a PNG file that count here.
final class _PngParts {
  _PngParts(this.head, this.dots, this.palette, this.transparent);

  factory _PngParts.of(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    PngHead? head;
    Uint8List? palette;
    Uint8List? transparent;
    final dots = BytesBuilder(copy: false);
    var at = _signature.length;
    while (true) {
      if (at + 12 > bytes.length) throw _damaged('cut short');
      final length = data.getUint32(at);
      final end = at + 8 + length;
      if (end + 4 > bytes.length) throw _damaged('a part is cut short');
      final name = String.fromCharCodes(bytes, at + 4, at + 8);
      if (data.getUint32(end) != crc32Of(bytes, at + 4, end)) {
        throw _damaged('the checksum of $name');
      }
      final part = Uint8List.sublistView(bytes, at + 8, end);
      if (head == null && name != 'IHDR') throw _damaged('no head');
      switch (name) {
        case 'IHDR':
          if (head != null) throw _damaged('two heads');
          head = PngHead.of(part);
        case 'PLTE':
          if (part.isEmpty || part.length % 3 != 0 || part.length > 768) {
            throw _damaged('the palette');
          }
          palette = part;
        case 'tRNS':
          transparent = part;
        case 'IDAT':
          dots.add(part);
        case 'IEND':
          return _PngParts(head!, dots.takeBytes(), palette, transparent);
        default:
          // A part that must be known has a capital letter first.
          if (name.codeUnitAt(0) & 0x20 == 0) {
            throw PdfImageException(PdfImageError.unsupported, 'part $name');
          }
      }
      at = end + 4;
    }
  }

  final PngHead head;
  final Uint8List dots;
  final Uint8List? palette;
  final Uint8List? transparent;
}

/// The colours and the opacity of a picture, a byte for each.
final class _Split {
  _Split(this._head, this._samples, this._palette, this._transparent);

  final PngHead _head;
  final Uint16List _samples;
  final Uint8List? _palette;
  final Uint8List? _transparent;

  late final Uint8List colours = _coloursOf();

  /// `null` when all dots are solid.
  late final Uint8List? opacity = _opacityOf();

  int get _dots => _head.width * _head.height;

  /// A sample of any depth as one byte.
  int _byteOf(int sample) =>
      _head.bits == 16 ? sample >> 8 : sample * 255 ~/ ((1 << _head.bits) - 1);

  Uint8List _coloursOf() {
    final palette = _palette;
    if (_head.hasPalette) {
      final out = Uint8List(_dots * 3);
      for (var i = 0; i < _dots; i++) {
        out.setRange(i * 3, i * 3 + 3, palette!, _samples[i] * 3);
      }
      return out;
    }
    final channels = _head.channels;
    final kept = _head.isGrey ? 1 : 3;
    final out = Uint8List(_dots * kept);
    for (var i = 0; i < _dots; i++) {
      for (var j = 0; j < kept; j++) {
        out[i * kept + j] = _byteOf(_samples[i * channels + j]);
      }
    }
    return out;
  }

  Uint8List? _opacityOf() {
    final transparent = _transparent;
    final channels = _head.channels;
    final int Function(int dot) at;
    if (_head.hasAlpha) {
      at = (dot) => _byteOf(_samples[dot * channels + channels - 1]);
    } else if (transparent == null) {
      return null;
    } else if (_head.hasPalette) {
      at = (dot) =>
          _samples[dot] < transparent.length ? transparent[_samples[dot]] : 255;
    } else {
      // One colour is see-through.
      if (transparent.length != channels * 2) throw _damaged('tRNS');
      final data = ByteData.sublistView(transparent);
      final colour = <int>[
        for (var j = 0; j < channels; j++) data.getUint16(j * 2),
      ];
      at = (dot) {
        for (var j = 0; j < channels; j++) {
          if (_samples[dot * channels + j] != colour[j]) return 255;
        }
        return 0;
      };
    }
    final out = Uint8List(_dots);
    var isSolid = true;
    for (var i = 0; i < _dots; i++) {
      out[i] = at(i);
      if (out[i] != 255) isSolid = false;
    }
    return isSolid ? null : out;
  }
}
