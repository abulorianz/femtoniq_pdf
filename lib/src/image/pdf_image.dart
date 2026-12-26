import 'dart:typed_data';

import '../errors/pdf_image_exception.dart';
import 'jpeg_image.dart';
import 'png_image.dart';
import 'stored_image.dart';

/// A PNG or JPEG picture. It is in the file once, however often it is shown.
final class PdfImage {
  PdfImage._(this._stored);

  /// Reads a `.png` or `.jpg` file. A PNG keeps its transparency.
  ///
  /// A PNG is checked as a whole. Of a JPEG only the head is read, and its dots
  /// go into the file as they are.
  ///
  /// Throws a [PdfImageException] for anything else.
  factory PdfImage.parse(Uint8List bytes) {
    if (isPng(bytes)) return PdfImage._(readPng(bytes));
    if (isJpeg(bytes)) return PdfImage._(readJpeg(bytes));
    throw const PdfImageException(
      PdfImageError.unknownFormat,
      'neither PNG nor JPEG',
    );
  }

  final StoredImage _stored;

  /// Dots across, the way up it is shown.
  int get width => _stored.isTurned ? _stored.height : _stored.width;

  /// Dots down, the way up it is shown.
  int get height => _stored.isTurned ? _stored.width : _stored.height;
}

/// The inside of a picture, for the parts of this package that build on it. It
/// is not exported.
extension ImageInside on PdfImage {
  StoredImage get stored => _stored;
}
