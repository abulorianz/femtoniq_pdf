import 'dart:typed_data';

import '../errors/pdf_image_exception.dart';
import '../objects/pdf_object.dart';

/// A picture in the form a PDF file keeps it in.
final class StoredImage {
  const StoredImage({
    required this.width,
    required this.height,
    required this.entries,
    required this.data,
    this.isPacked = true,
    this.opacity,
    this.orientation = 1,
  });

  /// Dots across and down, as they are stored: before [orientation] turns them.
  final int width;
  final int height;

  /// What the file says of the colours in [data] and how it is packed.
  final Map<String, PdfObject> entries;
  final Uint8List data;

  /// Whether [data] is packed already, as [entries] say.
  final bool isPacked;

  /// How solid each dot is, one byte for each, when not all are.
  final Uint8List? opacity;

  /// Which way up it is, from 1 to 8, as cameras write it.
  final int orientation;

  bool get isTurned => orientation >= 5;
}

/// Refuses a picture that would take too much memory to go through.
void checkImageSize(int width, int height) {
  const most = 40000000;
  if (width < 1 || height < 1) {
    throw const PdfImageException(PdfImageError.damaged, 'no dots');
  }
  if (width > most || height > most || width * height > most) {
    throw PdfImageException(PdfImageError.tooLarge, '$width x $height dots');
  }
}
