import '../layout/pdf_color.dart';
import '../layout/pdf_table_look.dart';
import '../layout/pdf_text_style.dart';

/// The fonts and colours of a report. Each of them can be changed.
final class PdfReportStyle {
  /// [strong] is for titles and totals, most often in the bold font. Without
  /// it, they are in [text].
  const PdfReportStyle({
    required this.text,
    PdfTextStyle? strong,
    this.accent = const PdfColor(0x1F4E79),
    this.quiet = const PdfColor(0x595959),
    this.look = PdfTableLook.ledger,
    this.totalFill = const PdfColor(0xBDD7F0),
    this.groupFill = const PdfColor(0xD9E8F6),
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

  PdfReportStyle copyWith({
    PdfTextStyle? text,
    PdfTextStyle? strong,
    PdfColor? accent,
    PdfColor? quiet,
    PdfTableLook? look,
    PdfColor? totalFill,
    PdfColor? groupFill,
  }) => PdfReportStyle(
    text: text ?? this.text,
    strong: strong ?? this.strong,
    accent: accent ?? this.accent,
    quiet: quiet ?? this.quiet,
    look: look ?? this.look,
    totalFill: totalFill ?? this.totalFill,
    groupFill: groupFill ?? this.groupFill,
  );
}
