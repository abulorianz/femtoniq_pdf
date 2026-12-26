import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'common.dart';

/// What is in a store, with its cost in cents.
typedef _Item = ({String code, String name, String unit, int count, int cost});

/// A stock report: a group for each store, with quantities and what they are
/// worth.
PdfReport stock(Language language) {
  final text = language.text;
  final piece = text('قطعة', 'piece');
  final box = text('كارتون', 'box');
  final stores = <(String, List<_Item>)>[
    (
      text('المخزن الرئيسي', 'Main store'),
      <_Item>[
        (
          code: 'MON-27',
          name: text('شاشة 27 بوصة', 'Monitor, 27 inch'),
          unit: piece,
          count: 46,
          cost: 24850,
        ),
        (
          code: 'KEY-AR',
          name: text('لوحة مفاتيح عربية', 'Arabic keyboard'),
          unit: piece,
          count: 380,
          cost: 1125,
        ),
        (
          code: 'PRN-HP',
          name: text('طابعة ليزر HP', 'HP laser printer'),
          unit: piece,
          count: 12,
          cost: 31500,
        ),
        (
          code: 'PAP-A4',
          name: text('ورق A4', 'A4 paper'),
          unit: box,
          count: 1250,
          cost: 1890,
        ),
      ],
    ),
    (
      text('مخزن الكرادة', 'Karrada store'),
      <_Item>[
        (
          code: 'MON-27',
          name: text('شاشة 27 بوصة', 'Monitor, 27 inch'),
          unit: piece,
          count: 5,
          cost: 24850,
        ),
        (
          code: 'CAB-3M',
          name: text('كيبل شبكة 3 متر', 'Network cable, 3 m'),
          unit: piece,
          count: 640,
          cost: 275,
        ),
        (
          code: 'INK-BK',
          name: text('حبر أسود', 'Black ink'),
          unit: piece,
          count: 74,
          cost: 1999,
        ),
      ],
    ),
  ];

  String worth(Iterable<_Item> items) => textOfUnits(
    items.fold(0, (sum, item) => sum + item.count * item.cost),
    PdfCurrency.usd,
  );
  PdfReportTotal totalOf(Iterable<_Item> items) =>
      PdfReportTotal(<String>['', worth(items)], PdfCurrency.usd);

  return PdfReport(
    header: headerOf(
      language,
      text('تقرير المخزن', 'Stock report'),
      details: <PdfReportDetail>[
        PdfReportDetail(text('الجرد بتاريخ', 'Counted on'), dayOfDecember(31)),
      ],
    ),
    columns: <PdfReportColumn>[
      PdfReportColumn(text('الرمز', 'Code'), width: const PdfWidth.fit()),
      PdfReportColumn(text('المادة', 'Item')),
      PdfReportColumn(text('الوحدة', 'Unit'), width: const PdfWidth.fit()),
      PdfReportColumn.number(text('الكمية', 'Quantity')),
      PdfReportColumn.amount(
        text('كلفة الوحدة', 'Unit cost'),
        currency: PdfCurrency.usd,
        isSummed: false,
      ),
      PdfReportColumn.amount(
        text('القيمة', 'Value'),
        currency: PdfCurrency.usd,
      ),
    ],
    groups: <PdfReportGroup>[
      for (final (name, items) in stores)
        PdfReportGroup(
          name,
          <PdfReportRow>[
            for (final item in items)
              PdfReportRow(<String>[
                item.code,
                item.name,
                item.unit,
                '${item.count}',
                textOfUnits(item.cost, PdfCurrency.usd),
                worth(<_Item>[item]),
              ]),
          ],
          subtotals: <PdfReportTotal>[totalOf(items)],
        ),
    ],
    totals: <PdfReportTotal>[totalOf(stores.expand((store) => store.$2))],
    style: style,
    words: language.words,
  );
}
