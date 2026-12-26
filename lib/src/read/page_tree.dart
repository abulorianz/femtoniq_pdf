import 'dart:typed_data';

import '../objects/pdf_object.dart';
import 'matrix.dart';
import 'pdf_file_reader.dart';
import 'pdf_read_limits.dart';
import 'pdf_read_result.dart';

/// A page, with what it takes from the branches above it.
final class PageNode {
  PageNode(this._file, this.dictionary, this._known, this.number);

  final PdfFileReader _file;
  final PdfDictionary dictionary;
  final Map<String, PdfObject> _known;

  /// Of its object in the file, if it has one.
  final int? number;

  /// What the page says of [key], or the branch above it.
  PdfObject? operator [](String key) => _known[key] ?? dictionary[key];

  PdfDictionary get resources => switch (_file.resolve(_known['Resources'])) {
    final PdfDictionary found => found,
    _ => const PdfDictionary(<String, PdfObject>{}),
  };

  /// The commands of the page. Several parts read as one, with room between.
  Uint8List readContent() {
    final content = _file.resolve(dictionary['Contents']);
    if (content is PdfNull) return Uint8List(0);
    if (content is! PdfArray) return _file.streamData(content);
    final all = BytesBuilder();
    for (final part in content.items) {
      final stream = _file.resolve(part);
      if (stream is! PdfStream) {
        _file.repairs.add(PdfRepair.missing);
        continue;
      }
      all
        ..add(_file.streamData(stream))
        ..addByte(0x0A);
    }
    return all.takeBytes();
  }

  /// The part of the page that is seen.
  ({double left, double bottom, double width, double height}) get box {
    List<double>? boxOf(String key) {
      final given = _file.resolve(_known[key]);
      if (given is! PdfArray || given.items.length != 4) return null;
      final [a, b, c, d] = given.items.map(_file.number).toList();
      final box = <double>[
        a < c ? a : c,
        b < d ? b : d,
        a < c ? c : a,
        b < d ? d : b,
      ];
      final isRight =
          box.every((side) => side.abs() < 1e6) &&
          box[2] > box[0] &&
          box[3] > box[1];
      return isRight ? box : null;
    }

    var sheet = boxOf('MediaBox');
    if (sheet == null) {
      // Other readers take a Letter sheet.
      _file.repairs.add(PdfRepair.missing);
      sheet = <double>[0, 0, 612, 792];
    }
    final cut = boxOf('CropBox') ?? sheet;
    final seen = <double>[
      cut[0] > sheet[0] ? cut[0] : sheet[0],
      cut[1] > sheet[1] ? cut[1] : sheet[1],
      cut[2] < sheet[2] ? cut[2] : sheet[2],
      cut[3] < sheet[3] ? cut[3] : sheet[3],
    ];
    final [left, bottom, right, top] = seen[2] > seen[0] && seen[3] > seen[1]
        ? seen
        : sheet;
    return (
      left: left,
      bottom: bottom,
      width: right - left,
      height: top - bottom,
    );
  }

  /// In quarters of a turn to the right.
  int get turns => switch (_file.resolve(_known['Rotate'])) {
    PdfNumber(:final value) => (value / 90).round() % 4,
    _ => 0,
  };

  double get _unit => switch (_file.resolve(dictionary['UserUnit'])) {
    PdfNumber(:final value) when value > 0 && value <= 75000 =>
      value.toDouble(),
    _ => 1,
  };

  ({double width, double height}) get size => sizeFor(turns);

  /// The size when it is seen with this many [turns].
  ({double width, double height}) sizeFor(int turns) {
    final (left: _, bottom: _, :width, :height) = box;
    final unit = _unit;
    return turns.isEven
        ? (width: width * unit, height: height * unit)
        : (width: height * unit, height: width * unit);
  }

  /// Puts the page the way it is seen, with 0 at its left and bottom.
  Matrix get start => startFor(turns);

  Matrix startFor(int turns) {
    final (:left, :bottom, :width, :height) = box;
    final turned = Matrix.move(-left, -bottom).then(switch (turns) {
      0 => Matrix.none,
      1 => Matrix(0, -1, 1, 0, 0, width),
      2 => Matrix(-1, 0, 0, -1, width, height),
      _ => Matrix(0, 1, -1, 0, height, 0),
    });
    final unit = _unit;
    return unit == 1 ? turned : turned.then(Matrix(unit, 0, 0, unit, 0, 0));
  }
}

/// The pages of a file in their order. They are the leaves of a tree, and take
/// what they do not say themselves from the branches above.
List<PageNode> pagesOf(PdfFileReader file, PdfReadLimits limits) {
  const deepest = 64;
  final pages = <PageNode>[];
  final seen = <int>{};

  void visit(PdfObject? object, Map<String, PdfObject> above, int depth) {
    if (depth > deepest) {
      throw const ReadStopped(PdfReadError.tooLarge, 'depth of the pages');
    }
    final node = file.resolve(object);
    if (node is! PdfDictionary ||
        (object is PdfReference && !seen.add(object.number))) {
      // The other pages are still there.
      file.repairs.add(PdfRepair.missing);
      return;
    }
    final known = <String, PdfObject>{
      ...above,
      for (final key in const <String>[
        'MediaBox',
        'CropBox',
        'Resources',
        'Rotate',
      ])
        key: ?node[key],
    };
    if (file.resolve(node['Kids']) case PdfArray(:final items)) {
      for (final kid in items) {
        visit(kid, known, depth + 1);
      }
      return;
    }
    if (pages.length >= limits.maxPages) {
      throw const ReadStopped(PdfReadError.tooLarge, 'number of pages');
    }
    final number = object is PdfReference ? object.number : null;
    pages.add(PageNode(file, node, known, number));
  }

  if (file.strayPages.isNotEmpty) {
    for (final page in file.strayPages) {
      visit(page, const <String, PdfObject>{}, 0);
    }
  } else {
    final catalog = file.dictionary(file.trailer['Root']);
    visit(catalog['Pages'], const <String, PdfObject>{}, 0);
  }
  if (pages.isEmpty) throw const ReadStopped.damaged('no pages');
  return pages;
}
