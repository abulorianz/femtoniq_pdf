import 'dart:math';

import '../layout/pdf_color.dart';
import 'chart_scale.dart';
import 'chart_sheet.dart';
import 'pdf_chart_look.dart';

/// Where something is written, unless something else is there.
typedef ValueLabel = ({ChartLabel label, double x, double y});

/// The part of a chart with an axis of values and one of labels.
final class ChartPlot {
  /// Takes the rest of [height] on the [sheet], and draws the axes and what is
  /// behind the values.
  ChartPlot(
    this._sheet,
    double height,
    List<String> labels,
    this._scale, {
    required bool showsValues,
    this.isHorizontal = false,
    String marksEnd = '',
  }) {
    final marks = <({double value, ChartLabel label})>[
      for (final (:value, :text) in _scale.marks)
        (value: value, label: _sheet.label('$text$marksEnd')),
    ];
    _count = labels.length;
    final line = marks.first.label.box.height;
    if (isHorizontal) {
      _layAcross(height, labels, marks, line, showsValues: showsValues);
    } else {
      _layUp(height, labels, marks, line, showsValues: showsValues);
    }
  }

  final ChartSheet _sheet;
  final ChartScale _scale;
  final bool isHorizontal;
  late final int _count;
  late final double _left;
  late final double _right;
  late final double _top;
  late final double _bottom;

  /// How much room each label has along its axis.
  double get slot =>
      (isHorizontal ? _bottom - _top : _right - _left) / max(1, _count);

  /// The place of [part] of the way from label [i] to the next, along its axis.
  double along(int i, [double part = 0.5]) {
    final far = (i + part) * slot;
    if (isHorizontal) return _top + far;
    return _sheet.isRightToLeft ? _right - far : _left + far;
  }

  /// The place of [value] along its axis.
  double placeOf(double value) {
    final part = (value - _scale.start) / (_scale.end - _scale.start);
    if (!isHorizontal) return _bottom - part * (_bottom - _top);
    final far = part * (_right - _left);
    return _sheet.isRightToLeft ? _right - far : _left + far;
  }

  void _layUp(
    double height,
    List<String> labels,
    List<({double value, ChartLabel label})> marks,
    double line, {
    required bool showsValues,
  }) {
    final beside = marks.map((mark) => mark.label.width).reduce(max) + 5;
    _left = _sheet.isRightToLeft ? 0 : beside;
    _right = _sheet.width - (_sheet.isRightToLeft ? beside : 0);
    _checkRoom(_right - _left);
    final (texts, step) = _labelsFor(labels);
    final below = texts.fold(
      0.0,
      (most, text) => max(most, text?.box.height ?? 0),
    );
    _top = _sheet.used + (showsValues ? line + 2 : line / 2);
    _bottom = height - below - 4;
    _checkRoom(_bottom - _top);

    for (final (:value, :label) in marks) {
      final y = placeOf(value);
      if (_sheet.look.gridLine case final grid? when value != 0) {
        _sheet.line(_left, y, _right, y, grid);
      }
      _sheet.put(
        label,
        _sheet.isRightToLeft ? _right + 5 : _left - 5 - label.width,
        y - label.box.height / 2,
      );
    }
    for (final (i, text) in texts.indexed) {
      if (text == null) continue;
      _sheet.put(text, along(i * step) - text.width / 2, _bottom + 4);
    }
  }

  /// The labels of the axis below. When not all have room, only every second
  /// one is written, or every third, and so on.
  (List<ChartLabel?>, int) _labelsFor(List<String> labels) {
    for (var step = 1; step < labels.length; step++) {
      final room = slot * step - 4;
      final texts = <ChartLabel?>[
        for (var i = 0; i < labels.length; i += step)
          _sheet.wrapped(labels[i], room, lines: step == 1 ? 2 : 1),
      ];
      if (!texts.contains(null)) return (texts, step);
    }
    return (
      <ChartLabel?>[
        if (labels.isNotEmpty) _sheet.wrapped(labels.first, slot * _count),
      ],
      max(1, labels.length),
    );
  }

  void _layAcross(
    double height,
    List<String> labels,
    List<({double value, ChartLabel label})> marks,
    double line, {
    required bool showsValues,
  }) {
    // The names have up to two fifths of the width, and go over lines then.
    final widest = labels.fold(
      0.0,
      (most, text) => max(most, _sheet.label(text).width),
    );
    final names = min(widest, _sheet.width * 0.4);
    final ends = marks.last.label.width / 2;
    final beyond = showsValues ? max(ends, marks.last.label.width + 4) : ends;
    _left = _sheet.isRightToLeft ? beyond : names + 6;
    _right = _sheet.width - (_sheet.isRightToLeft ? names + 6 : beyond);
    _checkRoom(_right - _left);
    _top = _sheet.used;
    _bottom = height - line - 4;
    _checkRoom(_bottom - _top);

    // Numbers that would touch are left out, but for the first.
    final gap = (placeOf(marks[1].value) - placeOf(marks[0].value)).abs();
    final widestMark = marks.map((mark) => mark.label.width).reduce(max);
    final step = max(1, ((widestMark + 6) / gap).ceil());
    for (final (i, (:value, :label)) in marks.indexed) {
      final x = placeOf(value);
      if (_sheet.look.gridLine case final grid? when value != 0) {
        _sheet.line(x, _top, x, _bottom, grid);
      }
      if (i % step == 0) _sheet.put(label, x - label.width / 2, _bottom + 4);
    }
    for (final (i, name) in labels.indexed) {
      final short = _sheet.label(name);
      final text = short.width <= names + 0.02
          ? short
          : _sheet.wrapped(name, names, lines: 3) ?? _sheet.cut(name, names);
      _sheet.put(
        text,
        _sheet.isRightToLeft ? _right + 6 : _left - 6 - text.width,
        along(i) - text.box.height / 2,
      );
    }
  }

  /// The line where the values are zero, over the marks.
  void drawAxis() {
    final zero = _scale.start > 0
        ? _scale.start
        : _scale.end < 0
        ? _scale.end
        : 0.0;
    final at = placeOf(zero);
    if (isHorizontal) {
      _sheet.line(at, _top, at, _bottom, _sheet.look.axisLine);
    } else {
      _sheet.line(_left, at, _right, at, _sheet.look.axisLine);
    }
  }

  /// Writes [labels] on the chart, if the look asks for it: all of them, or none
  /// when they have no room beside each other.
  void addValues(List<ValueLabel> labels) {
    switch (_sheet.look.values) {
      case PdfChartValues.never:
        return;
      case PdfChartValues.always:
        break;
      case PdfChartValues.automatic:
        if (!_haveRoom(labels)) return;
    }
    for (final (:label, :x, :y) in labels) {
      _sheet
        ..clear(x, y + 1, label.width, label.box.height - 2)
        ..put(label, x, y);
    }
  }

  bool _haveRoom(List<ValueLabel> labels) {
    for (final (i, a) in labels.indexed) {
      if (a.x < -1 || a.x + a.label.width > _sheet.width + 1) return false;
      for (final b in labels.skip(i + 1)) {
        if (a.x < b.x + b.label.width + 2 &&
            b.x < a.x + a.label.width + 2 &&
            a.y < b.y + b.label.box.height - 1 &&
            b.y < a.y + a.label.box.height - 1) {
          return false;
        }
      }
    }
    return true;
  }

  static void _checkRoom(double room) {
    if (room >= 20) return;
    throw ArgumentError.value(room, 'height', 'leaves no room for the chart');
  }

  /// A box from one place to another along both axes, whichever is across.
  ({double x, double y, double width, double height}) boxOf(
    double along1,
    double along2,
    double value1,
    double value2,
  ) {
    final (a, b) = (min(along1, along2), max(along1, along2));
    final (c, d) = (min(value1, value2), max(value1, value2));
    return isHorizontal
        ? (x: c, y: a, width: d - c, height: b - a)
        : (x: a, y: c, width: b - a, height: d - c);
  }
}

/// A line of the chart, over what is there.
typedef ChartLine = ({PdfColor color, List<double?> values});
