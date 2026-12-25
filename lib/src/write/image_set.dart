import '../image/pdf_image.dart';
import '../image/stored_image.dart';
import '../objects/pdf_object.dart';
import 'pdf_file_writer.dart';

/// The pictures of a file, each with the name that pages call it by. A picture
/// is written when it is first shown.
final class ImageSet {
  ImageSet(this._file);

  final PdfFileWriter _file;
  final Map<PdfImage, ({String name, PdfReference reference})> _images =
      Map<PdfImage, ({String name, PdfReference reference})>.identity();

  String nameOf(PdfImage image) => (_images[image] ??= (
    name: 'I${_images.length + 1}',
    reference: _write(image.stored),
  )).name;

  /// What the resources of a page name them by.
  PdfDictionary get names => PdfDictionary(<String, PdfObject>{
    for (final (:name, :reference) in _images.values) name: reference,
  });

  PdfReference _write(StoredImage image) {
    final opacity = image.opacity;
    final mask = opacity == null
        ? null
        : _file.addStream(
            opacity,
            _entriesOf(image, const <String, PdfObject>{
              'ColorSpace': PdfName('DeviceGray'),
              'BitsPerComponent': PdfNumber(8),
            }),
          );
    final entries = _entriesOf(image, <String, PdfObject>{
      ...image.entries,
      'SMask': ?mask,
    });
    return image.isPacked
        ? _file.add(PdfStream(PdfDictionary(entries), image.data))
        : _file.addStream(image.data, entries);
  }

  static Map<String, PdfObject> _entriesOf(
    StoredImage image,
    Map<String, PdfObject> more,
  ) => <String, PdfObject>{
    'Type': const PdfName('XObject'),
    'Subtype': const PdfName('Image'),
    'Width': PdfNumber(image.width),
    'Height': PdfNumber(image.height),
    ...more,
  };
}
