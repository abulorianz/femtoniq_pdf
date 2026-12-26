import 'dart:convert' show latin1;

import '../layout/laid_box.dart';
import '../objects/pdf_object.dart';
import '../write/outline.dart';
import '../write/pdf_file_writer.dart';
import 'drawn_page.dart';

/// The links and bookmarks of a document, page by page.
final class PageMarks {
  PageMarks(this._file);

  final PdfFileWriter _file;

  /// Links whose place may come later.
  final List<(PdfReference, PageLink, String)> _waiting =
      <(PdfReference, PageLink, String)>[];
  final Map<String, PdfArray> _places = <String, PdfArray>{};
  final List<({int level, OutlineItem item})> _bookmarks =
      <({int level, OutlineItem item})>[];

  /// Takes what is on [drawn], the page at [place]. Gives its links.
  List<PdfReference> take(DrawnPage drawn, PdfReference place) {
    for (final (:mark, :y) in drawn.places) {
      final here = PdfArray(<PdfObject>[
        place,
        const PdfName('XYZ'),
        const PdfNull(),
        PdfNumber(y),
        const PdfNull(),
      ]);
      if (mark.name case final name?) {
        if (_places.containsKey(name)) {
          throw StateError('there are two places with the name "$name"');
        }
        _places[name] = here;
      }
      if (mark.title case final title?) {
        final item = OutlineItem(
          <String, PdfObject>{'Title': PdfString.text(title), 'Dest': here},
          <OutlineItem>[],
          isOpen: true,
        );
        _bookmarks.add((level: mark.level, item: item));
      }
    }
    return <PdfReference>[
      for (final link in drawn.links)
        switch (link.target) {
          WebTarget(:final address) => _file.add(
            _noteOf(link, <String, PdfObject>{
              'A': PdfDictionary(<String, PdfObject>{
                'S': const PdfName('URI'),
                'URI': PdfString(latin1.encode(address)),
              }),
            }),
          ),
          PlaceTarget(:final name) => () {
            final note = _file.reserve();
            _waiting.add((note, link, name));
            return note;
          }(),
        },
    ];
  }

  /// Writes the links to places of the file, and the bookmarks. Gives the list
  /// of these, if there are any.
  PdfReference? close() {
    for (final (note, link, name) in _waiting) {
      final place = _places[name];
      if (place == null) {
        throw StateError('a link leads to "$name", and there is no such place');
      }
      _file.write(note, _noteOf(link, <String, PdfObject>{'Dest': place}));
    }
    final first = <OutlineItem>[];
    final above = <({int level, OutlineItem item})>[];
    for (final bookmark in _bookmarks) {
      while (above.isNotEmpty && above.last.level >= bookmark.level) {
        above.removeLast();
      }
      (above.isEmpty ? first : above.last.item.below).add(bookmark.item);
      above.add(bookmark);
    }
    return writeOutline(first, _file);
  }

  static PdfDictionary _noteOf(PageLink link, Map<String, PdfObject> target) =>
      PdfDictionary(<String, PdfObject>{
        'Type': const PdfName('Annot'),
        'Subtype': const PdfName('Link'),
        'Rect': PdfArray(<PdfObject>[
          PdfNumber(link.left),
          PdfNumber(link.bottom),
          PdfNumber(link.right),
          PdfNumber(link.top),
        ]),
        // No frame around it.
        'Border': const PdfArray(<PdfObject>[
          PdfNumber(0),
          PdfNumber(0),
          PdfNumber(0),
        ]),
        ...target,
      });
}
