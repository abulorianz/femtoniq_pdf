import 'dart:math';

import 'drawn_lines.dart';
import 'found_table.dart';
import 'table_draft.dart';
import 'table_rows.dart';
import 'text_lines.dart';
import 'text_pieces.dart';

/// A text with no wide gap in it.
typedef _Block = ({double left, double right, List<TextPiece> pieces});
typedef _Line = ({double baseline, double size, List<_Block> blocks});
typedef _Strip = ({double left, double right});

/// Finds tables with no lines between their columns, by strips that stay free
/// all the way down.
List<TableDraft> alignedTablesOf(
  List<TextPiece> pieces,
  List<DrawnLine> drawn,
) {
  final upright = pieces.where((piece) => piece.angle == 0).toList();
  final spaces = <TextPiece>[
    for (final piece in upright)
      if (piece.text.trim().isEmpty) piece,
  ];
  final letters = <TextPiece>[
    for (final piece in upright)
      if (piece.text.trim().isNotEmpty) piece,
  ];
  var lines = _linesOf(letters, 0.45);
  // A program that types the spaces between words leaves a gap without one only
  // between texts that have nothing to do with each other.
  if (spaces.length * 20 > letters.length) {
    lines = <_Line>[for (final line in lines) _cutWithoutSpace(line, spaces)];
  }
  return _tablesIn(lines, drawn, 0);
}

/// Cuts [line] where there is a gap with none of [spaces] in it.
_Line _cutWithoutSpace(_Line line, List<TextPiece> spaces) {
  final middles = <double>[
    for (final space in spaces)
      if ((space.baseline - line.baseline).abs() < line.size * 0.3)
        (space.left + space.right) / 2,
  ];
  final blocks = <_Block>[];
  for (final block in line.blocks) {
    final byPlace = block.pieces.toList()
      ..sort((a, b) => _leftOf(a).compareTo(_leftOf(b)));
    var part = <TextPiece>[];
    var right = double.negativeInfinity;
    void end() {
      if (part.isEmpty) return;
      // In the order they were drawn, which says how they were typed.
      final own = Set<TextPiece>.identity()..addAll(part);
      blocks.add(_blockOf(block.pieces.where(own.contains).toList()));
      part = <TextPiece>[];
    }

    for (final piece in byPlace) {
      final left = _leftOf(piece);
      if (left - right > line.size * 0.15 &&
          !middles.any((middle) => middle > right && middle < left)) {
        end();
      }
      part.add(piece);
      right = max(right, _rightOf(piece));
    }
    end();
  }
  return (baseline: line.baseline, size: line.size, blocks: blocks);
}

double _leftOf(TextPiece piece) => min(piece.left, piece.right);
double _rightOf(TextPiece piece) => max(piece.left, piece.right);

_Block _blockOf(List<TextPiece> pieces) => (
  left: pieces.map(_leftOf).reduce(min),
  right: pieces.map(_rightOf).reduce(max),
  pieces: pieces,
);

List<_Line> _linesOf(List<TextPiece> pieces, double gap) => <_Line>[
  for (final line in blockLinesOf(pieces, gap: gap))
    (
      baseline: line.first.first.baseline,
      size: line.first.first.size,
      blocks: <_Block>[for (final block in line) _blockOf(block)]
        ..sort((a, b) => a.left.compareTo(b.left)),
    ),
];

List<TableDraft> _tablesIn(
  List<_Line> lines,
  List<DrawnLine> drawn,
  int depth,
) {
  if (lines.length < _leastRows || depth > 32) return const <TableDraft>[];
  final found = _bestIn(lines);
  if (found == null) return const <TableDraft>[];
  final best = _withHeadings(lines, found);
  return <TableDraft>[
    ..._tablesIn(lines.sublist(0, best.from), drawn, depth + 1),
    _draftOf(best.lines, best.columns, drawn),
    ..._tablesIn(lines.sublist(best.to), drawn, depth + 1),
  ];
}

/// Fewer lines with more than one text are no table.
const int _leastRows = 3;

/// More lines than a page of text has.
const int _mostRows = 250;

typedef _Run = ({int from, int to, List<_Strip> columns});

/// The run of lines that makes the most of a table.
_Run? _bestIn(List<_Line> lines) {
  _Run? best;
  var bestScore = 0;
  for (var from = 0; from < lines.length; from++) {
    if (lines[from].blocks.length < 2) continue;
    var columns = <_Strip>[];
    var rows = 0;
    final end = min(lines.length, from + _mostRows);
    for (var i = from; i < end; i++) {
      final line = lines[i];
      if (i > from &&
          lines[i - 1].baseline - line.baseline > max(line.size, 6) * 4) {
        break;
      }
      columns = _withBlocks(columns, line);
      if (columns.length < 2) break;
      if (line.blocks.length < 2) continue;
      rows++;
      final score = (columns.length - 1) * rows;
      if (rows < _leastRows || score <= bestScore) continue;
      final run = (from: from, to: i + 1, columns: columns);
      if (!_isTable(lines.sublist(from, i + 1), columns)) continue;
      best = run;
      bestScore = score;
    }
  }
  if (best == null) return null;
  // The last text may go on below its row.
  var (:from, :to, :columns) = best;
  final step = rowStepOf(<ColumnLine>[
    for (final line in lines.sublist(from, to))
      (baseline: line.baseline, columns: _byColumn(line, columns)),
  ], columns.length);
  while (to < lines.length &&
      lines[to].blocks.length == 1 &&
      lines[to - 1].baseline - lines[to].baseline < step * 0.85) {
    final wider = _withBlocks(columns, lines[to]);
    if (wider.length < columns.length) break;
    columns = wider;
    to++;
  }
  return (from: from, to: to, columns: columns);
}

/// Headings can stand closer to each other than the texts below them. When each
/// word of the line above has a column of its own, it is the headings.
({int from, int to, List<_Line> lines, List<_Strip> columns}) _withHeadings(
  List<_Line> lines,
  _Run run,
) {
  final (:from, :to, :columns) = run;
  final own = lines.sublist(from, to);
  final same = (from: from, to: to, lines: own, columns: columns);
  if (from == 0 || columns.length < 3) return same;
  final above = lines[from - 1];
  if (above.baseline - own.first.baseline > above.size * 4) return same;
  final parts = _linesOf(<TextPiece>[
    for (final block in above.blocks) ...block.pieces,
  ], 0.17);
  if (parts.length != 1) return same;
  final words = parts.first;
  final wider = _withBlocks(columns, words);
  if (wider.length != columns.length) return same;
  final filled = <int>{for (final word in words.blocks) _columnAt(wider, word)};
  if (filled.length < columns.length) return same;
  return (
    from: from - 1,
    to: to,
    lines: <_Line>[words, ...own],
    columns: wider,
  );
}

/// The strips that text stands in, with those of [line].
List<_Strip> _withBlocks(List<_Strip> columns, _Line line) {
  final room = max(1.5, line.size * 0.25);
  final all = <_Strip>[
    ...columns,
    for (final block in line.blocks) (left: block.left, right: block.right),
  ]..sort((a, b) => a.left.compareTo(b.left));
  final joined = <_Strip>[];
  for (final strip in all) {
    if (joined.isNotEmpty && strip.left - joined.last.right < room) {
      final last = joined.removeLast();
      joined.add((left: last.left, right: max(last.right, strip.right)));
    } else {
      joined.add(strip);
    }
  }
  return joined;
}

int _columnAt(List<_Strip> columns, _Block block) {
  final middle = (block.left + block.right) / 2;
  return columns.indexWhere(
    (column) => middle >= column.left && middle <= column.right,
  );
}

bool _isTable(List<_Line> lines, List<_Strip> columns) {
  final byColumn = List<List<(_Block, double)>>.generate(
    columns.length,
    (_) => <(_Block, double)>[],
  );
  var rows = 0;
  var filled = 0;
  for (final line in lines) {
    if (line.blocks.length > 1) {
      rows++;
      filled += line.blocks.length;
    }
    for (final block in line.blocks) {
      byColumn[_columnAt(columns, block)].add((block, line.size));
    }
  }
  if (filled < rows * columns.length * 0.6) return false;
  if (byColumn.where(_isRunningText).length > 1) return false;
  if (columns.length == 2 && byColumn.any(_isListMark)) return false;
  return byColumn.where(_isAligned).length > columns.length * 0.6;
}

/// Lines of text fill their column.
bool _isRunningText(List<(_Block, double)> blocks) {
  final left = blocks.map((entry) => entry.$1.left).reduce(min);
  final right = blocks.map((entry) => entry.$1.right).reduce(max);
  final used = blocks.fold(
    0.0,
    (sum, entry) => sum + entry.$1.right - entry.$1.left,
  );
  return right - left > blocks.first.$2 * 12 &&
      used / blocks.length > (right - left) * 0.7;
}

final RegExp _mark = RegExp(
  r'^(?:[^\p{L}\p{N}]|\(?[\p{L}\p{N}]{1,3}[.)\-:])$',
  unicode: true,
);

/// The points or numbers in front of a list.
bool _isListMark(List<(_Block, double)> blocks) => blocks.every(
  (entry) =>
      _mark.hasMatch(entry.$1.pieces.map((piece) => piece.text).join().trim()),
);

/// Whether most texts of a column start, end or have their middle at one
/// place.
bool _isAligned(List<(_Block, double)> blocks) {
  if (blocks.length < 2) return true;
  bool isEven(double Function(_Block) sideOf) {
    final sides = <double>[for (final (block, _) in blocks) sideOf(block)]
      ..sort();
    final near = max(1.0, blocks.first.$2 * 0.25);
    final middle = sides[sides.length ~/ 2];
    return sides.where((side) => (side - middle).abs() <= near).length >=
        blocks.length * 0.6;
  }

  return isEven((block) => block.left) ||
      isEven((block) => block.right) ||
      isEven((block) => (block.left + block.right) / 2);
}

TableDraft _draftOf(
  List<_Line> lines,
  List<_Strip> columns,
  List<DrawnLine> drawn,
) {
  final own = <ColumnLine>[
    for (final line in lines)
      (baseline: line.baseline, columns: _byColumn(line, columns)),
  ];
  final rows =
      _betweenLines(own, columns, drawn) ?? rowsOf(own, columns.length);
  // The lines of borders and of cells are in the middle of the free room.
  final sides = <double>[
    columns.first.left,
    for (var i = 1; i < columns.length; i++)
      (columns[i - 1].right + columns[i].left) / 2,
    columns.last.right,
  ];
  double topOf(TextRow row) =>
      row.lines.first.baseline +
      row.lines.first.columns.values.first.first.size * 0.9;
  return TableDraft(
    <DraftCell>[
      for (final (i, row) in rows.indexed)
        for (var column = 0; column < columns.length; column++)
          DraftCell(
            column: column,
            row: i,
            left: sides[column],
            right: sides[column + 1],
            top: topOf(row),
            bottom: i + 1 < rows.length
                ? topOf(rows[i + 1])
                : row.lines.last.baseline - lines.last.size * 0.3,
            doubts: <PdfCellDoubt>{
              PdfCellDoubt.noLines,
              if (row.mayBelongAbove) PdfCellDoubt.mayBelongAbove,
            },
            pieces: <TextPiece>[
              for (final line in row.lines) ...?line.columns[column],
            ],
          ),
    ],
    columns.length,
    rows.length,
  );
}

Map<int, List<TextPiece>> _byColumn(_Line line, List<_Strip> columns) {
  final found = <int, List<TextPiece>>{};
  for (final block in line.blocks) {
    (found[_columnAt(columns, block)] ??= <TextPiece>[]).addAll(block.pieces);
  }
  return found;
}

/// The rows of a table that has lines between them, but not between its
/// columns. `null` when there is no line for each row.
List<TextRow>? _betweenLines(
  List<ColumnLine> lines,
  List<_Strip> columns,
  List<DrawnLine> drawn,
) {
  final (left, right) = (columns.first.left, columns.last.right);
  final heights = <double>[
    for (final line in drawn)
      if (!line.isUp &&
          min(line.to, right) - max(line.from, left) > (right - left) * 0.6)
        line.at,
  ];
  final rows = <TextRow>[];
  for (final (i, line) in lines.indexed) {
    final isNew =
        i == 0 ||
        heights.any((at) => at < lines[i - 1].baseline && at > line.baseline);
    if (isNew) {
      rows.add((lines: <ColumnLine>[line], mayBelongAbove: false));
    } else {
      rows.last.lines.add(line);
    }
  }
  // A line below the headings and one at the end are no lines for each row.
  final isEach =
      rows.length >= _leastRows &&
      rows.every(
        (row) => row.lines.where((line) => line.columns.length > 1).length <= 2,
      ) &&
      rows
              .where(
                (row) =>
                    row.lines.where((line) => line.columns.length > 1).length <=
                    1,
              )
              .length >
          rows.length * 0.7;
  return isEach ? rows : null;
}
