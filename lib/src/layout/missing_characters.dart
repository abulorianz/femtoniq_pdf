import '../errors/pdf_text_exception.dart';
import '../font/pdf_font.dart';
import '../shaping/line_shaper.dart';
import 'element_layout.dart';
import 'pdf_element.dart';
import 'pdf_text_style.dart';

/// A character that cannot be drawn.
final class PdfMissingCharacter {
  const PdfMissingCharacter(
    this.codePoint, {
    required this.index,
    required this.error,
  });

  final int codePoint;

  /// Where it is, counted in code points from the start of the text, as in a
  /// [PdfTextException]. The character there is `text.runes.elementAt(index)`.
  final int index;

  /// Why: the font has no shape for it, or this version cannot lay it out.
  final PdfTextError error;

  /// The character itself, to show it to a person.
  String get text => String.fromCharCode(codePoint);

  @override
  String toString() {
    final hex = codePoint.toRadixString(16).toUpperCase().padLeft(4, '0');
    return 'PdfMissingCharacter(${error.name}): U+$hex at $index';
  }
}

/// Asks a font what it can draw.
extension PdfFontCheck on PdfFont {
  /// Every character of [text] that a text in this font would throw a
  /// [PdfTextException] for, each time it is there, in the order of the text.
  /// Empty when all of it can be drawn.
  ///
  /// ```dart
  /// font.missingIn('أحمد 😀'); // One: 😀 at 5.
  /// ```
  ///
  /// Give the [direction] of the document when it has a fixed one: brackets are
  /// turned around by it.
  List<PdfMissingCharacter> missingIn(
    String text, {
    PdfTextDirection direction = PdfTextDirection.automatic,
  }) {
    final faults = <PdfMissingCharacter>[];
    // The same steps as for a text that is written, so that both agree.
    ElementLayout(
      LineShaper(
        onFault: (fault) => faults.add(
          PdfMissingCharacter(
            fault.codePoint!,
            index: fault.index!,
            error: fault.error,
          ),
        ),
      ),
      PdfTextStyle(font: this),
      direction,
    ).naturalWidth(PdfText(text));
    // Lines are laid out from left to right, whatever their direction is.
    return faults..sort((a, b) => a.index - b.index);
  }
}
