import '../objects/pdf_object.dart';
import 'edit_source.dart';

/// The layers of all [sources] together, and which of them are hidden. Without
/// this, what a file hides would show. `null` when there are none.
PdfDictionary? layersOf(Iterable<EditSource> sources) {
  final groups = <PdfObject>[];
  final hidden = <PdfObject>[];
  final lists = <String, List<PdfObject>>{};
  for (final source in sources) {
    final reader = source.reader;
    final layers = source.dictionary(source.catalog['OCProperties']);
    final settings = source.dictionary(layers['D']);
    List<PdfObject> listOf(PdfObject? object) =>
        switch (reader.attempt(() => reader.resolve(object), const PdfNull())) {
          PdfArray(:final items) => items,
          _ => const <PdfObject>[],
        };
    Iterable<PdfObject> copied(List<PdfObject> items) =>
        items.map(source.copier.copy);

    final own = listOf(layers['OCGs']);
    groups.addAll(copied(own));
    final isHiddenAtFirst = switch (reader.attempt(
      () => reader.resolve(settings['BaseState']),
      const PdfNull(),
    )) {
      PdfName(value: 'OFF') => true,
      _ => false,
    };
    if (isHiddenAtFirst) {
      final shown = <int>{
        for (final item in listOf(settings['ON']))
          if (item is PdfReference) item.number,
      };
      hidden.addAll(
        copied(<PdfObject>[
          for (final item in own)
            if (item is! PdfReference || !shown.contains(item.number)) item,
        ]),
      );
    } else {
      hidden.addAll(copied(listOf(settings['OFF'])));
    }
    for (final key in const <String>['Order', 'AS', 'RBGroups', 'Locked']) {
      (lists[key] ??= <PdfObject>[]).addAll(copied(listOf(settings[key])));
    }
  }
  if (groups.isEmpty) return null;
  return PdfDictionary(<String, PdfObject>{
    'OCGs': PdfArray(groups),
    'D': PdfDictionary(<String, PdfObject>{
      'OFF': PdfArray(hidden),
      for (final MapEntry(:key, :value) in lists.entries)
        if (value.isNotEmpty) key: PdfArray(value),
    }),
  });
}
