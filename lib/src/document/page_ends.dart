import '../layout/element_layout.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_element.dart';

/// Which page a header or footer is for.
final class PdfPageNumber {
  const PdfPageNumber(this.number, this.count);

  /// From 1.
  final int number;

  /// How many pages the file has.
  final int count;
}

/// Makes the header or footer of a page.
///
/// It is called twice for each page. The first time, only the height of what it
/// gives counts, and the number of pages is not known yet: it is a large one.
/// The second time, at the end of the file, it must not be higher.
typedef PdfPageEndBuilder = PdfElement Function(PdfPageNumber page);

/// The header and the footer of each page.
final class PageEnds {
  PageEnds(this._layout, this._width, {this.header, this.footer});

  /// Stands for the number of pages until it is known.
  static const int _unknownCount = 99999;

  final ElementLayout _layout;
  final double _width;
  final PdfPageEndBuilder? header;
  final PdfPageEndBuilder? footer;

  /// The heights that are left for the pages up to the last one asked for.
  final List<({double header, double footer})> _rooms =
      <({double header, double footer})>[];

  bool get areNone => header == null && footer == null;

  /// The room that the ends of page [number] take. Pages are asked for in
  /// order.
  ({double header, double footer}) roomOn(int number) {
    while (_rooms.length < number) {
      final page = PdfPageNumber(_rooms.length + 1, _unknownCount);
      double heightOf(PdfPageEndBuilder? build) =>
          build == null ? 0 : _layout.lay(build(page), _width).height;
      _rooms.add((header: heightOf(header), footer: heightOf(footer)));
    }
    return _rooms[number - 1];
  }

  LaidBox? headerOf(PdfPageNumber page) =>
      _lay(header, page, roomOn(page.number).header);

  LaidBox? footerOf(PdfPageNumber page) =>
      _lay(footer, page, roomOn(page.number).footer);

  LaidBox? _lay(PdfPageEndBuilder? build, PdfPageNumber page, double room) {
    if (build == null) return null;
    final box = _layout.lay(build(page), _width);
    if (box.height > room + 0.001) {
      throw StateError(
        'the header or footer of page ${page.number} is higher than the first '
        'time it was made',
      );
    }
    return box;
  }
}
