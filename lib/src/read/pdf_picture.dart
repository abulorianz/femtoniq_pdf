import 'dart:typed_data';

import 'pdf_read_result.dart';

enum PdfPictureFormat { png, jpeg }

/// A picture as a file of its own, to be saved or shown as it is.
final class PdfPictureFile {
  const PdfPictureFile(this.format, this.bytes);

  final PdfPictureFormat format;
  final Uint8List bytes;
}

/// A picture on a page. Places are in points, from the left and the bottom of
/// the page as it is seen.
final class PdfPagePicture {
  const PdfPagePicture({
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required PdfReadResult<PdfPictureFile> Function() read,
  }) : _read = read;

  final double left;
  final double right;
  final double top;
  final double bottom;
  final PdfReadResult<PdfPictureFile> Function() _read;

  /// A JPEG comes out as it is in the file, and any other as a PNG with the same
  /// dots. Fax and JPEG 2000 pictures give [PdfReadError.unsupported].
  PdfReadResult<PdfPictureFile> read() => _read();
}
