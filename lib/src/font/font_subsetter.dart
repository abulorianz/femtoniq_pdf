import 'dart:math' show max, min;
import 'dart:typed_data';

import '../errors/pdf_font_exception.dart';
import 'font_data.dart';
import 'pdf_font.dart';

/// A font that holds only the glyphs that are used.
final class FontSubset {
  const FontSubset(this.bytes, this.newIds);

  final Uint8List bytes;

  /// The number each glyph of the full font has in this one.
  final Map<SubsetGlyph, int> newIds;
}

/// A glyph of the full font, moved by [dx] and [dy].
typedef GlyphPart = ({int glyph, int dx, int dy});

/// A glyph as a file needs it: any number of [parts] drawn together, with an
/// [advance] of its own. No parts at all draw nothing.
final class SubsetGlyph {
  const SubsetGlyph(this.parts, {required this.advance});

  final List<GlyphPart> parts;
  final int advance;

  @override
  bool operator ==(Object other) {
    if (other is! SubsetGlyph ||
        other.advance != advance ||
        other.parts.length != parts.length) {
      return false;
    }
    for (var i = 0; i < parts.length; i++) {
      if (other.parts[i] != parts[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(advance, Object.hashAll(parts));
}

/// Keeps glyph 0, [glyphs], and the glyphs they are built from. Glyphs are
/// numbered in the order they are given.
FontSubset subsetFont(PdfFont font, Iterable<SubsetGlyph> glyphs) {
  final outlines = _Outlines(font);
  final newIds = <SubsetGlyph, int>{};
  final queue = <SubsetGlyph>[];
  void keep(SubsetGlyph glyph) {
    if (newIds.containsKey(glyph)) return;
    newIds[glyph] = queue.length;
    queue.add(glyph);
  }

  SubsetGlyph asInFont(int glyph) => SubsetGlyph(<GlyphPart>[
    (glyph: glyph, dx: 0, dy: 0),
  ], advance: font.advanceOf(glyph));

  keep(asInFont(0));
  glyphs.forEach(keep);
  final kept = <Uint8List>[];
  // The queue grows while the parts of composite glyphs are found.
  for (var i = 0; i < queue.length; i++) {
    final outline = switch (queue[i].parts) {
      [] => Uint8List(0),
      [(:final glyph, dx: 0, dy: 0)] => Uint8List.fromList(
        outlines.of(glyph).bytes,
      ),
      final parts => _joined(parts, outlines),
    };
    for (final at in _componentOffsets(FontData(outline))) {
      final part = outline[at] << 8 | outline[at + 1];
      if (part >= font.glyphCount) {
        throw const PdfFontException(PdfFontError.damaged, 'component glyph');
      }
      final component = asInFont(part);
      keep(component);
      final newId = newIds[component]!;
      outline[at] = newId >> 8;
      outline[at + 1] = newId & 0xFF;
    }
    kept.add(outline);
  }
  return FontSubset(_buildFile(font, queue, kept), newIds);
}

/// Finds the outline of a glyph through `loca`.
final class _Outlines {
  _Outlines(PdfFont font)
    : _isLong = font.requiredTable('head').u16(50) != 0,
      _offsets = font.requiredTable('loca'),
      _table = font.requiredTable('glyf');

  final bool _isLong;
  final FontData _offsets;
  final FontData _table;

  FontData of(int glyph) {
    final start = _offset(glyph);
    return _table.at(start, _offset(glyph + 1) - start);
  }

  int _offset(int index) =>
      _isLong ? _offsets.u32(index * 4) : _offsets.u16(index * 2) * 2;
}

/// The corner points of an outline.
typedef _Box = ({int left, int bottom, int right, int top});

/// The box around all of [parts], or `null` when they draw nothing.
_Box? _boxOf(List<GlyphPart> parts, _Outlines outlines) {
  _Box? box;
  for (final (:glyph, :dx, :dy) in parts) {
    final outline = outlines.of(glyph);
    if (outline.length == 0) continue;
    final own = (
      left: outline.i16(2) + dx,
      bottom: outline.i16(4) + dy,
      right: outline.i16(6) + dx,
      top: outline.i16(8) + dy,
    );
    box = box == null
        ? own
        : (
            left: min(box.left, own.left),
            bottom: min(box.bottom, own.bottom),
            right: max(box.right, own.right),
            top: max(box.top, own.top),
          );
  }
  return box;
}

/// An outline that draws [parts] together, each in its place.
Uint8List _joined(List<GlyphPart> parts, _Outlines outlines) {
  const argumentsAreWords = 0x0001;
  const argumentsArePlaces = 0x0002;
  const moreParts = 0x0020;
  final box = _boxOf(parts, outlines);
  if (box == null) return Uint8List(0);
  int checked(int value) => value >= -0x8000 && value <= 0x7FFF
      ? value
      : throw const PdfFontException(PdfFontError.damaged, 'glyph position');
  final drawn = <GlyphPart>[
    for (final part in parts)
      if (outlines.of(part.glyph).length > 0) part,
  ];
  final outline = ByteData(10 + drawn.length * 8)
    ..setInt16(0, -1)
    ..setInt16(2, checked(box.left))
    ..setInt16(4, checked(box.bottom))
    ..setInt16(6, checked(box.right))
    ..setInt16(8, checked(box.top));
  for (final (i, (:glyph, :dx, :dy)) in drawn.indexed) {
    final isLast = i == drawn.length - 1;
    outline
      ..setUint16(
        10 + i * 8,
        argumentsAreWords | argumentsArePlaces | (isLast ? 0 : moreParts),
      )
      ..setUint16(12 + i * 8, glyph)
      ..setInt16(14 + i * 8, checked(dx))
      ..setInt16(16 + i * 8, checked(dy));
  }
  return outline.buffer.asUint8List();
}

/// Where the glyph numbers stand in a composite outline.
List<int> _componentOffsets(FontData outline) {
  const wordArguments = 0x0001;
  const oneScale = 0x0008;
  const moreParts = 0x0020;
  const twoScales = 0x0040;
  const matrix = 0x0080;
  if (outline.length == 0 || outline.i16(0) >= 0) return const <int>[];
  final offsets = <int>[];
  var at = 10;
  int flags;
  do {
    flags = outline.u16(at);
    outline.u16(at + 2);
    offsets.add(at + 2);
    at += 4 + (flags & wordArguments != 0 ? 4 : 2);
    if (flags & oneScale != 0) {
      at += 2;
    } else if (flags & twoScales != 0) {
      at += 4;
    } else if (flags & matrix != 0) {
      at += 8;
    }
  } while (flags & moreParts != 0);
  return offsets;
}

Uint8List _buildFile(
  PdfFont font,
  List<SubsetGlyph> glyphs,
  List<Uint8List> outlines,
) {
  final locations = ByteData((glyphs.length + 1) * 4);
  final shapes = BytesBuilder(copy: false);
  final metrics = ByteData(glyphs.length * 4);
  for (final (i, glyph) in glyphs.indexed) {
    locations.setUint32(i * 4, shapes.length);
    shapes.add(outlines[i]);
    // Outlines start at multiples of four.
    shapes.add(Uint8List(-outlines[i].length & 3));
    // Drawing programs line the left side of the box up with this number.
    final bearing = switch (glyph.parts) {
      [(glyph: final only, dx: 0, dy: 0)] => font.leftBearingOf(only),
      _ when outlines[i].isEmpty => 0,
      _ => ByteData.sublistView(outlines[i]).getInt16(2),
    };
    metrics
      ..setUint16(i * 4, glyph.advance)
      ..setInt16(i * 4 + 2, bearing);
  }
  locations.setUint32(glyphs.length * 4, shapes.length);

  ByteData copyOf(String tag) =>
      Uint8List.fromList(font.requiredTable(tag).bytes).buffer.asByteData();
  final head = copyOf('head')
    ..setUint32(8, 0)
    ..setUint16(50, 1);
  final hhea = copyOf('hhea')..setUint16(34, glyphs.length);
  final maxp = copyOf('maxp')..setUint16(4, glyphs.length);
  final mostParts = glyphs.fold(0, (most, glyph) {
    final isPlain = glyph.parts.every((part) => part.dx == 0 && part.dy == 0);
    return isPlain && glyph.parts.length < 2
        ? most
        : max(most, glyph.parts.length);
  });
  if (mostParts > 0) {
    // A joined glyph is one more level of parts.
    if (maxp.lengthInBytes < 32) {
      throw const PdfFontException(PdfFontError.damaged, 'short maxp');
    }
    maxp
      ..setUint16(28, max(maxp.getUint16(28), mostParts))
      ..setUint16(30, maxp.getUint16(30) + 1);
  }

  final tables = <String, Uint8List>{
    for (final tag in const <String>['cvt ', 'fpgm'])
      if (font.table(tag) case final table?) tag: table.bytes,
    'glyf': shapes.takeBytes(),
    'head': head.buffer.asUint8List(),
    'hhea': hhea.buffer.asUint8List(),
    'hmtx': metrics.buffer.asUint8List(),
    'loca': locations.buffer.asUint8List(),
    'maxp': maxp.buffer.asUint8List(),
    if (font.table('prep') case final table?) 'prep': table.bytes,
  };
  return _joinTables(tables);
}

/// Puts [tables], which are in the order of their tags, into a font file.
Uint8List _joinTables(Map<String, Uint8List> tables) {
  final count = tables.length;
  var power = 1;
  var log = 0;
  while (power * 2 <= count) {
    power *= 2;
    log++;
  }
  final directory = ByteData(12 + count * 16)
    ..setUint32(0, 0x00010000)
    ..setUint16(4, count)
    ..setUint16(6, power * 16)
    ..setUint16(8, log)
    ..setUint16(10, (count - power) * 16);
  final body = BytesBuilder(copy: false);
  var record = 12;
  var headAt = 0;
  for (final MapEntry(key: tag, value: table) in tables.entries) {
    final offset = directory.lengthInBytes + body.length;
    if (tag == 'head') headAt = offset;
    for (var i = 0; i < 4; i++) {
      directory.setUint8(record + i, tag.codeUnitAt(i));
    }
    directory
      ..setUint32(record + 4, _checksum(table))
      ..setUint32(record + 8, offset)
      ..setUint32(record + 12, table.length);
    record += 16;
    body
      ..add(table)
      ..add(Uint8List(-table.length & 3));
  }
  final file =
      (BytesBuilder(copy: false)
            ..add(directory.buffer.asUint8List())
            ..add(body.takeBytes()))
          .takeBytes();
  final adjustment = (0xB1B0AFBA - _checksum(file)) % 0x100000000;
  file.buffer.asByteData().setUint32(headAt + 8, adjustment);
  return file;
}

int _checksum(Uint8List bytes) {
  var sum = 0;
  for (var i = 0; i < bytes.length; i += 4) {
    var word = 0;
    for (var j = 0; j < 4; j++) {
      word = word * 256 + (i + j < bytes.length ? bytes[i + j] : 0);
    }
    sum = (sum + word) % 0x100000000;
  }
  return sum;
}
