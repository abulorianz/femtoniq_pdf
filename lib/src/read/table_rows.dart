import 'dart:math';

import 'text_pieces.dart';

/// Text on one line of a table with no lines between its rows, by the number of
/// its column.
typedef ColumnLine = ({double baseline, Map<int, List<TextPiece>> columns});

/// A row made of such lines.
typedef TextRow = ({List<ColumnLine> lines, bool mayBelongAbove});

/// Whether [line] has something in most of its columns, as the first line of a
/// row does, or the middle one.
bool isWholeLine(ColumnLine line, int columnCount) =>
    line.columns.length >= max(2, (columnCount / 2).ceil());

/// How far a row is from the next, when both are one line high.
double rowStepOf(List<ColumnLine> lines, int columnCount) {
  final next = <double>[];
  final any = <double>[];
  int? before;
  for (final (i, line) in lines.indexed) {
    if (!isWholeLine(line, columnCount)) continue;
    if (before != null) {
      final step = lines[before].baseline - line.baseline;
      any.add(step);
      if (before == i - 1) next.add(step);
    }
    before = i;
  }
  final steps = (next.isEmpty ? any : next)..sort();
  return steps.isEmpty ? 0 : steps[steps.length ~/ 2];
}

/// Puts [lines], from the top down, into rows. The lines of one text stand
/// closer to each other than rows do.
List<TextRow> rowsOf(List<ColumnLine> lines, int columnCount) {
  final step = rowStepOf(lines, columnCount) * 0.85;
  double gapBefore(int i) => i <= 0 || i >= lines.length
      ? double.infinity
      : lines[i - 1].baseline - lines[i].baseline;

  // Whether a line belongs to the row of the one before it.
  final goesOn = List<bool>.filled(lines.length + 1, false);
  for (final (i, line) in lines.indexed) {
    if (isWholeLine(line, columnCount)) continue;
    final (above, below) = (gapBefore(i), gapBefore(i + 1));
    if (min(above, below) >= step) continue;
    // A text that is higher than the others in its row can start above them.
    goesOn[above <= below ? i : i + 1] = true;
  }
  final rows = <TextRow>[];
  for (final (i, line) in lines.indexed) {
    if (i > 0 && goesOn[i]) {
      rows.last.lines.add(line);
      continue;
    }
    rows.add((
      lines: <ColumnLine>[line],
      // As far as any row, but with little in it: nothing tells which it is.
      mayBelongAbove:
          i > 0 &&
          !goesOn[i + 1] &&
          line.columns.length == 1 &&
          columnCount > 2,
    ));
  }
  return rows;
}
