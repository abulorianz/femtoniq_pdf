import '../layout/pdf_color.dart';
import '../layout/pdf_page_format.dart';
import '../layout/pdf_table_look.dart';
import '../layout/pdf_text_style.dart';

/// The fonts and colours of a report, green when the app names none. Each of
/// them can be changed.
final class PdfReportStyle {
  /// [strong] is for titles and totals, most often in the bold font. Without
  /// it, they are in [text].
  const PdfReportStyle({
    required this.text,
    PdfTextStyle? strong,
    this.accent = const PdfColor(0x2E6B34),
    this.quiet = const PdfColor(0x595959),
    this.look = PdfTableLook.greenLedger,
    this.totalFill = const PdfColor(0xBFE0BF),
    this.groupFill = const PdfColor(0xE3F1E3),
    this.pageTotalFill = const PdfColor(0xF2F2F2),
    this.cellPadding = const PdfInsets.symmetric(horizontal: 6, vertical: 3),
    this.groupSpace = 10,
    this.subtotalSpace = 0,
    this.pageTotalSpace = 10,
    this.totalSpace = 10,
  }) : strong = strong ?? text;

  final PdfTextStyle text;
  final PdfTextStyle strong;

  /// Of the title, and of the lines below the header and above the footer.
  final PdfColor accent;

  /// Of what is less important, such as the address of the company.
  final PdfColor quiet;

  final PdfTableLook look;

  /// The ground of the totals.
  final PdfColor totalFill;

  /// The ground of the name of a group and of its subtotals.
  final PdfColor groupFill;

  /// The ground of the totals of each page.
  final PdfColor pageTotalFill;

  /// The room around what is in a cell of the table.
  final PdfInsets cellPadding;

  /// The empty room above the name of a group, in points.
  final double groupSpace;

  /// The empty room above the subtotals of a group.
  final double subtotalSpace;

  /// The empty room above the totals at the end of a page.
  final double pageTotalSpace;

  /// The empty room above the totals of the report.
  final double totalSpace;

  PdfReportStyle copyWith({
    PdfTextStyle? text,
    PdfTextStyle? strong,
    PdfColor? accent,
    PdfColor? quiet,
    PdfTableLook? look,
    PdfColor? totalFill,
    PdfColor? groupFill,
    PdfColor? pageTotalFill,
    PdfInsets? cellPadding,
    double? groupSpace,
    double? subtotalSpace,
    double? pageTotalSpace,
    double? totalSpace,
  }) => PdfReportStyle(
    text: text ?? this.text,
    strong: strong ?? this.strong,
    accent: accent ?? this.accent,
    quiet: quiet ?? this.quiet,
    look: look ?? this.look,
    totalFill: totalFill ?? this.totalFill,
    groupFill: groupFill ?? this.groupFill,
    pageTotalFill: pageTotalFill ?? this.pageTotalFill,
    cellPadding: cellPadding ?? this.cellPadding,
    groupSpace: groupSpace ?? this.groupSpace,
    subtotalSpace: subtotalSpace ?? this.subtotalSpace,
    pageTotalSpace: pageTotalSpace ?? this.pageTotalSpace,
    totalSpace: totalSpace ?? this.totalSpace,
  );
}
