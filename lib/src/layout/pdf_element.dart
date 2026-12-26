import '../image/pdf_image.dart';
import 'laid_box.dart';
import 'pdf_color.dart';
import 'pdf_page_format.dart';
import 'pdf_table_look.dart';
import 'pdf_text_style.dart';

part 'pdf_drawing.dart';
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
  PdfText(String text, {this.style, this.align, this.isWhole = false})
    : spans = <PdfTextSpan>[PdfTextSpan(text)];

  /// A text in several styles. The spans follow each other in the order they
  /// are typed.
  const PdfText.spans(
    this.spans, {
    this.style,
    this.align,
    this.isWhole = false,
  });

  final List<PdfTextSpan> spans;

  /// When it is `null`, the style of the table column the text is in, or that
  /// of the document.
  final PdfTextStyle? style;

  /// When it is `null`, that of the table column the text is in, or
  /// [PdfTextAlign.start].
  final PdfTextAlign? align;

  /// Whether lines break at `\n` alone, and all of a line is treated as one
  /// number is: such as `1,250 IQD`, whose currency belongs on the same line.
  final bool isWhole;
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

/// An element on a coloured ground, with lines around it. It is as wide as its
/// place. When it goes on over pages, each part has the ground and all lines.
final class PdfBox extends PdfElement {
  const PdfBox(
    this.child, {
    this.padding = const PdfInsets.all(8),
    this.fill,
    this.border = const PdfBorder(),
  });

  final PdfElement child;

  /// The room between the edges and the child. The lines take their place from
  /// it.
  final PdfInsets padding;
  final PdfColor? fill;
  final PdfBorder border;
}

/// A line across the place it stands in.
final class PdfDivider extends PdfElement {
  const PdfDivider({this.line = const PdfLineStyle()});

  final PdfLineStyle line;
}

/// A picture.
///
/// With one of [width] and [height] the other follows, and with both it is as
/// large as fits into them: it is never stretched. With none, it has 96 dots to
/// an inch. It is never wider than its place.
final class PdfPicture extends PdfElement {
  const PdfPicture(this.image, {this.width, this.height, this.align});

  final PdfImage image;

  /// In points.
  final double? width;
  final double? height;

  /// When it is `null`, that of the table column it is in, or
  /// [PdfTextAlign.start]: the side where the first child of a row stands.
  final PdfTextAlign? align;
}

/// An element that leads somewhere when it is clicked.
///
/// It looks as it did: give a text a colour of its own, to show that it is a
/// link. Links inside a link are not allowed.
final class PdfLink extends PdfElement {
  /// To an [address] with its scheme, such as `https://femtoniq.com`,
  /// `mailto:me@example.com` or `tel:+9647701234567`.
  PdfLink(String address, this.child) : target = WebTarget(_checked(address));

  /// To the [PdfPlace] or [PdfBookmark] with this [name], on any page of the
  /// file. It may come later.
  PdfLink.toPlace(String name, this.child) : target = PlaceTarget(name);

  final PdfElement child;
  final LinkTarget target;

  static String _checked(String address) {
    final uri = Uri.tryParse(address.trim());
    if (uri != null && uri.hasScheme && uri.toString().length > 4) {
      // Letters that are not of the web are written with their codes.
      return uri.toString();
    }
    throw ArgumentError.value(address, 'address', 'must start with a scheme');
  }
}

/// An element that a [PdfLink.toPlace] leads to.
final class PdfPlace extends PdfElement {
  const PdfPlace(this.name, this.child);

  final String name;
  final PdfElement child;
}

/// An element with a line in the list of contents that readers show beside the
/// pages.
final class PdfBookmark extends PdfElement {
  /// One with a higher [level] is below the last one with a lower level. With a
  /// [name], links lead here too.
  const PdfBookmark(this.title, this.child, {this.level = 0, this.name})
    : assert(level >= 0, 'must not be negative');

  final String title;
  final PdfElement child;
  final int level;
  final String? name;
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
