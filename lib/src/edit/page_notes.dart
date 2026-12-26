import '../objects/pdf_object.dart';
import '../read/matrix.dart';
import '../write/pdf_file_writer.dart';
import 'edit_source.dart';
import 'pdf_edit_loss.dart';

/// How a field looked, and where it is drawn.
typedef FieldLook = ({PdfReference part, Matrix at});

/// What lies on a page and is no part of its commands: links, notes and
/// fields.
final class PageNotes {
  PageNotes(this._source, this._file, PdfObject? list, this._page) {
    final reader = _source.reader;
    final notes = reader.attempt(() => reader.resolve(list), const PdfNull());
    if (notes is! PdfArray) return;
    final taken = <(PdfDictionary, PdfReference)>[];
    for (final item in notes.items) {
      final note = _source.dictionary(item);
      if (_nameOf(note['Subtype']) case final kind?) {
        if (kind == 'Widget') {
          _source.losses.add(PdfEditLoss.formFields);
          reader.attempt(() => _flatten(note), null);
          continue;
        }
        final place = _file.reserve();
        taken.add((note, place));
        if (item is PdfReference) _places[item.number] = place;
      }
    }
    for (final (note, place) in taken) {
      final copy = reader.attempt<PdfObject>(
        () => _copy(note),
        const PdfNull(),
      );
      _file.write(place, copy);
      if (copy is! PdfNull) kept.add(place);
    }
  }

  static const int _hidden = 2;
  static const int _notOnScreen = 32;

  final EditSource _source;
  final PdfFileWriter _file;
  final PdfReference _page;

  /// The new places of the notes, by their old numbers: some name each other.
  final Map<int, PdfReference> _places = <int, PdfReference>{};

  final List<PdfReference> kept = <PdfReference>[];
  final List<FieldLook> fields = <FieldLook>[];

  String? _nameOf(PdfObject? object) => switch (_source.reader.attempt(
    () => _source.reader.resolve(object),
    const PdfNull(),
  )) {
    PdfName(:final value) => value,
    _ => null,
  };

  PdfObject _copy(PdfDictionary note) {
    if (note['AA'] != null) _source.losses.add(PdfEditLoss.scripts);
    final target = _source.newTarget(note);
    if (target.isEmpty && _nameOf(note['Subtype']) == 'Link') {
      return const PdfNull();
    }
    const changed = <String>{
      'P', 'A', 'Dest', 'AA', 'StructParent', 'Parent', 'Popup', 'IRT', //
    };
    PdfReference? other(String key) => switch (note[key]) {
      PdfReference(:final number) => _places[number],
      _ => null,
    };
    return PdfDictionary(<String, PdfObject>{
      ..._source.copier.copyAll(<String, PdfObject>{
        for (final MapEntry(:key, :value) in note.entries.entries)
          if (!changed.contains(key)) key: value,
      }),
      ...target,
      'P': _page,
      for (final key in const <String>['Parent', 'Popup', 'IRT'])
        key: ?other(key),
    });
  }

  /// A field needs its form, which is not kept. What it shows becomes a part of
  /// the page.
  void _flatten(PdfDictionary field) {
    final reader = _source.reader;
    final flags = switch (reader.resolve(field['F'])) {
      PdfNumber(:final int value) => value,
      _ => 0,
    };
    if (flags & (_hidden | _notOnScreen) != 0) return;
    final look = _lookOf(field);
    final isStale = switch (reader.resolve(_source.form['NeedAppearances'])) {
      PdfBool(:final value) => value,
      _ => false,
    };
    if ((look == null || isStale) && _hasValue(field)) {
      _source.losses.add(PdfEditLoss.fieldValues);
    }
    if (look == null) return;
    final PdfStream(:dictionary, :data) = look;
    final box = _boxOf(dictionary['BBox']);
    final place = _boxOf(field['Rect']);
    if (box == null || place == null) return;
    final at = _fit(box, _matrixOf(dictionary['Matrix']), place);
    if (at == null) return;
    final part = _file.add(
      _source.copier.copy(
        PdfStream(
          PdfDictionary(<String, PdfObject>{
            ...dictionary.entries,
            'Type': const PdfName('XObject'),
            'Subtype': const PdfName('Form'),
            'Resources':
                dictionary['Resources'] ??
                _source.form['DR'] ??
                const PdfDictionary(<String, PdfObject>{}),
          }),
          data,
        ),
      ),
    );
    fields.add((part: part, at: at));
  }

  /// The normal look, in the state that the field is in.
  PdfStream? _lookOf(PdfDictionary field) {
    final looks = _source.dictionary(field['AP']);
    var look = _source.reader.resolve(looks['N']);
    if (look is PdfDictionary) {
      look = _source.reader.resolve(look[_nameOf(field['AS']) ?? 'Off']);
    }
    return look is PdfStream ? look : null;
  }

  /// Whether something is filled in, here or in the field it is a part of. An
  /// unmarked box has nothing to show.
  bool _hasValue(PdfDictionary field) {
    var current = field;
    for (var depth = 0; depth < 32; depth++) {
      switch (_source.reader.resolve(current['V'])) {
        case PdfNull():
          break;
        case PdfString(:final bytes):
          // Two bytes can be the mark of an empty UTF-16 text.
          return bytes.length > 2 || bytes.isNotEmpty && bytes.first < 0xFE;
        case PdfName(value: 'Off'):
          return false;
        case PdfName(:final value):
          final state = _nameOf(field['AS']);
          return state == null || state == value;
        default:
          return true;
      }
      if (current['Parent'] == null) return false;
      current = _source.dictionary(current['Parent']);
    }
    return false;
  }

  List<double>? _numbersOf(PdfObject? object, int count) {
    final reader = _source.reader;
    final list = reader.resolve(object);
    if (list is! PdfArray || list.items.length != count) return null;
    return list.items.map(reader.number).toList();
  }

  ({double left, double bottom, double right, double top})? _boxOf(
    PdfObject? object,
  ) {
    final sides = _numbersOf(object, 4);
    if (sides == null) return null;
    final [a, b, c, d] = sides;
    return (
      left: a < c ? a : c,
      bottom: b < d ? b : d,
      right: a < c ? c : a,
      top: b < d ? d : b,
    );
  }

  Matrix _matrixOf(PdfObject? object) => switch (_numbersOf(object, 6)) {
    [final a, final b, final c, final d, final e, final f] => Matrix(
      a,
      b,
      c,
      d,
      e,
      f, //
    ),
    _ => Matrix.none,
  };

  /// Brings the [box] of a look, turned by its own [matrix], onto its [place]
  /// (ISO 32000-1, section 12.5.5).
  static Matrix? _fit(
    ({double left, double bottom, double right, double top}) box,
    Matrix matrix,
    ({double left, double bottom, double right, double top}) place,
  ) {
    final corners = <({double x, double y})>[
      for (final x in <double>[box.left, box.right])
        for (final y in <double>[box.bottom, box.top])
          (x: matrix.place(x, y).x, y: matrix.place(x, y).y),
    ];
    double least(Iterable<double> values) =>
        values.reduce((a, b) => a < b ? a : b);
    double most(Iterable<double> values) =>
        values.reduce((a, b) => a > b ? a : b);
    final left = least(corners.map((corner) => corner.x));
    final bottom = least(corners.map((corner) => corner.y));
    final width = most(corners.map((corner) => corner.x)) - left;
    final height = most(corners.map((corner) => corner.y)) - bottom;
    if (!(width > 0 && height > 0)) return null;
    final across = (place.right - place.left) / width;
    final up = (place.top - place.bottom) / height;
    final at = Matrix(
      across,
      0,
      0,
      up,
      place.left - left * across,
      place.bottom - bottom * up,
    );
    return at.isFinite ? at : null;
  }
}
