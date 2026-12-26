import '../errors/pdf_code_exception.dart';

/// The widths of the bars of a code and the gaps between them, one after the
/// other, from a bar on.
typedef BarPattern = List<int>;

/// Code 128, by ISO 15417: any letter of ASCII, and digits in pairs.
BarPattern code128Of(String text) {
  if (text.isEmpty || text.codeUnits.any((unit) => unit > 127)) {
    throw PdfCodeException(PdfCodeError.notAllowed, text);
  }
  const most = 80;
  if (text.length > most) throw PdfCodeException(PdfCodeError.tooLong, text);
  final codes = _codesOf(text.codeUnits);
  var sum = codes.first;
  for (var i = 1; i < codes.length; i++) {
    sum += codes[i] * i;
  }
  return <int>[
    for (final code in <int>[...codes, sum % 103, _stop])
      ..._code128[code].codeUnits.map((unit) => unit - 0x30),
  ];
}

const int _stop = 106;

/// The numbers of the letters, with the changes between the three sets: A has
/// the control letters, B the small ones, and C pairs of digits.
List<int> _codesOf(List<int> text) {
  int digitsFrom(int at) {
    var end = at;
    while (end < text.length && text[end] >= 0x30 && text[end] <= 0x39) {
      end++;
    }
    return end - at;
  }

  /// The set that the letters from [at] on need first.
  String setFor(int at) {
    for (var i = at; i < text.length; i++) {
      if (text[i] < 0x20) return 'A';
      if (text[i] >= 0x60) return 'B';
    }
    return 'B';
  }

  const start = <String, int>{'A': 103, 'B': 104, 'C': 105};
  const change = <String, int>{'A': 101, 'B': 100, 'C': 99};
  final codes = <int>[];
  String? set;
  void use(String wanted) {
    if (set == wanted) return;
    codes.add((set == null ? start : change)[wanted]!);
    set = wanted;
  }

  var at = 0;
  while (at < text.length) {
    final digits = digitsFrom(at);
    // Pairs are worth a change when there are enough of them.
    final isAtEnd = at == 0 || at + digits == text.length;
    if (digits >= 2 &&
            digits.isEven &&
            (set == 'C' || digits >= 4 && isAtEnd) ||
        digits >= 6 && digits.isEven) {
      use('C');
      for (var i = 0; i < digits; i += 2) {
        codes.add((text[at + i] - 0x30) * 10 + text[at + i + 1] - 0x30);
      }
      at += digits;
      continue;
    }
    final unit = text[at];
    final isInSet = switch (set) {
      'A' => unit < 0x60,
      'B' => unit >= 0x20,
      _ => false,
    };
    if (!isInSet) use(setFor(at));
    codes.add(unit < 0x20 ? unit + 64 : unit - 0x20);
    at++;
  }
  return codes;
}

/// EAN-13, by ISO 15420, for goods. With 12 digits the last one, which checks
/// the others, is worked out.
({BarPattern pattern, String digits}) ean13Of(String text) {
  if (!RegExp(r'^[0-9]{12,13}$').hasMatch(text)) {
    throw PdfCodeException(PdfCodeError.notAllowed, text);
  }
  final numbers = <int>[for (final unit in text.codeUnits) unit - 0x30];
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    sum += numbers[i] * (i.isEven ? 1 : 3);
  }
  final check = -sum % 10;
  if (numbers.length == 12) {
    numbers.add(check);
  } else if (numbers.last != check) {
    throw PdfCodeException(PdfCodeError.wrongCheckDigit, text);
  }
  // The first digit is in how the next six are drawn.
  final turned = _firstDigits[numbers.first];
  final bits = StringBuffer('101');
  for (var i = 1; i <= 6; i++) {
    final left = _leftDigits[numbers[i]];
    bits.write(
      turned[i - 1] == 'L' ? left : _swapped(left).split('').reversed.join(),
    );
  }
  bits.write('01010');
  for (var i = 7; i <= 12; i++) {
    bits.write(_swapped(_leftDigits[numbers[i]]));
  }
  bits.write('101');
  final pattern = <int>[
    for (final run in RegExp('0+|1+').allMatches('$bits')) run[0]!.length,
  ];
  return (pattern: pattern, digits: numbers.join());
}

/// Bars where there were gaps.
String _swapped(String bits) =>
    bits.split('').map((bit) => bit == '0' ? '1' : '0').join();

const List<String> _firstDigits = <String>[
  'LLLLLL', 'LLGLGG', 'LLGGLG', 'LLGGGL', 'LGLLGG', //
  'LGGLLG', 'LGGGLL', 'LGLGLG', 'LGLGGL', 'LGGLGL',
];
const List<String> _leftDigits = <String>[
  '0001101', '0011001', '0010011', '0111101', '0100011', //
  '0110001', '0101111', '0111011', '0110111', '0001011',
];
const List<String> _code128 = <String>[
  '212222', '222122', '222221', '121223', '121322', '131222', '122213', //
  '122312', '132212', '221213', '221312', '231212', '112232', '122132',
  '122231', '113222', '123122', '123221', '223211', '221132', '221231',
  '213212', '223112', '312131', '311222', '321122', '321221', '312212',
  '322112', '322211', '212123', '212321', '232121', '111323', '131123',
  '131321', '112313', '132113', '132311', '211313', '231113', '231311',
  '112133', '112331', '132131', '113123', '113321', '133121', '313121',
  '211331', '231131', '213113', '213311', '213131', '311123', '311321',
  '331121', '312113', '312311', '332111', '314111', '221411', '431111',
  '111224', '111422', '121124', '121421', '141122', '141221', '112214',
  '112412', '122114', '122411', '142112', '142211', '241211', '221114',
  '413111', '241112', '134111', '111242', '121142', '121241', '114212',
  '124112', '124211', '411212', '421112', '421211', '212141', '214121',
  '412121', '111143', '111341', '131141', '114113', '114311', '411113',
  '411311', '113141', '114131', '311141', '411131', '211412', '211214',
  '211232', '2331112',
];
