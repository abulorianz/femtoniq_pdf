import '../image/pdf_image.dart';
import '../layout/pdf_color.dart';
import '../layout/pdf_element.dart';
import '../layout/pdf_text_style.dart';
import 'kept_order.dart';
import 'pdf_report_style.dart';
import 'pdf_report_words.dart';

/// What stands above the table on the first page: the company and its logo, the
/// title, the days it is about and other details.
final class PdfReportHeader {
  const PdfReportHeader({
    required this.title,
    this.company,
    this.companyDetails = const <String>[],
    this.logo,
    this.logoSize = 48,
    this.period,
    this.details = const <PdfReportDetail>[],
  });

  final String title;
  final String? company;

  /// A line each, such as the address and the phone number.
  final List<String> companyDetails;
  final PdfImage? logo;

  /// The most that the logo takes to each side, in points.
  final double logoSize;
  final PdfReportPeriod? period;

  /// Such as the number of an invoice and the name of the customer. Two stand
  /// side by side.
  final List<PdfReportDetail> details;

  /// The header as an element, for a document that the app puts together
  /// itself.
  PdfElement toElement(PdfReportStyle style, PdfReportWords words) =>
      PdfColumn(<PdfElement>[
        _top(style, words),
        PdfDivider(line: PdfLineStyle(color: style.accent, width: 1.5)),
        if (details.isNotEmpty) _details(style),
      ], spacing: 8);

  PdfElement _top(PdfReportStyle style, PdfReportWords words) {
    final PdfReportStyle(:text, :strong, :accent, :quiet) = style;
    final small = text.copyWith(size: text.size * 0.9, color: quiet);
    final (logo, company, period) = (this.logo, this.company, this.period);
    final hasCompany = company != null || companyDetails.isNotEmpty;
    final title = PdfColumn(<PdfElement>[
      PdfText(
        keptOrder(this.title),
        style: strong.copyWith(size: strong.size * 1.8, color: accent),
        align: hasCompany ? PdfTextAlign.end : PdfTextAlign.start,
      ),
      if (period != null)
        PdfText(
          period._textIn(words),
          style: small,
          align: hasCompany ? PdfTextAlign.end : PdfTextAlign.start,
        ),
    ]);
    return PdfRow(
      <PdfElement>[
        if (logo != null) PdfPicture(logo, width: logoSize, height: logoSize),
        if (hasCompany)
          PdfColumn(<PdfElement>[
            if (company != null)
              PdfText(
                keptOrder(company),
                style: strong.copyWith(size: strong.size * 1.25),
              ),
            for (final line in companyDetails)
              PdfText(keptOrder(line), style: small),
          ]),
        title,
      ],
      widths: <PdfWidth>[
        if (logo != null) const PdfWidth.fit(),
        if (hasCompany) const PdfWidth.share(1),
        const PdfWidth.share(1),
      ],
      spacing: 10,
    );
  }

  PdfElement _details(PdfReportStyle style) => PdfColumn(<PdfElement>[
    for (var i = 0; i < details.length; i += 2)
      PdfRow(<PdfElement>[
        details[i]._toElement(style),
        if (i + 1 < details.length)
          details[i + 1]._toElement(style)
        else
          const PdfSpace(0),
      ], spacing: 10),
  ], spacing: 2);
}

/// A name and what belongs to it, such as `Number` and `INV-1024`.
final class PdfReportDetail {
  const PdfReportDetail(this.name, this.value);

  final String name;
  final String value;

  PdfElement _toElement(PdfReportStyle style) => PdfText.spans(<PdfTextSpan>[
    PdfTextSpan('$name: ', style: style.strong),
    PdfTextSpan(keptOrder(value)),
  ], style: style.text);
}

/// The first and last day of a report, written as the app writes days.
final class PdfReportPeriod {
  const PdfReportPeriod(this.first, this.last);

  final String first;
  final String last;

  String _textIn(PdfReportWords words) =>
      '${words.from} ${keptOrder(first)} ${words.to} ${keptOrder(last)}';
}
