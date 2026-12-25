import 'bidi_class.dart';

/// The rules W1 to I2 for one isolating run sequence: characters of one level
/// that influence each other.
final class BidiRunRules {
  BidiRunRules({
    required List<int> indexes,
    required List<BidiClass> types,
    required List<int>? codePoints,
    required int level,
    required int before,
    required int after,
  }) : _indexes = indexes,
       _codePoints = codePoints,
       _level = level,
       _original = <BidiClass>[for (final i in indexes) types[i]],
       _types = <BidiClass>[for (final i in indexes) types[i]],
       _start = _directionOf(before > level ? before : level),
       _end = _directionOf(after > level ? after : level);

  /// Rule BD16 gives up on more open brackets than this.
  static const int _mostBrackets = 63;

  final List<int> _indexes;
  final List<int>? _codePoints;
  final int _level;
  final List<BidiClass> _original;
  final List<BidiClass> _types;

  /// The directions on both sides of the run, `sos` and `eos`.
  final BidiClass _start;
  final BidiClass _end;

  static BidiClass _directionOf(int level) =>
      level.isOdd ? BidiClass.r : BidiClass.l;

  void applyTo(List<int> levels) {
    _resolveMarks();
    _resolveNumbers();
    _resolveSeparators();
    _resolveBrackets();
    _resolveNeutrals();
    for (final (i, index) in _indexes.indexed) {
      levels[index] = switch (_types[i]) {
        BidiClass.l => _level.isOdd ? _level + 1 : _level,
        BidiClass.r => _level.isOdd ? _level : _level + 1,
        _ => _level.isOdd ? _level + 1 : _level + 2,
      };
    }
  }

  /// W1: a mark takes the class of the character it stands on.
  void _resolveMarks() {
    var previous = _start;
    for (final (i, type) in _types.indexed) {
      if (type == BidiClass.nsm) _types[i] = previous;
      previous = type.isIsolateStart || type == BidiClass.pdi
          ? BidiClass.on
          : _types[i];
    }
  }

  /// W2 and W3: digits after an Arabic letter are Arabic numbers.
  void _resolveNumbers() {
    var letter = _start;
    for (final (i, type) in _types.indexed) {
      switch (type) {
        case BidiClass.l || BidiClass.r || BidiClass.al:
          letter = type;
        case BidiClass.en when letter == BidiClass.al:
          _types[i] = BidiClass.an;
        default:
          break;
      }
    }
    for (final (i, type) in _types.indexed) {
      if (type == BidiClass.al) _types[i] = BidiClass.r;
    }
  }

  /// W4 to W7: the signs inside and around numbers.
  void _resolveSeparators() {
    for (var i = 1; i + 1 < _types.length; i++) {
      final before = _types[i - 1];
      if (before != _types[i + 1]) continue;
      final joins = switch (_types[i]) {
        BidiClass.es => before == BidiClass.en,
        BidiClass.cs => before == BidiClass.en || before == BidiClass.an,
        _ => false,
      };
      if (joins) _types[i] = before;
    }
    for (var i = 0; i < _types.length; i++) {
      if (_types[i] != BidiClass.et) continue;
      var end = i;
      while (end < _types.length && _types[end] == BidiClass.et) {
        end++;
      }
      final touchesNumber =
          (i > 0 && _types[i - 1] == BidiClass.en) ||
          (end < _types.length && _types[end] == BidiClass.en);
      _types.fillRange(i, end, touchesNumber ? BidiClass.en : BidiClass.on);
      i = end - 1;
    }
    var letter = _start;
    for (final (i, type) in _types.indexed) {
      switch (type) {
        case BidiClass.es || BidiClass.cs:
          _types[i] = BidiClass.on;
        case BidiClass.l || BidiClass.r:
          letter = type;
        case BidiClass.en when letter == BidiClass.l:
          _types[i] = BidiClass.l;
        default:
          break;
      }
    }
  }

  /// N0: a pair of brackets takes the direction of what is inside, or of what
  /// is before it.
  void _resolveBrackets() {
    final own = _directionOf(_level);
    for (final (open, close) in _bracketPairs()) {
      var hasOther = false;
      var hasOwn = false;
      for (var i = open + 1; i < close && !hasOwn; i++) {
        final direction = _strong(_types[i]);
        if (direction == own) {
          hasOwn = true;
        } else if (direction != null) {
          hasOther = true;
        }
      }
      if (hasOwn) {
        _setBracket(open, own);
        _setBracket(close, own);
      } else if (hasOther) {
        var before = _start;
        for (var i = open - 1; i >= 0; i--) {
          final direction = _strong(_types[i]);
          if (direction != null) {
            before = direction;
            break;
          }
        }
        // Either way it is one of the two directions: the other one when the
        // text before goes that way too, else our own.
        _setBracket(open, before);
        _setBracket(close, before);
      }
    }
  }

  void _setBracket(int i, BidiClass direction) {
    _types[i] = direction;
    // Marks on the bracket follow it.
    for (
      var j = i + 1;
      j < _types.length && _original[j] == BidiClass.nsm;
      j++
    ) {
      _types[j] = direction;
    }
  }

  /// BD16: the pairs, in the order of their opening brackets.
  List<(int, int)> _bracketPairs() {
    final codePoints = _codePoints;
    if (codePoints == null) return const <(int, int)>[];
    final pairs = <(int, int)>[];
    final open = <(int partner, int at)>[];
    for (final (i, index) in _indexes.indexed) {
      if (_types[i] != BidiClass.on) continue;
      final code = _canonical(codePoints[index]);
      final bracket = bracketOf(code);
      if (bracket == null) continue;
      if (bracket.opens) {
        if (open.length == _mostBrackets) return const <(int, int)>[];
        open.add((_canonical(bracket.partner), i));
        continue;
      }
      final match = open.lastIndexWhere((entry) => entry.$1 == code);
      if (match < 0) continue;
      pairs.add((open[match].$2, i));
      open.length = match;
    }
    return pairs..sort((a, b) => a.$1.compareTo(b.$1));
  }

  /// Two old angle brackets are the same characters as two newer ones.
  static int _canonical(int code) => switch (code) {
    0x2329 => 0x3008,
    0x232A => 0x3009,
    _ => code,
  };

  /// N1 and N2: neutral characters between two of one direction take it; the
  /// others take the direction of the run.
  void _resolveNeutrals() {
    for (var i = 0; i < _types.length; i++) {
      if (!_types[i].isNeutral) continue;
      var end = i;
      while (end < _types.length && _types[end].isNeutral) {
        end++;
      }
      final before = i == 0 ? _start : _strong(_types[i - 1]);
      final after = end == _types.length ? _end : _strong(_types[end]);
      _types.fillRange(i, end, before == after ? before : _directionOf(_level));
      i = end - 1;
    }
  }

  /// The direction a resolved class counts as next to neutrals: numbers count
  /// as right to left.
  static BidiClass? _strong(BidiClass type) => switch (type) {
    BidiClass.l => BidiClass.l,
    BidiClass.r || BidiClass.en || BidiClass.an => BidiClass.r,
    _ => null,
  };
}
