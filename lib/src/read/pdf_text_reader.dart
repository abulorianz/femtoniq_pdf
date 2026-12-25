import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'pdf_file_reader.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';
import 'pdf_text_document.dart';
import 'text_lines.dart';
import 'text_pieces.dart';

/// Reads the text of a file, page by page.
///
/// A small reader for the files this package writes, used by its tests. The
/// public reader, for files of other programs, comes in 0.3.0.
PdfReadResult<PdfTextDocument> readPdfText(
  Uint8List bytes, {
  PdfReadLimits? limits,
}) {
  final allowed = limits ?? PdfReadLimits();
  try {
    final file = PdfFileReader(bytes, allowed);
    return PdfReadSuccess<PdfTextDocument>(
      PdfTextDocument(
        title: _titleOf(file),
        pages: _PageReader(file, allowed).read(),
      ),
    );
  } on ReadStopped catch (stop) {
    return PdfReadFailure<PdfTextDocument>(stop.error, stop.detail);
  }
}

String? _titleOf(PdfFileReader file) {
  final information = file.trailer['Info'];
  if (information == null) return null;
  final title = file.resolve(file.dictionary(information)['Title']);
  return title is PdfString ? decodePdfText(title.bytes) : null;
}

final class _PageReader {
  _PageReader(this._file, this._limits);

  static const int _deepest = 64;

  final PdfFileReader _file;
  final PdfReadLimits _limits;
  final List<PdfPageText> _pages = <PdfPageText>[];
  final Set<int> _seen = <int>{};

  List<PdfPageText> read() {
    final catalog = _file.dictionary(_file.trailer['Root']);
    _visit(catalog['Pages'], const <String, PdfObject>{}, 0);
    return _pages;
  }

  /// Pages are the leaves of a tree, and take what they do not say themselves
  /// from the branches above.
  void _visit(PdfObject? object, Map<String, PdfObject> above, int depth) {
    if (depth > _deepest) {
      throw const ReadStopped(PdfReadError.tooLarge, 'depth of the pages');
    }
    if (object is PdfReference && !_seen.add(object.number)) {
      throw const ReadStopped.damaged('a page that is there twice');
    }
    final node = _file.dictionary(object);
    final known = <String, PdfObject>{
      ...above,
      for (final key in const <String>['MediaBox', 'Resources', 'Rotate'])
        key: ?node[key],
    };
    if (node['Kids'] != null) {
      for (final kid in _file.array(node['Kids'])) {
        _visit(kid, known, depth + 1);
      }
      return;
    }
    if (_pages.length >= _limits.maxPages) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of pages');
    }
    _pages.add(_readPage(node, known));
  }

  PdfPageText _readPage(PdfDictionary page, Map<String, PdfObject> known) {
    if (known['Rotate'] != null && _file.number(known['Rotate']) != 0) {
      throw const ReadStopped.unsupported('a turned page');
    }
    final box = _file.array(known['MediaBox']).map(_file.number).toList();
    if (box.length != 4) throw const ReadStopped.damaged('page size');
    return PdfPageText(
      width: (box[2] - box[0]).abs(),
      height: (box[3] - box[1]).abs(),
      lines: linesOf(_piecesOf(page, known)),
    );
  }

  List<TextPiece> _piecesOf(PdfDictionary page, Map<String, PdfObject> known) {
    final content = page['Contents'];
    if (content == null) return const <TextPiece>[];
    final resources = known['Resources'];
    PdfDictionary named(String kind) {
      final names = resources == null
          ? null
          : _file.dictionary(resources)[kind];
      return names == null
          ? const PdfDictionary(<String, PdfObject>{})
          : _file.dictionary(names);
    }

    return TextPieceReader(
      _file,
      fonts: named('Font'),
      objects: named('XObject'),
    ).read(_contentOf(content));
  }

  /// The commands of a page. Several parts read as one, with room between.
  Uint8List _contentOf(PdfObject content) {
    final parts = _file.resolve(content);
    if (parts is! PdfArray) return _file.streamData(content);
    final all = BytesBuilder();
    for (final part in parts.items) {
      all
        ..add(_file.streamData(part))
        ..addByte(0x0A);
    }
    return all.takeBytes();
  }
}
