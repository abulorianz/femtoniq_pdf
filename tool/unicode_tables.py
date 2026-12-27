"""Writes the Unicode data the package needs, from the official files.

    python3 tool/unicode_tables.py --download build/ucd   # fetch and verify
    python3 tool/unicode_tables.py build/ucd              # write the tables
    python3 tool/unicode_tables.py --check build/ucd      # fail when stale

The official files are not kept in the repository. Each is checked against its
SHA-256 before it is used.
"""

import hashlib
import pathlib
import sys
import unicodedata
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
VERSION = '18.0.0'
SOURCE = f'https://unicode.org/Public/{VERSION}/ucd/'
FILES = {
    'BidiTest.txt':
        '9af2f882a4ab50912e388f069a673b94eacd82fa6d07d20a3ff7f3c759e905aa',
    'BidiCharacterTest.txt':
        '045b24d2c8ab066951bd32fe8c6b4de34647f72b5b1c7df0265f24ab53573e01',
    'BidiBrackets.txt':
        '4b3b62e4a14b84ee752808c810c602534921c09a4a1bf78cfbee566d66c125b3',
    'BidiMirroring.txt':
        'cd54810ebf52f0e61a730c8b9cb25975de6c85f6d788a559b416afd548923fd6',
    'extracted/DerivedBidiClass.txt':
        'd9e23222522551348ea1ccfbb4f62efbf98982afb95840f8959c08ed992c5607',
    'extracted/DerivedJoiningType.txt':
        'e2408ff2c92b175b0f7bf62c989bbb54c7b077528fe31f8d69b96fa09e7d61ed',
}

# The order of the enum BidiClass.
CLASSES = ['L', 'R', 'AL', 'EN', 'ES', 'ET', 'AN', 'CS', 'NSM', 'BN', 'B',
           'S', 'WS', 'ON', 'LRE', 'LRO', 'RLE', 'RLO', 'PDF', 'LRI', 'RLI',
           'FSI', 'PDI']
LONG_CLASSES = {'Left_To_Right': 'L', 'Right_To_Left': 'R',
                'Arabic_Letter': 'AL', 'European_Terminator': 'ET',
                'Boundary_Neutral': 'BN'}
# The order of the enum JoiningType. Left-joining letters are only in scripts
# this package does not shape.
JOINING = {'U': 0, 'R': 1, 'D': 2, 'C': 3, 'T': 4, 'L': 0}

HEADER = f'''// Written by tool/unicode_tables.py from Unicode {VERSION}.
// Copyright 1991-2026 Unicode, Inc. See THIRD_PARTY_NOTICES.md.
// Do not edit by hand.
// dart format off
'''


def rows(text):
    for line in text.split('\n'):
        line = line.split('#')[0].strip()
        if line:
            yield [field.strip() for field in line.split(';')]


def span(field):
    first, _, last = field.partition('..')
    return int(first, 16), int(last or first, 16)


def steps(values):
    """Turns a value for each code point into the places where it changes."""
    out = []
    previous = None
    for code, value in enumerate(values):
        if value != previous:
            out += [code, value]
            previous = value
    return out


def listing(name, about, numbers):
    lines = [f'/// {about}', f'const List<int> {name} = <int>[']
    row = ' '
    for number in numbers:
        part = f' {number},'
        if len(row) + len(part) > 79:
            lines.append(row)
            row = ' '
        row += part
    return '\n'.join([*lines, row, '];', ''])


def bidi_classes(text):
    values = [CLASSES.index('L')] * 0x110000
    # The defaults of unassigned code points come first, in comments.
    for line in text.split('\n'):
        if line.startswith('# @missing:'):
            place, name = line[len('# @missing:'):].split(';')
            first, last = span(place.strip())
            code = CLASSES.index(LONG_CLASSES[name.strip()])
            values[first:last + 1] = [code] * (last - first + 1)
    for place, name in rows(text):
        first, last = span(place)
        values[first:last + 1] = [CLASSES.index(name)] * (last - first + 1)
    return values


def joining_types(text):
    values = [0] * 0x110000
    for place, name in rows(text):
        first, last = span(place)
        values[first:last + 1] = [JOINING[name]] * (last - first + 1)
    return values


def samples(files):
    """A small part of the official tests, for the tests without network."""
    lines = [line for line in files['BidiCharacterTest.txt'].split('\n')
             if line and not line.startswith('#')]
    chosen = lines[::120]
    return '\n'.join([
        HEADER,
        '/// Every 120th line of BidiCharacterTest.txt: the code points, the',
        '/// direction asked for, the level of the paragraph, the level of',
        '/// each character and their order from left to right.',
        'const List<String> bidiSamples = <String>[',
        *(f"  '{line}'," for line in chosen),
        '];',
        '',
    ])


# Letters that this package draws with a mark in them, and the marks. Unicode never
# changes how these are put together, so any version of Python knows them.
COMPOSED = [(0x00C0, 0x024F), (0x0600, 0x06FF), (0x1E00, 0x1EFF)]
MARKS = [(0x0300, 0x036F), (0x0600, 0x06FF)]


def compositions():
    """Threes: a letter, a mark, and the letter that holds both."""
    out = []
    for first, last in COMPOSED:
        for code in range(first, last + 1):
            parts = unicodedata.decomposition(chr(code)).split()
            if len(parts) != 2 or parts[0].startswith('<'):
                continue
            pair = [int(part, 16) for part in parts]
            if unicodedata.normalize('NFC', ''.join(map(chr, pair))) == chr(code):
                out += [*pair, code]
    return out


def combining_classes():
    values = [0] * (MARKS[-1][1] + 2)
    for first, last in MARKS:
        for code in range(first, last + 1):
            values[code] = unicodedata.combining(chr(code))
    return values


def composition_file():
    return '\n'.join([
        HEADER,
        listing('compositionTriples',
                'Threes: a letter, a mark, and the letter that holds both.',
                compositions()),
        listing('combiningClassSteps',
                'Pairs: a code point, and the combining class from there on.',
                steps(combining_classes())),
    ])


def outputs(files):
    yield 'lib/src/unicode/composition_data.dart', composition_file()
    mirrors = [int(field, 16) for pair in rows(files['BidiMirroring.txt'])
               for field in pair]
    brackets = [number for code, pair, kind in rows(files['BidiBrackets.txt'])
                for number in (int(code, 16), int(pair, 16), int(kind == 'o'))]
    yield 'lib/src/unicode/bidi_data.dart', '\n'.join([
        HEADER,
        listing('bidiClassSteps',
                'Pairs: a code point, and the class from there on.',
                steps(bidi_classes(files['extracted/DerivedBidiClass.txt']))),
        listing('mirrorPairs',
                'Pairs: a code point, and the one that looks turned around.',
                mirrors),
        listing('bracketTriples',
                'Threes: a bracket, its partner, and 1 when it opens.',
                brackets),
    ])
    yield 'lib/src/unicode/joining_data.dart', '\n'.join([
        HEADER,
        listing('joiningTypeSteps',
                'Pairs: a code point, and the joining type from there on.',
                steps(joining_types(
                    files['extracted/DerivedJoiningType.txt']))),
    ])
    yield 'test/bidi/bidi_samples.dart', samples(files)


def verified(name, content):
    if hashlib.sha256(content).hexdigest() != FILES[name]:
        sys.exit(f'{name} is not the file this tool knows')
    return content


def main():
    options = [word for word in sys.argv[1:] if word.startswith('--')]
    folder = pathlib.Path([w for w in sys.argv[1:] if w not in options][0])
    if '--download' in options:
        folder.mkdir(parents=True, exist_ok=True)
        for name in FILES:
            with urllib.request.urlopen(SOURCE + name, timeout=60) as reply:
                content = verified(name, reply.read())
            (folder / pathlib.Path(name).name).write_bytes(content)
        print(f'{len(FILES)} files of Unicode {VERSION}, verified')
        return
    files = {
        name: verified(
            name, (folder / pathlib.Path(name).name).read_bytes()
        ).decode('utf-8') for name in FILES
    }
    for path, content in outputs(files):
        target = ROOT / path
        if '--check' not in options:
            target.write_text(content, encoding='utf-8')
        elif target.read_text(encoding='utf-8') != content:
            sys.exit(f'{path} is out of date: run this tool again')
        print(f'{path}: {len(content)} characters')


if __name__ == '__main__':
    main()
