import '../objects/pdf_object.dart';
import '../write/pdf_file_writer.dart';
import 'edit_source.dart';

/// A bookmark as it is written, with those below it.
final class _Bookmark {
  _Bookmark(this.entries, this.below, {required this.isOpen});

  final Map<String, PdfObject> entries;
  final List<_Bookmark> below;
  final bool isOpen;

  /// How many are seen below this one when it is open.
  int get seen =>
      below.fold(0, (sum, one) => sum + 1 + (one.isOpen ? one.seen : 0));
}

/// Writes the bookmarks of all [sources], one file after the other. Gives
/// `null` when there are none.
PdfReference? writeBookmarks(Iterable<EditSource> sources, PdfFileWriter file) {
  final all = <_Bookmark>[
    for (final source in sources)
      ..._read(
        source,
        source.dictionary(source.catalog['Outlines'])['First'],
        <int>{},
        0,
      ),
  ];
  if (all.isEmpty) return null;
  final root = file.reserve();
  final (first, last) = _write(all, root, file);
  file.write(
    root,
    PdfDictionary(<String, PdfObject>{
      'Type': const PdfName('Outlines'),
      'First': first,
      'Last': last,
      'Count': PdfNumber(
        all.fold(0, (sum, one) => sum + 1 + (one.isOpen ? one.seen : 0)),
      ),
    }),
  );
  return root;
}

List<_Bookmark> _read(
  EditSource source,
  PdfObject? first,
  Set<int> seen,
  int depth,
) {
  const deepest = 64;
  final reader = source.reader;
  final found = <_Bookmark>[];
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
      _Bookmark(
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

(PdfReference, PdfReference) _write(
  List<_Bookmark> bookmarks,
  PdfReference parent,
  PdfFileWriter file,
) {
  final places = <PdfReference>[for (final _ in bookmarks) file.reserve()];
  for (final (i, one) in bookmarks.indexed) {
    final ends = one.below.isEmpty ? null : _write(one.below, places[i], file);
    file.write(
      places[i],
      PdfDictionary(<String, PdfObject>{
        ...one.entries,
        'Parent': parent,
        if (i > 0) 'Prev': places[i - 1],
        if (i + 1 < places.length) 'Next': places[i + 1],
        if (ends != null) ...<String, PdfObject>{
          'First': ends.$1,
          'Last': ends.$2,
          'Count': PdfNumber(one.isOpen ? one.seen : -one.seen),
        },
      }),
    );
  }
  return (places.first, places.last);
}
