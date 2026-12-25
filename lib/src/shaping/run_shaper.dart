import '../bidi/bidi_class.dart';
import '../errors/pdf_text_exception.dart';
import '../font/layout/glyph_definitions.dart';
import '../font/layout/layout_table.dart';
import '../font/pdf_font.dart';
import 'arabic_joining.dart';
import 'glyph_slot.dart';
import 'glyph_walker.dart';
import 'positioning.dart';
import 'script_rules.dart';
import 'shaped_line.dart';
import 'substitution.dart';

/// Turns text of one script and one direction into glyphs, with the layout
/// tables of the font.
final class RunShaper {
  RunShaper(this._font, {String? languageTag})
    : _languageTag = languageTag,
      _definitions = GlyphDefinitions(_font.table('GDEF')),
      _substitutions = switch (_font.table('GSUB')) {
        null => null,
        final table => LayoutTable(table, extensionType: 7),
      },
      _positions = switch (_font.table('GPOS')) {
        null => null,
        final table => LayoutTable(table, extensionType: 9),
      };

  static const List<String> _positionFeatures = <String>[
    'curs',
    'dist',
    'kern',
    'mark',
    'mkmk',
  ];

  final PdfFont _font;

  /// The OpenType tag of the language, for fonts with rules of its own.
  final String? _languageTag;
  final GlyphDefinitions _definitions;
  final LayoutTable? _substitutions;
  final LayoutTable? _positions;

  // The features of each script, read when it is first used.
  final Map<String, Map<String, List<int>>> _substitutionLookups =
      <String, Map<String, List<int>>>{};
  final Map<String, List<int>> _positionLookups = <String, List<int>>{};

  /// Shapes [codePoints], in reading order. [indexes] are their places in the
  /// whole text, for the exceptions.
  ///
  /// Throws a [PdfTextException] for a character that the font has no shape
  /// for, or that [rules] do not take.
  ShapedRun shape(
    List<int> codePoints,
    ScriptRules rules, {
    List<int>? indexes,
  }) {
    final slots = _slotsOf(codePoints, rules, indexes);
    final walker = GlyphWalker(slots, _definitions);
    _substitute(walker, rules);
    _position(walker, rules);
    return _place(walker, codePoints, isRightToLeft: rules.isRightToLeft);
  }

  List<GlyphSlot> _slotsOf(
    List<int> codePoints,
    ScriptRules rules,
    List<int>? indexes,
  ) {
    for (final (i, code) in codePoints.indexed) {
      if (!rules.accepts(code)) {
        throw PdfTextException(
          PdfTextError.unsupportedCharacter,
          codePoint: code,
          index: indexes?[i] ?? i,
        );
      }
    }
    final forms = rules.formsOf(codePoints);
    final slots = <GlyphSlot>[];
    for (final (i, code) in codePoints.indexed) {
      final glyph = _glyphFor(code, isRightToLeft: rules.isRightToLeft);
      if (glyph == 0) {
        throw PdfTextException(
          PdfTextError.missingGlyph,
          codePoint: code,
          index: indexes?[i] ?? i,
        );
      }
      slots.add(
        GlyphSlot(
          glyph: glyph,
          kind: _definitions.classOfGlyph(glyph),
          codePoints: <int>[code],
          start: i,
          end: i + 1,
          form: forms[i],
          isMark: isArabicMark(code),
        ),
      );
    }
    rules.orderMarks(slots);
    return slots;
  }

  int _glyphFor(int code, {required bool isRightToLeft}) {
    // Brackets and the like turn around with the direction.
    final glyph = _font.glyphFor(isRightToLeft ? mirrorOf(code) : code);
    // The joiners are never drawn, so a font without them can do.
    final isJoiner = code == zeroWidthJoiner || code == zeroWidthNonJoiner;
    return glyph == 0 && isJoiner ? _font.glyphFor(0x20) : glyph;
  }

  void _substitute(GlyphWalker walker, ScriptRules rules) {
    final table = _substitutions;
    if (table == null) return;
    final features = _substitutionLookups[rules.tag] ??= table.featuresOf(
      rules.tag,
      languageTag: _languageTag,
    );
    final substitution = Substitution(table, walker, _definitions);
    for (final stage in rules.stages) {
      final form = LetterForm.values.asNameMap()[stage.first];
      final lookups = <int>{for (final tag in stage) ...?features[tag]}.toList()
        ..sort();
      for (final index in lookups) {
        substitution.apply(index, (slot) => form == null || slot.form == form);
      }
    }
  }

  void _position(GlyphWalker walker, ScriptRules rules) {
    for (final slot in walker.slots) {
      slot.advance = slot.isJoiner || slot.isNonJoiner
          ? 0
          : _font.advanceOf(slot.glyph);
    }
    final table = _positions;
    if (table != null) {
      final lookups = _positionLookups[rules.tag] ??= () {
        final features = table.featuresOf(rules.tag, languageTag: _languageTag);
        return <int>{
          for (final tag in _positionFeatures) ...?features[tag],
        }.toList()..sort();
      }();
      lookups.forEach(Positioning(table, walker).apply);
    }
    for (final slot in walker.slots) {
      if (walker.isMark(slot)) slot.advance = 0;
    }
  }

  ShapedRun _place(
    GlyphWalker walker,
    List<int> codePoints, {
    required bool isRightToLeft,
  }) {
    final slots = walker.slots;
    final width = slots.fold(0, (sum, slot) => sum + slot.advance);
    final origins = <GlyphSlot, (int, int)>{};
    var pen = isRightToLeft ? width : 0;
    for (final slot in slots) {
      if (isRightToLeft) pen -= slot.advance;
      final target = origins[slot.anchor];
      origins[slot] = target == null
          ? (pen + slot.dx, slot.dy)
          : (target.$1 + slot.dx, target.$2 + slot.dy);
      if (!isRightToLeft) pen += slot.advance;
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
      clusters.add(GlyphCluster(codePoints.sublist(start, end), glyphs));
    }
    return ShapedRun(clusters, width, isRightToLeft: isRightToLeft);
  }

  PlacedGlyph _placed(GlyphSlot slot, (int, int) origin, GlyphWalker walker) {
    final isHidden = slot.isJoiner || slot.isNonJoiner;
    return PlacedGlyph(
      isHidden ? _font.glyphFor(0x20) : slot.glyph,
      slot.codePoints,
      origin.$1,
      origin.$2,
      advance: slot.advance,
      isMark: isHidden || walker.isMark(slot),
    );
  }
}
