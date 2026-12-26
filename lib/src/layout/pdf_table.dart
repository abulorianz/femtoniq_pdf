part of 'pdf_element.dart';

/// Rows of cells under a header, on as many pages as they take. The header
/// comes again at the top of each page.
///
/// A row that does not fit on the rest of a page moves to the next one as a
/// whole. Only a row higher than a page is divided.
///
/// [rows] is gone through once, and a table that is added to the document
/// itself, not inside another element, keeps no row longer than it needs. So
/// the rows may come one by one, from a `sync*` function for example.
final class PdfTable extends PdfElement {
  /// Each row, and the [header], has one cell for each of the [columns].
  PdfTable({
    required List<PdfTableColumn> columns,
    required Iterable<List<PdfElement>> rows,
    List<PdfElement>? header,
    PdfTextStyle? headerStyle,
    PdfTableLook look = PdfTableLook.ledger,
    PdfInsets cellPadding = const PdfInsets.symmetric(
      horizontal: 4,
      vertical: 3,
    ),
  }) : this.styled(
         columns: columns,
         rows: rows.map(PdfTableRow.new),
         header: header,
         headerStyle: headerStyle,
         look: look,
         cellPadding: cellPadding,
       );

  /// A table whose rows may have a ground and a style of their own, and cells
  /// over several columns, as a line of totals has.
  ///
  /// The [foot] comes after the last row, once. It is known from the start, so
  /// the columns have the room it needs all the way.
  PdfTable.styled({
    required this.columns,
    required Iterable<PdfTableRow> rows,
    this.foot = const <PdfTableRow>[],
    this.pageRows,
    this.header,
    this.headerStyle,
    this.look = PdfTableLook.ledger,
    this.cellPadding = const PdfInsets.symmetric(horizontal: 4, vertical: 3),
  }) : styledRows = rows;

  /// A table with nothing but texts, which take the style and alignment of
  /// their column.
  PdfTable.text({
    required List<PdfTableColumn> columns,
    required Iterable<List<String>> rows,
    List<String>? header,
    PdfTextStyle? headerStyle,
    PdfTableLook look = PdfTableLook.ledger,
    PdfInsets cellPadding = const PdfInsets.symmetric(
      horizontal: 4,
      vertical: 3,
    ),
  }) : this(
         columns: columns,
         rows: rows.map(_textsOf),
         header: header == null ? null : _textsOf(header),
         headerStyle: headerStyle,
         look: look,
         cellPadding: cellPadding,
       );

  final List<PdfTableColumn> columns;
  final Iterable<PdfTableRow> styledRows;
  final List<PdfTableRow> foot;

  /// Rows where a page ends in the middle of the table, such as the sum of the
  /// page. A table inside another element has none.
  final PdfTablePageRows? pageRows;
  final List<PdfElement>? header;

  /// What is in the cells of each row, without the [foot].
  Iterable<List<PdfElement>> get rows => styledRows.map((row) => row.cells);

  /// For the texts of the [header] that have no style of their own.
  final PdfTextStyle? headerStyle;

  /// Its lines and colours.
  final PdfTableLook look;

  /// The room around what is in a cell.
  final PdfInsets cellPadding;

  static List<PdfElement> _textsOf(List<String> texts) => <PdfElement>[
    for (final text in texts) PdfText(text),
  ];
}

/// A row of a [PdfTable].
final class PdfTableRow {
  /// Without [spans], each cell has a column of its own. With them, there is one
  /// for each cell, and they add up to the number of columns.
  const PdfTableRow(
    this.cells, {
    this.spans,
    this.style,
    this.fill,
    this.staysWithNext = false,
    this.spaceAbove = 0,
  });

  final List<PdfElement> cells;

  /// Over how many columns each cell goes.
  final List<int>? spans;

  /// For texts that have no style of their own, in place of that of their
  /// column.
  final PdfTextStyle? style;

  /// The ground of the row, in place of that of the look of the table. The
  /// coloured rows of the look are counted anew after it.
  final PdfColor? fill;

  /// Whether no page ends between this row and the next, as below the name of a
  /// group.
  final bool staysWithNext;

  /// Empty room between the row above and this one, in points, where the table
  /// is not drawn. There is none at the top of a page or below the header.
  final double spaceAbove;
}

/// The rows that a [PdfTable] adds where a page ends in the middle of it. They
/// are asked for in order, often several times for a page. Rows are counted from
/// 0, without the header and the foot.
abstract interface class PdfTablePageRows {
  /// Below the rows from [first] to [last], all that start on the page. If none
  /// does, [last] is before [first]. On the last page they stand above the foot.
  List<PdfTableRow> atEnd(int first, int last, {required bool isLastPage});

  /// Above the row [first], below the header of a new page.
  List<PdfTableRow> atStart(int first);
}

/// A column of a [PdfTable].
final class PdfTableColumn {
  const PdfTableColumn({
    this.width = const PdfWidth.share(1),
    this.align = PdfTextAlign.start,
    this.style,
  });

  /// With [PdfWidth.fit], the header and the first 100 rows say how wide the
  /// column is. A longer text further down breaks over two lines. For a longer
  /// number the column widens: its row starts a new page, and the rows from
  /// there on have the new widths. Name the longest text to have one width all
  /// the way.
  final PdfWidth width;

  /// For the texts of the column that have no alignment of their own, those in
  /// the header among them.
  final PdfTextAlign align;

  /// For the texts below the header that have no style of their own.
  final PdfTextStyle? style;
}
