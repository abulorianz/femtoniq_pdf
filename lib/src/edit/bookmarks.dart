import '../objects/pdf_object.dart';
import '../write/outline.dart';
import '../write/pdf_file_writer.dart';
import 'edit_source.dart';

/// Writes the bookmarks of all [sources], one file after the other. Gives
/// `null` when there are none.
PdfReference? writeBookmarks(
  Iterable<EditSource> sources,
  PdfFileWriter file,
) => writeOutline(<OutlineItem>[
  for (final source in sources)
    ..._read(
      source,
      source.dictionary(source.catalog['Outlines'])['First'],
      <int>{},
      0,
    ),
], file);

List<OutlineItem> _read(
  EditSource source,
  PdfObject? first,
  Set<int> seen,
  int depth,
) {
  const deepest = 64;
  final reader = source.reader;
  final found = <OutlineItem>[];
  PdfObject? next = first;
  // Each has a number of its own, so a circle ends.
  while (next is PdfReference && seen.add(next.number) && depth < deepest) {
    final item = source.dictionary(next);
    next = item['Next'];
    final below = _read(source, item['First'], seen, depth + 1);
    final hadTarget = item['Dest'] != null || item['A'] != null;
    final target = source.newTarget(item);
    // One that leads nowhere any more stays for those below it.
    if (target.isEmpty && below.isEmpty && hadTarget) continue;
    final title = reader.attempt(
      () => reader.resolve(item['Title']),
      const PdfNull(),
    );
    if (title is! PdfString) continue;
    final count = reader.attempt(
      () => reader.resolve(item['Count']),
      const PdfNull(),
    );
    found.add(
      OutlineItem(
        <String, PdfObject>{
          'Title': title,
          ...target,
          for (final key in const <String>['C', 'F'])
            if (item[key] case final value?) key: source.copier.copy(value),
        },
        below,
        isOpen: count is PdfNumber && count.value > 0,
      ),
    );
  }
  return found;
}
