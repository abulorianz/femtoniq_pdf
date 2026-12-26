"""Checks the example reports with programs that are not ours.

    dart run example/reports.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_report.py build

- qpdf: the structure of the files is sound.
- Poppler and PDFium find each amount, and draw the same pages.
- The amounts of a column end below each other.
"""

import re
import sys

import pypdfium2

from check_sample import check_pictures, check_structure, run

# Amounts that each report must show, worked out by hand. The first ones are in
# the same column, one below the other.
AMOUNTS = {
    'invoice': (4, ['1,300,000', '222,000', '820,000', '742,500',
                    '3,084,500', '-84,500', '3,000,000']),
    'statement': (0, ['750,000', '3,525,000', '2,500,000', '1,025,000']),
    'sales': (0, ['562,500', '168.50', '1,290,000', '390.75', '2,850,000',
                  '666.75', '4,702,500', '1,226.00']),
    'stock': (4, ['11,431.00', '4,275.00', '3,780.00', '23,625.00',
                  '43,111.00', '4,481.76', '47,592.76']),
}


def check_report(path, in_column, amounts):
    check_structure(path)
    document = pypdfium2.PdfDocument(path)
    texts = {
        'Poppler': run('pdftotext', path, '-').decode('utf-8'),
        'PDFium': '\n'.join(page.get_textpage().get_text_range()
                            for page in document),
    }
    for name, text in texts.items():
        text = re.sub('[\u2066-\u2069\u202a-\u202e]', '', text)
        missing = [amount for amount in amounts if amount not in text]
        if missing:
            sys.exit(f'FAILED {name} does not find {missing} in {path}')
        print(f'ok  {name} finds each amount in {path}')
    if in_column:
        check_ends(path, amounts[:in_column])
    check_pictures(path, document)


def check_ends(path, amounts):
    words = re.findall(r'xMax="([\d.]+)"[^>]*>([^<]+)</word>',
                       run('pdftotext', '-bbox', path, '-').decode('utf-8'))
    ends = [float(end) for end, word in words if word in amounts]
    if len(ends) != len(amounts) or max(ends) - min(ends) > 0.5:
        sys.exit(f'FAILED the amounts of {path} end at {ends}')
    print(f'ok  the amounts of {path} end at the same place')


if __name__ == '__main__':
    for name, (in_column, amounts) in AMOUNTS.items():
        for language in ('ar', 'en'):
            check_report(f'{sys.argv[1]}/{name}_{language}.pdf', in_column,
                         amounts)
