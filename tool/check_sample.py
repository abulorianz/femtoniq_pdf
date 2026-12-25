"""Checks the example files with programs that are not ours.

    dart run example/example.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_sample.py build/sample.pdf build/invoice.pdf

- qpdf: the structure of the file is sound.
- Poppler and PDFium: lines of one direction come out as they were typed, and
  every word and number of all lines is found. Both draw the same pages.
- Both find each line of the invoice once, over all of its pages.
- Both show the line below each row of its table, at several sizes.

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


def check_structure(path):
    run('qpdf', '--check', path)
    print(f'ok  qpdf finds no fault in the structure of {path}')


def check_lines(path):
    check_structure(path)
    document = pypdfium2.PdfDocument(path)
    page = document[0]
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

    check_pictures(path, document)


def check_invoice(path):
    check_structure(path)
    document = pypdfium2.PdfDocument(path)
    if len(document) != 2:
        sys.exit(f'FAILED the invoice has {len(document)} pages')
    wanted = [f'{number * 5},500' for number in range(1, 41)]
    texts = {
        'Poppler': run('pdftotext', path, '-').decode('utf-8'),
        'PDFium': '\n'.join(page.get_textpage().get_text_range()
                            for page in document),
    }
    for name, text in texts.items():
        expect(f'{name} finds each line of the invoice once, in order',
               re.findall(r'\d+,500\b', text), wanted)
        if text.count('المادة') != 2:
            sys.exit(f'FAILED {name} does not find the header on both pages')
        for number in (1, 2):
            # Poppler may put a space to the other side of a number.
            plain = re.sub('[\u202a-\u202e\\s]', '', text)
            if f'صفحة{number}من2' not in plain:
                sys.exit(f'FAILED {name} does not find page {number} of 2')
        if '4,120,000' not in text:
            sys.exit(f'FAILED {name} does not find the total')
    check_row_lines(path, document)
    check_pictures(path, document)


def check_row_lines(path, document):
    """A ground that is drawn over the end of a line hides it at some sizes."""
    for number, page in enumerate(document, 1):
        height = page.get_height()
        bounds = [shape.get_bounds() for shape in page.get_objects()
                  if shape.type == pypdfium2.raw.FPDF_PAGEOBJ_PATH]
        lines = [(left, height - (bottom + top) / 2)
                 for left, bottom, right, top in bounds
                 if top - bottom < 0.6 and right - left > 400]
        if len(lines) < 10:
            sys.exit(f'FAILED page {number}: only {len(lines)} lines')
        for scale in (1, 1.25, 1.5, 2, 3):
            pictures = {
                'PDFium': page.render(scale=scale).to_pil(),
                'Poppler': Image.open(io.BytesIO(run(
                    'pdftoppm', '-r', str(72 * scale), '-f', str(number),
                    '-l', str(number), '-png', path))),
            }
            for name, picture in pictures.items():
                picture = picture.convert('L')
                hidden = [round(y) for left, y in lines
                          if not shows_line(picture, left + 2, y, scale)]
                if hidden:
                    sys.exit(f'FAILED {name} hides lines of page {number} at '
                             f'{scale}: {hidden}')
        print(f'ok  Poppler and PDFium show {len(lines)} lines on page '
              f'{number}, at five sizes')


def shows_line(picture, x, y, scale):
    """Whether the dots at [y] are darker than those above and below. At [x],
    in the padding of a cell, there is no text."""
    across, down = int(x * scale), int(y * scale)

    def darkest(*rows):
        return min(picture.getpixel((across, down + row)) for row in rows)

    return darkest(-1, 0, 1) + 16 < min(darkest(-3), darkest(3))


def check_pictures(path, document):
    for number, page in enumerate(document, 1):
        drawn = page.render(scale=DPI / 72).to_pil().convert('L')
        png = run('pdftoppm', '-r', str(DPI), '-f', str(number), '-l',
                  str(number), '-png', path)
        other = Image.open(io.BytesIO(png)).convert('L')
        # The two may round the page size to a different pixel.
        size = (min(drawn.width, other.width),
                min(drawn.height, other.height))
        drawn, other = (image.crop((0, 0, *size)) for image in (drawn, other))
        # A stroke may fall a pixel or two off; ink of a missing or misplaced
        # sign is far from any ink of the other picture.
        if drawn.getextrema()[0] > 96:
            sys.exit(f'FAILED page {number}: nothing is drawn')
        if max(stray_ink(drawn, other), stray_ink(other, drawn)) > 0:
            sys.exit(f'FAILED page {number}: the pictures are not the same')
        print(f'ok  Poppler and PDFium draw the same page {number}')


def stray_ink(drawn, other):
    """How many dark dots of [drawn] have no ink of [other] around them."""
    dark = drawn.point(lambda value: 255 if value < 96 else 0)
    around = other.filter(ImageFilter.MinFilter(5))
    empty = around.point(lambda value: 255 if value > 160 else 0)
    return ImageChops.multiply(dark, empty).histogram()[255]


if __name__ == '__main__':
    check_lines(sys.argv[1])
    check_invoice(sys.argv[2])
