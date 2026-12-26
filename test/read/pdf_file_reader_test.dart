import 'dart:convert' show latin1;
import 'dart:math';
import 'dart:typed_data';

import 'package:femtoniq_pdf/src/compression/zlib.dart';
import 'package:femtoniq_pdf/src/objects/pdf_object.dart';
import 'package:femtoniq_pdf/src/read/pdf_file_reader.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_limits.dart';
import 'package:femtoniq_pdf/src/read/pdf_read_result.dart';
import 'package:test/test.dart';

/// Puts a file together, with tables of both kinds and later changes.
final class _File {
  final StringBuffer _out = StringBuffer('%PDF-1.7\n');
  final Map<int, (int, int, int)> _new = <int, (int, int, int)>{};
  int? _last;

  void object(int number, String text) {
    _new[number] = (1, _out.length, 0);
    _out.write('$number 0 obj\n$text\nendobj\n');
  }

  void delete(int number) => _new[number] = (0, 0, 1);

  void stream(int number, List<int> data, [String entries = '']) => object(
    number,
    '<</Length ${data.length} $entries>>\nstream\n'
    '${latin1.decode(data)}\nendstream',
  );

  /// [objects] together in the stream [number].
  void pack(int number, Map<int, String> objects) {
    final places = StringBuffer();
    final body = StringBuffer();
    for (final (i, MapEntry(:key, :value)) in objects.entries.indexed) {
      places.write('$key ${body.length} ');
      body.write('$value ');
      _new[key] = (2, number, i);
    }
    final data = latin1.encode('$places$body');
    stream(
      number,
      zlibCompress(data),
      '/Type /ObjStm /N ${objects.length} /First ${places.length} '
      '/Filter /FlateDecode',
    );
  }

  /// Ends the file, or a change of it, with a table as text.
  void table([String more = '']) {
    final start = _out.length;
    _out.write('xref\n');
    _new.forEach((number, place) {
      final (kind, offset, _) = place;
      _out.write(
        '$number 1\n${'$offset'.padLeft(10, '0')} 00000 '
        '${kind == 1 ? 'n' : 'f'} \n',
      );
    });
    _out.write('trailer\n<</Root 1 0 R ${_previous()} $more>>\n');
    _end(start);
  }

  /// The same, packed in the stream [number]. Without [ends], another table
  /// points to it.
  int packedTable(int number, {bool ends = true}) {
    final start = _out.length;
    _new[number] = (1, start, 0);
    final columns = <int>[1, 3, 1];
    var above = List<int>.filled(5, 0);
    final rows = BytesBuilder();
    for (final (kind, second, third) in _new.values) {
      final row = <int>[
        kind,
        second >> 16,
        second >> 8 & 0xFF,
        second & 0xFF,
        third,
      ];
      rows
        ..addByte(2)
        ..add(<int>[for (var i = 0; i < 5; i++) (row[i] - above[i]) & 0xFF]);
      above = row;
    }
    final index = _new.keys.map((number) => '$number 1').join(' ');
    final data = zlibCompress(rows.takeBytes());
    _out.write(
      '$number 0 obj\n<</Type /XRef /Root 1 0 R /Size 99 '
      '/W [${columns.join(' ')}] /Index [$index] ${_previous()} '
      '/Filter /FlateDecode /DecodeParms <</Predictor 12 /Columns 5>> '
      '/Length ${data.length}>>\nstream\n${latin1.decode(data)}\n'
      'endstream\nendobj\n',
    );
    if (ends) {
      _end(start);
    } else {
      _new.clear();
    }
    return start;
  }

  String _previous() => _last == null ? '' : '/Prev $_last';

  void _end(int start) {
    _out.write('startxref\n$start\n%%EOF\n');
    _last = start;
    _new.clear();
  }

  Uint8List get bytes => latin1.encode(_out.toString());
}

void main() {
  PdfFileReader read(Uint8List bytes, [PdfReadLimits? limits]) =>
      PdfFileReader(bytes, limits ?? PdfReadLimits());

  Object? valueOf(PdfFileReader file, int number) =>
      switch (file.resolve(PdfReference(number))) {
        PdfNumber(:final value) => value,
        PdfString(:final bytes) => latin1.decode(bytes),
        PdfNull() => null,
        final other => other.runtimeType,
      };

  Matcher stopsWith(PdfReadError error) =>
      throwsA(isA<ReadStopped>().having((stop) => stop.error, 'error', error));

  test('objects packed in a stream, with a packed table', () {
    final file = _File()
      ..object(1, '<</Pages <<>>>>')
      ..pack(5, <int, String>{2: '(two)', 3: '33', 4: '<</A 3 0 R>>'})
      ..packedTable(6);
    final reader = read(file.bytes);
    expect(valueOf(reader, 2), 'two');
    expect(valueOf(reader, 3), 33);
    expect(reader.number(reader.dictionary(const PdfReference(4))['A']), 33);
    expect(valueOf(reader, 77), isNull);
  });

  test('the latest change of an object is read, and a deleted one is not', () {
    final file = _File()
      ..object(1, '<</Pages <<>>>>')
      ..object(2, '(old)')
      ..object(3, '(gone)')
      ..object(4, '(kept)')
      ..table('/Note 1')
      ..object(2, '(new)')
      ..delete(3)
      ..table('/Note 2')
      ..pack(8, <int, String>{5: '(added)', 2: '(newest)'})
      ..packedTable(9);
    final reader = read(file.bytes);
    expect(
      <Object?>[for (var i = 2; i < 6; i++) valueOf(reader, i)],
      <Object?>['newest', null, 'kept', 'added'],
    );
  });

  test('a file with a table of each kind for the same change', () {
    final file = _File()
      ..object(1, '<</Pages <<>>>>')
      ..pack(5, <int, String>{2: '(packed)'});
    final packed = file.packedTable(6, ends: false);
    file
      ..object(1, '<</New 1 /Pages <<>>>>')
      ..delete(3)
      ..table('/XRefStm $packed');
    final reader = read(file.bytes);
    expect(valueOf(reader, 2), 'packed');
    expect(reader.dictionary(const PdfReference(1))['New'], isNotNull);
  });

  test('something before the file moves all of its places', () {
    for (final isPacked in <bool>[true, false]) {
      final file = _File()
        ..object(1, '<</Pages <<>>>>')
        ..object(2, '(two)');
      isPacked ? file.packedTable(3) : file.table();
      final bytes = Uint8List.fromList(<int>[
        ...'HTTP/1.1 200 OK\r\n\r\n'.codeUnits,
        ...file.bytes,
      ]);
      expect(valueOf(read(bytes), 2), 'two');
    }
  });

  test('filters one after another, each with its settings', () {
    final packed = zlibCompress(Uint8List.fromList(<int>[2, 7, 8, 2, 1, 1]));
    final hex = <String>[
      for (final byte in packed) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    final file = _File()
      ..object(1, '<</Pages <<>>>>')
      ..stream(
        2,
        latin1.encode('$hex>'),
        '/Filter [/ASCIIHexDecode /FlateDecode] '
        '/DecodeParms [null <</Predictor 12 /Columns 2>>]',
      )
      ..table();
    expect(read(file.bytes).streamData(const PdfReference(2)), <int>[
      7,
      8,
      8,
      9,
    ]);
  });

  test('tables that point in a circle, and other traps', () {
    final circle = latin1.decode(
      (_File()
            ..object(1, '<</Pages <<>>>>')
            ..table())
          .bytes,
    );
    final at = circle.indexOf('xref');
    // It is searched instead, and says so.
    final searched = read(
      latin1.encode(circle.replaceFirst('/Root', '/Prev $at /Root')),
    );
    expect(searched.repairs, <PdfRepair>{PdfRepair.objectTable});

    // A stream of objects that is packed in itself.
    final itself = _File()
      ..object(1, '<</Pages <<>>>>')
      ..pack(5, <int, String>{2: '1'});
    itself._new[5] = (2, 5, 0);
    itself.packedTable(6);
    final mended = read(itself.bytes);
    expect(valueOf(mended, 2), 1);
    expect(mended.repairs, <PdfRepair>{PdfRepair.objectTable});

    final many = _File()..object(1, '<</Pages <<>>>>');
    for (var i = 2; i < 40; i++) {
      many.object(i, '1');
    }
    many.packedTable(50);
    expect(
      () => read(many.bytes, PdfReadLimits(maxObjects: 20)),
      stopsWith(PdfReadError.tooLarge),
    );
  });

  test('damage in a packed file never throws anything else', () {
    final file = _File()
      ..object(1, '<</Pages <<>>>>')
      ..pack(5, <int, String>{2: '(two)', 3: '33', 4: '<</A 3 0 R>>'})
      ..packedTable(6)
      ..object(3, '(new)')
      ..table();
    final good = file.bytes;
    final random = Random(8);
    var stops = 0;
    for (var round = 0; round < 4000; round++) {
      final bytes = Uint8List.fromList(good);
      for (var i = 0; i < 1 + random.nextInt(5); i++) {
        bytes[random.nextInt(bytes.length)] = round.isEven
            ? random.nextInt(256)
            : 0x30 + random.nextInt(10);
      }
      try {
        final reader = read(bytes);
        for (var i = 0; i < 8; i++) {
          reader.resolve(PdfReference(i));
        }
      } on ReadStopped {
        stops++;
      }
    }
    expect(stops, lessThan(3999));
  });
}
