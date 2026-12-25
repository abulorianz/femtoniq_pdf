/// The text of a file.
final class PdfTextDocument {
  const PdfTextDocument({required this.title, required this.pages});

  final String? title;
  final List<PdfPageText> pages;
}

final class PdfPageText {
  const PdfPageText({
    required this.width,
    required this.height,
    required this.lines,
  });

  /// In points.
  final double width;
  final double height;

  /// From the top of the page down.
  final List<PdfTextLine> lines;
}

final class PdfTextLine {
  const PdfTextLine({
    required this.text,
    required this.left,
    required this.right,
    required this.baseline,
  });

  /// In reading order.
  final String text;

  /// In points, from the left and the bottom of the page.
  final double left;
  final double right;
  final double baseline;
}
