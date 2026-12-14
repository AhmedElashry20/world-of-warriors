"""The shemagh's woven check (our own, drawn here: no outside file): a 256 px tile, white where
the base thread shows and black where the coloured thread does (outfit.gdshader's pattern mode
paints the colours). Two thin lines every 32 px each way, a small diamond in every cell and a
dot at every crossing, as the cloth's classic houndstooth-like check reads from a step away.
    python3 tools/shemagh_pattern.py assets/characters/nimr/textures/shemagh_pattern.png
"""
import sys
from PIL import Image, ImageDraw, ImageFilter

S, CELL = 256, 32
im = Image.new("L", (S, S), 255)
d = ImageDraw.Draw(im)
for k in range(0, S, CELL):
    for off in (0, 4):
        d.line([(k + off, 0), (k + off, S)], fill=0, width=2)
        d.line([(0, k + off), (S, k + off)], fill=0, width=2)
for x in range(0, S, CELL):
    for y in range(0, S, CELL):
        cx, cy = x + 2 + CELL // 2, y + 2 + CELL // 2
        r = 6
        d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=0)
        d.polygon([(cx, cy - 2), (cx + 2, cy), (cx, cy + 2), (cx - 2, cy)], fill=255)
im = im.filter(ImageFilter.GaussianBlur(0.6))
im.save(sys.argv[1], optimize=True)
