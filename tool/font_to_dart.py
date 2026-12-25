"""Writes the test fonts as Dart text, so the tests on Node can read them too.

    python3 tool/font_to_dart.py [--check]
"""

import base64
import pathlib
import sys

FOLDER = pathlib.Path(__file__).resolve().parent.parent / 'test/fonts'

# The font, its version and copyright, the Dart file and the name in it.
FONTS = [
    ('Vazirmatn-Regular.ttf', '33.003',
     'Copyright 2015 The Vazirmatn Project Authors',
     'vazirmatn_regular.dart', 'vazirmatnRegular'),
    ('Vazirmatn-Bold.ttf', '33.003',
     'Copyright 2015 The Vazirmatn Project Authors',
     'vazirmatn_bold.dart', 'vazirmatnBold'),
    ('Amiri-Regular.ttf', '1.002',
     'Copyright 2010-2022 The Amiri Project Authors',
     'amiri_regular.dart', 'amiriRegular'),
    ('ScheherazadeNew-Regular.ttf', '4.500',
     'Copyright (c) 1994-2026, SIL Global',
     'scheherazade_new_regular.dart', 'scheherazadeNewRegular'),
    ('LayoutTest.ttf', '1.0', 'Copyright 2026 FEMTONIQ', 'layout_font.dart',
     'layoutTest'),
]


def dart_text(font, version, copyright, name):
    text = base64.b64encode((FOLDER / font).read_bytes()).decode('ascii')
    parts = [text[i:i + 76] for i in range(0, len(text), 76)]
    family, dash, _ = font.partition('-')
    license = (f'SIL OFL 1.1: {family}-OFL.txt' if dash
               else 'BSD 3-Clause: LICENSE')
    return '\n'.join([
        f'// Written by tool/font_to_dart.py from {font} {version}.',
        f'// {copyright}.',
        f'// {license}.',
        '// dart format off',
        "import 'dart:convert';",
        "import 'dart:typed_data';",
        '',
        f'final Uint8List {name} = base64.decode(_text);',
        '',
        'const String _text =',
        *(f"    '{part}'" for part in parts),
    ]) + ';\n'


def main():
    for font, version, copyright, file, name in FONTS:
        result = dart_text(font, version, copyright, name)
        out = FOLDER / file
        if '--check' not in sys.argv:
            out.write_text(result, encoding='ascii')
        elif out.read_text(encoding='ascii') != result:
            sys.exit(f'{file} is not the font')
        else:
            print(f'{file} is the font')


if __name__ == '__main__':
    main()
