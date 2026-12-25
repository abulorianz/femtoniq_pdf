import 'dart:typed_data';

import '../errors/pdf_image_exception.dart';
import 'stored_image.dart';

/// What the first part of a PNG file says of its dots.
final class PngHead {
  PngHead._(
    this.width,
    this.height,
    this.bits,
    this._kind, {
    required this.isInterlaced,
  });

  factory PngHead.of(Uint8List part) {
    if (part.length != 13) {
      throw const PdfImageException(PdfImageError.damaged, 'the head');
    }
    final data = ByteData.sublistView(part);
    final width = data.getUint32(0);
    final height = data.getUint32(4);
    checkImageSize(width, height);
    final [bits, kind, packing, filtering, interlacing] = part.sublist(8);
    final depths = switch (kind) {
      _grey => const <int>[1, 2, 4, 8, 16],
      _palette => const <int>[1, 2, 4, 8],
      _colour || _greyAlpha || _colourAlpha => const <int>[8, 16],
      _ => const <int>[],
    };
    if (!depths.contains(bits) ||
        packing != 0 ||
        filtering != 0 ||
        interlacing > 1) {
      throw const PdfImageException(PdfImageError.damaged, 'kind of dots');
    }
    return PngHead._(width, height, bits, kind, isInterlaced: interlacing == 1);
  }

  static const int _grey = 0;
  static const int _colour = 2;
  static const int _palette = 3;
  static const int _greyAlpha = 4;
  static const int _colourAlpha = 6;

  final int width;
  final int height;

  /// Bits for each sample.
  final int bits;
  final int _kind;
  final bool isInterlaced;

  bool get hasPalette => _kind == _palette;
  bool get hasAlpha => _kind == _greyAlpha || _kind == _colourAlpha;
  bool get isGrey => _kind == _grey || _kind == _greyAlpha;

  /// Samples for each dot.
  int get channels => switch (_kind) {
    _greyAlpha => 2,
    _colour => 3,
    _colourAlpha => 4,
    _ => 1,
  };

  /// The grids the dots are written in, one after the other: where each starts
  /// and how far apart its dots are.
  List<PngPass> get passes {
    if (!isInterlaced) return <PngPass>[PngPass(this, 0, 0, 1, 1)];
    return <PngPass>[
      for (final (x, y, dx, dy) in const <(int, int, int, int)>[
        (0, 0, 8, 8),
        (4, 0, 8, 8),
        (0, 4, 4, 8),
        (2, 0, 4, 4),
        (0, 2, 2, 4),
        (1, 0, 2, 2),
        (0, 1, 1, 2),
      ])
        if (x < width && y < height) PngPass(this, x, y, dx, dy),
    ];
  }

  /// The bytes of all rows, each with the one that says how it is filtered.
  int get unpackedLength =>
      passes.fold(0, (sum, pass) => sum + pass.rows * (pass.rowLength + 1));
}

final class PngPass {
  PngPass(PngHead head, this.x, this.y, this.dx, this.dy)
    : columns = (head.width - x + dx - 1) ~/ dx,
      rows = (head.height - y + dy - 1) ~/ dy,
      rowLength =
          (((head.width - x + dx - 1) ~/ dx) * head.channels * head.bits + 7) ~/
          8;

  final int x;
  final int y;
  final int dx;
  final int dy;
  final int columns;
  final int rows;

  /// In bytes.
  final int rowLength;
}

/// Undoes the filters and the interlacing of [data], and gives the samples of
/// each dot, row by row. [data] is [PngHead.unpackedLength] long.
Uint16List readPngRows(Uint8List data, PngHead head) {
  final channels = head.channels;
  final samples = Uint16List(head.width * head.height * channels);
  final step = (channels * head.bits + 7) ~/ 8;
  var at = 0;
  for (final pass in head.passes) {
    var above = Uint8List(pass.rowLength);
    for (var row = 0; row < pass.rows; row++) {
      final line = Uint8List.sublistView(data, at + 1, at + 1 + pass.rowLength);
      _unfilter(data[at], line, above, step);
      at += pass.rowLength + 1;
      above = line;

      final start = (pass.y + row * pass.dy) * head.width + pass.x;
      for (var i = 0; i < pass.columns; i++) {
        final to = (start + i * pass.dx) * channels;
        for (var j = 0; j < channels; j++) {
          samples[to + j] = _sampleAt(line, i * channels + j, head.bits);
        }
      }
    }
  }
  return samples;
}

int _sampleAt(Uint8List line, int index, int bits) {
  if (bits == 8) return line[index];
  if (bits == 16) return line[index * 2] << 8 | line[index * 2 + 1];
  final bit = index * bits;
  return line[bit >> 3] >> (8 - bits - (bit & 7)) & ((1 << bits) - 1);
}

/// Each byte was written as its distance from a guess, made from the bytes a
/// dot to the left and in the row [above].
void _unfilter(int filter, Uint8List line, Uint8List above, int step) {
  int left(int i) => i >= step ? line[i - step] : 0;
  int corner(int i) => i >= step ? above[i - step] : 0;
  final int Function(int i) guess;
  switch (filter) {
    case 0:
      return;
    case 1:
      guess = left;
    case 2:
      guess = (i) => above[i];
    case 3:
      guess = (i) => (left(i) + above[i]) >> 1;
    case 4:
      guess = (i) {
        final a = left(i);
        final b = above[i];
        final c = corner(i);
        final toA = (b - c).abs();
        final toB = (a - c).abs();
        final toC = (a + b - 2 * c).abs();
        if (toA <= toB && toA <= toC) return a;
        return toB <= toC ? b : c;
      };
    default:
      throw PdfImageException(PdfImageError.damaged, 'filter $filter');
  }
  for (var i = 0; i < line.length; i++) {
    line[i] = line[i] + guess(i);
  }
}
