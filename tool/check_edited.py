"""Checks the example of a changed file with programs that are not ours.

    dart run example/reports.dart
    dart run example/edit.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_edited.py build

- qpdf: the structure of the file is sound.
- Poppler and PDFium find what was on the pages before, and what is new.
- Both draw the same pages.
"""

import re
import sys

import pypdfium2

from check_sample import check_pictures, check_structure, run


def words_of(path):
    return re.findall(r'\d[\d.,/]*\d', run('pdftotext', path, '-').decode())


def main(folder):
    path = f'{folder}/edited.pdf'
    check_structure(path)
    document = pypdfium2.PdfDocument(path)
    if len(document) != 3:
        sys.exit(f'FAILED {path} has {len(document)} pages')
    found = words_of(path)
    for name in ('invoice_ar', 'sales_ar'):
        missing = [word for word in words_of(f'{folder}/{name}.pdf')
                   if word not in found]
        if missing:
            sys.exit(f'FAILED {missing} of {name} are not in {path}')
        print(f'ok  each number of {name} is in {path}')
    for number, stamp in enumerate(('مدفوع', 'مسودة', 'مسودة')):
        text = document[number].get_textpage().get_text_range()
        if stamp not in text:
            sys.exit(f'FAILED {stamp} is not on page {number + 1}')
    print('ok  PDFium finds what was drawn on the pages')
    check_pictures(path, document)


if __name__ == '__main__':
    main(sys.argv[1])
