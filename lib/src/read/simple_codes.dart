import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'font_codes.dart';
import 'glyph_names.dart';
import 'pdf_file_reader.dart';

/// The texts of the 256 codes of a font that has one byte for each letter, as
/// far as its encoding and the names of its letters say.
List<String?> textsOfSimpleFont(
  PdfFileReader file, {
  required PdfDictionary font,
  required PdfDictionary? descriptor,
  required String name,
}) {
  final encoding = file.resolve(font['Encoding']);
  final stated = switch (encoding) {
    PdfName(:final value) => value,
    PdfDictionary() => switch (file.resolve(encoding['BaseEncoding'])) {
      PdfName(:final value) => value,
      _ => null,
    },
    _ => null,
  };
  final texts =
      _named(stated) ??
      _ofFontItself(file, descriptor, name) ??
      (_isSymbolic(file, descriptor)
          ? List<String?>.filled(256, null)
          : _named('StandardEncoding')!);
  if (encoding is PdfDictionary) {
    _applyDifferences(file, encoding['Differences'], texts);
  }
  return texts;
}

List<String?>? _named(String? encoding) => switch (encoding) {
  'WinAnsiEncoding' => _table(winAnsiHigh),
  'MacRomanEncoding' => _table(macRomanHigh),
  'StandardEncoding' =>
    _table(standardHigh)
      ..[0x27] = '\u2019'
      ..[0x60] = '\u2018',
  _ => null,
};

/// Codes 20 to 7E are the same in all of them.
List<String?> _table(String high) => <String?>[
  for (var code = 0; code < 256; code++)
    if (code >= 0x80)
      _letter(high.codeUnitAt(code - 0x80))
    else if (code >= 0x20 && code < 0x7F)
      String.fromCharCode(code)
    else
      null,
];

/// Letters that are drawn together are two letters in the text.
String? _letter(int code) => switch (code) {
  0xFFFD => null,
  0xFB01 => 'fi',
  0xFB02 => 'fl',
  _ => String.fromCharCode(code),
};

bool _isSymbolic(PdfFileReader file, PdfDictionary? descriptor) =>
    switch (file.resolve(descriptor?['Flags'])) {
      PdfNumber(:final int value) => value & 4 != 0,
      _ => false,
    };

List<String?>? _ofFontItself(
  PdfFileReader file,
  PdfDictionary? descriptor,
  String name,
) {
  if (name == 'Symbol' || name.startsWith('Symbol,')) {
    return <String?>[
      for (var code = 0; code < 256; code++)
        code < 0x20 ? null : _letter(symbolCodes.codeUnitAt(code - 0x20)),
    ];
  }
  if (name == 'ZapfDingbats') {
    const others = <int, int>{
      0x20: 0x20, 0x25: 0x260E, 0x2A: 0x261B, 0x2B: 0x261E, 0x48: 0x2605, //
      0x6C: 0x25CF, 0x6E: 0x25A0, 0x73: 0x25B2, 0x74: 0x25BC, 0x75: 0x25C6,
      0x77: 0x25D7,
    };
    return <String?>[
      for (var code = 0; code < 256; code++)
        if (code >= 0xA1 && code < 0xFF)
          _letter(dingbatsHigh.codeUnitAt(code - 0xA1))
        else if (code >= 0x20 && code < 0x7F)
          String.fromCharCode(others[code] ?? code + 0x26E0)
        else
          null,
    ];
  }
  final program = file.resolve(descriptor?['FontFile']);
  return program is PdfStream ? _ofPostScript(file.streamData(program)) : null;
}

/// A PostScript font says the name of each code in plain text, before its
/// locked part: `dup 65 /A put`.
List<String?>? _ofPostScript(Uint8List program) {
  final all = latin1.decode(program);
  final end = all.indexOf('eexec');
  final head = end < 0 ? all : all.substring(0, end);
  if (head.contains(RegExp(r'/Encoding\s+StandardEncoding\s+def'))) {
    return _named('StandardEncoding');
  }
  final texts = List<String?>.filled(256, null);
  var isEmpty = true;
  for (final match in RegExp(
    r'dup\s+([0-9]{1,3})\s*/([^\s/]+)\s+put',
  ).allMatches(head)) {
    final code = int.parse(match[1]!);
    if (code > 255) continue;
    texts[code] = textOfGlyphName(match[2]!);
    isEmpty = false;
  }
  return isEmpty ? null : texts;
}

/// A list of a code and the names from there on: `[65 /A /B 97 /a]`.
void _applyDifferences(
  PdfFileReader file,
  PdfObject? differences,
  List<String?> texts,
) {
  final items = file.resolve(differences);
  if (items is! PdfArray) return;
  var code = 0;
  for (final item in items.items) {
    switch (file.resolve(item)) {
      case PdfNumber(:final int value):
        code = value;
      case PdfName(:final value):
        if (code >= 0 && code < 256) texts[code] = textOfGlyphName(value);
        code++;
      default:
        break;
    }
  }
}
