import 'dart:math';

import '../document/drawn_page.dart';
import '../document/page_ends.dart';
import '../layout/element_layout.dart';
import '../objects/pdf_number_text.dart';
import '../objects/pdf_object.dart';
import '../read/matrix.dart';
import '../shaping/line_shaper.dart';
import '../write/font_set.dart';
import '../write/image_set.dart';
import '../write/language_tag.dart';
import '../write/opacity_set.dart';
import '../write/page_content.dart';
import '../write/pdf_file_writer.dart';
import 'pdf_stamp.dart';

/// Draws the stamps of a file, with the fonts and pictures they share.
final class StampDrawer {
  StampDrawer(this._file);

  final PdfFileWriter _file;
  final FontSet _fonts = FontSet();
  late final ImageSet _images = ImageSet(_file);
  final OpacitySet _opacities = OpacitySet();
  PdfReference? _resources;
  final Map<PdfStamp, ElementLayout> _layouts =
      Map<PdfStamp, ElementLayout>.identity();

  /// Draws [stamp] as a part of its own, and gives it with where it goes on a
  /// page of this [size] as it is seen.
  ({PdfReference part, Matrix at}) draw(
    PdfStamp stamp,
    PdfPageNumber number,
    ({double width, double height}) size,
  ) {
    final layout = _layouts[stamp] ??= ElementLayout(
      LineShaper(languageTag: languageTagOf(stamp.language)),
      stamp.style,
      stamp.direction,
    );
    final element = stamp.build(number);
    // A little more, so that no line breaks for a rounded number.
    final width = stamp.width ?? layout.naturalWidth(element) + 0.01;
    final box = layout.lay(element, max(width, 0.01));
    final page = DrawnPage(
      box.height,
      PageContent(_fonts, _images, _opacities),
    );
    box.paint(page, 0, 0);
    if (page.links.isNotEmpty || page.places.isNotEmpty) {
      throw ArgumentError('a stamp cannot hold links or bookmarks');
    }

    // Some letters reach out of their line.
    final over = max(box.height, stamp.style.size);
    final part = _file.addStream(page.bytes, <String, PdfObject>{
      'Type': const PdfName('XObject'),
      'Subtype': const PdfName('Form'),
      'BBox': PdfArray(<PdfObject>[
        PdfNumber(-over),
        PdfNumber(-over),
        PdfNumber(width + over),
        PdfNumber(box.height + over),
      ]),
      // What lies on each other in the stamp is not seen through it.
      if (stamp.opacity < 1)
        'Group': const PdfDictionary(<String, PdfObject>{
          'S': PdfName('Transparency'),
        }),
      'Resources': _resources ??= _file.reserve(),
    });
    return (part: part, at: _place(stamp, width, box.height, size));
  }

  static (double, double) _turnOf(PdfStamp stamp) {
    final angle = stamp.angle % 360;
    return angle % 90 == 0
        ? turnOf(angle.round())
        : (cos(angle * pi / 180), sin(angle * pi / 180));
  }

  /// The box around the turned stamp stands between the margins. One that is
  /// too large for them is drawn smaller.
  static Matrix _place(
    PdfStamp stamp,
    double width,
    double height,
    ({double width, double height}) size,
  ) {
    final PdfStamp(:margins, :place) = stamp;
    final (cosine, sine) = _turnOf(stamp);
    final wide = width * cosine.abs() + height * sine.abs();
    final high = width * sine.abs() + height * cosine.abs();
    final across = _room(size.width, margins.left, margins.right, wide);
    final up = _room(size.height, margins.bottom, margins.top, high);
    final scale = min(1, min(across.length / wide, up.length / high));
    // Where the box around it goes, and where its own corner is in that box.
    final left = across.start + (across.length - wide * scale) * place.across;
    final bottom = up.start + (up.length - high * scale) * place.up;
    final x = max(0, -width * cosine) + max(0, height * sine);
    final y = max(0, -width * sine) + max(0, -height * cosine);
    return Matrix(
      cosine * scale,
      sine * scale,
      -sine * scale,
      cosine * scale,
      left + x * scale,
      bottom + y * scale,
    );
  }

  /// What the margins leave of a page. Where a stamp that is [needed] long does
  /// not fit, as on a tiny page, they take no more than half of it.
  static ({double start, double length}) _room(
    double length,
    double before,
    double after,
    double needed,
  ) {
    final margins = before + after;
    final part = needed > length - margins && margins > length / 2
        ? length / 2 / margins
        : 1.0;
    return (start: before * part, length: length - margins * part);
  }

  /// Writes what the stamps share, once all are drawn.
  void close() {
    final resources = _resources;
    if (resources == null) return;
    _file.write(
      resources,
      PdfDictionary(<String, PdfObject>{
        'Font': _fonts.write(_file),
        'XObject': _images.names,
        'ExtGState': ?_opacities.states,
      }),
    );
  }
}

/// [matrix] as the numbers of a command.
String matrixText(Matrix matrix) => <double>[
  matrix.a,
  matrix.b,
  matrix.c,
  matrix.d,
  matrix.e,
  matrix.f,
].map(_numberText).join(' ');

/// Turns need more digits than places: over a page, the third one shows.
String _numberText(double value) {
  final short = pdfNumberText(value);
  if (value.abs() >= 10 || value == value.roundToDouble()) return short;
  return value.toStringAsFixed(6);
}
