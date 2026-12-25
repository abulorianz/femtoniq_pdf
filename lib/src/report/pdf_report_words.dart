import '../layout/pdf_text_style.dart';

/// The fixed words of a report, and the side that its lines start from. The
/// same report comes out in another language with other words.
final class PdfReportWords {
  const PdfReportWords({
    required this.direction,
    required this.from,
    required this.to,
    required this.total,
    required this.notes,
    required this.page,
    this.language,
  });

  static const PdfReportWords arabic = PdfReportWords(
    direction: PdfTextDirection.rightToLeft,
    from: 'من',
    to: 'إلى',
    total: 'المجموع',
    notes: 'ملاحظات',
    page: _arabicPage,
  );

  static const PdfReportWords english = PdfReportWords(
    direction: PdfTextDirection.leftToRight,
    from: 'From',
    to: 'to',
    total: 'Total',
    notes: 'Notes',
    page: _englishPage,
  );

  final PdfTextDirection direction;

  /// Before the first day of the report.
  final String from;

  /// Between the first day and the last.
  final String to;
  final String total;
  final String notes;

  /// Such as "Page 1 of 3".
  final String Function(int number, int count) page;

  /// A code such as `tr` or `ckb`, for fonts with rules of their own for a
  /// language.
  final String? language;

  /// These words with some of them changed.
  PdfReportWords copyWith({
    PdfTextDirection? direction,
    String? from,
    String? to,
    String? total,
    String? notes,
    String Function(int number, int count)? page,
    String? language,
  }) => PdfReportWords(
    direction: direction ?? this.direction,
    from: from ?? this.from,
    to: to ?? this.to,
    total: total ?? this.total,
    notes: notes ?? this.notes,
    page: page ?? this.page,
    language: language ?? this.language,
  );

  static String _arabicPage(int number, int count) => 'صفحة $number من $count';
  static String _englishPage(int number, int count) => 'Page $number of $count';
}
