import 'dart:math';

import '../layout/laid_box.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import '../write/drawn_shape.dart';
import 'pdf_chart_look.dart';

/// A text that is laid out, and how wide it is.
typedef ChartLabel = ({LaidBox box, double width});

/// A part of the legend.
typedef LegendEntry = ({String name, PdfColor color, bool isLine});

/// What the kinds of charts have in common: their texts, their colours, and the
/// steps they draw in.
final class ChartSheet {
  ChartSheet(this.tools, this.look, this.width)
    : style = look.style ?? tools.style.copyWith(size: tools.style.size * 0.8),
      isRightToLeft = switch (look.direction) {
        PdfTextDirection.automatic => tools.isRightToLeft,
        final direction => direction == PdfTextDirection.rightToLeft,
      };

  final DrawingTools tools;
  final PdfChartLook look;
  final double width;
  final PdfTextStyle style;
  final bool isRightToLeft;

  final List<void Function(PageCanvas canvas, double x, double top)> _steps =
      <void Function(PageCanvas canvas, double x, double top)>[];

  /// How far down the sheet is taken, by the title and the legend.
  var used = 0.0;

  LaidDrawing finish(double height) => LaidDrawing(height, (canvas, x, top) {
    for (final step in _steps) {
      step(canvas, x, top);
    }
  });

  void draw(DrawnShape shape, ShapeLook look) =>
      _steps.add((canvas, x, top) => canvas.drawShape(shape, x, top, look));

  void put(ChartLabel label, double x, double y) => _steps.add(
    (canvas, left, top) => label.box.paint(canvas, left + x, top + y),
  );

  /// Hides the lines behind a text.
  void clear(double x, double y, double width, double height) => draw(
    DrawnShape()..addBox(x, y, width, height),
    ShapeLook(fill: PdfColor.white.rgb, opacity: 0.8),
  );

  void line(double x1, double y1, double x2, double y2, PdfLineStyle line) =>
      draw(
        DrawnShape()
          ..moveTo(x1, y1)
          ..lineTo(x2, y2),
        ShapeLook(line: line.color.rgb, lineWidth: line.width),
      );

  /// A text on one line, no wider than it needs.
  ChartLabel label(String text, {PdfColor? color, PdfTextStyle? style}) {
    final own = (style ?? this.style).copyWith(color: color);
    final width =
        tools.widthOf(PdfText(text, style: own, isWhole: true)) + 0.01;
    return (
      box: tools.lay(PdfText(text, style: own, isWhole: true), width),
      width: width,
    );
  }

  /// A text over several lines. `null` when a word of it is wider than [room],
  /// or it takes more than [lines] lines.
  ChartLabel? wrapped(String text, double room, {int lines = 2}) {
    if (room <= 0) return null;
    final words = text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
    for (final word in words) {
      if (tools.widthOf(PdfText(word, style: style, isWhole: true)) > room) {
        return null;
      }
    }
    final box = tools.lay(
      PdfText(text, style: style, align: PdfTextAlign.center),
      room,
    );
    return box.height > label('0').box.height * (lines + 0.5)
        ? null
        : (box: box, width: room);
  }

  /// A text over as many lines as it takes, with long words cut.
  ChartLabel cut(String text, double room) => (
    box: tools.lay(
      PdfText(text, style: style, align: PdfTextAlign.center),
      room,
    ),
    width: room,
  );

  /// Colours for things that have none of their own.
  List<PdfColor> colorsOf(List<PdfColor?> given) {
    var next = 0;
    return <PdfColor>[
      for (final color in given)
        color ??
            (next < look.colors.length
                ? look.colors[next++]
                : throw ArgumentError.value(
                    given.length,
                    'series',
                    'are more than the ${look.colors.length} colours',
                  )),
    ];
  }

  void addTitle(String? title) {
    if (title == null) return;
    final box = tools.lay(
      PdfText(title, style: look.titleStyle ?? tools.style),
      width,
    );
    put((box: box, width: width), 0, used);
    used += box.height + 4;
  }

  static const double _swatch = 7;

  /// The entries one after the other from the side where lines start, on as many
  /// lines as they take.
  void addLegend(List<LegendEntry> entries) {
    if (!(look.showsLegend ?? entries.length > 1)) return;
    const between = 14.0;
    const beside = 4.0;
    var start = 0.0;
    var lineHeight = 0.0;
    for (final entry in entries) {
      final text = _legendText(entry.name, width - _swatch - beside);
      final size = _swatch + beside + text.width;
      if (start > 0 && start + size > width) {
        start = 0;
        used += lineHeight + 2;
        lineHeight = 0;
      }
      lineHeight = max(lineHeight, text.box.height);
      final x = isRightToLeft ? width - start - size : start;
      _drawSwatch(
        entry,
        isRightToLeft ? x + text.width + beside : x,
        used + lineHeight / 2,
      );
      put(text, isRightToLeft ? x : x + _swatch + beside, used);
      start += size + between;
    }
    used += lineHeight + 6;
  }

  /// The entries one below the other, [x] from the left. Gives how high they
  /// are; with [draws] off, that is all.
  double legendColumn(
    List<LegendEntry> entries,
    double x,
    double y,
    double room, {
    bool draws = true,
  }) {
    var top = y;
    for (final entry in entries) {
      final text = _legendText(entry.name, room - _swatch - 5);
      if (draws) {
        final end = x + room;
        _drawSwatch(
          entry,
          isRightToLeft ? end - _swatch : x,
          top + label('0').box.height / 2,
        );
        put(
          text,
          isRightToLeft ? end - _swatch - 5 - text.width : x + _swatch + 5,
          top,
        );
      }
      top += text.box.height + 3;
    }
    return max(0, top - y - 3);
  }

  double legendWidth(List<LegendEntry> entries) => entries.fold(
    0,
    (most, entry) => max(most, label(entry.name).width + _swatch + 5),
  );

  ChartLabel _legendText(String text, double room) {
    final short = label(text);
    if (short.width <= room) return short;
    return (box: tools.lay(PdfText(text, style: style), room), width: room);
  }

  void _drawSwatch(LegendEntry entry, double x, double middle) {
    if (entry.isLine) {
      draw(
        DrawnShape()
          ..moveTo(x, middle)
          ..lineTo(x + _swatch, middle),
        ShapeLook(line: entry.color.rgb, lineWidth: 2),
      );
    } else {
      draw(
        DrawnShape()..addBox(x, middle - _swatch / 2, _swatch, _swatch),
        ShapeLook(fill: entry.color.rgb),
      );
    }
  }

  /// Black or white, whichever is read better on [color].
  static PdfColor inkOn(PdfColor color) {
    double part(int shift) =>
        pow((color.rgb >> shift & 0xFF) / 255, 2.2).toDouble();
    final light = 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0);
    return light > 0.3 ? const PdfColor(0x1B1F1D) : PdfColor.white;
  }

  /// Draws a dot with a white ring, so that it is seen over lines.
  void dot(double x, double y, PdfColor color, {double radius = 2.2}) => draw(
    DrawnShape()..addCircle(x, y, radius),
    ShapeLook(fill: color.rgb, line: PdfColor.white.rgb, lineWidth: 0.8),
  );
}
