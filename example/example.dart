import 'dart:io';

import 'package:femtoniq_pdf/femtoniq_pdf.dart';

/// Writes two files into `build/`: a page with lines in five languages, mixed
/// and in several fonts, and an invoice with a table that goes on over two pages:
///
///     dart run example/example.dart
///
/// It takes its fonts from the tests, so it runs in a copy of the repository:
/// https://github.com/abulorianz/femtoniq_pdf
Future<void> main() async {
  Directory('build').createSync();
  await _write('build/sample.pdf', _addLanguages);
  await _write(
    'build/invoice.pdf',
    _addInvoice,
    direction: PdfTextDirection.rightToLeft,
    footer: (page) => PdfColumn(<PdfElement>[
      const PdfDivider(line: PdfLineStyle(color: _green)),
      PdfRow(<PdfElement>[
        PdfText('ABC للتجارة'),
        PdfText(
          'صفحة ${page.number} من ${page.count}',
          align: PdfTextAlign.end,
        ),
      ]),
    ], spacing: 4),
  );
}

Future<void> _write(
  String path,
  void Function(PdfDocumentWriter pdf) addTo, {
  PdfTextDirection direction = PdfTextDirection.automatic,
  PdfPageEndBuilder? footer,
}) async {
  final sink = File(path).openWrite();
  final pdf = PdfDocumentWriter(
    sink,
    style: _normal,
    direction: direction,
    title: 'femtoniq_pdf',
    footer: footer,
  );
  addTo(pdf);
  pdf.close();
  await sink.done;
  stdout.writeln('$path: ${File(path).lengthSync()} bytes');
}

const PdfColor _green = PdfColor(0x2E6B34);

PdfFont _read(String name) =>
    PdfFont.parse(File('test/fonts/$name.ttf').readAsBytesSync());

final PdfTextStyle _normal = PdfTextStyle(font: _read('Vazirmatn-Regular'));
final PdfTextStyle _bold = PdfTextStyle(font: _read('Vazirmatn-Bold'));

void _addLanguages(PdfDocumentWriter pdf) {
  const size = 16.0;
  final normal = _normal.copyWith(size: size);
  final amiri = PdfTextStyle(font: _read('Amiri-Regular'), size: size);
  final scheherazade = PdfTextStyle(
    font: _read('ScheherazadeNew-Regular'),
    size: size,
  );
  pdf.add(
    PdfColumn(<PdfElement>[
      for (final line in const <String>[
        'السلام عليكم، هذا سطر عربي قابل للبحث',
        'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ',
        'Invoice for ABC Trading (paid)',
        "İstanbul'da ışık, ğüşöç ĞÜŞÖÇ 1.250,75 ₺",
        'Kurmancî: çêkirin, şîn, êvar, û (ez)',
        'شركة ABC للتجارة، رقم 07701234567',
        'المبلغ: 125,000.50 IQD (مدفوع)',
        'فاتورة رقم 2026/12/25 - INV-1024',
        'کۆی گشتی: 1,250,000 دینار (Total)',
        'قَالَ مُحَمَّدٌ السَّلَامُ عَلَيْكُمْ',
        // The isolate keeps the groups of the number in their order.
        'الهاتف: \u2066+964 770 123 4567\u2069',
      ])
        PdfText(line, style: normal),
      PdfText('رَاجِعْ أَسْعَارَ الْبَضَائِعِ', style: amiri),
      PdfText('مَصَانِعُ وَشَرِكَاتٌ', style: scheherazade),
      PdfText.spans(<PdfTextSpan>[
        const PdfTextSpan('المجموع: '),
        PdfTextSpan('1,250,000 ', style: _bold.copyWith(size: size)),
        const PdfTextSpan('دينار'),
      ], style: normal),
    ], spacing: 7),
  );
}

void _addInvoice(PdfDocumentWriter pdf) {
  pdf
    ..add(_invoiceHead())
    ..add(const PdfSpace(16))
    ..add(_invoiceTable(40))
    ..add(const PdfSpace(8))
    ..add(
      PdfBox(
        PdfRow(<PdfElement>[
          PdfText('المجموع', style: _bold),
          PdfText('4,120,000 IQD', style: _bold, align: PdfTextAlign.end),
        ]),
        fill: const PdfColor(0xBFE0BF),
      ),
    );
}

PdfElement _invoiceHead() => PdfColumn(<PdfElement>[
  PdfRow(
    <PdfElement>[
      PdfPicture(
        PdfImage.parse(File('example/logo.png').readAsBytesSync()),
        width: 42,
      ),
      PdfText('فاتورة', style: _bold.copyWith(size: 24, color: _green)),
    ],
    widths: const <PdfWidth>[PdfWidth.fit(), PdfWidth.share(1)],
    spacing: 12,
  ),
  PdfRow(<PdfElement>[
    PdfText('ABC للتجارة\nبغداد، شارع 14'),
    PdfText('الرقم: 1024\nالتاريخ: 2026/12/25', align: PdfTextAlign.end),
  ]),
  PdfText(
    'هذا نص أطول من سطر واحد، حتى يبين كيف ينتقل الكلام إلى السطر التالي عند '
    'الفراغات، ومعه اسم مثل ABC Trading ومبلغ مثل 125,000.50 داخل الجملة.',
  ),
], spacing: 10);

PdfElement _invoiceTable(int count) => PdfTable.text(
  columns: const <PdfTableColumn>[
    PdfTableColumn(width: PdfWidth.fit()),
    PdfTableColumn(),
    PdfTableColumn(width: PdfWidth.fit(), align: PdfTextAlign.end),
  ],
  header: const <String>['ت', 'المادة', 'المبلغ'],
  headerStyle: _bold,
  look: PdfTableLook.greenLedger,
  rows: <List<String>>[
    for (var i = 1; i <= count; i++)
      <String>[
        '$i',
        i % 7 == 0
            ? 'مادة رقم $i، ووصفها طويل فيأخذ أكثر من سطر واحد في هذا العمود '
                  'لأن الكلمات لا تتسع كلها في عرض العمود الأوسط'
            : 'مادة رقم $i',
        '${i * 5},500',
      ],
  ],
);
