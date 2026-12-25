import 'dart:typed_data';

import '../errors/pdf_font_exception.dart';

/// A window on the bytes of a font. Every read is checked, so a broken offset
/// gives a [PdfFontException], never a [RangeError].
final class FontData {
  FontData(Uint8List bytes) : this._(bytes, 0, bytes.length);

  FontData._(this._bytes, this._start, this.length);

  final Uint8List _bytes;
  final int _start;
  final int length;

  Uint8List get bytes => Uint8List.sublistView(_bytes, _start, _start + length);

  /// The window from [offset], [size] bytes long or up to the end.
  FontData at(int offset, [int? size]) {
    final end = offset + (size ?? length - offset);
    if (offset < 0 || offset > length || end < offset || end > length) {
      throw const PdfFontException(PdfFontError.damaged, 'offset out of range');
    }
    return FontData._(_bytes, _start + offset, end - offset);
  }

  int u8(int offset) {
    if (offset < 0 || offset >= length) {
      throw const PdfFontException(PdfFontError.damaged, 'read past the end');
    }
    return _bytes[_start + offset];
  }

  int u16(int offset) {
    // Checked once, as most of the time of a long file goes by here.
    if (offset < 0 || offset + 1 >= length) {
      throw const PdfFontException(PdfFontError.damaged, 'read past the end');
    }
    final at = _start + offset;
    return _bytes[at] << 8 | _bytes[at + 1];
  }

  int i16(int offset) {
    final value = u16(offset);
    return value < 0x8000 ? value : value - 0x10000;
  }

  // Multiplied, not shifted: a shift past 31 bits is signed on some platforms.
  int u32(int offset) => u16(offset) * 0x10000 + u16(offset + 2);

  String tag(int offset) =>
      String.fromCharCodes(<int>[for (var i = 0; i < 4; i++) u8(offset + i)]);
}
