"""Writes what HarfBuzz draws for the test lines, for our shaper to match.

    pip install uharfbuzz==0.57.0
    python3 tool/harfbuzz_expected.py           # writes the file
    python3 tool/harfbuzz_expected.py --check   # fails when it is out of date

HarfBuzz is a tool of the tests only. The package does not use it.
"""

import pathlib
import random
import sys
import unicodedata

import uharfbuzz as hb

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'test/shaping/harfbuzz_expected.dart'

# Three fonts, built in three ways, and a small one of our own with the rules
# they do not use. The name is what the Dart lists start with.
FONTS = [
    ('vazirmatn', 'Vazirmatn-Regular.ttf'),
    ('amiri', 'Amiri-Regular.ttf'),
    ('scheherazade', 'ScheherazadeNew-Regular.ttf'),
    ('layoutTest', 'LayoutTest.ttf'),
]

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
# For the rules of the small font: see layout_test_font.py.
LAYOUT_TEST = [
    (text, 'en') for text in (
        'a aa', 'bbc bb bcb', 'deed dee de', 'ghhg gh hgh', 'fh f fhh',
        'ijkikjkj ij jk', 'op po p', 'lmlnlmn nn', 'abc def ghi jkl mno p')
]
LANGUAGE_TAGS = {'tr': 'TRK ', 'fr': 'FRA ', 'ro': 'ROM ', 'ar': 'ARA ',
                 'ku': 'KUR ', 'ur': 'URD ', 'sd': 'SND '}

# Lines in the Arabic script, for fonts with rules for one language.
ARABIC_BY_LANGUAGE = [
    ('بِسْمِ اللَّهِ الرَّحْمٰنِ الرَّحِيمِ ۴۵۶۷ ههه، م؛', language)
    for language in ('ar', 'ku', 'ur', 'sd')
]

# Signs inside right-to-left text, where brackets turn around.
SIGNS = ['(نص) [نص] {نص} <نص> «نص»', 'أ/ب - ج = د + ه & و * ز', '"علي" \'حسن\' …']


def random_lines():
    """Letters with signs in combinations that nobody thought of."""
    pick = random.Random(1)
    letters = 'ابتجحدرسصطعفكلمنهويىةآأإؤئءگڵێەڕپچژۆیکهـ'
    signs = '\u064B\u064C\u064D\u064E\u064F\u0650\u0651\u0652\u0670'
    for _ in range(80):
        text = ''
        for _ in range(12):
            chance = pick.random()
            if chance < 0.1 and text:
                text += ' '
                continue
            text += letters[int(pick.random() * len(letters))]
            while pick.random() < 0.35:
                text += signs[int(pick.random() * len(signs))]
        yield text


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
    yield from random_lines()


def shape(font, text, language, is_latin):
    """Glyphs in reading order."""
    buffer = hb.Buffer()
    buffer.add_str(text)
    buffer.direction = 'ltr' if is_latin else 'rtl'
    buffer.script = 'Latn' if is_latin else 'Arab'
    buffer.language = language or 'und'
    hb.shape(font, buffer)
    pen = 0
    placed = []
    for info, position in zip(buffer.glyph_infos, buffer.glyph_positions):
        placed.append((info.codepoint, pen + position.x_offset,
                       position.y_offset))
        pen += position.x_advance
    # HarfBuzz gives the line from left to right.
    return pen, placed if is_latin else placed[::-1]


def quoted(text):
    return "'" + ''.join(f'\\u{ord(char):04X}' for char in text) + "'"


def listing(name, about, font, lines, is_latin):
    yield f'/// {about}'
    yield f'const List<HarfbuzzLine> {name} = <HarfbuzzLine>['
    for text, language in lines:
        if any(not font.get_nominal_glyph(ord(char)) for char in text):
            continue
        width, placed = shape(font, text, language, is_latin)
        numbers = ', '.join(str(n) for glyph in placed for n in glyph)
        tag = LANGUAGE_TAGS.get(language)
        yield f'  // {text}'
        yield (f"  ({quoted(text)}, {repr(tag) if tag else 'null'}, {width}, "
               f'<int>[{numbers}]),')
    yield '];'
    yield ''


def lists_of(name, file):
    font = hb.Font(hb.Face((ROOT / 'test/fonts' / file).read_bytes()))
    arabic = [(text, None) for text in right_to_left_lines()]
    yield from listing(f'{name}ArabicLines',
                       f'Right to left, in Arabic script. {file}.', font,
                       arabic + ARABIC_BY_LANGUAGE, False)
    yield from listing(f'{name}LatinLines',
                       f'Left to right, in Latin script. {file}.', font,
                       LAYOUT_TEST if name == 'layoutTest' else LATIN, True)


def main():
    result = '\n'.join([
        '// Written by tool/harfbuzz_expected.py. Do not edit by hand.',
        f'// HarfBuzz {hb.version_string()}.',
        '// dart format off',
        '',
        '/// The text, the OpenType tag of its language, the width of the line,',
        '/// and glyph, x and y of each glyph in reading order.',
        'typedef HarfbuzzLine = (String, String?, int, List<int>);',
        '',
        *(line for name, file in FONTS for line in lists_of(name, file)),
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
