import 'dart:io';

import 'package:femtoniq_pdf/src/bidi/bidi_class.dart';
import 'package:femtoniq_pdf/src/bidi/bidi_levels.dart';

/// Runs every case of the two official test files of the Unicode
/// Bidirectional Algorithm:
///
///     dart run tool/bidi_conformance.dart build/ucd
void main(List<String> arguments) {
  final folder = arguments.single;
  final isRight =
      _runClassTest(File('$folder/BidiTest.txt')) &
      _runCharacterTest(File('$folder/BidiCharacterTest.txt'));
  if (!isRight) exitCode = 1;
}

bool _runClassTest(File file) {
  var cases = 0;
  var failures = 0;
  var levels = '';
  var order = '';
  for (final line in file.readAsLinesSync()) {
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('@Levels:')) {
      levels = line.substring(8).trim();
    } else if (line.startsWith('@Reorder:')) {
      order = line.substring(9).trim();
    } else {
      final [names, bits] = line.split(';');
      final classes = <BidiClass>[
        for (final name in names.trim().split(' '))
          BidiClass.values.byName(name.toLowerCase()),
      ];
      // Bit 0 is the automatic direction, 1 is left to right, 2 right to left.
      final asked = int.parse(bits.trim(), radix: 16);
      for (final (bit, paragraph) in const <int?>[null, 0, 1].indexed) {
        if (asked & 1 << bit == 0) continue;
        cases++;
        final found = resolveBidi(classes, paragraph: paragraph);
        if (!_matches(classes, found.levels, levels, order)) {
          if (failures++ < 5) stdout.writeln('FAILED $line, bit $bit');
        }
      }
    }
  }
  return _report(file, cases, failures);
}

bool _runCharacterTest(File file) {
  var cases = 0;
  var failures = 0;
  for (final line in file.readAsLinesSync()) {
    if (line.isEmpty || line.startsWith('#')) continue;
    cases++;
    final [codes, asked, paragraph, levels, order] = line.split(';');
    final codePoints = <int>[
      for (final code in codes.split(' ')) int.parse(code, radix: 16),
    ];
    final classes = codePoints.map(BidiClass.of).toList();
    final found = resolveBidi(
      classes,
      codePoints: codePoints,
      paragraph: asked == '2' ? null : int.parse(asked),
    );
    if (found.paragraph != int.parse(paragraph) ||
        !_matches(classes, found.levels, levels, order)) {
      if (failures++ < 5) stdout.writeln('FAILED $line');
    }
  }
  return _report(file, cases, failures);
}

/// The files write `x` for the characters that rule X9 removes, and leave them
/// out of the order.
bool _matches(
  List<BidiClass> classes,
  List<int> levels,
  String wantedLevels,
  String wantedOrder,
) {
  final shown = <String>[
    for (final (i, level) in levels.indexed)
      classes[i].isRemoved ? 'x' : '$level',
  ];
  final order = visualOrder(levels).where((i) => !classes[i].isRemoved);
  return shown.join(' ') == wantedLevels && order.join(' ') == wantedOrder;
}

bool _report(File file, int cases, int failures) {
  final name = file.uri.pathSegments.last;
  stdout.writeln('$name: $cases cases, $failures failures');
  return failures == 0 && cases > 0;
}
