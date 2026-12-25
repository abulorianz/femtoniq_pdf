import 'pdf_page_format.dart';
import 'pdf_text_style.dart';

part 'pdf_table.dart';

/// Something to put on a page. Elements hold no more than what they are made
/// with, and may be used many times.
sealed class PdfElement {
  const PdfElement();
}

/// A text of any number of lines and paragraphs.
///
/// Lines break at spaces, and at `\n`. A word that is wider than the line
/// breaks between two letters. A number never does: the text is drawn smaller
/// until it fits, down to seven tenths of its size, and then it is a
/// `PdfTextException`.
final class PdfText extends PdfElement {
  PdfText(String text, {this.style, this.align})
    : spans = <PdfTextSpan>[PdfTextSpan(text)];

  /// A text in several styles. The spans follow each other in the order they
  /// are typed.
  const PdfText.spans(this.spans, {this.style, this.align});

  final List<PdfTextSpan> spans;

  /// When it is `null`, the style of the table column the text is in, or that
  /// of the document.
  final PdfTextStyle? style;

  /// When it is `null`, that of the table column the text is in, or
  /// [PdfTextAlign.start].
  final PdfTextAlign? align;
}

/// Elements one below the other.
final class PdfColumn extends PdfElement {
  const PdfColumn(this.children, {this.spacing = 0});

  final List<PdfElement> children;

  /// The room between two children, in points.
  final double spacing;
}

/// Elements side by side. The first stands where lines start: at the right in
/// a document that is written from right to left.
///
/// A row that does not fit on the rest of a page moves to the next one as a
/// whole. Only a row higher than a page is divided.
final class PdfRow extends PdfElement {
  /// [widths] has one entry for each child. Without it, all are equally wide.
  const PdfRow(this.children, {this.widths, this.spacing = 0});

  final List<PdfElement> children;
  final List<PdfWidth>? widths;

  /// The room between two children, in points.
  final double spacing;
}

/// An element with empty room around it.
final class PdfPadding extends PdfElement {
  const PdfPadding(this.insets, this.child);

  final PdfInsets insets;
  final PdfElement child;
}

/// Empty room of a height, in points. What does not fit on a page is left out.
final class PdfSpace extends PdfElement {
  const PdfSpace(this.height);

  final double height;
}

/// How wide a part of a row or a column of a table is.
sealed class PdfWidth {
  const PdfWidth();

  /// A fixed width, in points.
  const factory PdfWidth.points(double points) = PdfFixedWidth;

  /// A share of the room that the fixed widths leave.
  const factory PdfWidth.share(double share) = PdfSharedWidth;

  /// As wide as what is in it, with no line broken. When there is no room for
  /// that, the widest parts give way first.
  ///
  /// It is at least as wide as [longest], such as `10,000` for the numbers of
  /// that many rows.
  const factory PdfWidth.fit({String? longest}) = PdfFitWidth;
}

final class PdfFitWidth extends PdfWidth {
  const PdfFitWidth({this.longest});

  final String? longest;
}

final class PdfFixedWidth extends PdfWidth {
  const PdfFixedWidth(this.points);

  final double points;
}

final class PdfSharedWidth extends PdfWidth {
  const PdfSharedWidth(this.share);

  final double share;
}
