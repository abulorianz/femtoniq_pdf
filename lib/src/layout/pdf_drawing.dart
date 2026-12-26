part of 'pdf_element.dart';

/// An element that draws itself, such as a chart or a code. The parts of this
/// package that come after the layout make their elements of it.
abstract base class PdfDrawing extends PdfElement {
  const PdfDrawing();

  /// How wide it is when there is room enough.
  double naturalWidth(DrawingTools tools);

  LaidDrawing layIn(double width, DrawingTools tools);
}

/// What a [PdfDrawing] can ask of the layout it stands in.
abstract interface class DrawingTools {
  /// The style of the texts that have none of their own.
  PdfTextStyle get style;

  /// The side that things start from which have none of their own.
  PdfTextAlign get align;
  bool get isRightToLeft;

  LaidBox lay(PdfElement element, double width);

  /// How wide [element] is with no line broken.
  double widthOf(PdfElement element);
}
