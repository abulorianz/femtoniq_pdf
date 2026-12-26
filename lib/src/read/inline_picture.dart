import 'dart:math';
import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_parser.dart';
import 'pdf_read_result.dart';

/// A small picture between the commands of a page: `BI /W 8 ... ID data EI`. The
/// [parser] stands after `BI`, and is moved after `EI`.
PdfStream takeInlinePicture(PdfParser parser) {
  final entries = <String, PdfObject>{};
  while (true) {
    final key = parser.tryObject(references: false);
    if (key == null) break;
    if (key is! PdfName) throw const ReadStopped.damaged('inline picture');
    entries[_longKeys[key.value] ?? key.value] = parser.object(
      references: false,
    );
  }
  parser.expectWord('ID');
  final bytes = parser.bytes;
  final start = min(parser.position + 1, bytes.length);
  var end = start;
  bool isEnd(int at) =>
      bytes[at] == 0x45 &&
      bytes[at + 1] == 0x49 &&
      (at == start || bytes[at - 1] <= 0x20) &&
      (at + 2 == bytes.length || bytes[at + 2] <= 0x20) &&
      // The data may have these letters by chance. Commands are text.
      Iterable<int>.generate(min(12, bytes.length - at - 2), (i) => at + 2 + i)
          .map((i) => bytes[i])
          .every(
            (byte) =>
                byte >= 0x20 && byte < 0x7F ||
                byte == 0x0A ||
                byte == 0x0D ||
                byte == 0x09,
          );
  while (end + 2 <= bytes.length && !isEnd(end)) {
    end++;
  }
  if (end + 2 > bytes.length) {
    throw const ReadStopped.damaged('inline picture');
  }
  parser.position = end + 2;
  return PdfStream(
    PdfDictionary(entries),
    Uint8List.sublistView(bytes, start, end),
  );
}

const Map<String, String> _longKeys = <String, String>{
  'W': 'Width',
  'H': 'Height',
  'BPC': 'BitsPerComponent',
  'CS': 'ColorSpace',
  'F': 'Filter',
  'DP': 'DecodeParms',
  'D': 'Decode',
  'IM': 'ImageMask',
  'I': 'Interpolate',
};
