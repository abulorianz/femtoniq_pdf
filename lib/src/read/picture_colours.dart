import 'dart:math';
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_read_result.dart';

/// How the numbers of a dot become its colour.
sealed class PictureColours {
  const PictureColours(this.parts);

  /// Reads a colour space, by its name or as it is described.
  factory PictureColours.of(
    PdfFileReader file,
    PdfObject? given,
    PdfDictionary resources, [
    int depth = 0,
  ]) {
    if (depth > 4) throw const ReadStopped.damaged('colours in a circle');
    PictureColours of(PdfObject? object) =>
        PictureColours.of(file, object, resources, depth + 1);
    final space = file.resolve(given);
    if (space case PdfName(:final value)) {
      final known = _named(value);
      if (known != null) return known;
      final spaces = file.resolve(resources['ColorSpace']);
      final own = spaces is PdfDictionary ? spaces[value] : null;
      if (own != null) return of(own);
      throw ReadStopped.unsupported('the colours $value');
    }
    if (space is! PdfArray || space.items.isEmpty) {
      throw const ReadStopped.damaged('colours of a picture');
    }
    final items = space.items;
    PdfObject at(int i) => i < items.length
        ? items[i]
        : throw const ReadStopped.damaged('colours of a picture');
    final kind = file.resolve(items.first);
    switch (kind is PdfName ? kind.value : '') {
      case 'ICCBased':
        final profile = file.dictionary(at(1));
        return switch (file.number(profile['N'])) {
          1 => const _Grey(),
          3 => const _Rgb(),
          4 => const _Inks(),
          _ => throw const ReadStopped.damaged('colours of a picture'),
        };
      case 'Indexed' || 'I':
        final table = file.resolve(at(3));
        final base = of(at(1));
        if (base is _Indexed) throw const ReadStopped.damaged('colours');
        return _Indexed(
          base,
          table is PdfString ? table.bytes : file.streamData(table),
        );
      case 'Lab':
        return _Lab(file, file.dictionary(at(1)));
      case final name:
        final known = _named(name);
        if (known != null) return known;
        throw ReadStopped.unsupported('the colours $name');
    }
  }

  static PictureColours? _named(String name) => switch (name) {
    'DeviceGray' || 'G' || 'CalGray' => const _Grey(),
    'DeviceRGB' || 'RGB' || 'CalRGB' => const _Rgb(),
    'DeviceCMYK' || 'CMYK' => const _Inks(),
    _ => null,
  };

  static const PictureColours grey = _Grey();

  /// How many numbers a dot has.
  final int parts;

  bool get isGrey => false;

  /// The least and the most that each number stands for, when the picture does
  /// not say it. [most] is the largest number that is stored.
  List<double> rangesFor(int most) => <double>[
    for (var i = 0; i < parts; i++) ...<double>[0, 1],
  ];

  /// The bytes of red, green and blue of the numbers in [from], into [to].
  void write(List<double> from, Uint8List to, int at);
}

int _byte(double value) => (value.clamp(0, 1) * 255).round();

final class _Grey extends PictureColours {
  const _Grey() : super(1);

  @override
  bool get isGrey => true;

  @override
  void write(List<double> from, Uint8List to, int at) =>
      to.fillRange(at, at + 3, _byte(from[0]));
}

final class _Rgb extends PictureColours {
  const _Rgb() : super(3);

  @override
  void write(List<double> from, Uint8List to, int at) {
    for (var i = 0; i < 3; i++) {
      to[at + i] = _byte(from[i]);
    }
  }
}

/// Cyan, magenta, yellow and black.
final class _Inks extends PictureColours {
  const _Inks() : super(4);

  @override
  void write(List<double> from, Uint8List to, int at) {
    for (var i = 0; i < 3; i++) {
      to[at + i] = _byte((1 - from[i].clamp(0, 1)) * (1 - from[3].clamp(0, 1)));
    }
  }
}

/// Each number stands for one colour of a table.
final class _Indexed extends PictureColours {
  _Indexed(this._base, this._table) : super(1);

  final PictureColours _base;
  final Uint8List _table;

  @override
  List<double> rangesFor(int most) => <double>[0, most.toDouble()];

  @override
  void write(List<double> from, Uint8List to, int at) {
    final parts = _base.parts;
    final count = _table.length ~/ parts;
    if (count == 0) throw const ReadStopped.damaged('table of colours');
    final index = from[0].round().clamp(0, count - 1);
    final ranges = _base.rangesFor(255);
    _base.write(
      <double>[
        for (var i = 0; i < parts; i++)
          ranges[i * 2] +
              _table[index * parts + i] /
                  255 *
                  (ranges[i * 2 + 1] - ranges[i * 2]),
      ],
      to,
      at,
    );
  }
}

/// Colours as the eye sees them (CIE 1976).
final class _Lab extends PictureColours {
  _Lab(PdfFileReader file, PdfDictionary space)
    : _white = _numbers(file, space['WhitePoint'], <double>[0.95, 1, 1.09]),
      _range = _numbers(file, space['Range'], <double>[-100, 100, -100, 100]),
      super(3);

  final List<double> _white;
  final List<double> _range;

  static List<double> _numbers(
    PdfFileReader file,
    PdfObject? given,
    List<double> otherwise,
  ) {
    if (given == null) return otherwise;
    final numbers = file.array(given).map(file.number).toList();
    return numbers.length == otherwise.length
        ? numbers
        : throw const ReadStopped.damaged('colours of a picture');
  }

  @override
  List<double> rangesFor(int most) => <double>[0, 100, ..._range];

  @override
  void write(List<double> from, Uint8List to, int at) {
    final m = (from[0] + 16) / 116;
    double open(double v) => v >= 6 / 29 ? v * v * v : 108 / 841 * (v - 4 / 29);
    final x = _white[0] * open(m + from[1] / 500);
    final y = _white[1] * open(m);
    final z = _white[2] * open(m - from[2] / 200);
    final linear = <double>[
      3.1339 * x - 1.6169 * y - 0.4906 * z,
      -0.9785 * x + 1.9160 * y + 0.0333 * z,
      0.0720 * x - 0.2290 * y + 1.4057 * z,
    ];
    for (var i = 0; i < 3; i++) {
      final v = linear[i].clamp(0.0, 1.0);
      to[at + i] = _byte(
        v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055,
      );
    }
  }
}
