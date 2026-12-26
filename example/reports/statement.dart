import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'common.dart';

/// An account statement: the balance after each row, and sums that are carried
/// forward from page to page.
PdfReport statement(Language language) {
  final text = language.text;
  var balance = 0;
  var allDebit = 0;
  var allCredit = 0;
  final rows = <PdfReportRow>[];
  void add(int day, String name, {int debit = 0, int credit = 0}) {
    allDebit += debit;
    allCredit += credit;
    balance += debit - credit;
    rows.add(
      PdfReportRow(<String>[
        dayOfDecember(day),
        name,
        if (debit == 0) '' else '$debit',
        if (credit == 0) '' else '$credit',
        '$balance',
      ]),
    );
  }

  add(1, text('رصيد سابق', 'Opening balance'), debit: 750000);
  for (var i = 0; i < 40; i++) {
    final day = 1 + i * 30 ~/ 40;
    if (i % 4 == 3) {
      add(day, text('تسديد نقدي', 'Cash payment'), credit: 250000);
    } else {
      final number = 'INV-${1001 + i}';
      add(
        day,
        text('فاتورة رقم $number', 'Invoice $number'),
        debit: 45000 + i * 2500,
      );
    }
  }

  PdfReportColumn amount(String title, {bool isSummed = true}) =>
      PdfReportColumn.amount(
        title,
        currency: PdfCurrency.iqd,
        isSummed: isSummed,
      );
  return PdfReport(
    header: headerOf(
      language,
      text('كشف حساب', 'Account statement'),
      period: december,
      details: <PdfReportDetail>[
        PdfReportDetail(
          text('الحساب', 'Account'),
          text('مكتبة النور', 'Al-Noor Bookshop'),
        ),
        PdfReportDetail(text('رقم الحساب', 'Account number'), 'C-0042'),
      ],
    ),
    columns: <PdfReportColumn>[
      PdfReportColumn(text('التاريخ', 'Date'), width: const PdfWidth.fit()),
      PdfReportColumn(text('البيان', 'Description')),
      amount(text('مدين', 'Debit')),
      amount(text('دائن', 'Credit')),
      // Balances do not add up to anything.
      amount(text('الرصيد', 'Balance'), isSummed: false),
    ],
    rows: rows,
    totals: <PdfReportTotal>[
      PdfReportTotal(<String>['$allDebit', '$allCredit', ''], PdfCurrency.iqd),
      PdfReportTotal.line(text('الرصيد النهائي', 'Closing balance'), <String>[
        '',
        '',
        '$balance',
      ], PdfCurrency.iqd),
    ],
    pageTotals: PdfPageTotals.carriedForward,
    style: style,
    words: language.words,
  );
}
