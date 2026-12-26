import '../document/page_ends.dart';
import '../errors/pdf_edit_exception.dart';
import '../errors/pdf_text_exception.dart';
import '../objects/pdf_object.dart';
import '../read/pdf_file.dart';
import '../read/pdf_read_result.dart';
import '../write/pdf_file_writer.dart';
import 'bookmarks.dart';
import 'edit_source.dart';
import 'file_losses.dart';
import 'layers.dart';
import 'page_writer.dart';
import 'pdf_edit_loss.dart';
import 'pdf_edit_result.dart';
import 'pdf_stamp.dart';

/// Makes a new file from the pages of others: joins files, takes some of their
/// pages, puts them in another order, turns them, and draws on them.
///
/// ```dart
/// final bytes = PdfBytes();
/// final result = (PdfEditor()
///       ..add(invoice)
///       ..add(terms, pages: [0])
///       ..rotate(1))
///     .write(bytes);
/// if (result.losses.contains(PdfEditLoss.signature)) {
///   // Say so: the new file is not signed.
/// }
/// ```
///
/// The files themselves are not changed.
final class PdfEditor {
  /// A locked file is only taken when [allowsUnlocking] says so, as **the new
  /// file has no lock**: whoever gets it can open it.
  ///
  /// Without a [title], the new file has that of the first one.
  PdfEditor({this.title, this.allowsUnlocking = false});

  /// What the first file says of how to show the new one.
  static const List<String> _waysToShow = <String>[
    'Lang',
    'PageLayout',
    'PageMode',
    'ViewerPreferences',
  ];

  final String? title;
  final bool allowsUnlocking;

  final List<_TakenPage> _pages = <_TakenPage>[];

  int get pageCount => _pages.length;

  /// Puts the pages of [file] with these indexes at the end, or all of them.
  ///
  /// Throws a [PdfEditException] for a locked file, unless [allowsUnlocking].
  void add(PdfFile file, {Iterable<int>? pages}) =>
      insert(pageCount, file, pages: pages);

  /// Puts pages of [file] before the page that is at [index] now.
  void insert(int index, PdfFile file, {Iterable<int>? pages}) {
    RangeError.checkValueInInterval(index, 0, pageCount, 'index');
    if (file.isLocked && !allowsUnlocking) {
      throw const PdfEditException(
        PdfEditError.lockedFile,
        'the new file would have no lock',
      );
    }
    final wanted =
        pages ?? Iterable<int>.generate(file.pageCount, (index) => index);
    _pages.insertAll(index, <_TakenPage>[
      for (final page in wanted)
        _TakenPage(
          file,
          RangeError.checkValueInInterval(page, 0, file.pageCount - 1, 'pages'),
        ),
    ]);
  }

  void removeAt(int index) => _pages.removeAt(_checked(index));

  /// Moves the page at [from], so that it is at [to] afterwards.
  void move(int from, int to) {
    _checked(to);
    _pages.insert(to, _pages.removeAt(_checked(from)));
  }

  /// Turns a page to the right by this many [quarters] of a turn, or to the
  /// left when they are less than zero.
  void rotate(int index, [int quarters = 1]) =>
      _pages[_checked(index)].quarters += quarters;

  /// The old name of [rotate].
  @Deprecated('Use rotate. This goes away in 1.0.0.')
  void turn(int index, [int quarters = 1]) => rotate(index, quarters);

  /// Draws [stamp] on the pages with these indexes, or on all that are there
  /// now. It stays with its page when that is moved or turned, and stands
  /// upright on the page as it is seen in the end.
  void stamp(PdfStamp stamp, {Iterable<int>? pages}) {
    final wanted = pages == null
        ? _pages
        : <_TakenPage>[for (final index in pages) _pages[_checked(index)]];
    for (final page in wanted) {
      page.stamps.add(stamp);
    }
  }

  /// Writes the new file and closes [sink]. This can be done more than once.
  ///
  /// Throws a [PdfTextException] for a stamp that cannot be drawn right, and a
  /// [PdfEditException] for a page that is too large to read. What the sink got
  /// until then is not a file.
  PdfEditResult write(Sink<List<int>> sink) {
    if (_pages.isEmpty) throw StateError('there are no pages');
    try {
      return _write(sink);
    } on ReadStopped catch (stop) {
      throw PdfEditException(PdfEditError.tooLarge, stop.detail);
    }
  }

  PdfEditResult _write(Sink<List<int>> sink) {
    final file = PdfFileWriter(sink);
    final sources = <PdfFile, EditSource>{};
    final tree = file.reserve();
    final places = <PdfReference>[];
    for (final page in _pages) {
      final place = file.reserve();
      places.add(place);
      (sources[page.file] ??= EditSource(
        page.file,
        file,
      )).take(page.index, place);
    }
    sources.values.forEach(noteFileLosses);

    final writer = PageWriter(file, tree);
    for (final (i, page) in _pages.indexed) {
      final source = sources[page.file]!;
      writer.write(
        source,
        page.index,
        places[i],
        turns: (source.pages[page.index].turns + page.quarters) % 4,
        stamps: page.stamps,
        number: PdfPageNumber(i + 1, _pages.length),
      );
      source.copier.writeWaiting();
    }
    writer.close();

    final first = sources.values.first;
    final seen = first.copier.copyAll(<String, PdfObject>{
      for (final key in _waysToShow) key: ?first.catalog[key],
    });
    final bookmarks = writeBookmarks(sources.values, file);
    final layers = layersOf(sources.values);
    for (final source in sources.values) {
      source.copier.writeWaiting();
    }
    file.write(
      tree,
      PdfDictionary(<String, PdfObject>{
        'Type': const PdfName('Pages'),
        'Kids': PdfArray(places),
        'Count': PdfNumber(places.length),
      }),
    );
    final newTitle = title ?? _pages.first.file.details.title;
    file.close(
      catalog: file.add(
        PdfDictionary(<String, PdfObject>{
          'Type': const PdfName('Catalog'),
          'Pages': tree,
          ...seen,
          'Outlines': ?bookmarks,
          'OCProperties': ?layers,
        }),
      ),
      information: newTitle == null
          ? null
          : file.add(
              PdfDictionary(<String, PdfObject>{
                'Title': PdfString.text(newTitle),
              }),
            ),
    );
    return PdfEditResult(
      losses: <PdfEditLoss>{
        for (final source in sources.values) ...source.losses,
      },
      repairs: <PdfRepair>{
        for (final source in sources.values) ...source.reader.repairs,
      },
    );
  }

  int _checked(int index) => RangeError.checkValidIndex(index, _pages);
}

/// A page of a file, and what is done with it.
final class _TakenPage {
  _TakenPage(this.file, this.index);

  final PdfFile file;
  final int index;

  /// Turns to the right, besides those of the page itself.
  var quarters = 0;
  final List<PdfStamp> stamps = <PdfStamp>[];
}
