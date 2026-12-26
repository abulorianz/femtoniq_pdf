"""Makes the pictures of the README from files that the package writes.

    dart run example/example.dart
    dart run example/reports.dart
    dart run example/charts.dart
    dart run example/edit.dart
    dart run tool/gallery/tables.dart
    pip install pillow
    python3 tool/gallery/pictures.py

Needs pdftoppm, a part of Poppler.
"""

import io
import subprocess

from PIL import Image, ImageDraw, ImageFont

GROUND = (238, 242, 239)
INK = (28, 60, 40)
FONT = 'test/fonts/Vazirmatn-Bold.ttf'


def page(path, number, width):
    """A page of a file as a picture of this width, in full colour."""
    png = subprocess.run(
        ['pdftoppm', '-png', '-r', '200', '-f', str(number), '-l', str(number),
         path], check=True, capture_output=True).stdout
    picture = Image.open(io.BytesIO(png)).convert('RGB')
    height = round(picture.height * width / picture.width)
    return picture.resize((width, height), Image.LANCZOS)


def put(canvas, picture, x, y):
    ImageDraw.Draw(canvas).rectangle(
        (x - 1, y - 1, x + picture.width, y + picture.height),
        outline=(200, 210, 203))
    canvas.paste(picture, (x, y))


def label(canvas, text, x, y, size=34):
    ImageDraw.Draw(canvas).text(
        (x, y), text, fill=INK, font=ImageFont.truetype(FONT, size))


def save(canvas, name):
    canvas.save(f'screenshots/{name}.png', optimize=True)


def overview():
    """What the package does, in six parts."""
    parts = (
        ('Write', 'build/sample.pdf', 1),
        ('Report', 'build/invoice_ar.pdf', 1),
        ('Charts', 'build/charts_en.pdf', 1),
        ('Codes and links', 'build/charts_en.pdf', 3),
        ('Join and stamp', 'build/edited.pdf', 1),
        ('Read tables', 'build/gallery/tables.pdf', 1),
    )
    width, height, gap, head = 760, 660, 48, 62
    canvas = Image.new(
        'RGB', (2 * width + 3 * gap, 3 * (height + head) + 4 * gap), GROUND)
    for i, (text, path, number) in enumerate(parts):
        x = gap + i % 2 * (width + gap)
        y = gap + i // 2 * (height + head + gap)
        label(canvas, text, x, y)
        put(canvas, page(path, number, width).crop((0, 0, width, height)),
            x, y + head)
    save(canvas, 'overview')


def charts():
    """All kinds of charts, on two pages."""
    width, height, gap = 760, 1000, 48
    canvas = Image.new('RGB', (2 * width + 3 * gap, height + 2 * gap), GROUND)
    for i in range(2):
        put(canvas, page('build/charts_ar.pdf', i + 1, width)
            .crop((0, 0, width, height)), gap + i * (width + gap), gap)
    save(canvas, 'charts')


def tables():
    """A page of another program, and what is read from it."""
    width, height, gap, head = 760, 930, 48, 62
    canvas = Image.new(
        'RGB', (2 * width + 3 * gap, height + head + 2 * gap), GROUND)
    for i, text in enumerate(('The page', 'What is read')):
        x = gap + i * (width + gap)
        label(canvas, text, x, gap)
        put(canvas, page('build/gallery/tables.pdf', i + 1, width)
            .crop((0, 0, width, height)), x, gap + head)
    save(canvas, 'tables')


if __name__ == '__main__':
    overview()
    charts()
    tables()
