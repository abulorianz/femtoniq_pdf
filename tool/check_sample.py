"""Checks the example file with programs that are not ours.

    dart run example/example.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_sample.py build/sample.pdf

- qpdf: the structure of the file is sound.
- Poppler and PDFium: lines of one direction come out as they were typed, and
  every word and number of all lines is found. Both draw the same page.

How a line of two directions is copied is up to each reader, so its order is
not checked here. Our own reader is held to it by the tests.
"""

import io
import re
import subprocess
import sys
import unicodedata

import pypdfium2
from PIL import Image, ImageChops, ImageFilter

LINES = [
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
    'الهاتف: +964 770 123 4567',
    'رَاجِعْ أَسْعَارَ الْبَضَائِعِ',
    'مَصَانِعُ وَشَرِكَاتٌ',
    'المجموع: 1,250,000 دينار',
]
DPI = 288


def run(*command):
    return subprocess.run(command, check=True, capture_output=True).stdout


def poppler_lines(path):
    text = run('pdftotext', path, '-').decode('utf-8')
    # Poppler marks the direction of each part. It writes punctuation between
    # spaces as a left-to-right part, so that part is turned back here.
    text = re.sub('\u202a(\\W*)\u202c', lambda part: part[1][::-1], text)
    text = re.sub('[\u202a-\u202e\u200e\u200f]', '', text)
    return [line for line in text.replace('\f', '').split('\n') if line]


def pdfium_lines(page):
    return page.get_textpage().get_text_range().split('\r\n')


def expect(name, found, wanted):
    if found != wanted:
        sys.exit(f'FAILED {name}\n  wanted {wanted}\n  found  {found}')
    print(f'ok  {name}')


def normal(text):
    return unicodedata.normalize('NFC', text)


def expect_words(name, found):
    text = normal('\n'.join(found))
    missing = [word for line in LINES
               for word in re.findall(r'\d[\d.,/]*\d|\w+', line)
               if normal(word) not in text]
    if missing:
        sys.exit(f'FAILED {name}: {missing}')
    print(f'ok  {name}')


def main():
    path = sys.argv[1]
    run('qpdf', '--check', path)
    print('ok  qpdf finds no fault in the structure')
    page = pypdfium2.PdfDocument(path)[0]
    poppler, pdfium = poppler_lines(path), pdfium_lines(page)
    expect('Poppler reads the Arabic and Kurdish lines exactly', poppler[:2],
           LINES[:2])
    expect('PDFium reads the lines of five languages exactly', pdfium[:5],
           LINES[:5])
    # Poppler puts the signs on a letter in the order of Unicode's normal form,
    # in which the two texts are the same.
    for line in (9, 11, 12):
        expect(f'Poppler reads vowel signs, line {line + 1}',
               [normal(poppler[line])], [normal(LINES[line])])
        expect(f'PDFium reads vowel signs exactly, line {line + 1}',
               [pdfium[line]], [LINES[line]])
    expect('PDFium reads a line in two fonts exactly', pdfium[13:14],
           LINES[13:14])
    expect_words('Poppler finds every word and number', poppler)
    expect_words('PDFium finds every word and number', pdfium)

    drawn = page.render(scale=DPI / 72).to_pil().convert('L')
    other = Image.open(
        io.BytesIO(run('pdftoppm', '-r', str(DPI), '-png', path))
    ).convert('L')
    # The two may round the page size to a different pixel.
    size = (min(drawn.width, other.width), min(drawn.height, other.height))
    drawn, other = (image.crop((0, 0, *size)) for image in (drawn, other))
    # A stroke may fall a pixel or two off; ink of a missing or misplaced sign
    # is far from any ink of the other picture.
    if drawn.getextrema()[0] > 96:
        sys.exit('FAILED the pictures: nothing is drawn')
    if max(stray_ink(drawn, other), stray_ink(other, drawn)) > 0:
        sys.exit('FAILED the pictures: they do not show the same')
    print('ok  Poppler and PDFium draw the same page')


def stray_ink(drawn, other):
    """How many dark dots of [drawn] have no ink of [other] around them."""
    dark = drawn.point(lambda value: 255 if value < 96 else 0)
    around = other.filter(ImageFilter.MinFilter(5))
    empty = around.point(lambda value: 255 if value > 160 else 0)
    return ImageChops.multiply(dark, empty).histogram()[255]


if __name__ == '__main__':
    main()
