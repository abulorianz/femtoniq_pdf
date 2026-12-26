import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'common.dart';

/// A sales report: a group for each customer, two currencies, and the sum of
/// each page.
PdfReport sales(Language language) {
  final text = language.text;
  final all = _Sums();
  final groups = <PdfReportGroup>[];
  final customers = <(String, int)>[
    (text('مكتبة النور', 'Al-Noor Bookshop'), 6),
    (text('أسواق دجلة', 'Tigris Markets'), 11),
    (text('شركة الرافدين', 'Al-Rafidain Company'), 18),
  ];
  for (final (c, (name, count)) in customers.indexed) {
    final own = _Sums();
    final rows = <PdfReportRow>[
      for (var i = 0; i < count; i++)
        // Every fifth sale is in dollars, kept in cents.
        if (i % 5 == 4)
          _saleOf(c, i, 12550 + i * 1075, PdfCurrency.usd, <_Sums>[own, all])
        else
          _saleOf(c, i, 85000 + i * 12500, PdfCurrency.iqd, <_Sums>[own, all]),
    ];
    groups.add(PdfReportGroup(name, rows, subtotals: own.totals));
  }

  return PdfReport(
    header: headerOf(
      language,
      text('تقرير المبيعات', 'Sales report'),
      period: december,
    ),
    columns: <PdfReportColumn>[
      PdfReportColumn(text('التاريخ', 'Date'), width: const PdfWidth.fit()),
      PdfReportColumn(text('رقم الفاتورة', 'Invoice number')),
      // Each row names its currency.
      PdfReportColumn.amount(text('المبلغ', 'Amount')),
    ],
    groups: groups,
    totals: all.totals,
    pageTotals: PdfPageTotals.ofPage,
    style: style,
    words: language.words,
  );
}

PdfReportRow _saleOf(
  int customer,
  int number,
  int units,
  PdfCurrency currency,
  List<_Sums> sums,
) {
  for (final sum in sums) {
    sum.add(units, currency);
  }
  return PdfReportRow(<String>[
    dayOfDecember(1 + number),
    'INV-${1000 + customer * 100 + number}',
    textOfUnits(units, currency),
  ], currency: currency);
}

/// The sums that an app would ask its database for.
final class _Sums {
  final Map<PdfCurrency, int> _units = <PdfCurrency, int>{};

  void add(int units, PdfCurrency currency) =>
      _units.update(currency, (sum) => sum + units, ifAbsent: () => units);

  List<PdfReportTotal> get totals => <PdfReportTotal>[
    for (final MapEntry(key: currency, value: units) in _units.entries)
      PdfReportTotal(<String>[textOfUnits(units, currency)], currency),
  ];
}
