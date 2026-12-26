"""Checks the example of charts and codes with programs that are not ours.

    dart run example/charts.dart
    pip install pypdfium2==5.15.2 pillow
    python3 tool/check_charts.py build

- qpdf: the structure of the files is sound.
- PDFium finds the names and values, the bookmarks and the link.
- Poppler and PDFium draw the same pages.
"""

import sys

import pypdfium2

from check_sample import check_pictures, check_structure

WORDS = {
    'ar': ('بغداد', 'حزيران', 'السعر'),
    'en': ('Baghdad', 'June', 'Price'),
}
VALUES = ('64', '43%', '9.75', '12,500,000', '15.5')


def main(folder):
    for language, words in WORDS.items():
        path = f'{folder}/charts_{language}.pdf'
        check_structure(path)
        document = pypdfium2.PdfDocument(path)
        text = '\n'.join(page.get_textpage().get_text_range()
                         for page in document)
        missing = [word for word in words + VALUES + ('INV-1024',)
                   if word not in text]
        if missing:
            sys.exit(f'FAILED PDFium does not find {missing} in {path}')
        places = [mark.get_dest().get_index() for mark in document.get_toc()]
        if places != [0, 2]:
            sys.exit(f'FAILED the bookmarks of {path} lead to {places}')
        print(f'ok  PDFium finds the values and the bookmarks of {path}')
        check_pictures(path, document)


if __name__ == '__main__':
    main(sys.argv[1])
