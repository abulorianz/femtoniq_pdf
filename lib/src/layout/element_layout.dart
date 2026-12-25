import 'dart:math' show max;

import '../errors/pdf_text_exception.dart';
import '../shaping/line_shaper.dart';
import 'laid_box.dart';
import 'line_breaker.dart';
import 'pdf_element.dart';
import 'pdf_page_format.dart';
import 'pdf_text_style.dart';
import 'share_widths.dart';
import 'table_layout.dart';

/// What a text takes that does not say it itself.
///
/// Where `mayShrink` is false, a number that is too wide is not drawn smaller,
/// but gives a [NumberNeedsRoom].
typedef TextLook = ({PdfTextStyle style, PdfTextAlign align, bool mayShrink});

/// A number is [missing] points wider than its place, at a font size of [size].
final class NumberNeedsRoom implements Exception {
  const NumberNeedsRoom(this.missing, this.size);

  final double missing;
  final double size;
}

/// Works out the lines and places of elements for a width.
final class ElementLayout {
  /// [style] is for texts that have none of their own.
  ElementLayout(this._shaper, PdfTextStyle style, this._direction)
    : _plain = (style: style, align: PdfTextAlign.start, mayShrink: true);

  final LineShaper _shaper;
  final TextLook _plain;
  final PdfTextDirection _direction;

  /// The parts of [element], to put one below the other as they come. A table
  /// gives each row on its own.
  Iterable<LaidBox> layParts(PdfElement element, double width) =>
      element is PdfTable
      ? TableLayout(this, element, width, _plain).layRows()
      : <LaidBox>[lay(element, width)];

  LaidBox lay(PdfElement element, double width, [TextLook? look]) {
    final given = look ?? _plain;
    switch (element) {
      case PdfText():
        return _layText(element, width, given);
      case PdfColumn(:final children, :final spacing):
        _check(spacing, 'spacing');
        return LaidStack(<LaidBox>[
          for (final child in children) lay(child, width, given),
        ], spacing);
      case PdfRow(:final children, :final spacing):
        if (children.isEmpty) return const LaidSpace(0);
        final widths = shareWidths(
          _partsOf(element),
          width,
          spacing: spacing,
          fitWidthOf: (i) => _fitWidthOf(element, i, given),
        );
        final inside = _shrinking(given);
        return placeSideBySide(
          <LaidBox>[
            for (final (i, child) in children.indexed)
              lay(child, widths[i], inside),
          ],
          widths,
          width,
          spacing: spacing,
        );
      case PdfPadding(:final insets, :final child):
        _checkInsets(insets);
        final inside = width - insets.horizontal;
        if (inside <= 0) {
          throw ArgumentError.value(inside, 'insets', 'leave no room');
        }
        return LaidPadding(
          lay(child, inside, given),
          left: insets.left,
          top: insets.top,
          bottom: insets.bottom,
        );
      case PdfSpace(:final height):
        _check(height, 'height');
        return LaidSpace(height);
      case PdfTable():
        return TableLayout(this, element, width, _shrinking(given)).layWhole();
    }
  }

  /// Puts [boxes] side by side in [width], the first where lines start.
  LaidBox placeSideBySide(
    List<LaidBox> boxes,
    List<double> widths,
    double width, {
    required double spacing,
  }) {
    final isRightToLeft = _direction == PdfTextDirection.rightToLeft;
    final cells = <({double x, LaidBox box})>[];
    var start = 0.0;
    for (final (i, box) in boxes.indexed) {
      cells.add((
        x: isRightToLeft ? width - start - widths[i] : start,
        box: box,
      ));
      start += widths[i] + spacing;
    }
    return LaidRow(cells);
  }

  /// Only what stands in a cell itself can ask for a wider column.
  static TextLook _shrinking(TextLook look) =>
      (style: look.style, align: look.align, mayShrink: true);

  double _fitWidthOf(PdfRow row, int index, TextLook look) => max(
    naturalWidth(row.children[index], look),
    longestWidth(row.widths![index], look),
  );

  /// How wide the longest text that [width] names is, zero if it names none.
  double longestWidth(PdfWidth width, TextLook look) => switch (width) {
    PdfFitWidth(:final longest?) => naturalWidth(PdfText(longest), look),
    _ => 0,
  };

  /// How wide [element] is with no line broken but where the text says so.
  double naturalWidth(PdfElement element, TextLook look) {
    switch (element) {
      case PdfText():
        return <double>[
          for (final (spans: spans, breakLength: _) in _paragraphsOf(
            element,
            element.style ?? look.style,
            1,
          ))
            _shaper.shape(_prepare(spans, 0)).width,
        ].fold(0, max);
      case PdfColumn(:final children):
        return <double>[
          for (final child in children) naturalWidth(child, look),
        ].fold(0, max);
      case PdfRow(:final children, :final spacing):
        return naturalWidthOf(
          _partsOf(element),
          spacing: spacing,
          widthOf: (i) => element.widths?[i] is PdfFitWidth
              ? _fitWidthOf(element, i, look)
              : naturalWidth(children[i], look),
        );
      case PdfPadding(:final insets, :final child):
        _checkInsets(insets);
        return naturalWidth(child, look) + insets.horizontal;
      case PdfSpace():
        return 0;
      case PdfTable():
        return TableLayout(this, element, 0, look).naturalWidth();
    }
  }

  /// How wide parts side by side are, when the one of a number is as wide as
  /// [widthOf] says.
  double naturalWidthOf(
    List<PdfWidth> widths, {
    required double spacing,
    required double Function(int index) widthOf,
  }) {
    var sum = max(0, widths.length - 1) * spacing;
    var shares = 0.0;
    // What one share must be for the part that needs the most.
    var unit = 0.0;
    for (final (i, width) in widths.indexed) {
      switch (width) {
        case PdfFixedWidth(:final points):
          sum += points;
        case PdfSharedWidth(:final share):
          shares += share;
          if (share > 0) unit = max(unit, widthOf(i) / share);
        case PdfFitWidth():
          sum += widthOf(i);
      }
    }
    return sum + shares * unit;
  }

  static List<PdfWidth> _partsOf(PdfRow row) {
    _check(row.spacing, 'spacing');
    final count = row.children.length;
    final widths = row.widths;
    if (widths == null) {
      return List<PdfWidth>.filled(count, const PdfWidth.share(1));
    }
    if (widths.length == count) return widths;
    throw ArgumentError.value(
      widths.length,
      'widths',
      'must have one entry for each of the $count children',
    );
  }

  LaidBox _layText(PdfText text, double width, TextLook look) {
    const smallest = 0.7;
    var scale = 1.0;
    while (true) {
      try {
        return _layScaledText(text, width, scale, look);
      } on PartTooWide catch (part) {
        if (!look.mayShrink) {
          throw NumberNeedsRoom(
            part.width - width,
            (text.style ?? look.style).size,
          );
        }
        // Rounded down, as a file states sizes with three places.
        scale = (scale * width / part.width * 1000).floor() / 1000;
        if (scale < smallest) {
          throw const PdfTextException(PdfTextError.numberTooWide);
        }
      }
    }
  }

  LaidBox _layScaledText(
    PdfText text,
    double width,
    double scale,
    TextLook look,
  ) {
    final base = text.style ?? look.style;
    final lines = <TextLine>[];
    var offset = 0;
    for (final spans in _paragraphsOf(text, base, scale)) {
      final paragraph = _prepare(spans.spans, offset);
      offset += paragraph.codePoints.length + spans.breakLength;
      for (final line in LineBreaker(_shaper, paragraph, width).breakLines()) {
        // The height of the text's own style counts for each line, so that
        // they stand evenly.
        final size = base.size * scale;
        var up = base.font.ascent * size / base.font.unitsPerEm;
        var down = -base.font.descent * size / base.font.unitsPerEm;
        for (final run in line.runs) {
          final unit = run.size / run.font.unitsPerEm;
          up = max(up, run.font.ascent * unit);
          down = max(down, -run.font.descent * unit);
        }
        final height = (up + down) * base.lineHeight;
        lines.add((
          line: line,
          height: height,
          baseline: (height - up - down) / 2 + up,
        ));
      }
    }
    return LaidText(lines, width, text.align ?? look.align);
  }

  Paragraph _prepare(List<FontSpan> spans, int offset) => _shaper.prepare(
    spans,
    isRightToLeft: switch (_direction) {
      PdfTextDirection.automatic => null,
      PdfTextDirection.leftToRight => false,
      PdfTextDirection.rightToLeft => true,
    },
    offset: offset,
  );

  /// The spans of each paragraph, and how many characters end it.
  static List<({List<FontSpan> spans, int breakLength})> _paragraphsOf(
    PdfText text,
    PdfTextStyle base,
    double scale,
  ) {
    final paragraphs = <({List<FontSpan> spans, int breakLength})>[];
    var spans = <FontSpan>[];
    for (final span in text.spans) {
      final style = span.style ?? base;
      final size = scale == 1 ? style.size : style.size * scale;
      void add(String part) =>
          spans.add((text: part, font: style.font, size: size));
      var start = 0;
      for (final end in _lineEnd.allMatches(span.text)) {
        add(span.text.substring(start, end.start));
        paragraphs.add((spans: spans, breakLength: end.end - end.start));
        spans = <FontSpan>[];
        start = end.end;
      }
      add(span.text.substring(start));
    }
    return paragraphs..add((spans: spans, breakLength: 0));
  }

  static final RegExp _lineEnd = RegExp('\r\n|\r|\n');

  static void _checkInsets(PdfInsets insets) {
    _check(insets.left, 'insets.left');
    _check(insets.top, 'insets.top');
    _check(insets.right, 'insets.right');
    _check(insets.bottom, 'insets.bottom');
  }

  static void _check(double value, String name) {
    if (!(value >= 0 && value.isFinite)) {
      throw ArgumentError.value(value, name, 'must be zero or more');
    }
  }
}
