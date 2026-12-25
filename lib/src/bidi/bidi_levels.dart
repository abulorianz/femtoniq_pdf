import 'bidi_class.dart';
import 'bidi_run_rules.dart';

/// The levels of one line: even for left to right, odd for right to left.
final class BidiLevels {
  const BidiLevels(this.paragraph, this.levels);

  /// 0 for a line that starts at the left, 1 for one that starts at the right.
  final int paragraph;

  /// The level of each character. A control character that takes no part has
  /// the level of the character before it.
  final List<int> levels;
}

/// Runs the Unicode Bidirectional Algorithm (UAX #9, rules P2 to L1) over a
/// paragraph that is one line. [paragraph] is its level, or `null` to take it
/// from the first letter. [codePoints] are needed for the brackets only.
BidiLevels resolveBidi(
  List<BidiClass> classes, {
  List<int>? codePoints,
  int? paragraph,
}) {
  final partners = _matchIsolates(classes);
  final base =
      paragraph ?? _firstLetterLevel(classes, partners, 0, classes.length) ?? 0;
  final (explicit, types) = _explicitLevels(classes, partners, base);
  // Each run looks at the levels the controls gave, not at finished ones.
  final levels = List<int>.of(explicit);
  for (final run in _isolatingRuns(classes, explicit, partners)) {
    BidiRunRules(
      indexes: run,
      types: types,
      codePoints: codePoints,
      level: explicit[run.first],
      before: _levelBefore(classes, explicit, run.first, base),
      after: _levelAfter(classes, explicit, partners, run.last, base),
    ).applyTo(levels);
  }
  _fillRemoved(classes, levels, base);
  _resetSpaces(classes, levels, base);
  return BidiLevels(base, levels);
}

/// Rule L2: the characters from left to right, as indexes into [levels].
List<int> visualOrder(List<int> levels) {
  final order = List<int>.generate(levels.length, (i) => i);
  var highest = 0;
  var lowestOdd = 1 << 20;
  for (final level in levels) {
    if (level > highest) highest = level;
    if (level.isOdd && level < lowestOdd) lowestOdd = level;
  }
  for (var level = highest; level >= lowestOdd; level--) {
    for (var i = 0; i < order.length; i++) {
      if (levels[order[i]] < level) continue;
      var end = i;
      while (end < order.length && levels[order[end]] >= level) {
        end++;
      }
      order.setRange(i, end, order.sublist(i, end).reversed);
      i = end;
    }
  }
  return order;
}

/// Rule BD9: for each start of an isolate, where it ends, or the end of the
/// line; for each matched end, where it starts; -1 for all else.
List<int> _matchIsolates(List<BidiClass> classes) {
  final partners = List<int>.filled(classes.length, -1);
  final open = <int>[];
  for (final (i, type) in classes.indexed) {
    if (type.isIsolateStart) {
      partners[i] = classes.length;
      open.add(i);
    } else if (type == BidiClass.pdi && open.isNotEmpty) {
      final start = open.removeLast();
      partners[start] = i;
      partners[i] = start;
    }
  }
  return partners;
}

/// Rules P2 and P3: the level the first letter asks for, outside isolates.
int? _firstLetterLevel(
  List<BidiClass> classes,
  List<int> partners,
  int from,
  int to,
) {
  for (var i = from; i < to; i++) {
    final type = classes[i];
    if (type == BidiClass.l) return 0;
    if (type == BidiClass.r || type == BidiClass.al) return 1;
    if (type.isIsolateStart) i = partners[i];
  }
  return null;
}

/// Rules X1 to X8: the levels that control characters ask for, and the classes
/// after overrides.
(List<int>, List<BidiClass>) _explicitLevels(
  List<BidiClass> classes,
  List<int> partners,
  int base,
) {
  const deepest = 125;
  final levels = List<int>.filled(classes.length, base);
  final types = List<BidiClass>.of(classes);
  final stack = <({int level, BidiClass? override, bool isIsolate})>[
    (level: base, override: null, isIsolate: false),
  ];
  var tooDeepIsolates = 0;
  var tooDeepEmbeddings = 0;
  var openIsolates = 0;

  int nextLevel({required bool rightToLeft}) {
    final level = stack.last.level;
    return rightToLeft ? (level + 1) | 1 : (level + 2) & ~1;
  }

  void place(int i) {
    levels[i] = stack.last.level;
    types[i] = stack.last.override ?? types[i];
  }

  for (final (i, type) in classes.indexed) {
    switch (type) {
      case BidiClass.rle || BidiClass.lre || BidiClass.rlo || BidiClass.lro:
        levels[i] = stack.last.level;
        final level = nextLevel(
          rightToLeft: type == BidiClass.rle || type == BidiClass.rlo,
        );
        if (level <= deepest &&
            tooDeepIsolates == 0 &&
            tooDeepEmbeddings == 0) {
          stack.add((
            level: level,
            override: switch (type) {
              BidiClass.rlo => BidiClass.r,
              BidiClass.lro => BidiClass.l,
              _ => null,
            },
            isIsolate: false,
          ));
        } else if (tooDeepIsolates == 0) {
          tooDeepEmbeddings++;
        }
      case BidiClass.rli || BidiClass.lri || BidiClass.fsi:
        place(i);
        final isRight =
            type == BidiClass.rli ||
            (type == BidiClass.fsi &&
                _firstLetterLevel(classes, partners, i + 1, partners[i]) == 1);
        final level = nextLevel(rightToLeft: isRight);
        if (level <= deepest &&
            tooDeepIsolates == 0 &&
            tooDeepEmbeddings == 0) {
          openIsolates++;
          stack.add((level: level, override: null, isIsolate: true));
        } else {
          tooDeepIsolates++;
        }
      case BidiClass.pdi:
        if (tooDeepIsolates > 0) {
          tooDeepIsolates--;
        } else if (openIsolates > 0) {
          tooDeepEmbeddings = 0;
          while (!stack.last.isIsolate) {
            stack.removeLast();
          }
          stack.removeLast();
          openIsolates--;
        }
        place(i);
      case BidiClass.pdf:
        levels[i] = stack.last.level;
        if (tooDeepIsolates > 0) {
          break;
        } else if (tooDeepEmbeddings > 0) {
          tooDeepEmbeddings--;
        } else if (!stack.last.isIsolate && stack.length > 1) {
          stack.removeLast();
        }
      case BidiClass.b:
        levels[i] = base;
      case BidiClass.bn:
        levels[i] = stack.last.level;
      default:
        place(i);
    }
  }
  return (levels, types);
}

/// Rule BD13: runs of one level, joined over the isolates inside them.
List<List<int>> _isolatingRuns(
  List<BidiClass> classes,
  List<int> levels,
  List<int> partners,
) {
  final runs = <List<int>>[];
  // The run that waits for the end of an isolate, by where that end is.
  final waiting = <int, List<int>>{};
  List<int>? current;
  for (var i = 0; i < classes.length; i++) {
    if (classes[i].isRemoved) continue;
    final last = current?.last;
    final continues =
        last != null &&
        levels[last] == levels[i] &&
        !classes[last].isIsolateStart;
    if (classes[i] == BidiClass.pdi && waiting.containsKey(i)) {
      current = waiting.remove(i)!..add(i);
    } else if (continues &&
        !(classes[i] == BidiClass.pdi && partners[i] >= 0)) {
      current!.add(i);
    } else {
      current = <int>[i];
      runs.add(current);
    }
    if (classes[i].isIsolateStart && partners[i] < classes.length) {
      waiting[partners[i]] = current;
    }
  }
  return runs;
}

int _levelBefore(
  List<BidiClass> classes,
  List<int> levels,
  int index,
  int base,
) {
  for (var i = index - 1; i >= 0; i--) {
    if (!classes[i].isRemoved) return levels[i];
  }
  return base;
}

int _levelAfter(
  List<BidiClass> classes,
  List<int> levels,
  List<int> partners,
  int index,
  int base,
) {
  // An isolate that never ends reaches to the end of the paragraph.
  if (classes[index].isIsolateStart && partners[index] == classes.length) {
    return base;
  }
  for (var i = index + 1; i < classes.length; i++) {
    if (!classes[i].isRemoved) return levels[i];
  }
  return base;
}

/// Characters that rule X9 removes stay in our line, with their neighbour.
void _fillRemoved(List<BidiClass> classes, List<int> levels, int base) {
  var level = base;
  for (final (i, type) in classes.indexed) {
    if (type.isRemoved) {
      levels[i] = level;
    } else {
      level = levels[i];
    }
  }
}

/// Rule L1: spaces at the end of the line and before separators take the
/// direction of the paragraph.
void _resetSpaces(List<BidiClass> classes, List<int> levels, int base) {
  var isAtEnd = true;
  for (var i = classes.length - 1; i >= 0; i--) {
    final type = classes[i];
    if (type == BidiClass.b || type == BidiClass.s) {
      isAtEnd = true;
    } else if (type != BidiClass.ws &&
        type != BidiClass.pdi &&
        !type.isIsolateStart &&
        !type.isRemoved) {
      isAtEnd = false;
    }
    if (isAtEnd) levels[i] = base;
  }
}
