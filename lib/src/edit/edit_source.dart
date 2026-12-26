import '../objects/pdf_object.dart';
import '../read/page_tree.dart';
import '../read/pdf_file.dart';
import '../read/pdf_file_reader.dart';
import '../write/pdf_file_writer.dart';
import 'destinations.dart';
import 'object_copier.dart';
import 'pdf_edit_loss.dart';

/// A file that pages are taken from, while a new one is written.
final class EditSource {
  EditSource(this.file, PdfFileWriter writer)
    : reader = partsOfFile(file).reader,
      pages = partsOfFile(file).pages {
    copier = ObjectCopier(reader, writer, _placesByNumber);
  }

  final PdfFile file;
  final PdfFileReader reader;
  final List<PageNode> pages;
  late final ObjectCopier copier;
  late final Destinations _destinations = Destinations(reader, pages);
  late final PdfDictionary catalog = dictionary(reader.trailer['Root']);
  late final PdfDictionary form = dictionary(catalog['AcroForm']);

  final Set<PdfEditLoss> losses = <PdfEditLoss>{};

  final Map<int, PdfReference> _placesByNumber = <int, PdfReference>{};
  final Map<int, PdfReference> _placesByIndex = <int, PdfReference>{};

  /// Says that the page of this [index] is written at [place]. When a page is
  /// taken twice, links lead to the first.
  void take(int index, PdfReference place) {
    _placesByIndex.putIfAbsent(index, () => place);
    if (pages[index].number case final number?) {
      _placesByNumber.putIfAbsent(number, () => place);
    }
  }

  /// An empty one where there is none.
  PdfDictionary dictionary(PdfObject? object) =>
      reader.attempt(() => reader.resolve(object), const PdfNull())
          is PdfDictionary
      ? reader.resolve(object) as PdfDictionary
      : const PdfDictionary(<String, PdfObject>{});

  /// Where [destination] leads in the new file. `null` when its page is not
  /// taken.
  PdfArray? newDestination(PdfObject? destination) {
    final found = reader.attempt(() => _destinations.find(destination), null);
    final page = _placesByIndex[found?.page];
    if (found == null || page == null) {
      losses.add(PdfEditLoss.links);
      return null;
    }
    return PdfArray(<PdfObject>[page, ...found.place.map(copier.copy)]);
  }

  /// What `Dest` or an action of [from] does in the new file, as entries for
  /// the copy. Empty when nothing is left of it.
  Map<String, PdfObject> newTarget(PdfDictionary from) {
    PdfObject? destination = from['Dest'];
    if (destination == null && from['A'] != null) {
      final action = dictionary(from['A']);
      switch (reader.attempt(() => reader.resolve(action['S']), null)) {
        case PdfName(value: 'GoTo'):
          destination = action['D'];
        case PdfName(value: 'JavaScript'):
          losses.add(PdfEditLoss.scripts);
          return const <String, PdfObject>{};
        case PdfName():
          return <String, PdfObject>{'A': copier.copy(action)};
        default:
          return const <String, PdfObject>{};
      }
    }
    if (destination == null) return const <String, PdfObject>{};
    return <String, PdfObject>{'Dest': ?newDestination(destination)};
  }
}
