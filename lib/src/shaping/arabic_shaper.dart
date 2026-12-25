import '../errors/pdf_text_exception.dart';
import '../font/layout/glyph_definitions.dart';
import '../font/layout/layout_table.dart';
import '../font/pdf_font.dart';
import 'arabic_joining.dart';
import 'glyph_slot.dart';
import 'glyph_walker.dart';
import 'positioning.dart';
import 'shaped_line.dart';
import 'substitution.dart';

/// Lays out a line written in the Arabic script alone, right to left, with
/// the layout tables of the font. Other scripts get a shaper of their own.
final class ArabicShaper {
  ArabicShaper(this._font)
    : _definitions = GlyphDefinitions(_font.table('GDEF')),
      _substitutions = switch (_font.table('GSUB')) {
        null => null,
        final table => LayoutTable(table, extensionType: 7),
      },
      _positions = switch (_font.table('GPOS')) {
        null => null,
        final table => LayoutTable(table, extensionType: 9),
      };

  static const String _script = 'arab';

  /// The features, in the order OpenType gives them for the Arabic script.
  /// Those of one stage are applied together.
  static const List<List<String>> _stages = <List<String>>[
    <String>['ccmp', 'locl'],
    <String>['isol'],
    <String>['fina'],
    <String>['medi'],
    <String>['init'],
    <String>['rlig'],
    <String>['calt'],
    <String>['rclt', 'liga', 'clig', 'mset'],
  ];

  static const List<String> _positionFeatures = <String>[
    'curs',
    'dist',
    'kern',
    'mark',
    'mkmk',
  ];

  final PdfFont _font;
  final GlyphDefinitions _definitions;
  final LayoutTable? _substitutions;
  final LayoutTable? _positions;

  /// Throws a [PdfTextException] for a character that the font has no shape
  /// for, or that does not belong in a line of this script alone.
  ShapedLine shape(String text) {
    final typed = text.runes.toList();
    final slots = _slotsOf(typed);
    final walker = GlyphWalker(slots, _definitions);
    _substitute(walker);
    _position(walker);
    return _place(walker, typed);
  }

  List<GlyphSlot> _slotsOf(List<int> typed) {
    final types = <JoiningType>[
      for (final (i, code) in typed.indexed)
        joiningTypeOf(code) ??
            (throw PdfTextException(
              PdfTextError.unsupportedCharacter,
              codePoint: code,
              index: i,
            )),
    ];
    final forms = formsOf(types);
    final slots = <GlyphSlot>[
      for (final (i, code) in typed.indexed)
        _slot(code, i, forms[i], types[i] == JoiningType.transparent),
    ];
    _orderMarks(slots);
    return slots;
  }

  GlyphSlot _slot(int code, int index, LetterForm? form, bool isMark) {
    // The joiners are never drawn, so a font without them can do.
    final isJoiner = code == zeroWidthJoiner || code == zeroWidthNonJoiner;
    final glyph = _font.glyphFor(
      isJoiner && _font.glyphFor(code) == 0 ? 0x20 : code,
    );
    if (glyph == 0) {
      throw PdfTextException(
        PdfTextError.missingGlyph,
        codePoint: code,
        index: index,
      );
    }
    return GlyphSlot(
      glyph: glyph,
      kind: _definitions.classOfGlyph(glyph),
      codePoints: <int>[code],
      start: index,
      end: index + 1,
      form: form,
      isMark: isMark,
    );
  }

  /// Puts shadda before the vowel signs on the same letter, and the signs in
  /// one order, as fonts expect them. The text itself keeps its order.
  static void _orderMarks(List<GlyphSlot> slots) {
    const shadda = 0x0651;
    int rank(GlyphSlot slot) =>
        slot.codePoints[0] == shadda ? 0 : slot.codePoints[0];
    for (var i = 0; i < slots.length; i++) {
      if (!slots[i].isMark) continue;
      var end = i;
      while (end < slots.length && slots[end].isMark) {
        end++;
      }
      final marks = slots.sublist(i, end);
      // Insertion sort: runs are short, and equal marks keep their order.
      var isMoved = false;
      for (var j = 1; j < marks.length; j++) {
        for (var k = j; k > 0 && rank(marks[k]) < rank(marks[k - 1]); k--) {
          final mark = marks[k];
          marks[k] = marks[k - 1];
          marks[k - 1] = mark;
          isMoved = true;
        }
      }
      if (isMoved) {
        final first = slots[i].start;
        for (final mark in marks) {
          mark
            ..start = first
            ..end = first + marks.length;
        }
        slots.setRange(i, end, marks);
      }
      i = end;
    }
  }

  void _substitute(GlyphWalker walker) {
    final table = _substitutions;
    if (table == null) return;
    final features = table.featuresOf(_script);
    final substitution = Substitution(table, walker, _definitions);
    for (final stage in _stages) {
      final wanted = <int, Set<String>>{
        for (final tag in stage)
          for (final lookup in features[tag] ?? const <int>[])
            lookup: <String>{tag},
      };
      for (final index in wanted.keys.toList()..sort()) {
        final tags = wanted[index]!;
        final form = LetterForm.values.asNameMap()[tags.first];
        substitution.apply(index, (slot) => form == null || slot.form == form);
      }
    }
  }

  void _position(GlyphWalker walker) {
    for (final slot in walker.slots) {
      slot.advance = slot.isJoiner || slot.isNonJoiner
          ? 0
          : _font.advanceOf(slot.glyph);
    }
    final table = _positions;
    if (table != null) {
      final features = table.featuresOf(_script);
      final lookups = <int>{
        for (final tag in _positionFeatures) ...?features[tag],
      }.toList()..sort();
      final positioning = Positioning(table, walker);
      lookups.forEach(positioning.apply);
    }
    for (final slot in walker.slots) {
      if (walker.isMark(slot)) slot.advance = 0;
    }
  }

  ShapedLine _place(GlyphWalker walker, List<int> typed) {
    final slots = walker.slots;
    final width = slots.fold(0, (sum, slot) => sum + slot.advance);
    final origins = <GlyphSlot, (int, int)>{};
    var pen = width;
    for (final slot in slots) {
      pen -= slot.advance;
      final target = origins[slot.anchor];
      origins[slot] = target == null
          ? (pen + slot.dx, slot.dy)
          : (target.$1 + slot.dx, target.$2 + slot.dy);
    }
    final clusters = <GlyphCluster>[];
    for (var i = 0; i < slots.length;) {
      final start = slots[i].start;
      var end = slots[i].end;
      final glyphs = <PlacedGlyph>[];
      do {
        glyphs.add(_placed(slots[i], origins[slots[i]]!, walker));
        if (slots[i].end > end) end = slots[i].end;
        i++;
        // Marks stay with their letter.
      } while (i < slots.length &&
          (slots[i].start < end || walker.isMark(slots[i])));
      clusters.add(GlyphCluster(typed.sublist(start, end), glyphs));
    }
    return ShapedLine(clusters, width);
  }

  PlacedGlyph _placed(GlyphSlot slot, (int, int) origin, GlyphWalker walker) {
    final isHidden = slot.isJoiner || slot.isNonJoiner;
    return PlacedGlyph(
      isHidden ? _font.glyphFor(0x20) : slot.glyph,
      slot.codePoints,
      origin.$1,
      origin.$2,
      isMark: isHidden || walker.isMark(slot),
    );
  }
}
