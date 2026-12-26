import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'page_content.dart';
import 'page_tree.dart';
import 'pdf_details.dart';
import 'pdf_file_reader.dart';
import 'pdf_page_text.dart';
import 'pdf_picture.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';
import 'picture_reader.dart';
import 'text_font.dart';
import 'text_lines.dart';

/// Opens a PDF file of any program.
///
/// ```dart
/// switch (openPdf(bytes)) {
///   case PdfReadSuccess(value: final file):
///     for (var i = 0; i < file.pageCount; i++) {
///       if (file.readPage(i) case PdfReadSuccess(value: final page)) {
///         print(page.text.text);
///       }
///     }
///   case PdfReadFailure(:final error):
///     // Such as PdfReadError.passwordNeeded. Show your own message.
/// }
/// ```
///
/// A damaged or hostile file never throws. A locked file that opens without
/// asking needs no [password].
PdfReadResult<PdfFile> openPdf(
  Uint8List bytes, {
  String? password,
  PdfReadLimits? limits,
}) {
  final allowed = limits ?? PdfReadLimits();
  return _guarded(() {
    final reader = PdfFileReader(bytes, allowed, password: password);
    return PdfFile._(reader, pagesOf(reader, allowed), PdfDetails.of(reader));
  });
}

PdfReadResult<T> _guarded<T>(T Function() read) {
  try {
    return PdfReadSuccess<T>(read());
  } on ReadStopped catch (stop) {
    return PdfReadFailure<T>(stop.error, stop.detail);
  }
}

/// An open file. Its pages are read one by one, when they are asked for.
final class PdfFile {
  PdfFile._(this._reader, this._pages, this.details);

  final PdfFileReader _reader;
  final List<PageNode> _pages;
  final Map<int, TextFont> _fonts = <int, TextFont>{};

  final PdfDetails details;

  int get pageCount => _pages.length;

  /// What had to be mended so far, empty for a sound file. Look at it again after
  /// reading the pages: damage may show only there.
  ///
  /// **When it is not empty, something may be missing or changed.** See
  /// [PdfRepair].
  Set<PdfRepair> get repairs => Set<PdfRepair>.unmodifiable(_reader.repairs);

  /// Reads the page with this [index], counted from 0.
  ///
  /// A page that cannot be read gives a [PdfReadFailure], and the others can
  /// still be read.
  PdfReadResult<PdfPage> readPage(int index) {
    final node = _pages[RangeError.checkValidIndex(index, _pages)];
    return _guarded(() {
      _reader.startRead();
      final (:width, :height) = node.size;
      final content = PageContent(
        _reader,
        content: _contentOf(node),
        resources: node.resources,
        start: node.start,
        fonts: _fonts,
      );
      final pictures = <PdfPagePicture>[
        for (final placed in content.pictures) _pictureOf(placed),
      ];
      return PdfPage(
        text: PdfPageText(
          width: width,
          height: height,
          lines: linesOf(content.pieces),
          unreadable: <PdfUnreadable>[
            for (final letters in content.unread.values)
              PdfUnreadable(
                letters.font.reason,
                letters.count,
                letters.font.name,
              ),
          ],
        ),
        pictures: pictures,
        isScanned:
            !content.hasVisibleText &&
            _covered(pictures, width, height) > width * height * 0.7,
      );
    });
  }

  /// The commands of a page. Several parts read as one, with room between.
  Uint8List _contentOf(PageNode node) {
    final content = _reader.resolve(node.dictionary['Contents']);
    if (content is PdfNull) return Uint8List(0);
    if (content is! PdfArray) return _reader.streamData(content);
    final all = BytesBuilder();
    for (final part in content.items) {
      final stream = _reader.resolve(part);
      if (stream is! PdfStream) {
        _reader.repairs.add(PdfRepair.missing);
        continue;
      }
      all
        ..add(_reader.streamData(stream))
        ..addByte(0x0A);
    }
    return all.takeBytes();
  }

  PdfPagePicture _pictureOf(PlacedPicture placed) {
    final (:stream, :resources, :at) = placed;
    final corners = <(double, double)>[
      (0, 0),
      (1, 0),
      (0, 1),
      (1, 1),
    ].map((corner) => at.place(corner.$1, corner.$2));
    return PdfPagePicture(
      left: corners.map((corner) => corner.x).reduce(_least),
      right: corners.map((corner) => corner.x).reduce(_most),
      bottom: corners.map((corner) => corner.y).reduce(_least),
      top: corners.map((corner) => corner.y).reduce(_most),
      read: () => _guarded(() {
        _reader.startRead();
        return readPicture(_reader, stream, resources);
      }),
    );
  }

  static double _least(double a, double b) => a < b ? a : b;
  static double _most(double a, double b) => a > b ? a : b;

  /// How much of the page the pictures take. Some scanners cut a page into
  /// strips.
  static double _covered(
    List<PdfPagePicture> pictures,
    double width,
    double height,
  ) => pictures.fold(0, (sum, picture) {
    final across = _least(picture.right, width) - _most(picture.left, 0);
    final up = _least(picture.top, height) - _most(picture.bottom, 0);
    return across > 0 && up > 0 ? sum + across * up : sum;
  });
}

/// A page of a file.
final class PdfPage {
  const PdfPage({
    required this.text,
    required this.pictures,
    required this.isScanned,
  });

  final PdfPageText text;

  /// In the order they are drawn, the lowest first.
  final List<PdfPagePicture> pictures;

  /// Whether the page is a photograph of paper, with no text drawn on it. Its
  /// text is empty, unless the scanner added what it recognized.
  final bool isScanned;

  double get width => text.width;
  double get height => text.height;
}
