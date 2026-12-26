/// How sure it is that a cell is what the page shows.
enum PdfCellConfidence {
  /// The page draws lines around the cell, and its text stands within them.
  certain,

  /// The cell was found by how the text is aligned.
  likely,

  /// Something does not fit. **Compare the cell with the page.** Its
  /// `doubts` say what it is.
  weak,
}

/// Why a cell is not certain.
enum PdfCellDoubt {
  /// No line is drawn between the cell and one next to it.
  noLines,

  /// The row may be a part of the one above it: a text that goes on there.
  mayBelongAbove,

  /// The cells of the row have two lines each, at the same heights. They may be
  /// two rows with no line between them.
  mayBeMoreRows,

  /// A text goes over the line between two cells, or seems to. It is put as a
  /// whole into the one it starts at the side of.
  crossesLine,

  /// The lines around the cell do not make a box.
  unclearLines,

  /// Some letters could not be read. They are U+FFFD in the text.
  unreadable,

  /// The page is a picture, and its text is what a program recognized in it.
  recognized,

  /// There is a table inside the cell. Its text is there, and not here.
  tableInside,
}

/// A cell of a table that was found on a page.
final class PdfFoundCell {
  const PdfFoundCell({
    required this.text,
    required this.column,
    required this.columnSpan,
    required this.rowSpan,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    this.doubts = const <PdfCellDoubt>{},
  });

  /// As it was typed, with a line break between its lines. Empty for a cell
  /// with nothing in it.
  final String text;

  /// The column it starts in, from 0 on the side that reading starts from.
  final int column;

  /// How many columns and rows it takes: 1, or more for a merged cell.
  final int columnSpan;
  final int rowSpan;

  /// In points, from the left and the bottom of the page.
  final double left;
  final double right;
  final double top;
  final double bottom;

  /// Empty when the cell is certain.
  final Set<PdfCellDoubt> doubts;

  PdfCellConfidence get confidence => doubts.isEmpty
      ? PdfCellConfidence.certain
      : doubts.length == 1 && doubts.single == PdfCellDoubt.noLines
      ? PdfCellConfidence.likely
      : PdfCellConfidence.weak;
}

final class PdfFoundRow {
  const PdfFoundRow(this.cells, {required this.page});

  /// The cells that start in this row, in the order of the columns.
  final List<PdfFoundCell> cells;

  /// The index of the page it stands on, counted from 0.
  final int page;
}

/// A table that was found in a file.
final class PdfFoundTable {
  const PdfFoundTable({
    required this.rows,
    required this.columnCount,
    required this.isRightToLeft,
  });

  final List<PdfFoundRow> rows;
  final int columnCount;

  /// Whether the first column is at the right.
  final bool isRightToLeft;

  /// The text of each row, one for each column. A merged cell has its text at
  /// its first place, and an empty one at the others.
  List<List<String>> get texts => <List<String>>[
    for (final row in rows)
      () {
        final texts = List<String>.filled(columnCount, '');
        for (final cell in row.cells) {
          texts[cell.column] = cell.text;
        }
        return texts;
      }(),
  ];
}
