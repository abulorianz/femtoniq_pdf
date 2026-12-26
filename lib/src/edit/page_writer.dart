import 'dart:typed_data';

import '../document/page_ends.dart';
import '../objects/pdf_object.dart';
import '../read/matrix.dart';
import '../read/pdf_read_result.dart';
import '../write/pdf_file_writer.dart';
import 'edit_source.dart';
import 'page_commands.dart';
import 'page_notes.dart';
import 'pdf_edit_loss.dart';
import 'pdf_stamp.dart';
import 'stamp_drawer.dart';

/// Something drawn on a page besides its own commands.
typedef _Part = ({PdfReference part, Matrix at, double opacity});

/// Writes pages of other files into a new one.
final class PageWriter {
  PageWriter(this._file, this._tree) : _stamps = StampDrawer(_file);

  final PdfFileWriter _file;
  final PdfReference _tree;
  final StampDrawer _stamps;

  /// Writes the page [index] of [source] at [place], seen with this many
  /// [turns].
  void write(
    EditSource source,
    int index,
    PdfReference place, {
    required int turns,
    required List<PdfStamp> stamps,
    required PdfPageNumber number,
  }) {
    final node = source.pages[index];
    source.reader.startRead();
    if (node.dictionary['AA'] != null) source.losses.add(PdfEditLoss.scripts);
    final notes = PageNotes(source, _file, node.dictionary['Annots'], place);

    final toPage = node.startFor(turns).inverse;
    final behind = <_Part>[];
    final above = <_Part>[
      for (final (:part, :at) in notes.fields) (part: part, at: at, opacity: 1),
    ];
    for (final stamp in stamps) {
      final (:part, :at) = _stamps.draw(stamp, number, node.sizeFor(turns));
      (stamp.isBehind ? behind : above).add((
        part: part,
        at: at.then(toPage),
        opacity: stamp.opacity,
      ));
    }

    const changed = <String>{
      'Parent', 'Annots', 'AA', 'B', 'StructParents', 'Tabs', 'Rotate', //
      'Contents', 'Resources', 'MediaBox', 'CropBox',
    };
    final copier = source.copier;
    final read = _readContent(source, index);
    final isPlain = behind.isEmpty && above.isEmpty && !read.isMended;
    final names = _Names(source, node['Resources']);
    _file.write(
      place,
      PdfDictionary(<String, PdfObject>{
        ...copier.copyAll(<String, PdfObject>{
          for (final MapEntry(:key, :value) in node.dictionary.entries.entries)
            if (!changed.contains(key)) key: value,
        }),
        'Type': const PdfName('Page'),
        'Parent': _tree,
        for (final key in const <String>['MediaBox', 'CropBox'])
          if (node[key] case final value?) key: copier.copy(value),
        if (turns != 0) 'Rotate': PdfNumber(turns * 90),
        if (notes.kept.isNotEmpty) 'Annots': PdfArray(notes.kept),
        if (isPlain) ...<String, PdfObject>{
          'Resources': copier.copy(
            node['Resources'] ?? const PdfDictionary(<String, PdfObject>{}),
          ),
          if (node.dictionary['Contents'] case final content?)
            'Contents': copier.copy(content),
        } else ...<String, PdfObject>{
          // The names come up while the commands are made.
          'Contents': _content(source, index, read, behind, above, names),
          'Resources': names.resources,
        },
      }),
    );
  }

  /// The commands of a page, and whether they are damaged in the file. They are
  /// read even when nothing is drawn on the page, as only that shows it.
  static ({Uint8List? commands, bool isMended}) _readContent(
    EditSource source,
    int index,
  ) {
    final reader = source.reader;
    final known = <PdfRepair>{...reader.repairs};
    reader.repairs.clear();
    final commands = reader.attempt<Uint8List?>(
      source.pages[index].readContent,
      null,
    );
    final isMended = reader.repairs.contains(PdfRepair.cutData);
    reader.repairs.addAll(known);
    return (commands: commands, isMended: isMended);
  }

  PdfArray _content(
    EditSource source,
    int index,
    ({Uint8List? commands, bool isMended}) read,
    List<_Part> behind,
    List<_Part> above,
    _Names names,
  ) {
    final node = source.pages[index];
    final reader = source.reader;
    final commands = PageCommands(read.commands ?? Uint8List(0));
    final given = reader.attempt(
      () => reader.resolve(node.dictionary['Contents']),
      const PdfNull(),
    );
    return PdfArray(<PdfObject>[
      if (behind.isNotEmpty)
        _file.addStream(_asBytes(_commandsOf(behind, names))),
      _file.addStream(PageCommands.before),
      if (commands.isMended || read.isMended)
        _file.addStream(commands.content)
      else if (given is PdfArray)
        ...given.items.map(source.copier.copy)
      else if (given is PdfStream)
        source.copier.copy(node.dictionary['Contents']!),
      _file.addStream(commands.after(_commandsOf(above, names))),
    ]);
  }

  static String _commandsOf(List<_Part> parts, _Names names) => <String>[
    for (final (:part, :at, :opacity) in parts)
      <String>[
        'q',
        if (opacity < 1) '/${names.ofOpacity(opacity)} gs',
        '${matrixText(at)} cm /${names.ofPart(part)} Do Q\n',
      ].join(' '),
  ].join();

  static Uint8List _asBytes(String text) => Uint8List.fromList(text.codeUnits);

  /// Writes what the pages share.
  void close() => _stamps.close();
}

/// The resources of a page, with names that it does not use yet.
final class _Names {
  _Names(this._source, PdfObject? resources)
    : _given = _source.dictionary(resources);

  final EditSource _source;
  final PdfDictionary _given;
  final Map<String, PdfObject> _parts = <String, PdfObject>{};
  final Map<String, PdfObject> _states = <String, PdfObject>{};

  String ofPart(PdfReference part) => _add('XObject', _parts, part);

  String ofOpacity(double opacity) => _add(
    'ExtGState',
    _states,
    PdfDictionary(<String, PdfObject>{
      'ca': PdfNumber(opacity),
      'CA': PdfNumber(opacity),
    }),
  );

  String _add(String kind, Map<String, PdfObject> added, PdfObject object) {
    final used = _source.dictionary(_given[kind]);
    var name = 'Added${added.length + 1}';
    while (used[name] != null || added.containsKey(name)) {
      name = '${name}x';
    }
    added[name] = object;
    return name;
  }

  PdfDictionary get resources {
    final copier = _source.copier;
    PdfDictionary withAdded(String kind, Map<String, PdfObject> added) =>
        PdfDictionary(<String, PdfObject>{
          ...copier.copyAll(_source.dictionary(_given[kind]).entries),
          ...added,
        });
    return PdfDictionary(<String, PdfObject>{
      ...copier.copyAll(_given.entries),
      if (_parts.isNotEmpty) 'XObject': withAdded('XObject', _parts),
      if (_states.isNotEmpty) 'ExtGState': withAdded('ExtGState', _states),
    });
  }
}
