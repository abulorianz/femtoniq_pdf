"""Checks the example file with programs that are not ours.

    dart run example/example.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_sample.py build/sample.pdf

- qpdf: the structure of the file is sound.
- Poppler and PDFium: the text comes out exactly as it was typed, and both
  draw the same page.
"""

import io
import re
import subprocess
import sys

import pypdfium2
from PIL import Image, ImageChops

LINES = [
    'السلام عليكم، هذا سطر عربي قابل للبحث',
    'بەڕێوەبردنی کۆمپانیا: ژمارەی پارەی گوڵ، چا و ڤیدیۆ',
]
DPI = 144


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


def main():
    path = sys.argv[1]
    run('qpdf', '--check', path)
    print('ok  qpdf finds no fault in the structure')
    page = pypdfium2.PdfDocument(path)[0]
    expect('Poppler reads both lines exactly', poppler_lines(path), LINES)
    expect('PDFium reads both lines exactly', pdfium_lines(page), LINES)

    drawn = page.render(scale=DPI / 72).to_pil().convert('L')
    other = Image.open(
        io.BytesIO(run('pdftoppm', '-r', str(DPI), '-png', path))
    ).convert('L')
    # The two may round the page size to a different pixel.
    size = (min(drawn.width, other.width), min(drawn.height, other.height))
    drawn, other = (image.crop((0, 0, *size)) for image in (drawn, other))
    # A stroke may fall a pixel off; a missing or misplaced letter shows as
    # dark spots far from any ink of the other picture.
    small = tuple(side // 4 for side in size)
    reduced = [image.resize(small, Image.BOX) for image in (drawn, other)]
    ink = min(image.getextrema()[0] for image in reduced)
    apart = ImageChops.difference(*reduced).getextrema()[1]
    if ink > 128 or apart > 90:
        sys.exit(f'FAILED the pictures: ink {ink}, apart {apart}')
    print(f'ok  Poppler and PDFium draw the same page (apart {apart} of 255)')


if __name__ == '__main__':
    main()
