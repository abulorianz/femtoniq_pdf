/// The text of a letter by its name in a font, such as `eacute` or `uni0628`,
/// and `null` for a name that says nothing, such as `g27`.
String? textOfGlyphName(String name) {
  // What follows a point is about the look: `afii57415.fina`.
  final point = name.indexOf('.');
  if (point == 0) return null;
  final base = point < 0 ? name : name.substring(0, point);
  final parts = <String>[];
  // Letters that are drawn together: `f_i`.
  for (final part in base.split('_')) {
    final text = _textOf(part);
    if (text == null) return null;
    parts.add(text);
  }
  return parts.join();
}

String? _textOf(String name) {
  if (name.length == 1) {
    final code = name.codeUnitAt(0);
    final isLetter =
        code >= 0x41 && code <= 0x5A || code >= 0x61 && code <= 0x7A;
    return isLetter ? name : null;
  }
  final ligature = _ligatures[name];
  if (ligature != null) return ligature;
  final code = _codes[name] ?? _accented(name) ?? _numbered(name);
  if (code != null) return String.fromCharCode(code);
  return _hex(name);
}

const Map<String, String> _ligatures = <String, String>{
  'ff': 'ff',
  'fi': 'fi',
  'fl': 'fl',
  'ffi': 'ffi',
  'ffl': 'ffl',
};

String? _hex(String name) {
  if (name.startsWith('uni') &&
      name.length >= 7 &&
      (name.length - 3) % 4 == 0) {
    final units = <int>[];
    for (var i = 3; i < name.length; i += 4) {
      final unit = _hexNumber(name.substring(i, i + 4));
      if (unit == null) return null;
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }
  if (name.startsWith('u') && name.length >= 5 && name.length <= 7) {
    final code = _hexNumber(name.substring(1));
    if (code != null && code <= 0x10FFFF) return String.fromCharCode(code);
  }
  return null;
}

/// Capital letters only, as names must have them. `uniform` is no number.
int? _hexNumber(String text) =>
    RegExp(r'^[0-9A-F]+$').hasMatch(text) ? int.parse(text, radix: 16) : null;

/// `Aacute`: a letter and its accent.
int? _accented(String name) {
  final letters = _accents[name.substring(1)];
  if (letters == null) return null;
  final at = letters.$1.indexOf(name[0]);
  return at < 0 ? null : letters.$2.codeUnitAt(at);
}

const Map<String, (String, String)> _accents = <String, (String, String)>{
  'acute': ('ACEILNORSUYZaceilnorsuyz', 'ÁĆÉÍĹŃÓŔŚÚÝŹáćéíĺńóŕśúýź'),
  'breve': ('AEGIOUaegiou', 'ĂĔĞĬŎŬăĕğĭŏŭ'),
  'circumflex': ('ACEGHIJOSUWYaceghijosuwy', 'ÂĈÊĜĤÎĴÔŜÛŴŶâĉêĝĥîĵôŝûŵŷ'),
  'dieresis': ('AEIOUYaeiouy', 'ÄËÏÖÜŸäëïöüÿ'),
  'grave': ('AEIOUaeiou', 'ÀÈÌÒÙàèìòù'),
  'macron': ('AEIOUaeiou', 'ĀĒĪŌŪāēīōū'),
  'ogonek': ('AEIUaeiu', 'ĄĘĮŲąęįų'),
  'ring': ('AUau', 'ÅŮåů'),
  'tilde': ('AINOUainou', 'ÃĨÑÕŨãĩñõũ'),
  'caron': ('CDEGLNRSTZcdeglnrstz', 'ČĎĚǦĽŇŘŠŤŽčďěǧľňřšťž'),
  'cedilla': ('CScs', 'ÇŞçş'),
  'dotaccent': ('CEGIZcegz', 'ĊĖĠİŻċėġż'),
  'hungarumlaut': ('OUou', 'ŐŰőű'),
};

/// Arabic and Hebrew letters have numbers for names in many fonts.
int? _numbered(String name) {
  if (!name.startsWith('afii')) return null;
  final number = int.tryParse(name.substring(4));
  if (number == null) return null;
  for (final (first, last, code) in _runs) {
    if (number >= first && number <= last) return code + number - first;
  }
  return _others[number];
}

const List<(int, int, int)> _runs = <(int, int, int)>[
  (57392, 57401, 0x0660), // The digits.
  (57409, 57434, 0x0621), // hamza to ghain
  (57440, 57446, 0x0640), // tatweel to noon
  (57448, 57458, 0x0648), // waw to sukun
  (57664, 57690, 0x05D0), // The letters of Hebrew.
];

const Map<int, int> _others = <int, int>{
  57381: 0x066A,
  57388: 0x060C,
  57403: 0x061B,
  57407: 0x061F,
  57470: 0x0647,
  57505: 0x06A4,
  57506: 0x067E,
  57507: 0x0686,
  57508: 0x0698,
  57509: 0x06AF,
  57511: 0x0679,
  57512: 0x0688,
  57513: 0x0691,
  57514: 0x06BA,
  57519: 0x06D2,
  57534: 0x06D5,
};

final Map<String, int> _codes = <String, int>{
  for (final (first, names) in _names)
    for (final (i, name) in names.split(' ').indexed) name: first + i,
};

/// Names in the order of their codes, from the first one on.
const List<(int, String)> _names = <(int, String)>[
  (
    0x0020,
    'space exclam quotedbl numbersign dollar percent ampersand '
        'quotesingle parenleft parenright asterisk plus comma hyphen '
        'period slash zero one two three four five six seven eight nine '
        'colon semicolon less equal greater question at',
  ),
  (0x005B, 'bracketleft backslash bracketright asciicircum underscore grave'),
  (0x007B, 'braceleft bar braceright asciitilde'),
  (
    0x00A1,
    'exclamdown cent sterling currency yen brokenbar section dieresis '
        'copyright ordfeminine guillemotleft logicalnot',
  ),
  (0x00AE, 'registered macron degree plusminus'),
  (0x00B4, 'acute mu paragraph periodcentered cedilla'),
  (
    0x00BA,
    'ordmasculine guillemotright onequarter onehalf threequarters '
        'questiondown',
  ),
  (0x00C6, 'AE'),
  (0x00D0, 'Eth'),
  (0x00D7, 'multiply Oslash'),
  (0x00DE, 'Thorn germandbls'),
  (0x00E6, 'ae'),
  (0x00F0, 'eth'),
  (0x00F7, 'divide oslash'),
  (0x00FE, 'thorn'),
  (0x0110, 'Dcroat dcroat'),
  (0x0126, 'Hbar hbar'),
  (0x0131, 'dotlessi IJ ij'),
  (0x0138, 'kgreenlandic'),
  (0x013F, 'Ldot ldot'),
  (0x0141, 'Lslash lslash'),
  (0x0149, 'napostrophe Eng eng'),
  (0x0152, 'OE oe'),
  (0x0166, 'Tbar tbar'),
  (0x017F, 'longs'),
  (0x0192, 'florin'),
  (0x02C6, 'circumflex caron'),
  (0x02D8, 'breve dotaccent ring ogonek tilde hungarumlaut'),
  (0x0391, 'Alpha Beta Gamma'),
  (0x0395, 'Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho'),
  (0x03A3, 'Sigma Tau Upsilon Phi Chi Psi'),
  (0x03B1, 'alpha beta gamma delta epsilon zeta eta theta iota kappa lambda'),
  (0x03BD, 'nu xi omicron pi rho sigma1 sigma tau upsilon phi chi psi omega'),
  (0x03D1, 'theta1 Upsilon1'),
  (0x03D5, 'phi1 omega1'),
  (0x2013, 'endash emdash'),
  (0x2018, 'quoteleft quoteright quotesinglbase'),
  (0x201C, 'quotedblleft quotedblright quotedblbase'),
  (0x2020, 'dagger daggerdbl bullet'),
  (0x2026, 'ellipsis'),
  (0x2030, 'perthousand'),
  (0x2032, 'minute second'),
  (0x2039, 'guilsinglleft guilsinglright'),
  (0x2044, 'fraction'),
  (0x20AC, 'Euro'),
  (0x2111, 'Ifraktur'),
  (0x2118, 'weierstrass'),
  (0x211C, 'Rfraktur'),
  (0x2122, 'trademark'),
  (0x2126, 'Omega'),
  (0x2135, 'aleph'),
  (0x2190, 'arrowleft arrowup arrowright arrowdown arrowboth arrowupdn'),
  (0x21B5, 'carriagereturn'),
  (0x21D0, 'arrowdblleft arrowdblup arrowdblright arrowdbldown arrowdblboth'),
  (0x2200, 'universal'),
  (0x2202, 'partialdiff existential'),
  (0x2205, 'emptyset Delta gradient element notelement'),
  (0x220B, 'suchthat'),
  (0x220F, 'product'),
  (0x2211, 'summation minus'),
  (0x2217, 'asteriskmath'),
  (0x221A, 'radical'),
  (0x221D, 'proportional infinity'),
  (0x2220, 'angle'),
  (0x2227, 'logicaland logicalor intersection union integral'),
  (0x2234, 'therefore'),
  (0x223C, 'similar'),
  (0x2245, 'congruent'),
  (0x2248, 'approxequal'),
  (0x2260, 'notequal equivalence'),
  (0x2264, 'lessequal greaterequal'),
  (0x2282, 'propersubset propersuperset notsubset'),
  (0x2286, 'reflexsubset reflexsuperset'),
  (0x2295, 'circleplus'),
  (0x2297, 'circlemultiply'),
  (0x22A5, 'perpendicular'),
  (0x22C5, 'dotmath'),
  (0x2320, 'integraltp integralbt'),
  (0x2329, 'angleleft angleright'),
  (0x25CA, 'lozenge'),
  (0x2660, 'spade'),
  (0x2663, 'club'),
  (0x2665, 'heart diamond'),
];
