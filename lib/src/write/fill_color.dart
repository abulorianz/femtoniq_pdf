import '../objects/pdf_number_text.dart';

/// The colour that a page fills shapes and letters with, so that it is written
/// only where it changes.
final class FillColor {
  /// Pages start with black. A part that comes after another one of the same
  /// page finds the colour that this left: it is not [isKnown].
  FillColor({bool isKnown = true}) : _rgb = isKnown ? 0 : null;

  int? _rgb;

  /// The command that changes the colour to [rgb], nothing if it is that.
  String changeTo(int rgb) {
    if (rgb == _rgb) return '';
    _rgb = rgb;
    return '${colorNumbers(rgb)} rg\n';
  }
}

/// Red, green and blue from 0 to 1, as a command takes them.
String colorNumbers(int rgb) => <String>[
  for (final shift in const <int>[16, 8, 0])
    pdfNumberText((rgb >> shift & 0xFF) / 255),
].join(' ');
