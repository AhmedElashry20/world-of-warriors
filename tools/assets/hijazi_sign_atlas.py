#!/usr/bin/env python3
"""Packs the street shop signs (assets/ui/street/sign_01..10.jpg, the project's own) into one 1k
picture, assets/ui/street/hijazi_sign_atlas.jpg, so Jeddah's shopfronts (scenes/maps/styles/hijazi.gd)
draw every sign of a stretch of street in one go. Prints each sign's place in it (u0, v0, u1, v1)
for hijazi.gd's SIGN_UV.

    python3 tools/assets/hijazi_sign_atlas.py
"""
import os
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "ui", "street", "sign_%02d.jpg")
OUT = os.path.join(ROOT, "assets", "ui", "street", "hijazi_sign_atlas.jpg")
SIZE = 1024
COL_W = 470
GAP = 4


def main():
    atlas = Image.new("RGB", (SIZE, SIZE), (40, 36, 30))
    cols = [GAP, GAP]
    rects = []
    for k in range(1, 11):
        im = Image.open(SRC % k).convert("RGB")
        h = round(im.height * COL_W / im.width)
        # Into the column with room (the shorter one), each sign whole, keeping its proportions.
        c = 0 if cols[0] <= cols[1] else 1
        if cols[c] + h > SIZE:
            scale = (SIZE - cols[c] - GAP) / h
            h = int(h * scale)
        w = round(h * im.width / im.height) if h < round(im.height * COL_W / im.width) else COL_W
        x = GAP + c * (SIZE // 2)
        y = cols[c]
        atlas.paste(im.resize((w, h), Image.LANCZOS), (x, y))
        rects.append((x / SIZE, y / SIZE, (x + w) / SIZE, (y + h) / SIZE, im.width / im.height))
        cols[c] += h + GAP
    atlas.save(OUT, quality=88)
    print("const SIGN_UV := [")
    for r in rects:
        print("\tRect2(%.4f, %.4f, %.4f, %.4f)," % (r[0], r[1], r[2] - r[0], r[3] - r[1]))
    print("]")
    print("const SIGN_ASPECT := [%s]" % ", ".join("%.3f" % r[4] for r in rects))


if __name__ == "__main__":
    main()
