import 'dart:typed_data';

import '../image/png_writer.dart';
import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_picture.dart';
import 'pdf_read_result.dart';
import 'picture_colours.dart';

/// Turns a picture of a page into a file of its own. Throws only [ReadStopped].
PdfPictureFile readPicture(
  PdfFileReader file,
  PdfStream stream,
  PdfDictionary resources,
) {
  final (data, :pictureFilter, settings: _) = file.streamParts(stream);
  switch (pictureFilter) {
    case null:
      return _Dots(file, stream.dictionary, resources, data).toPng();
    case 'DCTDecode' || 'DCT':
      return PdfPictureFile(PdfPictureFormat.jpeg, data);
    case 'CCITTFaxDecode' || 'CCF' || 'JBIG2Decode':
      throw const ReadStopped.unsupported('a picture packed as a fax');
    default:
      throw const ReadStopped.unsupported('a JPEG 2000 picture');
  }
}

/// A picture as rows of numbers.
final class _Dots {
  _Dots(this._file, this._entries, this._resources, this._data) {
    // Four bytes for each dot at the end, and never more than a file may be.
    if (width < 1 || height < 1) {
      throw const ReadStopped.damaged('the size of a picture');
    }
    _file.checkSize(width * height * 4);
  }

  final PdfFileReader _file;
  final PdfDictionary _entries;
  final PdfDictionary _resources;
  final Uint8List _data;

  late final int width = _whole('Width');
  late final int height = _whole('Height');

  /// A shape that is painted in one colour, and says only where.
  late final bool _isShape = switch (_file.resolve(_entries['ImageMask'])) {
    PdfBool(:final value) => value,
    _ => false,
  };
  late final int _bits = _isShape ? 1 : _whole('BitsPerComponent');
  late final PictureColours _colours = _isShape
      ? PictureColours.grey
      : PictureColours.of(_file, _entries['ColorSpace'], _resources);

  int _whole(String key) => switch (_file.resolve(_entries[key])) {
    PdfNumber(:final int value) when value >= 0 && value <= 0xFFFFFF => value,
    _ => throw ReadStopped.damaged('$key of a picture'),
  };

  PdfPictureFile toPng() {
    final Uint8List dots;
    final int channels;
    if (_isShape) {
      // Black where it is painted, and nothing elsewhere.
      dots = Uint8List(width * height * 2);
      _eachDot((i, values) => dots[i * 2 + 1] = 255 - _grey(values[0]));
      channels = 2;
    } else {
      final solid = _solid();
      final isGrey = _colours.isGrey;
      channels = (isGrey ? 1 : 3) + (solid == null ? 0 : 1);
      dots = Uint8List(width * height * channels);
      final rgb = Uint8List(3);
      _eachDot((i, values) {
        final at = i * channels;
        _colours.write(values, rgb, 0);
        dots[at] = rgb[0];
        if (!isGrey) {
          dots[at + 1] = rgb[1];
          dots[at + 2] = rgb[2];
        }
        if (solid != null) dots[at + channels - 1] = solid[i];
      });
    }
    return PdfPictureFile(
      PdfPictureFormat.png,
      writePng(dots, width: width, height: height, channels: channels),
    );
  }

  static int _grey(double value) => (value.clamp(0, 1) * 255).round();

  /// Calls [use] with the number of each dot and what it stands for. The list is
  /// the same one each time.
  void _eachDot(void Function(int index, List<double> values) use) {
    if (!const <int>{1, 2, 4, 8, 16}.contains(_bits)) {
      throw const ReadStopped.damaged('bits of a picture');
    }
    final parts = _colours.parts;
    final most = (1 << _bits) - 1;
    final ranges = _ranges(most);
    final row = (width * parts * _bits + 7) ~/ 8;
    if (_data.length < row * height) _file.repairs.add(PdfRepair.cutData);
    int byte(int at) => at < _data.length ? _data[at] : 0;
    final values = List<double>.filled(parts, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        for (var p = 0; p < parts; p++) {
          final bit = (x * parts + p) * _bits;
          final at = y * row + (bit >> 3);
          final stored = switch (_bits) {
            8 => byte(at),
            16 => byte(at) << 8 | byte(at + 1),
            _ => byte(at) >> (8 - _bits - (bit & 7)) & most,
          };
          final from = ranges[p * 2];
          values[p] = from + stored * (ranges[p * 2 + 1] - from) / most;
        }
        use(y * width + x, values);
      }
    }
  }

  List<double> _ranges(int most) {
    final stated = _file.resolve(_entries['Decode']);
    if (stated is PdfArray && stated.items.length == _colours.parts * 2) {
      return stated.items.map(_file.number).toList();
    }
    return _colours.rangesFor(most);
  }

  /// How solid each dot is, or `null` when all of them are.
  Uint8List? _solid() {
    final soft = _file.resolve(_entries['SMask']);
    final hard = _file.resolve(_entries['Mask']);
    if (soft is PdfStream) return _fitted(soft, isShape: false);
    if (hard is PdfStream) return _fitted(hard, isShape: true);
    return hard is PdfArray ? _withoutColour(hard) : null;
  }

  /// Another picture says it, which may have another size.
  Uint8List _fitted(PdfStream stream, {required bool isShape}) {
    final (data, :pictureFilter, settings: _) = _file.streamParts(stream);
    if (pictureFilter != null) {
      throw const ReadStopped.unsupported('how clear a picture is');
    }
    final mask = _Dots(_file, stream.dictionary, _resources, data);
    if (mask._colours.parts != 1) throw const ReadStopped.damaged('a mask');
    final all = Uint8List(mask.width * mask.height);
    mask._eachDot((i, values) {
      final value = _grey(values[0]);
      // In a shape, 1 is where nothing is painted.
      all[i] = isShape ? 255 - value : value;
    });
    return Uint8List.fromList(<int>[
      for (var y = 0; y < height; y++)
        for (var x = 0; x < width; x++)
          all[y * mask.height ~/ height * mask.width + x * mask.width ~/ width],
    ]);
  }

  /// Dots of one colour, or of a range of colours, are not painted.
  Uint8List _withoutColour(PdfArray given) {
    final limits = given.items.map(_file.number).toList();
    final parts = _colours.parts;
    if (limits.length != parts * 2) throw const ReadStopped.damaged('a mask');
    final most = (1 << _bits) - 1;
    final ranges = _ranges(most);
    final solid = Uint8List(width * height);
    _eachDot((i, values) {
      for (var p = 0; p < parts; p++) {
        final span = ranges[p * 2 + 1] - ranges[p * 2];
        final stored = span == 0
            ? 0
            : (values[p] - ranges[p * 2]) / span * most;
        if (stored.round() < limits[p * 2] ||
            stored.round() > limits[p * 2 + 1]) {
          solid[i] = 255;
          return;
        }
      }
    });
    return solid;
  }
}
