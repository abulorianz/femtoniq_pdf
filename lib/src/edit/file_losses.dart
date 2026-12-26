import '../objects/pdf_object.dart';
import 'edit_source.dart';
import 'pdf_edit_loss.dart';

/// Notes what [source] says of the file as a whole, and is not kept.
void noteFileLosses(EditSource source) {
  final EditSource(:catalog, :file, :losses) = source;
  final names = source.dictionary(catalog['Names']);
  final opening = source.dictionary(catalog['OpenAction']);
  if (names['EmbeddedFiles'] != null) losses.add(PdfEditLoss.attachments);
  if (names['JavaScript'] != null ||
      catalog['AA'] != null ||
      opening['JS'] != null) {
    losses.add(PdfEditLoss.scripts);
  }
  if (catalog['StructTreeRoot'] != null) losses.add(PdfEditLoss.structure);
  if (catalog['OutputIntents'] != null) losses.add(PdfEditLoss.archiving);
  if (source.form['XFA'] != null) losses.add(PdfEditLoss.formFields);
  if (catalog['PageLabels'] != null) losses.add(PdfEditLoss.pageLabels);
  final details = file.details;
  if (<String?>[
    details.author,
    details.subject,
    details.keywords,
  ].any((text) => text != null && text.isNotEmpty)) {
    losses.add(PdfEditLoss.details);
  }
  source.reader.attempt(() => _noteFields(source), null);
}

void _noteFields(EditSource source) {
  final reader = source.reader;
  final seen = <int>{};
  final waiting = <(PdfObject?, PdfObject?)>[(source.form['Fields'], null)];
  while (waiting.isNotEmpty) {
    final (list, kindAbove) = waiting.removeLast();
    final fields = reader.resolve(list);
    if (fields is! PdfArray) continue;
    for (final item in fields.items) {
      if (item is PdfReference && !seen.add(item.number)) continue;
      final field = source.dictionary(item);
      final kind = field['FT'] ?? kindAbove;
      final isSignature = switch (reader.resolve(kind)) {
        PdfName(value: 'Sig') => true,
        _ => false,
      };
      if (!isSignature) {
        source.losses.add(PdfEditLoss.formFields);
      } else if (reader.resolve(field['V']) is PdfDictionary) {
        source.losses.add(PdfEditLoss.signature);
      }
      waiting.add((field['Kids'], kind));
    }
  }
}
