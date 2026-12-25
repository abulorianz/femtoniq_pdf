import '../../errors/pdf_font_exception.dart';
import '../font_data.dart';

/// One lookup of a `GSUB` or `GPOS` table: subtables of one kind, tried in
/// order at each glyph.
final class Lookup {
  Lookup(this.type, this.flags, this.markSet, this.subtables);

  final int type;
  final int flags;

  /// The mark set of the `useMarkFilteringSet` flag, or -1.
  final int markSet;
  final List<FontData> subtables;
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
    return Lookup(type, flags, markSet, subtables);
  }
}
