"""Writes the sample files of other programs as Dart text, so the tests on Node
can read them too.

    python3 tool/pdf_samples.py [--check]

The files hold made-up texts, written for these tests with the program that each
one is named after. LibreOffice, ReportLab, pdfTeX (changed by pypdf), cairo and
Chrome are among them.
"""

import base64
import pathlib
import sys

FOLDER = pathlib.Path(__file__).resolve().parent.parent / 'test/read/samples'
OUT = FOLDER.parent / 'pdf_samples.dart'


def main():
    lines = [
        '// Written by tool/pdf_samples.py from test/read/samples.',
        '// dart format off',
        "import 'dart:convert';",
        "import 'dart:typed_data';",
        '',
        '/// A file of another program, by its name without `.pdf`.',
        'Uint8List pdfSample(String name) => base64.decode(_files[name]!);',
        '',
        'const Map<String, String> _files = <String, String>{',
    ]
    for path in sorted(FOLDER.glob('*.pdf')):
        text = base64.b64encode(path.read_bytes()).decode('ascii')
        lines.append(f"  '{path.stem}':")
        lines += [f"      '{text[i:i + 76]}'" for i in range(0, len(text), 76)]
        lines[-1] += ','
    result = '\n'.join(lines) + '\n};\n'
    if '--check' not in sys.argv:
        OUT.write_text(result, encoding='ascii')
    elif OUT.read_text(encoding='ascii') != result:
        sys.exit(f'{OUT.name} is not what the files are')
    else:
        print(f'{OUT.name} is what the files are')


if __name__ == '__main__':
    main()
