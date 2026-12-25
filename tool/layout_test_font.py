"""Draws the small test font that uses the layout rules real fonts seldom do.

    pip install fonttools==4.67.0
    python3 tool/layout_test_font.py

Its letters are plain boxes of different sizes. HarfBuzz says what its rules
give, as for the other fonts: run harfbuzz_expected.py and font_to_dart.py
after this.
"""

import pathlib

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

OUT = pathlib.Path(__file__).resolve().parent.parent / 'test/fonts/LayoutTest.ttf'

LETTERS = 'abcdefghijklmnop'
OTHERS = ['a.1', 'a.2', 'b.1', 'd.1', 'd.2', 'd.3', 'e.1', 'h.1', 'g_h', 'i.1',
          'j.1', 'k.1']

FEATURES = """
languagesystem DFLT dflt;
languagesystem latn dflt;

table GDEF {
  GlyphClassDef [a-p a.1 a.2 b.1 d.1 d.2 d.3 e.1 h.1 i.1 j.1 k.1], [g_h], , ;
} GDEF;

# Used only from inside the contexts below.
lookup split { sub d by d.1 d.2; } split;
lookup change { sub d.2 by d.3; sub e by e.1; sub h by h.1; } change;
lookup join { sub g h by g_h; } join;
lookup drop { sub f by NULL; } drop;
lookup byGlyph { sub i by i.1; sub j by j.1; sub k by k.1; } byGlyph;
lookup shift { pos l <10 20 30 0>; pos m <-5 0 -40 0>; } shift;

feature calt {
  # One of several shapes.
  lookup choose { sub a from [a.1 a.2]; } choose;
  # Tried from the end: each b looks at the b after it, changed already.
  lookup reverse { rsub b' [c b.1] by b.1; } reverse;
  # The numbers of the glyphs of a context move when one becomes two,
  lookup grow {
    sub d' lookup split e' lookup change e' lookup change;
  } grow;
  # when two become one,
  lookup shrink {
    sub g' lookup join h' lookup change h' lookup change;
  } shrink;
  # and when one is taken out.
  lookup less {
    sub f' lookup drop h' lookup change;
  } less;
  # Rules by glyph, several for the same first one.
  lookup rules {
    sub i' lookup byGlyph j k;
    sub i j' lookup byGlyph;
    sub i' lookup byGlyph k;
    sub j' lookup byGlyph k' lookup byGlyph;
  } rules;
  # Taken out where nothing is around it.
  lookup remove { sub p by NULL; } remove;
} calt;

feature kern {
  lookup pairs { pos l' lookup shift m' lookup shift; } pairs;
  lookup wide { pos n' 25 [l m n]; } wide;
} kern;
"""


def box(width, height):
    pen = TTGlyphPen(None)
    pen.moveTo((40, 0))
    pen.lineTo((40, height))
    pen.lineTo((width - 40, height))
    pen.lineTo((width - 40, 0))
    pen.closePath()
    return pen.glyph()


def main():
    names = ['.notdef', 'space', *LETTERS, *OTHERS]
    widths = {name: 400 + 10 * i for i, name in enumerate(names)}
    glyphs = {name: box(widths[name], 300 + 10 * i)
              for i, name in enumerate(names)}
    glyphs['space'] = TTGlyphPen(None).glyph()
    builder = FontBuilder(1000, isTTF=True)
    builder.setupGlyphOrder(names)
    builder.setupCharacterMap(
        {0x20: 'space', **{ord(letter): letter for letter in LETTERS}})
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics(
        {name: (width, 0 if name == 'space' else 40)
         for name, width in widths.items()})
    builder.setupHorizontalHeader(ascent=900, descent=-200)
    builder.setupNameTable({
        'copyright': 'Copyright 2026 FEMTONIQ. BSD 3-Clause.',
        'familyName': 'Layout Test',
        'styleName': 'Regular',
        'psName': 'LayoutTest-Regular',
    })
    builder.setupOS2(sTypoAscender=900, sTypoDescender=-200, fsType=0)
    builder.setupPost()
    # A plain context stays one (GPOS 7), in place of a chained one.
    builder.font.cfg['fontTools.otlLib.builder:WRITE_GPOS7'] = True
    addOpenTypeFeaturesFromString(builder.font, FEATURES)
    # No time of making, so that the file is the same each time.
    builder.font['head'].created = builder.font['head'].modified = 0
    builder.font.recalcTimestamp = False
    builder.save(OUT)


if __name__ == '__main__':
    main()
