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
    required this.columns,
    required this.rows,
    this.header,
    this.headerStyle,
    this.look = PdfTableLook.ledger,
    this.cellPadding = const PdfInsets.symmetric(horizontal: 4, vertical: 3),
  });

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
  final Iterable<List<PdfElement>> rows;
  final List<PdfElement>? header;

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
