import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'font_codes.dart';

/// A text outside the page content: UTF-16 or UTF-8 when it says so, else one
/// byte for each character.
String decodePdfText(Uint8List bytes) {
  bool startsWith(List<int> mark) =>
      bytes.length >= mark.length &&
      mark.indexed.every((entry) => bytes[entry.$1] == entry.$2);
  if (startsWith(const <int>[0xFE, 0xFF])) return _utf16(bytes, 0, 1);
  // Not allowed, but some programs write it.
  if (startsWith(const <int>[0xFF, 0xFE])) return _utf16(bytes, 1, 0);
  if (startsWith(const <int>[0xEF, 0xBB, 0xBF])) {
    return utf8.decode(Uint8List.sublistView(bytes, 3), allowMalformed: true);
  }
  return String.fromCharCodes(<int>[
    for (final byte in bytes)
      switch (byte) {
        >= 0x18 && < 0x20 => pdfTextLow.codeUnitAt(byte - 0x18),
        >= 0x80 && <= 0xA0 => pdfTextHigh.codeUnitAt(byte - 0x80),
        _ => byte,
      },
  ]);
}

String _utf16(Uint8List bytes, int high, int low) => String.fromCharCodes(<int>[
  for (var i = 2; i + 1 < bytes.length; i += 2)
    bytes[i + high] << 8 | bytes[i + low],
]);
