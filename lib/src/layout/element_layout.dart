import 'dart:math' show max;

import '../errors/pdf_text_exception.dart';
import '../shaping/line_shaper.dart';
import 'laid_box.dart';
import 'line_breaker.dart';
import 'pdf_element.dart';
import 'pdf_text_style.dart';

/// Works out the lines and places of elements for a width.
final class ElementLayout {
  ElementLayout(this._shaper, this._style, this._direction);

  final LineShaper _shaper;

  /// For texts that have no style of their own.
  final PdfTextStyle _style;
  final PdfTextDirection _direction;

  LaidBox lay(PdfElement element, double width) {
    switch (element) {
      case PdfText():
        return _layText(element, width);
      case PdfColumn(:final children, :final spacing):
        _check(spacing, 'spacing');
        return LaidStack(<LaidBox>[
          for (final child in children) lay(child, width),
        ], spacing);
      case PdfRow():
        return _layRow(element, width);
      case PdfPadding(:final insets, :final child):
        _check(insets.left, 'insets.left');
        _check(insets.top, 'insets.top');
        _check(insets.right, 'insets.right');
        _check(insets.bottom, 'insets.bottom');
        return LaidPadding(
          lay(child, _room(width - insets.horizontal)),
          left: insets.left,
          top: insets.top,
          bottom: insets.bottom,
        );
      case PdfSpace(:final height):
        _check(height, 'height');
        return LaidSpace(height);
    }
  }

  LaidBox _layRow(PdfRow row, double width) {
    _check(row.spacing, 'spacing');
    if (row.children.isEmpty) return const LaidSpace(0);
    final widths = _widthsOf(row, width);
    final isRightToLeft = _direction == PdfTextDirection.rightToLeft;
    var start = 0.0;
    return LaidRow(<({double x, LaidBox box})>[
      for (final (i, child) in row.children.indexed)
        () {
          final x = isRightToLeft ? width - start - widths[i] : start;
          start += widths[i] + row.spacing;
          return (x: x, box: lay(child, widths[i]));
        }(),
    ]);
  }

  static List<double> _widthsOf(PdfRow row, double width) {
    final count = row.children.length;
    final widths =
        row.widths ?? List<PdfWidth>.filled(count, const PdfWidth.share(1));
    if (widths.length != count) {
      throw ArgumentError.value(
        widths.length,
        'widths',
        'must have one entry for each of the $count children',
      );
    }
    var free = width - (count - 1) * row.spacing;
    var shares = 0.0;
    for (final width in widths) {
      switch (width) {
        case PdfFixedWidth(:final points):
          _check(points, 'widths');
          free -= points;
        case PdfSharedWidth(:final share):
          _check(share, 'widths');
          shares += share;
      }
    }
    return <double>[
      for (final width in widths)
        _room(switch (width) {
          PdfFixedWidth(:final points) => free < -0.001 ? -1 : points,
          PdfSharedWidth(:final share) => free * share / shares,
        }),
    ];
  }

  LaidBox _layText(PdfText text, double width) {
    const smallest = 0.7;
    var scale = 1.0;
    while (true) {
      try {
        return _layScaledText(text, width, scale);
      } on PartTooWide catch (part) {
        // Rounded down, as a file states sizes with three places.
        scale = (scale * width / part.width * 1000).floor() / 1000;
        if (scale < smallest) {
          throw const PdfTextException(PdfTextError.numberTooWide);
        }
      }
    }
  }

  LaidBox _layScaledText(PdfText text, double width, double scale) {
    final base = text.style ?? _style;
    final lines = <TextLine>[];
    var offset = 0;
    for (final spans in _paragraphsOf(text, base, scale)) {
      final paragraph = _shaper.prepare(
        spans.spans,
        isRightToLeft: switch (_direction) {
          PdfTextDirection.automatic => null,
          PdfTextDirection.leftToRight => false,
          PdfTextDirection.rightToLeft => true,
        },
        offset: offset,
      );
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
    return LaidText(lines, width, text.align);
  }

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

  static double _room(double width) {
    if (width > 0) return width;
    throw ArgumentError.value(width, 'width', 'no room is left');
  }

  static void _check(double value, String name) {
    if (!(value >= 0 && value.isFinite)) {
      throw ArgumentError.value(value, name, 'must be zero or more');
    }
  }
}
