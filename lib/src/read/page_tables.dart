import 'aligned_tables.dart';
import 'drawn_lines.dart';
import 'found_table.dart';
import 'lined_tables.dart';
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
  final lined = LinedTables(lines, pieces);
  final drafts = <({double top, double bottom, PdfFoundTable table})>[
    for (final draft in <TableDraft>[
      ...lined.found,
      ...alignedTablesOf(lined.rest, lines),
    ])
      (
        top: draft.top,
        bottom: draft.bottom,
        table: draft.read(page, isRecognized: isRecognized),
      ),
  ]..sort((a, b) => b.top.compareTo(a.top));
  return drafts;
}
