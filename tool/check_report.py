"""Checks the example reports with programs that are not ours.

    dart run example/report.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_report.py build/report_ar.pdf build/report_en.pdf

- qpdf: the structure of the files is sound.
- Poppler and PDFium find each amount, and draw the same pages.
- The ones of all amounts of a column stand below each other.
"""

import re
import sys

import pypdfium2

from check_sample import check_pictures, check_structure, run

AMOUNTS = ['1,300,000', '222,000', '820,000', '742,500', '3,084,500',
           '-84,500', '3,000,000']


def check_report(path):
    check_structure(path)
    document = pypdfium2.PdfDocument(path)
    texts = {
        'Poppler': run('pdftotext', path, '-').decode('utf-8'),
        'PDFium': '\n'.join(page.get_textpage().get_text_range()
                            for page in document),
    }
    for name, text in texts.items():
        text = re.sub('[\u2066-\u2069\u202a-\u202e]', '', text)
        missing = [amount for amount in AMOUNTS if amount not in text]
        if missing:
            sys.exit(f'FAILED {name} does not find {missing} in {path}')
        print(f'ok  {name} finds each amount in {path}')
    check_ends(path)
    check_pictures(path, document)


def check_ends(path):
    words = re.findall(r'xMax="([\d.]+)"[^>]*>([^<]+)</word>',
                       run('pdftotext', '-bbox', path, '-').decode('utf-8'))
    ends = [float(end) for end, word in words if word in AMOUNTS[:4]]
    if len(ends) != 4 or max(ends) - min(ends) > 0.5:
        sys.exit(f'FAILED the amounts of {path} end at {ends}')
    print(f'ok  the amounts of {path} end at the same place')


if __name__ == '__main__':
    for given in sys.argv[1:]:
        check_report(given)
