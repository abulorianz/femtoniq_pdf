import 'package:femtoniq_pdf/charts.dart';
import 'package:femtoniq_pdf/femtoniq_pdf.dart';
import 'package:femtoniq_pdf/reader.dart';
import 'package:femtoniq_pdf/src/chart/chart_number.dart';
import 'package:femtoniq_pdf/src/chart/chart_scale.dart';
import 'package:test/test.dart';

import '../edit/edited.dart';
import '../fonts/vazirmatn_regular.dart';

void main() {
  final style = PdfTextStyle(font: PdfFont.parse(vazirmatnRegular), size: 10);

  PdfPage drawn(
    PdfElement chart, {
    PdfTextDirection direction = PdfTextDirection.leftToRight,
  }) {
    final bytes = PdfBytes();
    PdfDocumentWriter(bytes, style: style, direction: direction)
      ..add(chart)
      ..close();
    final file = openFile(bytes.takeBytes());
    return switch (file.readPage(0)) {
      PdfReadSuccess(:final value) => value,
      final failure => fail('$failure'),
    };
  }

  /// Each word of the page, and the middle of it.
  Map<String, double> wordsOf(PdfPage page) => <String, double>{
    for (final line in page.text.lines)
      for (final word in line.words) word.text: (word.left + word.right) / 2,
  };

  const series = <PdfChartSeries>[
    PdfChartSeries('first', <String?>['10', '20', '35']),
    PdfChartSeries('second', <String?>['5', null, '15']),
  ];
  const labels = <String>['aa', 'bb', 'cc'];

  group('an axis', () {
    List<String> marks(double least, double most, {bool isWhole = false}) =>
        <String>[
          for (final mark in ChartScale(
            least,
            most,
            steps: 5,
            isWhole: isWhole,
          ).marks)
            mark.text,
        ];

    test('has round numbers that take in all values', () {
      expect(marks(0, 47), <String>['0', '10', '20', '30', '40', '50']);
      expect(marks(0, 12500000), <String>[
        '0', '2,500,000', '5,000,000', '7,500,000', '10,000,000', //
        '12,500,000',
      ]);
      expect(marks(-3, 4), <String>[
        '\u2066-4\u2069', '\u2066-2\u2069', '0', '2', '4', //
      ]);
      expect(marks(0, 0.3), <String>['0.0', '0.1', '0.2', '0.3']);
      expect(marks(0, 1.2), <String>[
        '0.00',
        '0.25',
        '0.50',
        '0.75',
        '1.00',
        '1.25',
      ]);
    });

    test('has no halves of what is counted whole, and is never empty', () {
      expect(marks(0, 2, isWhole: true), <String>['0', '1', '2']);
      expect(marks(0, 0), hasLength(greaterThan(1)));
      expect(marks(7, 7), hasLength(greaterThan(1)));
    });
  });

  test('shares are 100% together, with none shown as zero', () {
    List<int> of(List<String?> texts) => percentsOf(ChartNumber.all(texts));
    expect(of(<String>['1', '1', '1']), <int>[34, 33, 33]);
    expect(of(<String?>['2.5', null, '7.50']), <int>[25, 0, 75]);
    expect(of(<String>['1', '999']), <int>[0, 100]);
    expect(of(<String>['0', '0']), <int>[0, 0]);
    expect(percentText(0), '<1%');
  });

  test('bars have their labels, their values and a legend', () {
    final words = wordsOf(
      drawn(PdfBarChart(title: 'Sales', labels: labels, series: series)),
    );
    expect(
      words.keys,
      containsAll(<String>[
        'Sales', 'first', 'second', 'aa', 'bb', 'cc', '10', '20', '35', '5', //
        '15', '40',
      ]),
    );
    expect(words['aa']!, lessThan(words['cc']!));
    // The value is over its bar.
    expect(words['35']!, lessThan(words['cc']!));
    expect(words['15']!, greaterThan(words['cc']!));
  });

  test('the first label is at the right in a document from there', () {
    final chart = PdfBarChart(labels: labels, series: series);
    final words = wordsOf(
      drawn(chart, direction: PdfTextDirection.rightToLeft),
    );
    expect(words['aa']!, greaterThan(words['cc']!));
    // The numbers of the axis too.
    expect(words['40']!, greaterThan(words['aa']!));
    final turned = wordsOf(
      drawn(
        PdfBarChart(
          labels: labels,
          series: series,
          look: const PdfChartLook(direction: PdfTextDirection.rightToLeft),
        ),
      ),
    );
    expect(turned['aa']!, greaterThan(turned['cc']!));
  });

  group('values', () {
    PdfBarChart crowded(PdfChartValues values) => PdfBarChart(
      labels: <String>[for (var i = 1; i <= 31; i++) '$i'],
      series: <PdfChartSeries>[
        PdfChartSeries('x', <String>[
          for (var i = 1; i <= 31; i++) '${12345000 + i}',
        ]),
      ],
      look: PdfChartLook(values: values),
    );

    test('are left out where they have no room, unless asked for', () {
      int lengthOf(PdfChartValues values) =>
          drawn(crowded(values)).text.text.length;
      final none = lengthOf(PdfChartValues.never);
      expect(lengthOf(PdfChartValues.automatic), none);
      expect(lengthOf(PdfChartValues.always), greaterThan(none + 31 * 8));
      final few = PdfBarChart(
        labels: labels,
        series: series.take(1).toList(),
        look: const PdfChartLook(values: PdfChartValues.never),
      );
      expect(wordsOf(drawn(few)), isNot(contains('35')));
    });

    test('are exact, and must be numbers', () {
      final page = drawn(
        PdfLineChart(
          labels: const <String>['a', 'b'],
          series: const <PdfChartSeries>[
            PdfChartSeries('x', <String>['1234567.05', '-0.10']),
          ],
        ),
      );
      expect(page.text.text, contains('1,234,567.05'));
      expect(page.text.text, contains('-0.10'));
      expect(
        () => PdfBarChart(
          labels: const <String>['a'],
          series: const <PdfChartSeries>[
            PdfChartSeries('x', <String>['1,000']),
          ],
        ),
        throwsA(isA<PdfAmountException>()),
      );
    });
  });

  test('labels with no room are every second one, or fewer', () {
    final words = wordsOf(
      drawn(
        PdfLineChart(
          labels: <String>[for (var i = 1; i <= 60; i++) 'day$i'],
          series: <PdfChartSeries>[
            PdfChartSeries('x', List<String>.filled(60, '1')),
          ],
        ),
      ),
    ).keys.where((word) => word.startsWith('day')).toList();
    expect(words, contains('day1'));
    expect(words, isNot(contains('day2')));
    expect(words.length, inInclusiveRange(5, 30));
  });

  test('a circle has each part, its value and its share', () {
    final page = drawn(
      PdfPieChart(
        slices: const <PdfChartSlice>[
          PdfChartSlice('Baghdad', '750000'),
          PdfChartSlice('Basra', '250000'),
        ],
        hole: 0.5,
      ),
    );
    final text = page.text.text;
    expect(text, contains('750,000'));
    expect('75%'.allMatches(text), hasLength(2));
    expect('25%'.allMatches(text), hasLength(2));
  });

  test('every kind is drawn, in both directions, alone and in a table', () {
    final charts = <PdfElement>[
      for (final grouping in PdfBarGrouping.values)
        for (final isHorizontal in const <bool>[true, false])
          PdfBarChart(
            labels: labels,
            series: series,
            grouping: grouping,
            isHorizontal: isHorizontal,
            height: 120,
          ),
      for (final area in PdfLineArea.values)
        PdfLineChart(labels: labels, series: series, area: area, height: 120),
      PdfBarChart(
        labels: labels,
        series: series,
        lines: const <PdfChartSeries>[
          PdfChartSeries('target', <String>['12', '18', '40']),
        ],
        height: 120,
      ),
      PdfPieChart(
        slices: const <PdfChartSlice>[PdfChartSlice('all', '1')],
        height: 120,
      ),
      PdfScatterChart(
        series: const <PdfChartPoints>[
          PdfChartPoints('x', <(String, String)>[('1.5', '-3'), ('9', '12')]),
        ],
        acrossTitle: 'across',
        upTitle: 'up',
        height: 120,
      ),
      PdfBarChart(
        labels: const <String>['none'],
        series: const <PdfChartSeries>[
          PdfChartSeries('x', <String?>[null]),
        ],
        height: 120,
      ),
    ];
    for (final direction in const <PdfTextDirection>[
      PdfTextDirection.leftToRight,
      PdfTextDirection.rightToLeft,
    ]) {
      for (final chart in charts) {
        final alone = drawn(chart, direction: direction);
        expect(alone.text.lines, isNotEmpty);
        drawn(
          PdfTable(
            columns: const <PdfTableColumn>[PdfTableColumn(), PdfTableColumn()],
            rows: <List<PdfElement>>[
              <PdfElement>[PdfText('x'), chart],
            ],
          ),
          direction: direction,
        );
      }
    }
  });

  test('what makes no sense is told at once', () {
    for (final make in <Object Function()>[
      () => PdfBarChart(labels: const <String>['a'], series: series),
      () => PdfBarChart(labels: labels, series: series, height: 0),
      () => PdfBarChart(
        labels: labels,
        series: series,
        lines: series,
        isHorizontal: true,
      ),
      () => PdfPieChart(slices: const <PdfChartSlice>[]),
      () =>
          PdfPieChart(slices: const <PdfChartSlice>[PdfChartSlice('a', '-1')]),
      () => PdfPieChart(
        slices: const <PdfChartSlice>[PdfChartSlice('a', '1')],
        hole: 1,
      ),
      () => PdfLineChart(
        labels: const <String>['a'],
        series: const <PdfChartSeries>[
          PdfChartSeries('x', <String>['-1']),
        ],
        area: PdfLineArea.stacked,
      ),
    ]) {
      expect(make, throwsArgumentError);
    }
    // Colours are not used twice.
    expect(
      () => drawn(
        PdfBarChart(
          labels: const <String>['a'],
          series: List<PdfChartSeries>.generate(
            9,
            (i) => PdfChartSeries('$i', const <String>['1']),
          ),
        ),
      ),
      throwsArgumentError,
    );
    expect(
      () => drawn(PdfBarChart(labels: labels, series: series, height: 40)),
      throwsArgumentError,
    );
  });
}
