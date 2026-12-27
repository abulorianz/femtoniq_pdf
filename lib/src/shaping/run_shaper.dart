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
  /// [onFault] is told of each character that cannot be drawn. Without it, the
  /// first one is thrown.
  RunShaper(
    this._font, {
    String? languageTag,
    void Function(PdfTextException)? onFault,
  }) : _languageTag = languageTag,
       _onFault = onFault,
       _definitions = GlyphDefinitions(_font.table('GDEF')),
       _substitutions = switch (_font.table('GSUB')) {
         null => null,
         final table => LayoutTable(table, extensionType: 7),
       },
       _positions = switch (_font.table('GPOS')) {
         null => null,
         final table => LayoutTable(table, extensionType: 9),
       };

  final PdfFont _font;

  /// The OpenType tag of the language, for fonts with rules of its own.
  final String? _languageTag;
  final void Function(PdfTextException)? _onFault;
  final GlyphDefinitions _definitions;
  final LayoutTable? _substitutions;
  final LayoutTable? _positions;

  // The features of each script, read when it is first used.
  final Map<String, List<_LookupUse>> _substitutionLookups =
      <String, List<_LookupUse>>{};
  final Map<String, List<int>> _positionLookups = <String, List<int>>{};

  /// Shapes [codePoints], in reading order. [indexes] are their places in the
  /// whole text, for the exceptions. [forms] are the forms that neighbours in
  /// another font ask for, when there are any.
  ///
  /// Throws a [PdfTextException] for a character that the font has no shape
  /// for, or that [rules] do not take.
  ShapedRun shape(
    List<int> codePoints,
    ScriptRules rules, {
    required double size,
    int color = 0,
    List<int>? indexes,
    List<LetterForm?>? forms,
  }) {
    final slots = _slotsOf(
      codePoints,
      rules,
      indexes,
      forms ?? rules.formsOf(codePoints),
    );
    final walker = GlyphWalker(slots, _definitions);
    _substitute(walker, rules);
    _checkMirrors(slots, rules, indexes);
    _position(walker, rules);
    return _place(
      walker,
      codePoints,
      size: size,
      color: color,
      isRightToLeft: rules.isRightToLeft,
    );
  }

  List<GlyphSlot> _slotsOf(
    List<int> codePoints,
    ScriptRules rules,
    List<int>? indexes,
    List<LetterForm?> forms,
  ) {
    final refused = <int>{};
    for (final (i, code) in codePoints.indexed) {
      if (rules.accepts(code)) continue;
      refused.add(i);
      _report(PdfTextError.unsupportedCharacter, code, indexes?[i] ?? i);
    }
    final slots = <GlyphSlot>[];
    for (final (i, code) in codePoints.indexed) {
      // Brackets and the like turn around with the direction.
      final mirrored = rules.isRightToLeft ? mirrorOf(code) : code;
      final turned = mirrored == code ? 0 : _font.glyphFor(mirrored);
      final isRefused = refused.contains(i);
      final glyph = isRefused ? 0 : (turned != 0 ? turned : _glyphFor(code));
      if (glyph == 0 && !isRefused) {
        _report(PdfTextError.missingGlyph, code, indexes?[i] ?? i);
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
          isMirrored: turned != 0,
        ),
      );
    }
    rules.orderMarks(slots);
    return slots;
  }

  void _report(PdfTextError error, int code, int index) {
    final fault = PdfTextException(error, codePoint: code, index: index);
    _onFault == null ? throw fault : _onFault(fault);
  }

  int _glyphFor(int code) {
    final glyph = _font.glyphFor(code);
    // The joiners are never drawn, so a font without them can do.
    final isJoiner = code == zeroWidthJoiner || code == zeroWidthNonJoiner;
    return glyph == 0 && isJoiner ? _font.glyphFor(0x20) : glyph;
  }

  /// A sign that should be turned around, in a font without the turned sign,
  /// must have been replaced by a rule of the font.
  void _checkMirrors(
    List<GlyphSlot> slots,
    ScriptRules rules,
    List<int>? indexes,
  ) {
    if (!rules.isRightToLeft) return;
    for (final slot in slots) {
      if (slot.isMirrored || slot.codePoints.length != 1) continue;
      if (slot.glyph == 0) continue; // Reported before.
      final code = slot.codePoints.single;
      if (mirrorOf(code) != code && slot.glyph == _font.glyphFor(code)) {
        _report(
          PdfTextError.missingGlyph,
          code,
          indexes?[slot.start] ?? slot.start,
        );
      }
    }
  }

  void _substitute(GlyphWalker walker, ScriptRules rules) {
    final table = _substitutions;
    if (table == null) return;
    final uses = _substitutionLookups[rules.tag] ??= _usesOf(table, rules);
    final substitution = Substitution(table, walker, _definitions);
    for (final use in uses) {
      substitution.apply(use.index, use.takes);
    }
  }

  /// The lookups that [rules] ask for, in the order they are run.
  List<_LookupUse> _usesOf(LayoutTable table, ScriptRules rules) {
    final features = table.featuresOf(rules.tag, languageTag: _languageTag);
    final uses = <_LookupUse>[];
    for (final stage in rules.stages) {
      final tags = <int, List<String>>{};
      for (final tag in stage) {
        for (final index in features[tag] ?? const <int>[]) {
          (tags[index] ??= <String>[]).add(tag);
        }
      }
      for (final index in tags.keys.toList()..sort()) {
        uses.add(_LookupUse(index, tags[index]!));
      }
    }
    return uses;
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
          for (final tag in positionFeatures) ...?features[tag],
        }.toList()..sort();
      }();
      lookups.forEach(
        Positioning(table, walker, isRightToLeft: rules.isRightToLeft).apply,
      );
    }
    for (final slot in walker.slots) {
      if (walker.isMark(slot)) slot.advance = 0;
    }
  }

  ShapedRun _place(
    GlyphWalker walker,
    List<int> codePoints, {
    required double size,
    required int color,
    required bool isRightToLeft,
  }) {
    final slots = walker.slots;
    final width = slots.fold(0, (sum, slot) => sum + slot.advance);
    var pen = isRightToLeft ? width : 0;
    for (final slot in slots) {
      if (isRightToLeft) pen -= slot.advance;
      slot.left = pen;
      final target = slot.anchor;
      if (target != null && target.isPlaced) {
        slot
          ..x = target.x + slot.dx
          ..y = target.y + slot.dy;
      } else {
        slot
          ..x = pen + slot.dx
          ..y = _heightOf(slot);
      }
      slot.isPlaced = true;
      if (!isRightToLeft) pen += slot.advance;
    }
    final clusters = <GlyphCluster>[];
    for (var i = 0; i < slots.length;) {
      final start = slots[i].start;
      var end = slots[i].end;
      final glyphs = <PlacedGlyph>[];
      do {
        glyphs.add(_placed(slots[i], walker));
        if (slots[i].end > end) end = slots[i].end;
        i++;
        // Marks stay with their letter.
      } while (i < slots.length &&
          (slots[i].start < end || walker.isMark(slots[i])));
      clusters.add(GlyphCluster(codePoints.sublist(start, end), glyphs));
    }
    return ShapedRun(
      clusters,
      width,
      font: _font,
      size: size,
      color: color,
      isRightToLeft: isRightToLeft,
    );
  }

  /// The height of a letter, with that of the letters it follows.
  static int _heightOf(GlyphSlot slot) {
    var height = 0;
    for (GlyphSlot? link = slot; link != null; link = link.leans) {
      height += link.dy;
    }
    return height;
  }

  PlacedGlyph _placed(GlyphSlot slot, GlyphWalker walker) {
    final isHidden = slot.isJoiner || slot.isNonJoiner;
    return PlacedGlyph(
      isHidden ? _font.glyphFor(0x20) : slot.glyph,
      slot.codePoints,
      slot.x,
      slot.y,
      left: slot.left,
      advance: slot.advance,
      isMark: isHidden || walker.isMark(slot),
    );
  }
}

/// A lookup, and the glyphs that the features which ask for it take.
final class _LookupUse {
  _LookupUse(this.index, List<String> tags)
    : _takesAll = tags.any((tag) => tag != 'rtlm' && !_forms.containsKey(tag)),
      _takesUnturned = tags.contains('rtlm'),
      _wantedForms = <LetterForm>[for (final tag in tags) ?_forms[tag]];

  static final Map<String, LetterForm> _forms = LetterForm.values.asNameMap();

  final int index;
  final bool _takesAll;

  /// Whether it is for the signs that are not turned around yet.
  final bool _takesUnturned;
  final List<LetterForm> _wantedForms;

  bool takes(GlyphSlot slot) =>
      _takesAll ||
      (_takesUnturned && !slot.isMirrored) ||
      _wantedForms.contains(slot.form);
}
