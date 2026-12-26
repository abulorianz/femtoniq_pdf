import 'dart:io';

import 'package:femtoniq_pdf/charts.dart';
import 'package:femtoniq_pdf/codes.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';

import 'reports/common.dart';

/// Writes each kind of chart, a page of codes, and links between them into
/// `build/charts_ar.pdf` and `build/charts_en.pdf`:
///
///     dart run example/charts.dart
void main() {
  Directory('build').createSync();
  for (final (language, code) in const <(Language, String)>[
    (Language.arabic, 'ar'),
    (Language.english, 'en'),
  ]) {
    final bytes = PdfBytes();
    final pdf = PdfDocumentWriter(
      bytes,
      style: style.text,
      direction: language.words.direction,
      footer: (page) => PdfText(
        language.words.page(page.number, page.count),
        align: PdfTextAlign.center,
      ),
    );
    _addCharts(pdf, language);
    _addCodes(pdf, language);
    pdf.close();
    final file = File('build/charts_$code.pdf')
      ..writeAsBytesSync(bytes.takeBytes());
    stdout.writeln('${file.path}: ${file.lengthSync()} bytes');
  }
}

final PdfTextStyle _heading = style.strong.copyWith(
  size: 15,
  color: const PdfColor(0x1F6B35),
);

final PdfChartLook _look = PdfChartLook(titleStyle: style.strong);

void _addCharts(PdfDocumentWriter pdf, Language language) {
  final text = language.text;
  final months = <String>[
    text('كانون الثاني', 'January'),
    text('شباط', 'February'),
    text('آذار', 'March'),
    text('نيسان', 'April'),
    text('أيار', 'May'),
    text('حزيران', 'June'),
  ];
  final baghdad = PdfChartSeries(text('بغداد', 'Baghdad'), const <String>[
    '42',
    '38',
    '51',
    '47',
    '60',
    '64',
  ]);
  final basra = PdfChartSeries(text('البصرة', 'Basra'), const <String>[
    '25',
    '31',
    '28',
    '36',
    '33',
    '41',
  ]);
  final erbil = PdfChartSeries(text('أربيل', 'Erbil'), const <String>[
    '18',
    '22',
    '26',
    '21',
    '29',
    '27',
  ]);
  final branches = <PdfChartSeries>[baghdad, basra, erbil];

  PdfRow pair(PdfElement first, PdfElement second) =>
      PdfRow(<PdfElement>[first, second], spacing: 20);

  pdf
    ..add(
      PdfBookmark(
        text('الرسوم البيانية', 'Charts'),
        PdfText(
          text('المبيعات بالملايين، 2026', 'Sales in millions, 2026'),
          style: _heading,
        ),
      ),
    )
    ..add(const PdfSpace(10))
    ..add(
      PdfBarChart(
        title: text('مبيعات الفروع', 'Sales by branch'),
        labels: months,
        series: branches,
        look: _look,
        height: 185,
      ),
    )
    ..add(const PdfSpace(14))
    ..add(
      pair(
        PdfBarChart(
          title: text('مجموع الفروع', 'All branches'),
          labels: months,
          series: branches,
          grouping: PdfBarGrouping.stacked,
          look: _look,
          height: 170,
        ),
        PdfBarChart(
          title: text('حصة كل فرع', 'Share of each branch'),
          labels: months,
          series: branches,
          grouping: PdfBarGrouping.shares,
          look: _look,
          height: 170,
        ),
      ),
    )
    ..add(const PdfSpace(14))
    ..add(
      pair(
        PdfPieChart(
          title: text('نصف السنة', 'Half a year'),
          slices: <PdfChartSlice>[
            PdfChartSlice(baghdad.name, '302'),
            PdfChartSlice(basra.name, '194'),
            PdfChartSlice(erbil.name, '143'),
            PdfChartSlice(text('الموصل', 'Mosul'), '58'),
          ],
          look: _look,
          height: 150,
        ),
        PdfPieChart(
          title: text('طرق الدفع', 'Ways to pay'),
          slices: <PdfChartSlice>[
            PdfChartSlice(text('نقد', 'Cash'), '61'),
            PdfChartSlice(text('آجل', 'On credit'), '27'),
            PdfChartSlice(text('بطاقة', 'Card'), '12'),
          ],
          hole: 0.55,
          look: _look,
          height: 150,
        ),
      ),
    )
    ..addPageBreak()
    ..add(
      PdfLineChart(
        title: text('الربح والخسارة', 'Profit and loss'),
        labels: months,
        series: <PdfChartSeries>[
          PdfChartSeries(text('هذه السنة', 'This year'), const <String?>[
            '6.5',
            '-2.25',
            '4',
            '9.75',
            '12',
            '15.5',
          ]),
        ],
        look: _look,
        height: 170,
      ),
    )
    ..add(const PdfSpace(14))
    ..add(
      pair(
        PdfLineChart(
          title: text('زوار الموقع', 'Visitors'),
          labels: <String>[for (var day = 1; day <= 31; day++) '$day'],
          series: <PdfChartSeries>[
            PdfChartSeries('2026', <String>[
              for (var day = 1; day <= 31; day++)
                '${800 + day * 37 + day * day * 13 % 290}',
            ]),
          ],
          area: PdfLineArea.filled,
          look: _look,
          height: 160,
        ),
        PdfLineChart(
          title: text('الطلبات', 'Orders'),
          labels: months,
          series: branches,
          area: PdfLineArea.stacked,
          look: _look,
          height: 160,
        ),
      ),
    )
    ..add(const PdfSpace(14))
    ..add(
      pair(
        PdfBarChart(
          title: text('أكثر المواد مبيعاً', 'Best sellers'),
          labels: <String>[
            text('شاشة 27 بوصة', 'Monitor, 27 inch'),
            text('لوحة مفاتيح عربية لاسلكية', 'Arabic keyboard, wireless'),
            text('طابعة ليزر', 'Laser printer'),
            text('ماوس', 'Mouse'),
          ],
          series: const <PdfChartSeries>[
            PdfChartSeries('', <String>[
              '12500000',
              '9750000',
              '6400000',
              '900000',
            ]),
          ],
          isHorizontal: true,
          look: _look,
          height: 170,
        ),
        PdfScatterChart(
          title: text('السعر والكمية', 'Price and quantity'),
          acrossTitle: text('السعر', 'Price'),
          upTitle: text('الكمية', 'Quantity'),
          series: <PdfChartPoints>[
            PdfChartPoints(text('المواد', 'Items'), <(String, String)>[
              for (var i = 1; i <= 24; i++)
                ('${i * 12 + i * i % 7 * 5}', '${95 - i * 3 + i * i % 11 * 3}'),
            ]),
          ],
          look: _look,
          height: 170,
        ),
      ),
    )
    ..add(const PdfSpace(14))
    ..add(
      PdfBarChart(
        title: text('المبيعات والهدف', 'Sales and target'),
        labels: months,
        series: <PdfChartSeries>[baghdad],
        lines: <PdfChartSeries>[
          PdfChartSeries(text('الهدف', 'Target'), const <String>[
            '40',
            '42',
            '44',
            '50',
            '55',
            '60',
          ]),
        ],
        look: _look,
        height: 165,
      ),
    );
}

void _addCodes(PdfDocumentWriter pdf, Language language) {
  final text = language.text;
  const address = 'https://example.com/pay/INV-1024';
  final link = style.text.copyWith(color: const PdfColor(0x2F6DB5));
  pdf
    ..addPageBreak()
    ..add(
      PdfBookmark(
        text('الرموز والروابط', 'Codes and links'),
        PdfText(text('الرموز والروابط', 'Codes and links'), style: _heading),
      ),
    )
    ..add(const PdfSpace(12))
    ..add(
      PdfRow(<PdfElement>[
        PdfLink(
          address,
          PdfColumn(<PdfElement>[
            PdfQrCode(address, align: PdfTextAlign.center),
            PdfText(
              text('امسح الرمز للدفع، أو اضغط عليه', 'Scan to pay, or click'),
              style: link,
              align: PdfTextAlign.center,
            ),
          ]),
        ),
        PdfBarcode.code128('INV-1024', align: PdfTextAlign.center),
        PdfBarcode.ean13('629104150021', align: PdfTextAlign.center),
      ], spacing: 12),
    );
}
