import 'dart:convert' show latin1;
import 'dart:typed_data';

import '../read/inline_picture.dart';
import '../read/pdf_parser.dart';
import '../read/pdf_read_result.dart';

/// The commands of a page, made ready for others to come after them.
///
/// Every `q` keeps a state that a `Q` brings back. Pages with one too many are
/// common, and what is drawn after them would land somewhere else.
final class PageCommands {
  factory PageCommands(Uint8List content) {
    final parser = PdfParser(content);
    final tooMany = <int>[];
    var open = 0;
    try {
      while (!parser.isAtEnd) {
        if (parser.tryObject(references: false) != null) continue;
        final at = parser.position;
        switch (parser.takeWord()) {
          case '':
            throw const ReadStopped.damaged('page content');
          case 'BI':
            takeInlinePicture(parser);
          case 'q':
            open++;
          case 'Q':
            open > 0 ? open-- : tooMany.add(at);
        }
      }
    } on ReadStopped {
      // Other programs stop drawing here too.
    }
    if (tooMany.isEmpty) return PageCommands._(content, false, open);
    final mended = Uint8List.fromList(content);
    for (final at in tooMany) {
      mended[at] = 0x20;
    }
    return PageCommands._(mended, true, open);
  }

  PageCommands._(this.content, this.isMended, this._open);

  final Uint8List content;

  /// Whether [content] is other than what is in the file.
  final bool isMended;
  final int _open;

  static final Uint8List before = latin1.encode('q\n');

  /// Brings back the state of an empty page, and goes on with [more].
  Uint8List after(String more) =>
      latin1.encode('\n${'Q ' * (_open + 1)}\n$more');
}
