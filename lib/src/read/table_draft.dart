import 'found_table.dart';
import 'matrix.dart';
import 'reading_order.dart';
import 'text_lines.dart';
import 'text_pieces.dart';

/// A cell whose text is not put together yet. Columns are counted from the left.
final class DraftCell {
  DraftCell({
    required this.column,
    required this.row,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    this.columnSpan = 1,
    this.rowSpan = 1,
    Set<PdfCellDoubt>? doubts,
    List<TextPiece>? pieces,
  }) : doubts = doubts ?? <PdfCellDoubt>{},
       pieces = pieces ?? <TextPiece>[];

  int column;
  int row;
  final int columnSpan;
  final int rowSpan;
  final double left;
  final double right;
  final double top;
  final double bottom;
  final Set<PdfCellDoubt> doubts;
  final List<TextPiece> pieces;

  bool get hasText => pieces.any((piece) => piece.text.trim().isNotEmpty);
}

/// A table on a page, before its cells are read.
final class TableDraft {
  TableDraft(this.cells, this.columnCount, this.rowCount);

  final List<DraftCell> cells;
  final int columnCount;
  final int rowCount;

  double get left => _least((cell) => cell.left);
  double get right => -_least((cell) => -cell.right);
  double get top => -_least((cell) => -cell.top);
  double get bottom => _least((cell) => cell.bottom);

  double _least(double Function(DraftCell) side) =>
      cells.map(side).reduce((a, b) => a < b ? a : b);

  /// Whether there is text in more than one row and more than one column.
  bool get isTable {
    final filled = cells.where((cell) => cell.hasText);
    return filled.map((cell) => cell.column).toSet().length > 1 &&
        filled.map((cell) => cell.row).toSet().length > 1;
  }

  /// Reads the cells, and brings their places [back] onto the page.
  PdfFoundTable read(int page, Matrix back, {required bool isRecognized}) {
    final isRightToLeft = _isRightToLeft();
    final rows = List<List<PdfFoundCell>>.generate(
      rowCount,
      (_) => <PdfFoundCell>[],
    );
    for (final cell in cells) {
      final text = linesOf(
        cell.pieces,
      ).map((line) => line.text.trim()).join('\n');
      final box = back.boxOf(cell.left, cell.right, cell.top, cell.bottom);
      rows[cell.row].add(
        PdfFoundCell(
          text: text,
          column: isRightToLeft
              ? columnCount - cell.column - cell.columnSpan
              : cell.column,
          columnSpan: cell.columnSpan,
          rowSpan: cell.rowSpan,
          left: box.left,
          right: box.right,
          top: box.top,
          bottom: box.bottom,
          doubts: Set<PdfCellDoubt>.unmodifiable(<PdfCellDoubt>{
            ...cell.doubts,
            if (text.contains('\uFFFD')) PdfCellDoubt.unreadable,
            if (isRecognized && text.isNotEmpty) PdfCellDoubt.recognized,
          }),
        ),
      );
    }
    for (final row in rows) {
      row.sort((a, b) => a.column.compareTo(b.column));
    }
    return PdfFoundTable(
      rows: <PdfFoundRow>[for (final row in rows) PdfFoundRow(row, page: page)],
      columnCount: columnCount,
      isRightToLeft: isRightToLeft,
    );
  }

  /// The headings tell the side that reading starts from. What is below them can
  /// be names in another script.
  bool _isRightToLeft() {
    final leans = List<int>.filled(rowCount, 0);
    for (final cell in cells) {
      if (cell.pieces.isEmpty) continue;
      final lean = TextBlock(cell.pieces).lean;
      // The unit of an amount, such as IQD, says nothing.
      if (lean < 0 && cell.pieces.any((piece) => _digit.hasMatch(piece.text))) {
        continue;
      }
      leans[cell.row] += lean.sign;
    }
    return leans.firstWhere((lean) => lean != 0, orElse: () => 0) > 0;
  }

  static final RegExp _digit = RegExp('[0-9]');
}
