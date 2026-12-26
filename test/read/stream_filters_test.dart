import 'dart:convert' show latin1;
import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/src/compression/zlib.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:femtoniq_pdf/src/read/stream_filters.dart';
import 'package:test/test.dart';

void main() {
  Uint8List undo(
    String name,
    List<int> data, {
    FilterSettings settings = plainSettings,
    int limit = 1 << 20,
  }) => undoFilter(name, Uint8List.fromList(data), settings, limit: limit);

  Matcher stopsWith(PdfReadError error) =>
      throwsA(isA<ReadStopped>().having((stop) => stop.error, 'error', error));

  FilterSettings predictor(
    int kind, {
    int columns = 1,
    int colors = 1,
    int bits = 8,
  }) => (
    predictor: kind,
    columns: columns,
    colors: colors,
    bits: bits,
    earlyChange: 1,
  );

  test('hex', () {
    expect(undo('ASCIIHexDecode', '48 65\n6c6C 6F7>xx'.codeUnits), <int>[
      ...'Hello'.codeUnits,
      0x70,
    ]);
    expect(
      () => undo('ASCIIHexDecode', '4x'.codeUnits),
      stopsWith(PdfReadError.damaged),
    );
  });

  test('base 85', () {
    expect(undo('ASCII85Decode', '87cUR\nD]i,"Ebo80~>'.codeUnits), <int>[
      ...'Hello World!'.codeUnits,
    ]);
    expect(undo('ASCII85Decode', 'z87cUR~>'.codeUnits), <int>[
      ...<int>[0, 0, 0, 0],
      ...'Hell'.codeUnits,
    ]);
    expect(undo('ASCII85Decode', '87~>'.codeUnits), 'H'.codeUnits);
    for (final wrong in <String>['uuuuu~>', '8~>', 'v~>', '8z~>']) {
      expect(
        () => undo('ASCII85Decode', wrong.codeUnits),
        stopsWith(PdfReadError.damaged),
        reason: wrong,
      );
    }
  });

  test('run lengths', () {
    expect(undo('RunLengthDecode', <int>[2, 1, 2, 3, 254, 9, 128, 7]), <int>[
      1, 2, 3, 9, 9, 9, //
    ]);
    expect(
      () => undo('RunLengthDecode', <int>[5, 1]),
      stopsWith(PdfReadError.damaged),
    );
  });

  test('LZW, with the example of the specification', () {
    expect(
      undo('LZWDecode', <int>[
        0x80, 0x0B, 0x60, 0x50, 0x22, 0x0C, 0x0C, 0x85, 0x01, //
      ]),
      <int>[45, 45, 45, 45, 45, 65, 45, 45, 45, 66],
    );
    expect(
      () => undo('LZWDecode', <int>[0x80, 0x7F, 0xFF, 0xFF]),
      stopsWith(PdfReadError.damaged),
    );
  });

  test('LZW with codes of every width', () {
    final random = Random(3);
    for (final early in <int>[0, 1]) {
      final data = <int>[
        for (var i = 0; i < 30000; i++) random.nextInt(i % 7 == 0 ? 256 : 4),
      ];
      expect(
        undo(
          'LZWDecode',
          _lzw(data, early),
          settings: (
            predictor: 1,
            columns: 1,
            colors: 1,
            bits: 8,
            earlyChange: early,
          ),
        ),
        data,
      );
    }
  });

  test('every PNG predictor', () {
    final random = Random(4);
    for (final (columns, colors, bits) in const <(int, int, int)>[
      (5, 1, 8),
      (7, 3, 8),
      (3, 4, 16),
      (13, 1, 1),
    ]) {
      final row = (columns * colors * bits + 7) ~/ 8;
      final rows = <List<int>>[
        for (var r = 0; r < 25; r++)
          <int>[for (var i = 0; i < row; i++) random.nextInt(256)],
      ];
      final packed = zlibCompress(
        _pngFilter(rows, (colors * bits + 7) ~/ 8, random),
      );
      expect(
        undo(
          'FlateDecode',
          packed,
          settings: predictor(15, columns: columns, colors: colors, bits: bits),
        ),
        rows.expand((row) => row),
      );
    }
  });

  test('the TIFF predictor', () {
    final packed = zlibCompress(
      Uint8List.fromList(<int>[1, 2, 3, 1, 1, 1, 250, 0, 0, 10, 0, 0]),
    );
    expect(
      undo(
        'FlateDecode',
        packed,
        settings: predictor(2, columns: 2, colors: 3),
      ),
      <int>[1, 2, 3, 2, 3, 4, 250, 0, 0, 4, 0, 0],
    );
  });

  test('settings that make no sense are damage, not a crash', () {
    final packed = zlibCompress(Uint8List(8));
    for (final settings in <FilterSettings>[
      predictor(15, columns: 0),
      predictor(15, columns: 1 << 40),
      predictor(15, colors: -1),
      predictor(15, bits: 7),
      predictor(9),
      predictor(16),
    ]) {
      expect(
        () => undo('FlateDecode', packed, settings: settings),
        stopsWith(PdfReadError.damaged),
      );
    }
  });

  test('nothing goes past the limit', () {
    final bombs = <String, List<int>>{
      'FlateDecode': zlibCompress(Uint8List(100000)),
      'LZWDecode': _lzw(Uint8List(100000), 1),
      'RunLengthDecode': <int>[
        for (var i = 0; i < 1000; i++) ...<int>[129, 0],
      ],
      'ASCII85Decode': latin1.encode('z' * 30000),
      'ASCIIHexDecode': latin1.encode('00' * 100000),
    };
    bombs.forEach((name, data) {
      expect(
        () => undo(name, data, limit: 99999),
        stopsWith(PdfReadError.tooLarge),
        reason: name,
      );
    });
  });

  test('the filters of pictures are said to be unsupported', () {
    for (final name in <String>['DCTDecode', 'JPXDecode', 'Crypt', '']) {
      expect(() => undo(name, <int>[1]), stopsWith(PdfReadError.unsupported));
    }
  });
}

/// Packs [data] as LZW does, clearing the table when it is full.
Uint8List _lzw(List<int> data, int early) {
  final out = BytesBuilder();
  var held = 0;
  var bits = 0;
  void put(int code, int width) {
    held = held << width | code;
    bits += width;
    while (bits >= 8) {
      bits -= 8;
      out.addByte(held >> bits & 0xFF);
      held &= (1 << bits) - 1;
    }
  }

  var codes = <String, int>{};
  var next = 258;
  int width() => switch (next - 1 + early) {
    < 512 => 9,
    < 1024 => 10,
    < 2048 => 11,
    _ => 12,
  };
  int codeOf(String text) =>
      text.length == 1 ? text.codeUnitAt(0) : codes[text]!;

  put(256, 9);
  var text = '';
  var isFirst = true;
  for (final byte in data) {
    final longer = text + String.fromCharCode(byte);
    if (longer.length == 1 || codes.containsKey(longer)) {
      text = longer;
      continue;
    }
    put(codeOf(text), isFirst ? 9 : width());
    isFirst = false;
    codes[longer] = next++;
    text = String.fromCharCode(byte);
    if (next == 4095) {
      put(codeOf(text), width());
      next++;
      put(256, 12);
      codes = <String, int>{};
      next = 258;
      text = '';
      isFirst = true;
    }
  }
  if (text.isNotEmpty) {
    put(codeOf(text), isFirst ? 9 : width());
    next++;
  }
  put(257, isFirst ? 9 : width());
  put(0, 7);
  return out.takeBytes();
}

/// Each row with a filter of its own, and the number of the filter before it.
Uint8List _pngFilter(List<List<int>> rows, int pixel, Random random) {
  final out = BytesBuilder();
  for (final (r, row) in rows.indexed) {
    final kind = r < 5 ? r : random.nextInt(5);
    out.addByte(kind);
    for (var i = 0; i < row.length; i++) {
      final a = i >= pixel ? row[i - pixel] : 0;
      final b = r > 0 ? rows[r - 1][i] : 0;
      final c = r > 0 && i >= pixel ? rows[r - 1][i - pixel] : 0;
      final p = a + b - c;
      final nearest =
          (p - a).abs() <= (p - b).abs() && (p - a).abs() <= (p - c).abs()
          ? a
          : (p - b).abs() <= (p - c).abs()
          ? b
          : c;
      final guess = <int>[0, a, b, (a + b) ~/ 2, nearest][kind];
      out.addByte((row[i] - guess) & 0xFF);
    }
  }
  return out.takeBytes();
}
