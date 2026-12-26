import '../errors/pdf_text_exception.dart';
import '../layout/laid_box.dart';
import '../layout/pdf_element.dart';
import '../layout/table_layout.dart';

/// The pages of a document, as a table sees them.
abstract interface class PageFlow {
  /// The height that is left on this page, and that of the whole next one.
  double get room;
  double get nextRoom;

  /// Whether nothing stands on this page yet.
  bool get isAtTop;

  void paint(LaidBox box);
  void endPage();
}

/// Puts a table with [PdfTablePageRows] on the pages. Room for the rows at the
/// end of a page is kept free from its start.
final class TablePages {
  TablePages(this._flow, this._table, this._rows);

  final PageFlow _flow;
  final TableLayout _table;
  final PdfTablePageRows _rows;

  /// The first row that starts on this page, and the last so far.
  var _first = 0;
  var _last = -1;

  /// What stands at the end of this page if it ends now.
  LaidBox _end = const LaidSpace(0);

  /// The widths of the columns on this page, once the table is on it.
  Object? _widths;

  /// Whether this page has no more of the table than its top.
  var _isFresh = false;

  /// Whether the rows are over, and with them the rows of the pages.
  var _isInFoot = false;

  void add() {
    for (final block in _table.blocks()) {
      if (block.isFoot && !_isInFoot) _endRows();
      _addBlock(block);
    }
    if (!_isInFoot) _endRows();
  }

  void _addBlock(TableBlock block) {
    var (box, end) = _lay(block);
    if (_widths == null) {
      // The header does not stand alone at the end of a page.
      final top = _topOf(_first);
      if (!_flow.isAtTop &&
          top.height + box.height + end.height > _flow.room + _tolerance) {
        _flow.endPage();
      }
      _startPage();
    } else if (!identical(_widths, _table.widths)) {
      _settle(block);
      _nextPage(block.first);
      (box, end) = _lay(block);
    }

    var hasStarted = false;
    LaidBox? rest = box;
    while (rest != null) {
      if (_isFresh && !hasStarted) rest = LaidTable.atTop(rest);
      final room = _flow.room - end.height;
      if (rest.height <= room + _tolerance) {
        _flow.paint(rest);
        break;
      }
      final next = _topOf(block.first).height + end.height;
      final (head, tail) = rest.split(room, _flow.nextRoom - next);
      if (head != null) {
        _flow.paint(head);
        hasStarted = true;
        _last = block.last;
        _end = end;
      } else if (_isFresh) {
        throw const PdfTextException(PdfTextError.lineTooHigh);
      }
      if (tail != null) {
        _nextPage(hasStarted ? block.last + 1 : block.first);
        end = _endOf(_first, block.last);
      }
      rest = tail;
    }
    _last = block.last;
    _end = end;
    _isFresh = false;
  }

  /// The [block], and the end of a page that ends after it, with the same
  /// widths.
  (LaidBox, LaidBox) _lay(TableBlock block) {
    while (true) {
      final box = _table.layBlock(block);
      final before = _table.widths;
      final isNewPage = _widths != null && !identical(_widths, before);
      final end = _endOf(isNewPage ? block.first : _first, block.last);
      if (identical(before, _table.widths)) return (box, end);
    }
  }

  /// Widens the columns until all of a new page that starts with [block] fits.
  void _settle(TableBlock block) {
    Object? before;
    while (!identical(before, _table.widths)) {
      before = _table.widths;
      _topOf(block.first);
      _lay(block);
    }
  }

  LaidBox _endOf(int first, int last, {bool isLastPage = false}) => _isInFoot
      ? const LaidSpace(0)
      : _table.layPageRows(_rows.atEnd(first, last, isLastPage: isLastPage));

  LaidTable _topOf(int first) => _table.top(
    _isInFoot || first == 0 ? const <PdfTableRow>[] : _rows.atStart(first),
  );

  void _nextPage(int first) {
    _flow
      ..paint(_end)
      ..endPage();
    _first = first;
    _last = first - 1;
    _startPage();
  }

  void _startPage() {
    _flow.paint(_topOf(_first));
    _widths = _table.widths;
    _end = _endOf(_first, _last);
    _isFresh = true;
  }

  void _endRows() {
    if (_widths == null) {
      // A table with no rows, or with a foot alone.
      if (!_flow.isAtTop && _topOf(0).height > _flow.room + _tolerance) {
        _flow.endPage();
      }
      _startPage();
    }
    final end = _endOf(_first, _last, isLastPage: true);
    _isInFoot = true;
    _end = const LaidSpace(0);
    // The columns do not change in the middle of a page.
    if (!identical(_widths, _table.widths) ||
        end.height > _flow.room + _tolerance) {
      _nextPage(_first);
    }
    _flow.paint(end);
  }

  static const double _tolerance = 0.001;
}
