"""Writes what HarfBuzz draws for the test lines, for our shaper to match.

    pip install uharfbuzz==0.57.0
    python3 tool/harfbuzz_expected.py           # writes the file
    python3 tool/harfbuzz_expected.py --check   # fails when it is out of date

HarfBuzz is a tool of the tests only. The package does not use it.
"""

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


# Lines from left to right, each with its language.
LATIN = [
    ('Invoice for ABC Trading, 1,250.75 USD (paid)', 'en'),
    ('AVATAR Type To. "office" file offline flow fjord', 'en'),
    ("İstanbul'da ışık, ğüşöç ĞÜŞÖÇ ıİ iI fiyat fi 1.250,75 ₺", 'tr'),
    ('Kurmancî: çêkirin, şîn, êvar, û, Ê Î Û Ş Ç', 'ku'),
    ('œuvre Æ ß ñ é à ő ż ř đ ł', 'fr'),
    ('Știință și țară', 'ro'),
    ('+964 770 123 4567 #12 50% a/b <x> [y] {z} 2026-12-25', 'en'),
    ('٠١٢٣٤٥٦٧٨٩ ۰۱۲۳۴۵۶۷۸۹ ٣٫٥ ٪', 'en'),
    ('fi\u200cfi A\u200dV', 'en'),
]
LANGUAGE_TAGS = {'tr': 'TRK ', 'fr': 'FRA ', 'ro': 'ROM '}

# Signs inside right-to-left text, where brackets turn around.
SIGNS = ['(نص) [نص] {نص} <نص> «نص»', 'أ/ب - ج = د + ه & و * ز', '"علي" \'حسن\' …']


def right_to_left_lines():
    yield ARABIC
    yield KURDISH
    yield from WORDS
    yield from SIGNS
    letters = [*range(0x0620, 0x0700), *range(0x0750, 0x0780),
               *range(0x08A0, 0x08C9)]
    for code in letters:
        char = chr(code)
        if unicodedata.category(char) in ('Lo', 'Lm') and code not in NOT_YET:
            # Alone, first, in the middle and last.
            yield f'{char} {char}ب ب{char}ب ب{char}'


def shape(font, text, language=None):
    """Glyphs in reading order. A language means a line of Latin script."""
    buffer = hb.Buffer()
    buffer.add_str(text)
    buffer.direction = 'ltr' if language else 'rtl'
    buffer.script = 'Latn' if language else 'Arab'
    buffer.language = language or 'und'
    hb.shape(font, buffer)
    pen = 0
    placed = []
    for info, position in zip(buffer.glyph_infos, buffer.glyph_positions):
        placed.append((info.codepoint, pen + position.x_offset,
                       position.y_offset))
        pen += position.x_advance
    # HarfBuzz gives the line from left to right.
    return pen, placed if language else placed[::-1]


def quoted(text):
    return "'" + ''.join(f'\\u{ord(char):04X}' for char in text) + "'"


def listing(name, about, font, lines):
    yield f'/// {about}'
    yield f'const List<HarfbuzzLine> {name} = <HarfbuzzLine>['
    for text, language in lines:
        if any(not font.get_nominal_glyph(ord(char)) for char in text):
            continue
        width, placed = shape(font, text, language)
        numbers = ', '.join(str(n) for glyph in placed for n in glyph)
        tag = LANGUAGE_TAGS.get(language)
        yield f'  // {text}'
        yield (f"  ({quoted(text)}, {repr(tag) if tag else 'null'}, {width}, "
               f'<int>[{numbers}]),')
    yield '];'
    yield ''


def main():
    font = hb.Font(hb.Face(FONT.read_bytes()))
    result = '\n'.join([
        '// Written by tool/harfbuzz_expected.py. Do not edit by hand.',
        f'// HarfBuzz {hb.version_string()}, {FONT.name}.',
        '// dart format off',
        '',
        '/// The text, the OpenType tag of its language, the width of the line,',
        '/// and glyph, x and y of each glyph in reading order.',
        'typedef HarfbuzzLine = (String, String?, int, List<int>);',
        '',
        *listing('harfbuzzArabicLines', 'Right to left, in Arabic script.',
                 font, ((text, None) for text in right_to_left_lines())),
        *listing('harfbuzzLatinLines', 'Left to right, in Latin script.',
                 font, LATIN),
    ])
    if '--check' in sys.argv:
        if OUT.read_text(encoding='utf-8') != result:
            sys.exit(f'{OUT.name} does not match HarfBuzz: run this tool again')
        print(f'{OUT.name} matches HarfBuzz {hb.version_string()}')
        return
    OUT.write_text(result, encoding='utf-8')
    print(f"{result.count('  // ')} lines")


if __name__ == '__main__':
    main()
