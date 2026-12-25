import '../../errors/pdf_font_exception.dart';
import '../font_data.dart';
import 'glyph_sets.dart';

/// One lookup of a `GSUB` or `GPOS` table: subtables of one kind, tried in
/// order at each glyph.
final class Lookup {
  Lookup(
    this.type,
    this.flags,
    this.markSet,
    this.subtables, {
    int? contextType,
  }) : _contextType = contextType;

  final int type;

  /// The type of the plain contexts in the table of this lookup. The chained
  /// ones are the next, and the types before it all name first the glyphs that
  /// they change. Without it, nothing is known of the subtables.
  final int? _contextType;

  final Map<int, bool> _starts = <int, bool>{};
  final int flags;

  /// The mark set of the `useMarkFilteringSet` flag, or -1.
  final int markSet;
  final List<FontData> subtables;

  /// Whether a subtable may do something at [glyph]. Most lookups have nothing
  /// for most glyphs, and need not be tried there again and again.
  bool mayStartAt(int glyph) =>
      _starts[glyph] ??= subtables.any((it) => _covers(it, glyph));

  bool _covers(FontData subtable, int glyph) {
    final contextType = _contextType;
    if (contextType == null || type > contextType + 1) return true;
    var at = 2;
    final format = type >= contextType ? subtable.u16(0) : 0;
    // Whoever reads the rule says what is wrong with it.
    if (format > 3) return true;
    if (format == 3) {
      // This format has a set for each place, and that of [glyph] comes after
      // those before it.
      final isChained = type > contextType;
      final countAt = isChained ? 4 + subtable.u16(2) * 2 : 2;
      if (subtable.u16(countAt) == 0) return false;
      at = countAt + (isChained ? 2 : 4);
    }
    return coverageIndex(subtable.at(subtable.u16(at)), glyph) >= 0;
  }
}

/// The part that `GSUB` and `GPOS` share: scripts, features and lookups.
final class LayoutTable {
  LayoutTable(this._table, {required int extensionType})
    : _extensionType = extensionType,
      _features = _table.at(_table.u16(6)),
      _lookups = _table.at(_table.u16(8));

  static const int _useMarkSet = 0x0010;
  static const int _noRequiredFeature = 0xFFFF;

  final FontData _table;
  final int _extensionType;
  final FontData _features;
  final FontData _lookups;
  final Map<int, Lookup> _parsed = <int, Lookup>{};

  /// The lookups of each feature of [script], or of the font's default script
  /// when it does not name [script]. A [languageTag] the font has rules for
  /// brings its own features.
  Map<String, List<int>> featuresOf(String script, {String? languageTag}) {
    final language = _languageSystem(script, languageTag);
    if (language == null) return const <String, List<int>>{};
    final indexes = <int>[
      if (language.u16(2) != _noRequiredFeature) language.u16(2),
      for (var i = 0; i < language.u16(4); i++) language.u16(6 + i * 2),
    ];
    final found = <String, List<int>>{};
    for (final index in indexes) {
      if (index >= _features.u16(0)) {
        throw const PdfFontException(PdfFontError.damaged, 'feature index');
      }
      final record = 2 + index * 6;
      final feature = _features.at(_features.u16(record + 4));
      (found[_features.tag(record)] ??= <int>[]).addAll(<int>[
        for (var i = 0; i < feature.u16(2); i++) feature.u16(4 + i * 2),
      ]);
    }
    return found;
  }

  Lookup lookup(int index) => _parsed[index] ??= _parse(index);

  FontData? _languageSystem(String script, String? languageTag) {
    final scripts = _table.at(_table.u16(4));
    FontData? chosen;
    for (var i = 0; i < scripts.u16(0); i++) {
      final tag = scripts.tag(2 + i * 6);
      if (tag != script && tag != 'DFLT') continue;
      chosen = scripts.at(scripts.u16(2 + i * 6 + 4));
      if (tag == script) break;
    }
    if (chosen == null) return null;
    for (var i = 0; i < chosen.u16(2); i++) {
      if (chosen.tag(4 + i * 6) == languageTag) {
        return chosen.at(chosen.u16(4 + i * 6 + 4));
      }
    }
    final offset = chosen.u16(0);
    return offset == 0 ? null : chosen.at(offset);
  }

  Lookup _parse(int index) {
    if (index >= _lookups.u16(0)) {
      throw const PdfFontException(PdfFontError.damaged, 'lookup index');
    }
    final table = _lookups.at(_lookups.u16(2 + index * 2));
    var type = table.u16(0);
    final flags = table.u16(2);
    final count = table.u16(4);
    final subtables = <FontData>[];
    for (var i = 0; i < count; i++) {
      var subtable = table.at(table.u16(6 + i * 2));
      if (table.u16(0) == _extensionType) {
        type = subtable.u16(2);
        subtable = subtable.at(subtable.u32(4));
      }
      subtables.add(subtable);
    }
    final markSet = flags & _useMarkSet == 0 ? -1 : table.u16(6 + count * 2);
    return Lookup(
      type,
      flags,
      markSet,
      subtables,
      // The type that leads to other tables stands two after it in both.
      contextType: _extensionType - 2,
    );
  }
}
