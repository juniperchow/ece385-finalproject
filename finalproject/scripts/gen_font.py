#!/usr/bin/env python3
"""Generate the checked-in ASCII ROM; optional regeneration needs Pillow >=10.4.
Uses Pillow's built-in bitmap font, so no host font files are needed.
Normal builds consume the checked-in .mem and do not need Pillow.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
font = ImageFont.load_default_imagefont()
rows = []
for code in range(128):
    tile = Image.new('1', (8, 16))
    if 32 <= code < 127:
        ImageDraw.Draw(tile).text((1, 2), chr(code), font=font, fill=1)
    for y in range(16):
        rows.append(sum(int(tile.getpixel((x, y))) << (7-x) for x in range(8)))
out = Path(__file__).resolve().parents[1] / 'rtl/mem/font8x16.mem'
out.write_text(''.join(f'{row:02x}\n' for row in rows))
print(out)
