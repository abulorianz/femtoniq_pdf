import 'package:femtoniq_pdf/reports.dart';
import 'package:femtoniq_pdf/src/report/pdf_amount.dart' show numberText;
import 'package:test/test.dart';

void main() {
  String plain(String text) => text.replaceAll(RegExp('[\u2066\u2069]'), '');

  test('an amount has commas and the decimals of its currency', () {
    const cases = <(String, PdfCurrency, String)>[
      ('0', PdfCurrency.iqd, '0'),
      ('999', PdfCurrency.iqd, '999'),
      ('1000', PdfCurrency.iqd, '1,000'),
      ('1250000', PdfCurrency.iqd, '1,250,000'),
      ('1250.000', PdfCurrency.iqd, '1,250'),
      ('0012', PdfCurrency.iqd, '12'),
      ('0', PdfCurrency.usd, '0.00'),
      ('0.05', PdfCurrency.usd, '0.05'),
      ('-0.05', PdfCurrency.usd, '-0.05'),
      ('99.5', PdfCurrency.usd, '99.50'),
      ('99.5000', PdfCurrency.usd, '99.50'),
      ('-1234.5', PdfCurrency.usd, '-1,234.50'),
      ('-0.00', PdfCurrency.usd, '0.00'),
      ('1.5', PdfCurrency('KWD', decimals: 3), '1.500'),
    ];
    for (final (given, currency, wanted) in cases) {
      expect(plain(PdfAmount(given, currency).text), wanted, reason: given);
    }
  });

  test('an amount longer than a double can hold stays exact', () {
    const digits = '123456789012345678901234567890.12';
    expect(
      PdfAmount(digits, PdfCurrency.usd).text,
      '123,456,789,012,345,678,901,234,567,890.12',
    );
    expect(
      PdfAmount(digits, PdfCurrency.usd).units,
      BigInt.parse('12345678901234567890123456789012'),
    );
  });

  test('the sign of a currency is its code, or its own', () {
    expect(PdfAmount('5', PdfCurrency.iqd).withSign, '5 IQD');
    const dinar = PdfCurrency('IQD', decimals: 0, sign: 'د.ع');
    expect(PdfAmount('5', dinar).withSign, '5 د.ع');
  });

  test('what is no amount is an error, and nothing is rounded', () {
    void expectError(String text, PdfCurrency currency, PdfAmountError error) =>
        expect(
          () => PdfAmount(text, currency),
          throwsA(
            isA<PdfAmountException>()
                .having((e) => e.error, 'error', error)
                .having((e) => e.text, 'text', text),
          ),
          reason: text,
        );
    for (final text in <String>[
      '',
      ' 1',
      '1,000',
      '1e3',
      '+1',
      '--1',
      '.5',
      '5.',
      '1.2.3',
      '١٢',
      '1\n', //
    ]) {
      expectError(text, PdfCurrency.usd, PdfAmountError.notANumber);
    }
    expectError('1.005', PdfCurrency.usd, PdfAmountError.tooManyDecimals);
    expectError('0.5', PdfCurrency.iqd, PdfAmountError.tooManyDecimals);
  });

  test('a number that is no amount keeps its decimals', () {
    expect(numberText('1250.50'), '1,250.50');
    expect(plain(numberText('-1250')), '-1,250');
    expect(() => numberText('a'), throwsA(isA<PdfAmountException>()));
  });
}
