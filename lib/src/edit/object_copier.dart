import '../objects/pdf_object.dart';
import '../read/pdf_file_reader.dart';
import '../read/pdf_read_result.dart';
import '../write/pdf_file_writer.dart';

/// Copies objects of one file into a new one, each once, however often it is
/// pointed to.
final class ObjectCopier {
  ObjectCopier(this._from, this._to, this._pages);

  final PdfFileReader _from;
  final PdfFileWriter _to;

  /// The new places of the pages that are taken, by their old numbers.
  final Map<int, PdfReference> _pages;
  final Map<int, PdfReference> _copies = <int, PdfReference>{};
  final List<int> _waiting = <int>[];

  /// [object] with its references led to the new file. What they point to is
  /// written by [writeWaiting].
  PdfObject copy(PdfObject object) => switch (object) {
    PdfReference(:final number) => _pages[number] ?? _copyOf(number),
    PdfArray(:final items) => PdfArray(<PdfObject>[
      for (final item in items) copy(item),
    ]),
    PdfDictionary(:final entries) => PdfDictionary(copyAll(entries)),
    PdfStream(:final dictionary, :final data) => PdfStream(
      PdfDictionary(copyAll(_withoutLock(dictionary.entries))),
      data,
    ),
    PdfNumber(:final value) => PdfNumber.exact(value),
    _ => object,
  };

  Map<String, PdfObject> copyAll(Map<String, PdfObject> entries) =>
      <String, PdfObject>{
        for (final MapEntry(:key, :value) in entries.entries) key: copy(value),
      };

  PdfReference _copyOf(int number) => _copies[number] ??= () {
    _waiting.add(number);
    return _to.reserve();
  }();

  /// The length is stated anew, and a filter that unlocks has nothing to do.
  Map<String, PdfObject> _withoutLock(Map<String, PdfObject> entries) {
    final kept = <String, PdfObject>{...entries}..remove('Length');
    final filter = _from.resolve(entries['Filter']);
    if (filter is! PdfArray || filter.items.isEmpty) return kept;
    if (_from.resolve(filter.items.first) case PdfName(value: 'Crypt')) {
      kept['Filter'] = PdfArray(filter.items.sublist(1));
      if (_from.resolve(entries['DecodeParms']) case PdfArray(:final items)) {
        kept['DecodeParms'] = PdfArray(items.skip(1).toList());
      }
    }
    return kept;
  }

  /// Writes all that was pointed to and is not written yet.
  void writeWaiting() {
    while (_waiting.isNotEmpty) {
      final number = _waiting.removeLast();
      _to.write(_copies[number]!, _read(number));
    }
  }

  PdfObject _read(int number) {
    try {
      final object = _from.resolve(PdfReference(number));
      // The list of pages is a new one, and pages that are not taken stay out.
      final entries = object is PdfDictionary ? object.entries : null;
      if (entries?['Type'] case PdfName(
        value: 'Page' || 'Pages' || 'Catalog',
      )) {
        return const PdfNull();
      }
      return copy(object);
    } on ReadStopped catch (stop) {
      if (stop.error != PdfReadError.damaged) rethrow;
      _from.repairs.add(PdfRepair.missing);
      return const PdfNull();
    }
  }
}
