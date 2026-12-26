import '../objects/pdf_object.dart';

/// The opacities that the pages of a file use, by their names.
final class OpacitySet {
  final Map<double, String> _names = <double, String>{};

  String nameOf(double opacity) => _names[opacity] ??= 'O${_names.length + 1}';

  /// `null` when all is drawn in full.
  PdfDictionary? get states => _names.isEmpty
      ? null
      : PdfDictionary(<String, PdfObject>{
          for (final MapEntry(key: opacity, value: name) in _names.entries)
            name: PdfDictionary(<String, PdfObject>{'ca': PdfNumber(opacity)}),
        });
}
