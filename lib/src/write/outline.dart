import '../objects/pdf_object.dart';
import 'pdf_file_writer.dart';

/// A bookmark as it is written, with those below it.
final class OutlineItem {
  OutlineItem(this.entries, this.below, {required this.isOpen});

  final Map<String, PdfObject> entries;
  final List<OutlineItem> below;
  final bool isOpen;

  /// How many are seen below this one when it is open.
  int get seen =>
      below.fold(0, (sum, one) => sum + 1 + (one.isOpen ? one.seen : 0));
}

/// Writes the list of contents. Gives `null` when there is nothing in it.
PdfReference? writeOutline(List<OutlineItem> items, PdfFileWriter file) {
  if (items.isEmpty) return null;
  final root = file.reserve();
  final (first, last) = _write(items, root, file);
  file.write(
    root,
    PdfDictionary(<String, PdfObject>{
      'Type': const PdfName('Outlines'),
      'First': first,
      'Last': last,
      'Count': PdfNumber(
        items.fold(0, (sum, one) => sum + 1 + (one.isOpen ? one.seen : 0)),
      ),
    }),
  );
  return root;
}

(PdfReference, PdfReference) _write(
  List<OutlineItem> bookmarks,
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
