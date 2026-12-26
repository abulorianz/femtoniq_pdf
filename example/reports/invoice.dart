import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reports.dart';

import 'common.dart';

/// An invoice: a total, and below it a discount and what is left to pay.
PdfReport invoice(Language language) {
  final text = language.text;
  final items = <(String, int, int)>[
    (text('شاشة 27 بوصة', 'Monitor, 27 inch'), 4, 325000),
    (text('لوحة مفاتيح عربية', 'Arabic keyboard'), 12, 18500),
    (text('طابعة ليزر HP', 'HP laser printer'), 2, 410000),
    (text('ورق A4، كارتون', 'A4 paper, box'), 30, 24750),
  ];
  final total = items.fold(0, (sum, item) => sum + item.$2 * item.$3);
  const discount = 84500;
  return PdfReport(
    header: headerOf(
      language,
      text('فاتورة بيع', 'Sales invoice'),
      details: <PdfReportDetail>[
        PdfReportDetail(text('رقم الفاتورة', 'Invoice number'), 'INV-1024'),
        PdfReportDetail(text('التاريخ', 'Date'), dayOfDecember(25)),
        PdfReportDetail(
          text('الزبون', 'Customer'),
          text('مكتبة النور', 'Al-Noor Bookshop'),
        ),
        PdfReportDetail(
          text('طريقة الدفع', 'Payment'),
          text('آجل', 'On credit'),
        ),
      ],
    ),
    columns: <PdfReportColumn>[
      PdfReportColumn(text('ت', 'No.'), width: const PdfWidth.fit()),
      PdfReportColumn(text('المادة', 'Item')),
      PdfReportColumn.number(text('الكمية', 'Quantity')),
      PdfReportColumn.amount(
        text('السعر', 'Price'),
        currency: PdfCurrency.iqd,
        isSummed: false,
      ),
      PdfReportColumn.amount(
        text('المبلغ', 'Amount'),
        currency: PdfCurrency.iqd,
      ),
    ],
    rows: <PdfReportRow>[
      for (final (i, (name, count, price)) in items.indexed)
        PdfReportRow(<String>[
          '${i + 1}',
          name,
          '$count',
          '$price',
          '${count * price}',
        ]),
    ],
    totals: <PdfReportTotal>[
      PdfReportTotal(<String>['', '$total'], PdfCurrency.iqd),
      PdfReportTotal.line(text('الخصم', 'Discount'), const <String>[
        '',
        '-$discount',
      ], PdfCurrency.iqd),
      PdfReportTotal.line(text('الصافي', 'Net'), <String>[
        '',
        '${total - discount}',
      ], PdfCurrency.iqd),
    ],
    notes: <String>[
      text(
        'البضاعة المباعة ترد خلال 7 أيام مع هذه الفاتورة.',
        'Goods can be returned within 7 days with this invoice.',
      ),
    ],
    style: style,
    words: language.words,
  );
}
