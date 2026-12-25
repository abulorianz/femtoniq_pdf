import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../errors/pdf_text_exception.dart';
import '../layout/element_layout.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_page_format.dart';
import '../layout/pdf_text_style.dart';
import '../objects/pdf_object.dart';
import '../shaping/line_shaper.dart';
import '../shaping/shaped_line.dart';
import '../write/font_set.dart';
import '../write/language_tag.dart';
import '../write/pdf_file_writer.dart';
import '../write/text_content.dart';

/// Writes a PDF file element by element, each below the one before it, on as
/// many pages as it takes.
///
/// A page goes to the sink as soon as it is full and is not kept, so a long
/// file takes little more memory than a short one. Call [close] at the end:
/// without it the file is not complete.
///
/// ```dart
/// final bytes = PdfBytes();
/// PdfDocumentWriter(bytes, style: PdfTextStyle(font: font))
///   ..add(PdfText('السلام عليكم'))
///   ..close();
/// save(bytes.takeBytes());
/// ```
final class PdfDocumentWriter {
  /// [sink] gets the bytes of the file, and is closed with it: [PdfBytes], or
  /// the `openWrite()` of a file.
  ///
  /// [style] is for texts that have none of their own. [direction] is the side
  /// that lines start from; with [PdfTextDirection.rightToLeft], the first
  /// child of a row stands at the right too. [language] is a code such as `tr`
  /// or `ckb`, for fonts with rules of their own for a language.
  PdfDocumentWriter(
    Sink<List<int>> sink, {
    required PdfTextStyle style,
    PdfPageFormat format = PdfPageFormat.a4,
    PdfTextDirection direction = PdfTextDirection.automatic,
    String? language,
    String? title,
  }) : _format = _checked(format),
       _title = title,
       _layout = ElementLayout(
         LineShaper(languageTag: languageTagOf(language)),
         style,
         direction,
       ),
       _file = PdfFileWriter(sink);

  final PdfPageFormat _format;
  final String? _title;
  final ElementLayout _layout;
  final PdfFileWriter _file;
  final FontSet _fonts = FontSet();

  late final PdfReference _tree = _file.reserve();
  late final PdfReference _resources = _file.reserve();
  final List<PdfReference> _pages = <PdfReference>[];

  /// The page that is being filled, once something stands on it.
  _Page? _page;
  var _used = 0.0;
  var _isClosed = false;

  /// Puts [element] below what is there, and goes on to new pages as needed.
  ///
  /// Throws a [PdfTextException] for a text that cannot be drawn right. The
  /// element is then left out as a whole, and the file can go on. Of a
  /// [PdfTable], the rows before the one at fault stay.
  void add(PdfElement element) {
    _checkOpen();
    for (final box in _layout.layParts(element, _format.contentWidth)) {
      if (box is LaidTable && box.startsPage) addPageBreak();
      for (final (i, part) in _divide(box).indexed) {
        if (i > 0) _endPage();
        if (part != null) _paint(part);
      }
    }
  }

  /// Ends the page, so that what follows starts on a new one. Does nothing at
  /// the top of a page.
  void addPageBreak() {
    _checkOpen();
    if (_page != null) _endPage();
  }

  /// Writes the rest of the file and closes the sink. A document with nothing
  /// in it gets one empty page.
  void close() {
    _checkOpen();
    _isClosed = true;
    if (_page != null || _pages.isEmpty) _endPage();
    _file
      ..write(
        _resources,
        PdfDictionary(<String, PdfObject>{'Font': _fonts.write(_file)}),
      )
      ..write(
        _tree,
        PdfDictionary(<String, PdfObject>{
          'Type': const PdfName('Pages'),
          'Kids': PdfArray(_pages),
          'Count': PdfNumber(_pages.length),
        }),
      );
    final title = _title;
    _file.close(
      catalog: _file.add(
        PdfDictionary(<String, PdfObject>{
          'Type': const PdfName('Catalog'),
          'Pages': _tree,
        }),
      ),
      information: title == null
          ? null
          : _file.add(
              PdfDictionary(<String, PdfObject>{
                'Title': PdfString.text(title),
              }),
            ),
    );
  }

  void _paint(LaidBox box) {
    final page = _page ??= _Page(_format, _fonts);
    box.paint(page, _format.margins.left, _format.margins.top + _used);
    _used += box.height;
  }

  /// The part of [box] for the rest of this page, `null` if nothing of it fits
  /// there, and the part for each page after it.
  List<LaidBox?> _divide(LaidBox box) {
    final parts = <LaidBox?>[];
    var room = _format.contentHeight - _used;
    LaidBox? rest = box;
    while (rest != null) {
      final isWholePage = parts.isNotEmpty || _page == null;
      final (head, tail) = rest.height <= room + _tolerance
          ? (rest, null)
          : rest.split(room, _format.contentHeight);
      if (head == null && isWholePage) {
        throw const PdfTextException(PdfTextError.lineTooHigh);
      }
      parts.add(head);
      rest = tail;
      room = _format.contentHeight;
    }
    return parts;
  }

  void _endPage() {
    final page = _page ?? _Page(_format, _fonts);
    _pages.add(
      _file.add(
        PdfDictionary(<String, PdfObject>{
          'Type': const PdfName('Page'),
          'Parent': _tree,
          'MediaBox': PdfArray(<PdfObject>[
            const PdfNumber(0),
            const PdfNumber(0),
            PdfNumber(_format.width),
            PdfNumber(_format.height),
          ]),
          'Resources': _resources,
          'Contents': _file.addStream(page.content),
        }),
      ),
    );
    _page = null;
    _used = 0;
  }

  void _checkOpen() {
    if (_isClosed) throw StateError('the document is closed');
  }

  static PdfPageFormat _checked(PdfPageFormat format) {
    // The most that every reader takes, by the PDF standard.
    const longest = 14400;
    final PdfPageFormat(:width, :height, :margins) = format;
    final isPage =
        width > 0 && height > 0 && width <= longest && height <= longest;
    final hasMargins =
        margins.left >= 0 &&
        margins.top >= 0 &&
        margins.right >= 0 &&
        margins.bottom >= 0;
    if (isPage &&
        hasMargins &&
        format.contentWidth > 0 &&
        format.contentHeight > 0) {
      return format;
    }
    throw ArgumentError.value(
      '$width x $height',
      'format',
      'must be a page with room between its margins',
    );
  }

  static const double _tolerance = 0.001;
}

/// Collects the bytes of a file in memory.
final class PdfBytes implements Sink<List<int>> {
  final BytesBuilder _bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) => _bytes.add(data);

  @override
  void close() {}

  /// Gives the bytes, and keeps none.
  Uint8List takeBytes() => _bytes.takeBytes();
}

/// A page that is being filled.
final class _Page implements PageCanvas {
  _Page(this._format, FontSet fonts) : _text = TextContent(fonts);

  final PdfPageFormat _format;
  final TextContent _text;

  Uint8List get content => latin1.encode(_text.toString());

  @override
  void drawLine(
    ShapedLine line, {
    required double x,
    required double baseline,
  }) => _text.addLine(line, x: x, y: _format.height - baseline);
}
