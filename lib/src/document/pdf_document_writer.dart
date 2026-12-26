import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../errors/pdf_text_exception.dart';
import '../image/pdf_image.dart';
import '../layout/element_layout.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_page_format.dart';
import '../layout/pdf_text_style.dart';
import '../objects/pdf_object.dart';
import '../shaping/line_shaper.dart';
import '../shaping/shaped_line.dart';
import '../write/font_set.dart';
import '../write/image_set.dart';
import '../write/language_tag.dart';
import '../write/page_content.dart';
import '../write/pdf_file_writer.dart';
import 'page_ends.dart';
import 'table_pages.dart';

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
  ///
  /// [header] and [footer] stand on each page, between its margins.
  PdfDocumentWriter(
    Sink<List<int>> sink, {
    required PdfTextStyle style,
    PdfPageFormat format = PdfPageFormat.a4,
    PdfTextDirection direction = PdfTextDirection.automatic,
    String? language,
    String? title,
    PdfPageEndBuilder? header,
    PdfPageEndBuilder? footer,
  }) : _format = _checked(format),
       _title = title,
       _layout = ElementLayout(
         LineShaper(languageTag: languageTagOf(language)),
         style,
         direction,
       ),
       _file = PdfFileWriter(sink) {
    _ends = PageEnds(
      _layout,
      _format.contentWidth,
      header: header,
      footer: footer,
    );
  }

  final PdfPageFormat _format;
  final String? _title;
  final ElementLayout _layout;
  final PdfFileWriter _file;
  final FontSet _fonts = FontSet();
  late final ImageSet _images = ImageSet(_file);
  late final PageEnds _ends;

  late final PdfReference _tree = _file.reserve();
  late final PdfReference _resources = _file.reserve();
  final List<PdfReference> _pages = <PdfReference>[];

  /// Where the header and footer of each page go, once their number is known.
  final List<PdfReference> _endContents = <PdfReference>[];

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
    if (element case PdfTable(:final pageRows?)) {
      final table = _layout.tableOf(element, _format.contentWidth);
      TablePages(_Flow(this), table, pageRows).add();
      return;
    }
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
    _writeEnds();
    _file
      ..write(
        _resources,
        PdfDictionary(<String, PdfObject>{
          'Font': _fonts.write(_file),
          'XObject': _images.names,
        }),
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
    final page = _page ??= _newPage();
    final header = _ends.roomOn(_pages.length + 1).header;
    box.paint(page, _format.margins.left, _format.margins.top + header + _used);
    _used += box.height;
  }

  /// The part of [box] for the rest of this page, `null` if nothing of it fits
  /// there, and the part for each page after it.
  List<LaidBox?> _divide(LaidBox box) {
    final parts = <LaidBox?>[];
    var room = _roomOn(_pages.length + 1) - _used;
    var rest = box;
    while (rest.height > room + _tolerance) {
      final next = _roomOn(_pages.length + parts.length + 2);
      final (head, tail) = rest.split(room, next);
      final isWholePage = parts.isNotEmpty || _page == null;
      if (head == null && isWholePage) {
        throw const PdfTextException(PdfTextError.lineTooHigh);
      }
      parts.add(head);
      if (tail == null) return parts;
      rest = tail;
      room = next;
    }
    return parts..add(rest);
  }

  /// The height that page [number] has for elements.
  double _roomOn(int number) {
    final (:header, :footer) = _ends.roomOn(number);
    final room = _format.contentHeight - header - footer;
    if (room > 0) return room;
    throw const PdfTextException(PdfTextError.lineTooHigh);
  }

  _Page _newPage() => _Page(_format, PageContent(_fonts, _images));

  /// Writes the header and footer of each page, now that their number is
  /// known.
  void _writeEnds() {
    for (final (i, reference) in _endContents.indexed) {
      final number = PdfPageNumber(i + 1, _pages.length);
      final PdfPageFormat(:margins, :height) = _format;
      final page = _newPage();
      _ends.headerOf(number)?.paint(page, margins.left, margins.top);
      final footer = _ends.footerOf(number);
      footer?.paint(
        page,
        margins.left,
        height - margins.bottom - footer.height,
      );
      _file.writeStream(reference, page.bytes);
    }
  }

  void _endPage() {
    final page = _page ?? _newPage();
    final content = _file.addStream(page.bytes);
    if (!_ends.areNone) _endContents.add(_file.reserve());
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
          'Contents': _ends.areNone
              ? content
              : PdfArray(<PdfObject>[content, _endContents.last]),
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

/// The pages of a document, for the parts that end pages themselves.
final class _Flow implements PageFlow {
  _Flow(this._pdf);

  final PdfDocumentWriter _pdf;

  @override
  double get room => _pdf._roomOn(_pdf._pages.length + 1) - _pdf._used;

  @override
  double get nextRoom => _pdf._roomOn(_pdf._pages.length + 2);

  @override
  bool get isAtTop => _pdf._page == null;

  @override
  void paint(LaidBox box) => _pdf._paint(box);

  @override
  void endPage() => _pdf._endPage();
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
  _Page(this._format, this._content);

  final PdfPageFormat _format;
  final PageContent _content;

  Uint8List get bytes => latin1.encode(_content.toString());

  @override
  void drawLine(
    ShapedLine line, {
    required double x,
    required double baseline,
  }) => _content.addLine(line, x: x, y: _format.height - baseline);

  @override
  void fillGround(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) => _content.fillGround(
    x,
    _format.height - top - height,
    width,
    height,
    color.rgb,
  );

  @override
  void fill(
    double x,
    double top,
    double width,
    double height,
    PdfColor color,
  ) =>
      _content.fill(x, _format.height - top - height, width, height, color.rgb);

  @override
  void drawImage(
    PdfImage image,
    double x,
    double top,
    double width,
    double height,
  ) => _content.addImage(
    image,
    x: x,
    y: _format.height - top - height,
    width: width,
    height: height,
  );
}
