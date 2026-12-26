import 'dart:math';

import 'drawn_lines.dart';

/// Boxes made by lines: the places between columns from left to right, and
/// between rows from the top down.
final class LineGrid {
  LineGrid(this.across, this.down, this.cells, this.open);

  final List<double> across;
  final List<double> down;
  final List<GridCell> cells;

  /// The sides with no line of their own. Lines that reach out to them say where
  /// they are.
  final OpenSides open;

  late final Map<(int, int), GridCell> _byPlace = <(int, int), GridCell>{
    for (final cell in cells)
      for (var column = cell.column; column < cell.columnEnd; column++)
        for (var row = cell.row; row < cell.rowEnd; row++) (column, row): cell,
  };

  /// The cell at a point of the page, if it is in the grid.
  GridCell? at(double x, double y) {
    if (x < across.first || x > across.last) return null;
    if (y > down.first || y < down.last) return null;
    final column = min(
      across.lastIndexWhere((line) => line <= x),
      across.length - 2,
    );
    final row = min(down.lastIndexWhere((line) => line >= y), down.length - 2);
    return _byPlace[(column, row)];
  }

  double get area => (across.last - across.first) * (down.first - down.last);
}

typedef OpenSides = ({bool left, bool right, bool top, bool bottom});

/// A box of a grid, from its first column and row up to before its last ones.
final class GridCell {
  GridCell(
    this.column,
    this.columnEnd,
    this.row,
    this.rowEnd, {
    this.isClear = true,
  });

  final int column;
  final int columnEnd;
  final int row;
  final int rowEnd;

  /// Whether the lines around it make a box.
  final bool isClear;
}

/// How far lines may be from each other, and still count as one or as touching.
/// Browsers leave a little room between the borders of cells.
const double _near = 3;

/// The grids that [lines] make.
List<LineGrid> gridsOf(List<DrawnLine> lines) {
  final across = _joined(lines.where((line) => !line.isUp), 0.5);
  final up = _joined(lines.where((line) => line.isUp), 0.5);
  // More than this is a drawing.
  if (across.length < 2 || across.length * up.length > 4000000) {
    return <LineGrid>[];
  }
  return <LineGrid>[
    for (final group in _touching(across, up)) ?_gridOf(group.$1, group.$2),
  ];
}

/// The lines that are almost at one place as one, where they meet.
List<DrawnLine> _joined(Iterable<DrawnLine> lines, double near) {
  final sorted = lines.toList()..sort((a, b) => a.at.compareTo(b.at));
  final joined = <DrawnLine>[];
  for (var i = 0; i < sorted.length;) {
    final at = sorted[i].at;
    final same = <DrawnLine>[];
    while (i < sorted.length && sorted[i].at - at <= near) {
      same.add(sorted[i++]);
    }
    same.sort((a, b) => a.from.compareTo(b.from));
    final middle = (at + same.map((line) => line.at).reduce(max)) / 2;
    var (from, to) = (same.first.from, same.first.to);
    void end() {
      // Shorter ones are dots, or the dashes of a letter.
      if (to - from > 5) {
        joined.add(DrawnLine(middle, from, to, isUp: same.first.isUp));
      }
    }

    for (final line in same.skip(1)) {
      if (line.from - to > _near) {
        end();
        from = line.from;
        to = line.to;
      } else {
        to = max(to, line.to);
      }
    }
    end();
  }
  return joined;
}

/// Groups of lines that touch each other.
List<(List<DrawnLine>, List<DrawnLine>)> _touching(
  List<DrawnLine> across,
  List<DrawnLine> up,
) {
  final group = List<int>.generate(across.length + up.length, (i) => i);
  int rootOf(int i) {
    var at = i;
    while (group[at] != at) {
      at = group[at] = group[group[at]];
    }
    return at;
  }

  for (final (i, line) in across.indexed) {
    for (final (j, other) in up.indexed) {
      if (other.at >= line.from - _near &&
          other.at <= line.to + _near &&
          line.at >= other.from - _near &&
          line.at <= other.to + _near) {
        group[rootOf(i)] = rootOf(across.length + j);
      }
    }
  }
  final groups = <int, (List<DrawnLine>, List<DrawnLine>)>{};
  for (var i = 0; i < group.length; i++) {
    final (first, second) = groups[rootOf(i)] ??= (
      <DrawnLine>[],
      <DrawnLine>[],
    );
    if (i < across.length) {
      first.add(across[i]);
    } else {
      second.add(up[i - across.length]);
    }
  }
  return groups.values.toList();
}

LineGrid? _gridOf(List<DrawnLine> across, List<DrawnLine> up) {
  if (across.isEmpty || up.isEmpty) return null;
  final (columns, isLeftOpen, isRightOpen) = _places(up, across);
  final (rows, isBottomOpen, isTopOpen) = _places(across, up);
  if (columns.length < 3 || rows.length < 3) return null;
  if (columns.length * rows.length > 200000) return null;
  final down = rows.reversed.toList();
  final (width, height) = (columns.length - 1, down.length - 1);

  // Which of the smallest boxes have a line at their right, and below them.
  bool isDrawn(List<DrawnLine> lines, double at, double from, double to) {
    var drawn = 0.0;
    for (final line in lines) {
      if ((line.at - at).abs() > _near) continue;
      drawn += max(0, min(line.to, to) - max(line.from, from));
    }
    return drawn > (to - from) / 2;
  }

  final isRightDrawn = <bool>[
    for (var row = 0; row < height; row++)
      for (var column = 0; column < width; column++)
        column == width - 1 ||
            isDrawn(up, columns[column + 1], down[row + 1], down[row]),
  ];
  final isBelowDrawn = <bool>[
    for (var row = 0; row < height; row++)
      for (var column = 0; column < width; column++)
        row == height - 1 ||
            isDrawn(
              across,
              down[row + 1],
              columns[column],
              columns[column + 1],
            ),
  ];

  // Those with no line between them are one cell.
  final isTaken = List<bool>.filled(width * height, false);
  final cells = <GridCell>[];
  for (var first = 0; first < isTaken.length; first++) {
    if (isTaken[first]) continue;
    final part = <int>[first];
    isTaken[first] = true;
    void take(int box) {
      if (isTaken[box]) return;
      isTaken[box] = true;
      part.add(box);
    }

    for (var i = 0; i < part.length; i++) {
      final box = part[i];
      final column = box % width;
      if (!isRightDrawn[box]) take(box + 1);
      if (!isBelowDrawn[box]) take(box + width);
      if (column > 0 && !isRightDrawn[box - 1]) take(box - 1);
      if (box >= width && !isBelowDrawn[box - width]) take(box - width);
    }
    final left = part.map((box) => box % width).reduce(min);
    final right = part.map((box) => box % width).reduce(max) + 1;
    final top = part.map((box) => box ~/ width).reduce(min);
    final bottom = part.map((box) => box ~/ width).reduce(max) + 1;
    if ((right - left) * (bottom - top) == part.length) {
      cells.add(GridCell(left, right, top, bottom));
    } else {
      for (final box in part) {
        final (column, row) = (box % width, box ~/ width);
        cells.add(GridCell(column, column + 1, row, row + 1, isClear: false));
      }
    }
  }
  return _withoutUnused(columns, down, cells, (
    left: isLeftOpen,
    right: isRightOpen,
    top: isTopOpen,
    bottom: isBottomOpen,
  ));
}

/// Where [lines] stand, and where the lines that go the [other] way end when
/// they reach out of them: many tables have no lines at their sides.
///
/// Says whether the first and the last place are such ends.
(List<double>, bool, bool) _places(
  List<DrawnLine> lines,
  List<DrawnLine> other,
) {
  final all = lines.map((line) => line.at).toList()..sort();
  final places = <double>[];
  for (final at in all) {
    if (places.isEmpty || at - places.last > _near) places.add(at);
  }
  final first = other.map((line) => line.from).reduce(min);
  final last = other.map((line) => line.to).reduce(max);
  final isFirstOpen = first < places.first - _near * 2;
  final isLastOpen = last > places.last + _near * 2;
  return (
    <double>[if (isFirstOpen) first, ...places, if (isLastOpen) last],
    isFirstOpen,
    isLastOpen,
  );
}

/// Leaves out the places where no cell starts.
LineGrid _withoutUnused(
  List<double> across,
  List<double> down,
  List<GridCell> cells,
  OpenSides open,
) {
  List<int> used(int Function(GridCell) start, int last) =>
      <int>{...cells.map(start), last}.toList()..sort();
  final columns = used((cell) => cell.column, across.length - 1);
  final rows = used((cell) => cell.row, down.length - 1);
  // A place inside a cell is not among them: the next one is its end.
  int placeIn(List<int> kept, int place) =>
      kept.indexWhere((one) => one >= place);
  return LineGrid(
    <double>[for (final place in columns) across[place]],
    <double>[for (final place in rows) down[place]],
    <GridCell>[
      for (final cell in cells)
        GridCell(
          placeIn(columns, cell.column),
          placeIn(columns, cell.columnEnd),
          placeIn(rows, cell.row),
          placeIn(rows, cell.rowEnd),
          isClear: cell.isClear,
        ),
    ],
    open,
  );
}
