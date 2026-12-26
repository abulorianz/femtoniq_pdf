import 'dart:math';

import 'drawn_lines.dart';
import 'found_table.dart';
import 'line_grid.dart';
import 'matrix.dart';
import 'reading_order.dart';
import 'table_draft.dart';
import 'table_rows.dart';
import 'text_lines.dart';
import 'text_pieces.dart';

/// Finds the tables of a page that lines are drawn around.
///
/// Each of the [pieces] goes into one cell of one table at most. The others
/// are left in [rest].
final class LinedTables {
  LinedTables(this.lines, List<TextPiece> pieces) {
    // The smallest first: what stands in a table inside a cell belongs there.
    final grids = gridsOf(lines)..sort((a, b) => a.area.compareTo(b.area));
    rest = pieces;
    final inner = <TableDraft>[];
    for (final grid in grids) {
      final filled = _FilledGrid(grid, rest);
      final draft = filled.draft();
      if (draft == null || !draft.isTable) continue;
      for (final other in inner) {
        filled
            .cellAt(
              (other.left + other.right) / 2,
              (other.top + other.bottom) / 2,
            )
            ?.doubts
            .add(PdfCellDoubt.tableInside);
      }
      rest = filled.outside;
      inner.add(draft);
      found.add(draft);
    }
  }

  final List<DrawnLine> lines;
  final List<TableDraft> found = <TableDraft>[];
  late List<TextPiece> rest;
}

/// The middle of a piece, on the page.
Point<double> middleOf(TextPiece piece) {
  final along = (piece.left + piece.right) / 2;
  final up = piece.baseline + piece.size * 0.25;
  if (piece.angle == 0) return Point<double>(along, up);
  final (cosine, sine) = turnOf(piece.angle);
  return Point<double>(along * cosine - up * sine, along * sine + up * cosine);
}

final class _FilledGrid {
  _FilledGrid(this._grid, List<TextPiece> pieces) {
    final upright = <TextPiece>[];
    for (final piece in pieces) {
      final middle = middleOf(piece);
      final cell = _grid.at(middle.x, middle.y);
      if (cell == null || !_fits(piece, cell)) {
        outside.add(piece);
      } else if (piece.angle == 0) {
        upright.add(piece);
      } else {
        _draftOf(cell).pieces.add(piece);
      }
    }
    var last = const <TextPiece>[];
    for (final text in _textsOf(upright)) {
      _addText(text);
      if (last.isNotEmpty) _noteClose(last.last, text.first);
      last = text;
    }
    // The order they were drawn in says how some were typed.
    final order = Map<TextPiece, int>.identity()
      ..addEntries(<MapEntry<TextPiece, int>>[
        for (final (i, piece) in pieces.indexed) MapEntry(piece, i),
      ]);
    for (final draft in _drafts.values) {
      draft.pieces.sort((a, b) => order[a]!.compareTo(order[b]!));
    }
  }

  final LineGrid _grid;
  final List<TextPiece> outside = <TextPiece>[];
  late final Map<GridCell, DraftCell> _drafts = Map<GridCell, DraftCell>.of(
    <GridCell, DraftCell>{
      for (final cell in _grid.cells)
        cell: DraftCell(
          column: cell.column,
          columnSpan: cell.columnEnd - cell.column,
          row: cell.row,
          rowSpan: cell.rowEnd - cell.row,
          left: _grid.across[cell.column],
          right: _grid.across[cell.columnEnd],
          top: _grid.down[cell.row],
          bottom: _grid.down[cell.rowEnd],
          doubts: <PdfCellDoubt>{if (!cell.isClear) PdfCellDoubt.unclearLines},
        ),
    },
  );

  /// Whether [piece] can be the text of [cell]. A pale word over the whole page
  /// is askew, or higher than a cell.
  bool _fits(TextPiece piece, GridCell cell) {
    if (piece.angle % 90 != 0) return false;
    final draft = _draftOf(cell);
    return piece.size * 0.7 < draft.top - draft.bottom ||
        piece.angle % 180 != 0;
  }

  DraftCell _draftOf(GridCell cell) => _drafts[cell]!;

  DraftCell? cellAt(double x, double y) => switch (_grid.at(x, y)) {
    final cell? => _draftOf(cell),
    null => null,
  };

  /// The [pieces] that were drawn one right after the other, with no room
  /// between them: they are one text. Spaces that are typed can fill the room
  /// between columns, so two of them end it.
  static List<List<TextPiece>> _textsOf(List<TextPiece> pieces) {
    final texts = <List<TextPiece>>[];
    var spaces = 0;
    for (final piece in pieces) {
      if (texts.isEmpty || !_isNext(texts.last.last, piece) || spaces > 1) {
        texts.add(<TextPiece>[]);
      }
      texts.last.add(piece);
      spaces = piece.text.trim().isEmpty ? spaces + 1 : 0;
    }
    return texts;
  }

  static bool _isNext(TextPiece last, TextPiece next) =>
      (last.baseline - next.baseline).abs() < next.size * 0.1 &&
      _gapBetween(last, next) < next.size * 0.06;

  /// Below zero where they overlap.
  static double _gapBetween(TextPiece a, TextPiece b) =>
      max(_leftOf(b) - _rightOf(a), _leftOf(a) - _rightOf(b));

  static double _leftOf(TextPiece piece) => min(piece.left, piece.right);
  static double _rightOf(TextPiece piece) => max(piece.left, piece.right);

  DraftCell _cellOf(TextPiece piece) {
    final middle = middleOf(piece);
    return cellAt(middle.x, middle.y)!;
  }

  void _addText(List<TextPiece> text) {
    final cells = <DraftCell>{
      for (final piece in text)
        if (piece.text.trim().isNotEmpty) _cellOf(piece),
    };
    if (cells.isEmpty) return;
    final whole = cells.length == 1 ? cells.first : _ownerOf(text, cells);
    whole.pieces.addAll(text);
    final deep = text.first.size * 0.5;
    final isOut = text.any(
      (piece) =>
          piece.text.trim().isNotEmpty &&
          (_leftOf(piece) < whole.left - deep ||
              _rightOf(piece) > whole.right + deep),
    );
    if (!isOut && cells.length == 1) return;
    for (final cell in <DraftCell>{whole, ...cells}) {
      cell.doubts.add(PdfCellDoubt.crossesLine);
    }
  }

  /// The cell of a text that goes over lines. It starts at a side of its own
  /// cell, and ends anywhere in the others.
  static DraftCell _ownerOf(List<TextPiece> text, Set<DraftCell> cells) {
    final left = text.map(_leftOf).reduce(min);
    final right = text.map(_rightOf).reduce(max);
    final first = cells.reduce((a, b) => a.left <= b.left ? a : b);
    final last = cells.reduce((a, b) => a.right >= b.right ? a : b);
    final (before, after) = (left - first.left, last.right - right);
    // Words start where they are read from, when they stand at that side.
    final near = text.first.size * 1.5;
    final lean = TextBlock(text).lean;
    if (lean < 0 && before.abs() < near) return first;
    if (lean > 0 && after.abs() < near) return last;
    return before.abs() <= after.abs() ? first : last;
  }

  /// Two words with no more than a space between them can be one text too, with
  /// a line that goes through it.
  void _noteClose(TextPiece last, TextPiece next) {
    if ((last.baseline - next.baseline).abs() >= next.size * 0.1) return;
    if (last.text.trim().isEmpty || next.text.trim().isEmpty) return;
    final gap = _gapBetween(last, next) / next.size;
    if (gap < 0 || gap > 0.36) return;
    final (a, b) = (_cellOf(last), _cellOf(next));
    if (identical(a, b)) return;
    a.doubts.add(PdfCellDoubt.crossesLine);
    b.doubts.add(PdfCellDoubt.crossesLine);
  }

  TableDraft? draft() {
    var cells = _drafts.values.toList();
    var columnCount = _grid.across.length - 1;
    var rowCount = _grid.down.length - 1;

    // Double lines leave thin strips, and a line that reaches out of the table
    // makes a column with nothing in it.
    bool isEmpty(bool Function(DraftCell) isIn) =>
        cells.where(isIn).every((cell) => !cell.hasText);
    for (var column = columnCount - 1; column >= 0; column--) {
      final width = _grid.across[column + 1] - _grid.across[column];
      bool isIn(DraftCell cell) =>
          cell.column == column && cell.columnSpan == 1;
      final isWhole =
          cells.where(isIn).fold(0, (sum, cell) => sum + cell.rowSpan) ==
          rowCount;
      final isThin =
          width < 5 ||
          column == 0 && _grid.open.left ||
          column == _grid.across.length - 2 && _grid.open.right;
      if (columnCount > 2 && isWhole && isThin && isEmpty(isIn)) {
        cells = <DraftCell>[
          for (final cell in cells)
            if (!isIn(cell)) cell..column -= cell.column > column ? 1 : 0,
        ];
        columnCount--;
      }
    }
    for (var row = rowCount - 1; row >= 0; row--) {
      final height = _grid.down[row] - _grid.down[row + 1];
      bool isIn(DraftCell cell) => cell.row == row && cell.rowSpan == 1;
      final isWhole =
          cells.where(isIn).fold(0, (sum, cell) => sum + cell.columnSpan) ==
          columnCount;
      final isThin =
          height < 5 ||
          row == 0 && _grid.open.top ||
          row == _grid.down.length - 2 && _grid.open.bottom;
      if (rowCount > 2 && isWhole && isThin && isEmpty(isIn)) {
        cells = <DraftCell>[
          for (final cell in cells)
            if (!isIn(cell)) cell..row -= cell.row > row ? 1 : 0,
        ];
        rowCount--;
      }
    }
    return _divided(TableDraft(cells, columnCount, rowCount));
  }

  /// Many tables have lines between their columns only. A row whose cells all
  /// have several lines at the same heights is several rows.
  static TableDraft _divided(TableDraft table) {
    final cells = <DraftCell>[];
    var added = 0;
    for (var row = 0; row < table.rowCount; row++) {
      final own = table.cells.where((cell) => cell.row == row).toList();
      final parts = _partsOf(own, table);
      for (final cell in own) {
        if (parts == null) {
          cells.add(cell..row += added);
          continue;
        }
        for (final (i, part) in parts.indexed) {
          cells.add(
            DraftCell(
              column: cell.column,
              row: row + added + i,
              left: cell.left,
              right: cell.right,
              top: i == 0 ? cell.top : part.top,
              bottom: i == parts.length - 1 ? cell.bottom : parts[i + 1].top,
              doubts: <PdfCellDoubt>{
                ...cell.doubts,
                PdfCellDoubt.noLines,
                if (part.row.mayBelongAbove) PdfCellDoubt.mayBelongAbove,
              },
              pieces: <TextPiece>[
                for (final line in part.row.lines)
                  ...?line.columns[cell.column],
              ],
            ),
          );
        }
      }
      if (parts != null) added += parts.length - 1;
    }
    return TableDraft(cells, table.columnCount, table.rowCount + added);
  }

  static List<({TextRow row, double top})>? _partsOf(
    List<DraftCell> cells,
    TableDraft table,
  ) {
    const least = 3;
    if (cells.length != table.columnCount || cells.length < 2) return null;
    if (cells.any((cell) => cell.rowSpan > 1 || cell.columnSpan > 1)) {
      return null;
    }
    final byPiece = Map<TextPiece, int>.identity();
    for (final cell in cells) {
      for (final piece in cell.pieces) {
        if (piece.angle != 0) return null;
        byPiece[piece] = cell.column;
      }
    }
    final lines = <ColumnLine>[
      for (final line in blockLinesOf(byPiece.keys.toList()))
        (baseline: line.first.first.baseline, columns: <int, List<TextPiece>>{})
          ..columns.addAll(_byColumn(line, byPiece)),
    ];
    // Most of the columns have something on almost all of the rows.
    final whole = lines
        .where((line) => isWholeLine(line, cells.length))
        .toList();
    if (whole.length < 2) return null;
    final even = cells.where(
      (cell) =>
          whole.where((line) => line.columns.containsKey(cell.column)).length >=
          whole.length * 0.8,
    );
    if (even.length < 2 || even.length <= cells.length / 2) return null;
    if (whole.length < least) {
      // Two rows, or one with two lines in each cell.
      for (final cell in cells) {
        cell.doubts.add(PdfCellDoubt.mayBeMoreRows);
      }
      return null;
    }
    final rows = rowsOf(lines, cells.length);
    return <({TextRow row, double top})>[
      for (final row in rows)
        (
          row: row,
          top:
              row.lines.first.baseline +
              row.lines.first.columns.values.first.first.size,
        ),
    ];
  }

  static Map<int, List<TextPiece>> _byColumn(
    List<List<TextPiece>> line,
    Map<TextPiece, int> columnOf,
  ) {
    final columns = <int, List<TextPiece>>{};
    for (final block in line) {
      for (final piece in block) {
        (columns[columnOf[piece]!] ??= <TextPiece>[]).add(piece);
      }
    }
    return columns;
  }
}
