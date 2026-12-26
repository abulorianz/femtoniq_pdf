import 'dart:math';

import 'aligned_tables.dart';
import 'drawn_lines.dart';
import 'found_table.dart';
import 'lined_tables.dart';
import 'matrix.dart';
import 'table_draft.dart';
import 'text_pieces.dart';

/// A table, and where it is on its page.
typedef PlacedTable = ({PdfFoundTable table, double top, double bottom});

/// The tables of the page with this index, from the top down. Lines that are
/// drawn come first, and how the text is aligned counts where there are none.
List<PlacedTable> tablesOf(
  List<TextPiece> pieces,
  List<DrawnLine> lines, {
  required int page,
  required bool isRecognized,
}) {
  // A wide table is often turned to stand on a high page.
  final angle = _mostUsedAngle(pieces);
  final upright = angle == 0
      ? pieces
      : <TextPiece>[
          for (final piece in pieces)
            piece.turnedTo((piece.angle - angle) % 360),
        ];
  final (cosine, sine) = turnOf(angle);
  final lined = LinedTables(<DrawnLine>[
    for (final line in lines) line.turned(cosine, sine),
  ], upright);
  final drafts = <TableDraft>[
    ...lined.found,
    ...alignedTablesOf(lined.rest, lined.lines),
  ]..sort((a, b) => b.top.compareTo(a.top));
  final back = Matrix(cosine, sine, -sine, cosine, 0, 0);
  return <PlacedTable>[
    for (final draft in drafts)
      () {
        final (left: _, right: _, :top, :bottom) = back.boxOf(
          draft.left,
          draft.right,
          draft.top,
          draft.bottom,
        );
        return (
          table: draft.read(page, back, isRecognized: isRecognized),
          top: top,
          bottom: bottom,
        );
      }(),
  ];
}

/// 0, 90, 180 or 270.
int _mostUsedAngle(List<TextPiece> pieces) {
  final counts = <int, int>{0: 0};
  for (final piece in pieces) {
    if (piece.angle % 90 == 0) {
      counts[piece.angle] = (counts[piece.angle] ?? 0) + 1;
    }
  }
  final most = counts.values.reduce(max);
  return counts.keys.firstWhere((angle) => counts[angle] == most);
}
