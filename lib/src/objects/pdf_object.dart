import 'dart:typed_data';

/// The kinds of values a PDF file is made of (ISO 32000-1, section 7.3).
sealed class PdfObject {
  const PdfObject();
}

final class PdfNull extends PdfObject {
  const PdfNull();
}

final class PdfBool extends PdfObject {
  const PdfBool(this.value);

  final bool value;
}

final class PdfNumber extends PdfObject {
  const PdfNumber(this.value) : isExact = false;

  /// A number of another file, to be written with all of its digits.
  const PdfNumber.exact(this.value) : isExact = true;

  final num value;
  final bool isExact;
}

final class PdfName extends PdfObject {
  const PdfName(this.value);

  final String value;
}

final class PdfString extends PdfObject {
  const PdfString(this.bytes);

  /// Text as UTF-16 with its byte order mark, which holds every language.
  factory PdfString.text(String text) {
    final units = text.codeUnits;
    final bytes = Uint8List(units.length * 2 + 2)
      ..[0] = 0xFE
      ..[1] = 0xFF;
    for (final (i, unit) in units.indexed) {
      bytes[i * 2 + 2] = unit >> 8;
      bytes[i * 2 + 3] = unit & 0xFF;
    }
    return PdfString(bytes);
  }

  final Uint8List bytes;
}

final class PdfArray extends PdfObject {
  const PdfArray(this.items);

  final List<PdfObject> items;
}

final class PdfDictionary extends PdfObject {
  const PdfDictionary(this.entries);

  final Map<String, PdfObject> entries;

  PdfObject? operator [](String key) => entries[key];
}

/// Points to an object kept elsewhere in the file.
final class PdfReference extends PdfObject {
  const PdfReference(this.number, [this.generation = 0]);

  final int number;
  final int generation;
}

final class PdfStream extends PdfObject {
  const PdfStream(this.dictionary, this.data);

  final PdfDictionary dictionary;

  /// As stored in the file, compressed or not.
  final Uint8List data;
}
