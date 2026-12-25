import '../bidi/bidi_class.dart';

/// [text], so that each of its lines with no Arabic letter is drawn as in a
/// Latin document. In an Arabic one, `INV-1024` would read `1024-INV`, and the
/// plus of a phone number would stand at its end.
String keptOrder(String text) => text
    .split('\n')
    .map((line) => _needsMarks(line) ? '\u2066$line\u2069' : line)
    .join('\n');

bool _needsMarks(String line) {
  var hasSigns = false;
  for (final codePoint in line.runes) {
    switch (BidiClass.of(codePoint)) {
      // Arabic, or with marks of its own.
      case BidiClass.r ||
          BidiClass.al ||
          BidiClass.an ||
          BidiClass.lre ||
          BidiClass.lro ||
          BidiClass.rle ||
          BidiClass.rlo ||
          BidiClass.lri ||
          BidiClass.rli ||
          BidiClass.fsi:
        return false;
      // Letters and digits alone are drawn the same way everywhere.
      case BidiClass.l || BidiClass.en:
        break;
      default:
        hasSigns = true;
    }
  }
  return hasSigns;
}
