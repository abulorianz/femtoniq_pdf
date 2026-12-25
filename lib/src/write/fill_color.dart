import '../objects/pdf_number_text.dart';

/// The colour that a page fills shapes and letters with, so that it is written
/// only where it changes.
final class FillColor {
  /// Pages start with black.
  var _rgb = 0;

  /// The command that changes the colour to [rgb], nothing if it is that.
  String changeTo(int rgb) {
    if (rgb == _rgb) return '';
    _rgb = rgb;
    final parts = <String>[
      for (final shift in const <int>[16, 8, 0])
        pdfNumberText((rgb >> shift & 0xFF) / 255),
    ];
    return '${parts.join(' ')} rg\n';
  }
}
