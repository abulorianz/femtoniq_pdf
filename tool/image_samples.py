"""Makes the small pictures that the tests read, and checks how they are shown.

    pip install pillow pypdfium2==5.15.2
    python3 tool/image_samples.py                         # writes the samples
    dart run tool/pictures.dart                           # shows them in a file
    python3 tool/image_samples.py --check build/pictures.pdf

Each kind of PNG is written here, by the standard, from dots that are known. A
page of the checked file shows one of them, and PDFium and Poppler must both
show those dots.
"""

import base64
import io
import pathlib
import random
import struct
import subprocess
import sys
import zlib

from PIL import Image, ImageOps

OUT = pathlib.Path(__file__).resolve().parent.parent / 'test/image/image_samples.dart'
WIDTH, HEIGHT = 13, 11
GREY, COLOUR, PALETTE, GREY_ALPHA, COLOUR_ALPHA = 0, 2, 3, 4, 6
CHANNELS = {GREY: 1, COLOUR: 3, PALETTE: 1, GREY_ALPHA: 2, COLOUR_ALPHA: 4}
DEPTHS = {GREY: (1, 2, 4, 8, 16), PALETTE: (1, 2, 4, 8), COLOUR: (8, 16),
          GREY_ALPHA: (8, 16), COLOUR_ALPHA: (8, 16)}
PASSES = ((0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4),
          (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2))


def chunk(name, data):
    return (struct.pack('>I', len(data)) + name + data
            + struct.pack('>I', zlib.crc32(name + data)))


def packed(samples, bits):
    if bits == 16:
        return b''.join(struct.pack('>H', sample) for sample in samples)
    text = ''.join(f'{sample:0{bits}b}' for sample in samples)
    text += '0' * (-len(text) % 8)
    return bytes(int(text[i:i + 8], 2) for i in range(0, len(text), 8))


def filtered(line, above, kind, step):
    result = bytearray([kind])
    for i, value in enumerate(line):
        a = line[i - step] if i >= step else 0
        b = above[i]
        c = above[i - step] if i >= step else 0
        near = min((a, b, c), key=lambda it: abs(a + b - c - it))
        guess = (0, a, b, (a + b) // 2, near)[kind]
        result.append((value - guess) & 0xFF)
    return bytes(result)


def png(kind, bits, dots, interlaced, extra=()):
    """[dots] is a list of rows of tuples of samples."""
    step = max(1, CHANNELS[kind] * bits // 8)
    data = b''
    count = 0
    for x, y, dx, dy in PASSES if interlaced else ((0, 0, 1, 1),):
        above = None
        for row in dots[y::dy]:
            samples = [sample for dot in row[x::dx] for sample in dot]
            if not samples:
                continue
            line = packed(samples, bits)
            data += filtered(line, above or bytes(len(line)), count % 5, step)
            above = line
            count += 1
    head = struct.pack('>IIBBBBB', WIDTH, HEIGHT, bits, kind, 0, 0, interlaced)
    dots = zlib.compress(data)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', head) + b''.join(extra)
            + chunk(b'tEXt', b'Comment\0a part to pass over')
            # In two parts, as many programs write them.
            + chunk(b'IDAT', dots[:20]) + chunk(b'IDAT', dots[20:])
            + chunk(b'IEND', b''))


def png_samples(pick):
    """The name, the file, and red, green, blue and opacity of each dot."""
    for kind, depths in DEPTHS.items():
        for bits in depths:
            for interlaced in (0, 1):
                for clear in ((False, True) if kind <= PALETTE else (False,)):
                    most = (1 << bits) - 1
                    dots = [[tuple(int(pick.random() * (most + 1))
                                   for _ in range(CHANNELS[kind]))
                             for _ in range(WIDTH)] for _ in range(HEIGHT)]
                    extra, colours, opacity = [], None, None
                    if kind == PALETTE:
                        colours = [tuple(int(pick.random() * 256)
                                         for _ in range(3))
                                   for _ in range(most + 1)]
                        extra = [chunk(b'PLTE', bytes(sum(colours, ())))]
                        if clear:
                            opacity = [int(pick.random() * 256)
                                       for _ in range(most // 2 + 1)]
                            extra.append(chunk(b'tRNS', bytes(opacity)))
                    elif clear:
                        extra = [chunk(b'tRNS', b''.join(
                            struct.pack('>H', it) for it in dots[3][5]))]
                    name = (f'png {kind} {bits}' + ' interlaced' * interlaced
                            + ' clear' * clear)
                    file = png(kind, bits, dots, interlaced, extra)
                    yield name, file, [
                        shown(dot, kind, bits, colours, opacity,
                              dots[3][5] if clear else None)
                        for row in dots for dot in row]


def shown(dot, kind, bits, colours, opacity, clear):
    if kind == PALETTE:
        solid = opacity[dot[0]] if opacity and dot[0] < len(opacity) else 255
        return (*colours[dot[0]], solid)
    one = [it >> 8 if bits == 16 else it * 255 // ((1 << bits) - 1)
           for it in dot]
    solid = one.pop() if kind in (GREY_ALPHA, COLOUR_ALPHA) else 255
    if clear is not None and dot == clear:
        solid = 0
    return (*(one * 3 if len(one) == 1 else one), solid)


def jpeg_samples():
    # Four plain colours, so that the dots are known in spite of the packing.
    picture = Image.new('RGB', (48, 32))
    for i, colour in enumerate(((200, 30, 40), (40, 160, 60), (30, 60, 190),
                                (230, 210, 60))):
        picture.paste(colour, (i % 2 * 24, i // 2 * 16,
                               i % 2 * 24 + 24, i // 2 * 16 + 16))
    for name, image, more in (
            ('jpeg', picture, {}),
            ('jpeg progressive', picture, {'progressive': True}),
            ('jpeg grey', picture.convert('L'), {}),
            ('jpeg inks', picture.convert('CMYK'), {})):
        yield name, jpeg(image, **more)
    for way in range(1, 9):
        exif = Image.Exif()
        exif[0x0112] = way
        yield f'jpeg way {way}', jpeg(picture, exif=exif)


def jpeg(image, **more):
    out = io.BytesIO()
    image.save(out, 'JPEG', quality=95, subsampling=0, **more)
    return out.getvalue()


def text_of(data):
    return base64.b64encode(data).decode('ascii')


def write():
    lines = [
        '// Written by tool/image_samples.py. Do not edit by hand.',
        '// dart format off',
        '',
        '/// The name, the file, and red, green, blue and opacity of each dot,',
        '/// the last two as base64.',
        'const List<(String, String, String)> pngSamples = <(String, String, String)>[',
    ]
    for name, file, dots in png_samples(random.Random(2)):
        lines.append(f"  ('{name}', '{text_of(file)}', "
                     f"'{text_of(bytes(sum(dots, ())))}'),")
    lines += ['];', '', '/// The name and the file.',
              'const List<(String, String)> jpegSamples = <(String, String)>[']
    for name, file in jpeg_samples():
        lines.append(f"  ('{name}', '{text_of(file)}'),")
    OUT.write_text('\n'.join([*lines, '];', '']), encoding='ascii')


def expected():
    """The pictures as they must be seen on white paper."""
    for name, _, dots in png_samples(random.Random(2)):
        image = Image.new('RGB', (WIDTH, HEIGHT))
        image.putdata([tuple(round(255 + (it - 255) * dot[3] / 255)
                             for it in dot[:3]) for dot in dots])
        yield name, image, 3
    # Only from the committed samples: programs pack a JPEG in their own ways.
    source = OUT.read_text(encoding='ascii').split('jpegSamples')[1]
    for line in source.splitlines():
        if line.startswith("  ('jpeg"):
            name, text = line.strip()[2:-3].split("', '")
            image = Image.open(io.BytesIO(base64.b64decode(text)))
            image = ImageOps.exif_transpose(image).convert('RGB')
            # Each program has its own way from inks to light.
            yield name, image, 70 if 'inks' in name else 6


def check(path):
    import pypdfium2
    document = pypdfium2.PdfDocument(path)
    wanted = list(expected())
    if len(document) != len(wanted):
        sys.exit(f'FAILED {len(document)} pages for {len(wanted)} pictures')
    for number, (name, image, most) in enumerate(wanted, 1):
        poppler = subprocess.run(
            ['pdftoppm', '-r', '72', '-f', str(number), '-l', str(number),
             '-png', path], check=True, capture_output=True).stdout
        for reader, page in (
                ('PDFium', document[number - 1].render().to_pil()),
                ('Poppler', Image.open(io.BytesIO(poppler)))):
            page = page.convert('RGB')
            if (page.width, page.height) != (image.width * 10,
                                             image.height * 10):
                sys.exit(f'FAILED {name} in {reader}: {page.size}')
            far = max(abs(a - b)
                      for x in range(image.width) for y in range(image.height)
                      for a, b in zip(page.getpixel((x * 10 + 5, y * 10 + 5)),
                                      image.getpixel((x, y))))
            if far > most:
                sys.exit(f'FAILED {name} in {reader}: a dot is {far} off')
    print(f'ok  PDFium and Poppler show all {len(wanted)} pictures')


if __name__ == '__main__':
    if '--check' in sys.argv:
        check(sys.argv[2])
    else:
        write()
