import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

/// The language of an example. The code of each report is the same for both.
enum Language {
  arabic(PdfReportWords.arabic),
  english(PdfReportWords.english);

  const Language(this.words);

  /// The words of the package. They also say which side the lines start from.
  final PdfReportWords words;

  /// The text of the app in this language.
  String text(String arabic, String english) =>
      this == Language.arabic ? arabic : english;
}

PdfFont _read(String name) =>
    PdfFont.parse(File('test/fonts/$name.ttf').readAsBytesSync());

final PdfReportStyle style = PdfReportStyle(
  text: PdfTextStyle(font: _read('Vazirmatn-Regular'), size: 10),
  strong: PdfTextStyle(font: _read('Vazirmatn-Bold'), size: 10),
);

final PdfImage _logo = PdfImage.parse(
  File('example/logo.png').readAsBytesSync(),
);

/// The top of each example: the same company, with another [title].
PdfReportHeader headerOf(
  Language language,
  String title, {
  PdfReportPeriod? period,
  List<PdfReportDetail> details = const <PdfReportDetail>[],
}) => PdfReportHeader(
  title: title,
  company: language.text('ABC للتجارة العامة', 'ABC General Trading'),
  companyDetails: <String>[
    language.text('بغداد، شارع 14', '14 Street, Baghdad'),
    '+964 770 123 4567',
  ],
  logo: _logo,
  period: period,
  details: details,
);

const PdfReportPeriod december = PdfReportPeriod('2026/12/01', '2026/12/31');

String dayOfDecember(int day) => '2026/12/${'$day'.padLeft(2, '0')}';

/// `12550` cents as `125.50`. Whole numbers of the smallest unit are exact, and
/// a `double` is not.
String textOfUnits(int units, PdfCurrency currency) {
  final digits = '$units'.padLeft(currency.decimals + 1, '0');
  final point = digits.length - currency.decimals;
  return currency.decimals == 0
      ? digits
      : '${digits.substring(0, point)}.${digits.substring(point)}';
}
