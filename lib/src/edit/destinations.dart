import 'dart:convert' show latin1;

import '../objects/pdf_object.dart';
import '../read/pdf_file_reader.dart';
import '../read/page_tree.dart';

/// Finds the pages that links and bookmarks of a file lead to.
final class Destinations {
  Destinations(this._file, List<PageNode> pages)
    : _pages = pages,
      _catalog = switch (_file.resolve(_file.trailer['Root'])) {
        final PdfDictionary catalog => catalog,
        _ => const PdfDictionary(<String, PdfObject>{}),
      };

  final PdfFileReader _file;
  final List<PageNode> _pages;
  final PdfDictionary _catalog;

  /// Names stand for places in many files.
  late final Map<String, PdfObject> _named = _readNames();

  /// The index of the page that [destination] leads to, and where on it, as the
  /// rest of the array says. `null` when there is no such page.
  ({int page, List<PdfObject> place})? find(PdfObject? destination) {
    var found = _file.resolve(destination);
    if (_nameOf(found) case final name?) found = _file.resolve(_named[name]);
    if (found is PdfDictionary) found = _file.resolve(found['D']);
    if (found is! PdfArray || found.items.isEmpty) return null;
    final page = switch (found.items.first) {
      PdfReference(:final number) => _pages.indexWhere(
        (page) => page.number == number,
      ),
      // Not allowed inside one file, but some programs write it.
      PdfNumber(:final int value) when value < _pages.length => value,
      _ => -1,
    };
    if (page < 0) return null;
    return (
      page: page,
      place: <PdfObject>[
        for (final item in found.items.skip(1)) _file.resolve(item),
      ],
    );
  }

  static String? _nameOf(PdfObject object) => switch (object) {
    PdfName(:final value) => value,
    PdfString(:final bytes) => latin1.decode(bytes),
    _ => null,
  };

  Map<String, PdfObject> _readNames() {
    final all = <String, PdfObject>{};
    if (_file.resolve(_catalog['Dests']) case PdfDictionary(:final entries)) {
      all.addAll(entries);
    }
    final names = _file.resolve(_catalog['Names']);
    if (names is! PdfDictionary) return all;
    final seen = <int>{};
    // A tree of lists: a name, its place, the next name and so on.
    final waiting = <PdfObject?>[names['Dests']];
    while (waiting.isNotEmpty) {
      final next = waiting.removeLast();
      if (next is PdfReference && !seen.add(next.number)) continue;
      final node = _file.resolve(next);
      if (node is! PdfDictionary) continue;
      if (_file.resolve(node['Kids']) case PdfArray(:final items)) {
        waiting.addAll(items);
      }
      if (_file.resolve(node['Names']) case PdfArray(:final items)) {
        for (var i = 0; i + 1 < items.length; i += 2) {
          final name = _nameOf(_file.resolve(items[i]));
          if (name != null) all[name] = items[i + 1];
        }
      }
    }
    return all;
  }
}
