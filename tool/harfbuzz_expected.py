"""Writes what HarfBuzz draws for the test lines, for our shaper to match.

    pip install uharfbuzz==0.57.0
    python3 tool/harfbuzz_expected.py           # writes the file
    python3 tool/harfbuzz_expected.py --check   # fails when it is out of date

HarfBuzz is a tool of the tests only. The package does not use it.
"""

import json
import pathlib
import sys
import unicodedata

import uharfbuzz as hb

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = ROOT / 'test/fonts/Vazirmatn-Regular.ttf'
OUT = ROOT / 'test/shaping/harfbuzz_expected.dart'

ARABIC = 'السلام عليكم، هذا سطر عربي قابل للبحث'
KURDISH = 'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ'

# The small signs of the Quran stand outside this version.
NOT_YET = {0x06E5, 0x06E6}

WORDS = [
    'لا إله الأرض الآن للإدارة',
    'مُحَمَّدٌ رَسُولٌ',
    'الله لله',
    'لَا لِأَ لَّا بِلَاً',
    # Shadda typed before the vowel sign, and after it.
    'س\u0651\u064Eم س\u064E\u0651م',
    'س\u064C\u064E\u0651م س\u0652\u064F\u0651م س\u0670\u0651م',
    'هٰذا رَحمٰن',
    'می\u200cخواهم کتێب\u200cەکان',
    'ه\u200d \u200dه',
    'مـــرحبا بـڵـا',
    'ڵا بڵا گوڵان ڵاڵا',
    'پێشەکی ژیان چۆن گەڕان ڤیان',
    'یک کی یپی بینین تیپی پیتی',
    'ئێمە ئاو هەڵبژاردن',
    'لآِ أَلآُ',  # A vowel sign on the second letter of a ligature.
    'بـَب مـِّن',  # Vowel signs on a stretched line.
    'ع\u200dم م\u200dع',
    'نص. نص: نص! نص؟ نص؛ نص،',
    'فاتورة المبيعات وكشف الحساب',
]


def lines():
    yield ARABIC
    yield KURDISH
    yield from WORDS
    for code in range(0x0620, 0x0700):
        char = chr(code)
        if unicodedata.category(char) in ('Lo', 'Lm') and code not in NOT_YET:
            # Alone, first, in the middle and last.
            yield f'{char} {char}ب ب{char}ب ب{char}'


def shape(font, text):
    buffer = hb.Buffer()
    buffer.add_str(text)
    buffer.direction = 'rtl'
    buffer.script = 'Arab'
    buffer.language = 'und'
    hb.shape(font, buffer)
    pen = 0
    placed = []
    for info, position in zip(buffer.glyph_infos, buffer.glyph_positions):
        placed.append((info.codepoint, pen + position.x_offset,
                       position.y_offset))
        pen += position.x_advance
    # HarfBuzz gives the line from left to right; we keep the reading order.
    return pen, placed[::-1]


def quoted(text):
    return "'" + ''.join(f'\\u{ord(char):04X}' for char in text) + "'"


def main():
    face = hb.Face(FONT.read_bytes())
    font = hb.Font(face)
    out = [
        '// Written by tool/harfbuzz_expected.py. Do not edit by hand.',
        f'// HarfBuzz {hb.version_string()}, {FONT.name}.',
        '// dart format off',
        '',
        '/// The text, the width of the line, and glyph, x and y of each glyph.',
        'const List<(String, int, List<int>)> harfbuzzLines =',
        '    <(String, int, List<int>)>[',
    ]
    for text in lines():
        if any(not font.get_nominal_glyph(ord(char)) for char in text):
            continue
        width, placed = shape(font, text)
        numbers = ', '.join(str(n) for glyph in placed for n in glyph)
        out.append(f'  // {text}')
        out.append(f'  ({quoted(text)}, {width}, <int>[{numbers}]),')
    out += ['];', '']
    result = '\n'.join(out)
    if '--check' in sys.argv:
        if OUT.read_text(encoding='utf-8') != result:
            sys.exit(f'{OUT.name} does not match HarfBuzz: run this tool again')
        print(f'{OUT.name} matches HarfBuzz {hb.version_string()}')
        return
    OUT.write_text(result, encoding='utf-8')
    print(json.dumps({'lines': result.count('\n  (')}))


if __name__ == '__main__':
    main()
