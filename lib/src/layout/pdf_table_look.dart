import 'pdf_color.dart';

/// The lines and colours of a table. What is `null` is not drawn.
final class PdfTableLook {
  const PdfTableLook({
    this.headerFill,
    this.stripeFill,
    this.headerLine,
    this.rowLine,
    this.columnLine,
  });

  /// A line around each cell as in [grid], and every second row on a light blue
  /// ground, below a blue header. A table has this look when the app names none.
  static const PdfTableLook ledger = PdfTableLook(
    headerFill: PdfColor(0xBDD7F0),
    stripeFill: PdfColor(0xEAF3FB),
    headerLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    rowLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    columnLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
  );

  /// The [ledger] in green, as a report has it when the app names none.
  static const PdfTableLook greenLedger = PdfTableLook(
    headerFill: PdfColor(0xBFE0BF),
    stripeFill: PdfColor(0xF1F8F1),
    headerLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    rowLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    columnLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
  );

  /// Text alone.
  static const PdfTableLook plain = PdfTableLook();

  /// A thin line below each row, and a dark one below the header.
  static const PdfTableLook lined = PdfTableLook(
    headerLine: PdfLineStyle(color: PdfColor(0x404040), width: 1),
    rowLine: PdfLineStyle(color: PdfColor(0xD0D0D0)),
  );

  /// A line around each cell, and a grey header.
  static const PdfTableLook grid = PdfTableLook(
    headerFill: PdfColor(0xEDEDED),
    headerLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    rowLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
    columnLine: PdfLineStyle(color: PdfColor(0x9A9A9A)),
  );

  /// Every second row on a light ground, below a darker header.
  static const PdfTableLook striped = PdfTableLook(
    headerFill: PdfColor(0xDDE3EA),
    stripeFill: PdfColor(0xF4F6F8),
  );

  final PdfColor? headerFill;

  /// Behind the second row, the fourth and so on.
  final PdfColor? stripeFill;

  /// Below the header.
  final PdfLineStyle? headerLine;

  /// Below each row. With a [columnLine], also at the top of the table on each
  /// page.
  final PdfLineStyle? rowLine;

  /// Between the columns, and at both sides of the table.
  final PdfLineStyle? columnLine;

  /// This look with some of it changed. To leave a line or a colour out, make a
  /// [PdfTableLook] without it.
  PdfTableLook copyWith({
    PdfColor? headerFill,
    PdfColor? stripeFill,
    PdfLineStyle? headerLine,
    PdfLineStyle? rowLine,
    PdfLineStyle? columnLine,
  }) => PdfTableLook(
    headerFill: headerFill ?? this.headerFill,
    stripeFill: stripeFill ?? this.stripeFill,
    headerLine: headerLine ?? this.headerLine,
    rowLine: rowLine ?? this.rowLine,
    columnLine: columnLine ?? this.columnLine,
  );
}
