import '../bidi/bidi_class.dart';
import '../shaping/line_shaper.dart';
import '../shaping/shaped_line.dart';

/// A part of a text that may not be broken is wider than a line.
final class PartTooWide implements Exception {
  const PartTooWide(this.width);

  final double width;
}

/// Cuts a paragraph into lines that are no wider than [_width].
final class LineBreaker {
  LineBreaker(
    this._shaper,
    this._paragraph,
    this._width, {
    this.mayBreak = true,
  });

  /// Widths are sums of many small numbers. This much is no overflow.
  static const double _tolerance = 0.001;

  final LineShaper _shaper;
  final Paragraph _paragraph;
  final double _width;

  /// Whether the paragraph may take more than one line.
  final bool mayBreak;

  /// Throws a [PartTooWide] when a letter or a number alone does not fit.
  List<ShapedLine> breakLines() {
    final whole = _shaper.shape(_paragraph);
    if (_fits(whole)) return <ShapedLine>[whole];
    if (!mayBreak) throw PartTooWide(whole.width);
    final words = _wordsOf(_paragraph);
    if (words.isEmpty) return <ShapedLine>[whole];

    final lines = <ShapedLine>[];
    var start = words.first.start;
    var word = 0;
    while (word < words.length) {
      final (line, last) = _wordsThatFit(words, word, start);
      if (line != null) {
        lines.add(line);
        word = last + 1;
        if (word < words.length) start = words[word].start;
      } else {
        final (part, end) = _lettersThatFit(start, words[word].end);
        lines.add(part);
        start = end;
      }
    }
    return lines;
  }

  bool _fits(ShapedLine line) => line.width <= _width + _tolerance;

  double _widthOf(int start, int end) =>
      _shaper.shape(_paragraph, start, end).width;

  /// The line from [start], inside the word number [first], with as many words
  /// as it holds, and the number of the last one. No line when not even one
  /// fits.
  (ShapedLine?, int) _wordsThatFit(List<_Word> words, int first, int start) {
    var last = first - 1;
    var used = 0.0;
    for (var i = first; i < words.length; i++) {
      final word = words[i];
      used += _widthOf(i == first ? start : word.start, word.end);
      if (used > _width + _tolerance) break;
      last = i;
      if (i + 1 < words.length) used += _widthOf(word.end, words[i + 1].start);
    }
    // Together, words can take a little more room than each on its own.
    for (; last >= first; last--) {
      final line = _shaper.shape(_paragraph, start, words[last].end);
      if (_fits(line)) return (line, last);
    }
    return (null, last);
  }

  /// The most letters of a long word that fit, and where they end.
  (ShapedLine, int) _lettersThatFit(int start, int end) {
    final ends = _breaksIn(_paragraph, start, end);
    var low = 0;
    var high = ends.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (_widthOf(start, ends[middle]) <= _width + _tolerance) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    for (var i = low; i >= 0; i--) {
      final line = _shaper.shape(_paragraph, start, ends[i]);
      if (_fits(line)) return (line, ends[i]);
    }
    throw PartTooWide(_widthOf(start, ends.first));
  }
}

typedef _Word = ({int start, int end});

/// The words between the spaces that a line may break at. Spaces at the start
/// belong to the first word.
List<_Word> _wordsOf(Paragraph paragraph) {
  final words = <_Word>[];
  int? start = 0;
  int? end;
  for (var i = 0; i < paragraph.codePoints.length; i++) {
    if (_isBreakingSpace(paragraph, i)) {
      if (start != null && end != null) {
        words.add((start: start, end: end));
        start = null;
        end = null;
      }
    } else {
      start ??= i;
      end = i + 1;
    }
  }
  if (start != null && end != null) words.add((start: start, end: end));
  return words;
}

bool _isBreakingSpace(Paragraph paragraph, int i) {
  const figureSpace = 0x2007;
  // The spaces that keep words together are of another class, but for one.
  return paragraph.classes[i] == BidiClass.ws &&
      paragraph.codePoints[i] != figureSpace;
}

/// The places a long word may break at: between two letters, but not before a
/// mark, and not inside a number.
List<int> _breaksIn(Paragraph paragraph, int start, int end) {
  final classes = paragraph.classes;
  bool isDigit(int i) =>
      classes[i] == BidiClass.en || classes[i] == BidiClass.an;
  // Points and commas count between two digits only. Other signs, such as those
  // for plus, minus, percent and money, also before and after a number.
  bool isNumberSign(int i) => switch (classes[i]) {
    BidiClass.es || BidiClass.et => true,
    BidiClass.cs =>
      i > start && i + 1 < end && isDigit(i - 1) && isDigit(i + 1),
    _ => false,
  };

  final places = <int>[];
  var isInNumber = false;
  for (var i = start; i < end; i++) {
    final belongs = isDigit(i) || isNumberSign(i);
    final joinsLast =
        classes[i] == BidiClass.nsm || classes[i].isRemoved || i == start;
    if (!joinsLast && !(belongs && isInNumber)) places.add(i);
    if (!joinsLast || i == start) isInNumber = belongs;
  }
  places.add(end);
  return places;
}
