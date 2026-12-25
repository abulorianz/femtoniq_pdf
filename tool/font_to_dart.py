"""Writes the test font as Dart text, so the tests on Node can read it too.

    python3 tool/font_to_dart.py [--check]
"""

import base64
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONT = ROOT / 'test/fonts/Vazirmatn-Regular.ttf'
OUT = ROOT / 'test/fonts/vazirmatn_regular.dart'


def main():
    text = base64.b64encode(FONT.read_bytes()).decode('ascii')
    parts = [text[i:i + 76] for i in range(0, len(text), 76)]
    result = '\n'.join([
        '// Written by tool/font_to_dart.py from Vazirmatn-Regular.ttf 33.003.',
        '// Copyright 2015 The Vazirmatn Project Authors, SIL OFL 1.1: OFL.txt.',
        '// dart format off',
        "import 'dart:convert';",
        "import 'dart:typed_data';",
        '',
        'final Uint8List vazirmatnRegular = base64.decode(_text);',
        '',
        'const String _text =',
        *(f"    '{part}'" for part in parts),
    ]) + ';\n'
    if '--check' in sys.argv:
        if OUT.read_text(encoding='ascii') != result:
            sys.exit(f'{OUT.name} is not the font')
        print(f'{OUT.name} is the font')
        return
    OUT.write_text(result, encoding='ascii')


if __name__ == '__main__':
    main()
