#!/usr/bin/env python3
"""Redraws the wordmark in tool/brand/svg/lockup-h-light.svg from Inter.

The logo book sets the name in Inter Display Bold with -2% tracking; this
shapes WORD with assets/fonts/InterVariable.ttf at opsz 32, wght 700 (so
kerning and the Ü accent come from the font), writes the outline into the
lockup's fourth <path> in font units, keeps its baseline and left edge,
and fits the viewBox width. Then run gen_brand.py.

Needs: pip install fonttools uharfbuzz
Run from the repo root:  python3 tool/brand/gen_wordmark.py
"""
import os
import re

import uharfbuzz as hb
from fontTools.pens.basePen import BasePen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

WORD = 'Üisal'
TRACK = -41  # -2% of the 2048-unit em
AXES = {'opsz': 32, 'wght': 700}
MARGIN = 7.3  # right edge of the box past the last letter, in px

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, '..', '..', 'assets', 'fonts', 'InterVariable.ttf')
SVG = os.path.join(HERE, 'svg', 'lockup-h-light.svg')


def num(v):
    return ('%.2f' % v).rstrip('0').rstrip('.')


class _Pen(BasePen):
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.cmds, self.xs = [], []

    def _pts(self, *pts):
        self.xs += [p[0] for p in pts]
        return ' '.join(f'{num(x)} {num(y)}' for x, y in pts)

    def _moveTo(self, p):
        self.cmds.append('M' + self._pts(p))

    def _lineTo(self, p):
        self.cmds.append('L' + self._pts(p))

    def _curveToOne(self, a, b, c):
        self.cmds.append('C' + self._pts(a, b, c))

    def _closePath(self):
        self.cmds.append('Z')


def outline():
    font = hb.Font(hb.Face(hb.Blob.from_file_path(FONT)))
    font.set_variations(AXES)
    buf = hb.Buffer()
    buf.add_str(WORD)
    buf.guess_segment_properties()
    hb.shape(font, buf, {})
    tt = instantiateVariableFont(TTFont(FONT), AXES)
    glyphs, order = tt.getGlyphSet(), tt.getGlyphOrder()
    x, d, right = 0, '', 0
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        pen = _Pen(glyphs)
        glyphs[order[info.codepoint]].draw(
            TransformPen(pen, (1, 0, 0, -1, x + pos.x_offset, -pos.y_offset)))
        d += ''.join(pen.cmds)
        right = max([right] + pen.xs)
        x += pos.x_advance + TRACK
    return d, right


def main():
    svg = open(SVG).read()
    d, right = outline()
    m = re.search(r'<path transform="translate\(([-\d.]+),([-\d.]+)\) '
                  r'scale\(([-\d.]+)\)" d="[^"]*"', svg)
    tx, _, s = map(float, m.groups())
    svg = svg[:m.start()] + re.sub(r'd="[^"]*"', f'd="{d}"', m.group(0)) \
        + svg[m.end():]
    w = round(tx + right * s + MARGIN)
    svg = re.sub(r'viewBox="0 0 [\d.]+ ([\d.]+)" width="[\d.]+"',
                 lambda v: f'viewBox="0 0 {w} {v.group(1)}" width="{w}"', svg)
    open(SVG, 'w').write(svg)


if __name__ == '__main__':
    main()
