import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';

/// Where something [size] wide starts in [room], from the left.
double startOf(
  PdfTextAlign align,
  double size,
  double room,
  DrawingTools tools,
) => switch (align) {
  PdfTextAlign.center => (room - size) / 2,
  PdfTextAlign.start => tools.isRightToLeft ? room - size : 0,
  PdfTextAlign.end => tools.isRightToLeft ? 0 : room - size,
};
