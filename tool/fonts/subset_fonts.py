#!/usr/bin/env python3
"""Subsets the text fonts in assets/fonts to what the app can show.

The upstream files (Inter 4.000, JetBrains Mono 2.304) carry about 2,000
glyphs each: Vietnamese, IPA, small caps, thirteen character variants and
eight stylistic sets. The app is in Kazakh, Russian, Chinese, English,
Kyrgyz and Uzbek, and the only OpenType feature it asks for is tabular
figures. Anything left out here falls back to the system font, the same way
Chinese already does.

Run it on the full upstream files, never on files it has already cut:

    pip install fonttools
    python3 tool/fonts/subset_fonts.py <dir with the upstream fonts>

To add a script or a feature, edit UNICODES or FEATURES and run it again.
"""
import sys
from pathlib import Path

from fontTools import subset

FONTS = [
    'Inter-400.otf',
    'Inter-500.otf',
    'Inter-600.otf',
    'Inter-700.otf',
    'Inter-800.otf',
    'InterDisplay-600.otf',
    'JetBrainsMono-Regular.ttf',
    'JetBrainsMono-SemiBold.ttf',
]

UNICODES = ','.join([
    'U+0020-007E',  # Basic Latin
    'U+00A0-017F',  # Latin-1 and Latin Extended-A (names, Turkish, Polish...)
    'U+02BB-02BC',  # Uzbek o' and g'
    'U+02C6-02C7,U+02D8-02DD',  # spacing accents
    'U+0300-036F',  # combining marks
    'U+0370-03FF',  # Greek (delta, lambda in the heat-loss screens)
    'U+0400-052F',  # Cyrillic: Russian, Kazakh, Kyrgyz, Uzbek
    'U+2000-206F',  # punctuation: dashes, quotes, ellipsis, narrow space
    'U+2070-209F',  # superscripts and subscripts
    'U+20A0-20BF',  # currency, tenge included
    'U+2100-21FF',  # numero sign, arrows
    'U+2200-22FF',  # maths
    'U+2500-27BF',  # box drawing, shapes, symbols, check marks
])

# What Flutter turns on by default, plus tabular figures (the one feature
# the app sets) and its proportional pair.
FEATURES = 'calt,ccmp,locl,kern,mark,mkmk,case,tnum,pnum'

OUT = Path(__file__).resolve().parents[2] / 'assets' / 'fonts'


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    src = Path(sys.argv[1]).resolve()
    if src == OUT:
        sys.exit('Give the upstream fonts, not assets/fonts itself.')
    for name in FONTS:
        before = (src / name).stat().st_size
        subset.main([
            str(src / name),
            f'--output-file={OUT / name}',
            f'--unicodes={UNICODES}',
            f'--layout-features={FEATURES}',
            '--name-IDs=*',
            '--notdef-outline',
        ])
        after = (OUT / name).stat().st_size
        print(f'{name}: {before // 1024} KB -> {after // 1024} KB')


if __name__ == '__main__':
    main()
