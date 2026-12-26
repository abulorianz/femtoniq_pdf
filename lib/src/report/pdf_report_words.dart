import '../layout/pdf_text_style.dart';

/// The fixed words of a report, and the side that its lines start from. The
/// same report comes out in another language with other words.
final class PdfReportWords {
  const PdfReportWords({
    required this.direction,
    required this.from,
    required this.to,
    required this.total,
    required this.subtotal,
    required this.pageTotal,
    required this.carriedForward,
    required this.broughtForward,
    required this.notes,
    required this.page,
    this.language,
  });

  static const PdfReportWords arabic = PdfReportWords(
    direction: PdfTextDirection.rightToLeft,
    from: 'من',
    to: 'إلى',
    total: 'المجموع',
    subtotal: 'مجموع القسم',
    pageTotal: 'مجموع الصفحة',
    carriedForward: 'المنقول إلى الصفحة التالية',
    broughtForward: 'المنقول من الصفحة السابقة',
    notes: 'ملاحظات',
    page: _arabicPage,
  );

  static const PdfReportWords english = PdfReportWords(
    direction: PdfTextDirection.leftToRight,
    from: 'From',
    to: 'to',
    total: 'Total',
    subtotal: 'Subtotal',
    pageTotal: 'Page total',
    carriedForward: 'Carried forward',
    broughtForward: 'Brought forward',
    notes: 'Notes',
    page: _englishPage,
  );

  final PdfTextDirection direction;

  /// Before the first day of the report.
  final String from;

  /// Between the first day and the last.
  final String to;
  final String total;

  /// Below the rows of a group.
  final String subtotal;

  /// At the end of a page, for the rows on it.
  final String pageTotal;

  /// At the end of a page, for all rows up to there.
  final String carriedForward;

  /// The same sum again at the top of the next page.
  final String broughtForward;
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
    String? subtotal,
    String? pageTotal,
    String? carriedForward,
    String? broughtForward,
    String? notes,
    String Function(int number, int count)? page,
    String? language,
  }) => PdfReportWords(
    direction: direction ?? this.direction,
    from: from ?? this.from,
    to: to ?? this.to,
    total: total ?? this.total,
    subtotal: subtotal ?? this.subtotal,
    pageTotal: pageTotal ?? this.pageTotal,
    carriedForward: carriedForward ?? this.carriedForward,
    broughtForward: broughtForward ?? this.broughtForward,
    notes: notes ?? this.notes,
    page: page ?? this.page,
    language: language ?? this.language,
  );

  static String _arabicPage(int number, int count) => 'صفحة $number من $count';
  static String _englishPage(int number, int count) => 'Page $number of $count';
}
