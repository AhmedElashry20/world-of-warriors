"""Street-name plates for the modern Gulf districts (abudhabi, riyadh_olaya, jeddah_hamra).

The real names of the streets in and around each fighting area, from OpenStreetMap (ODbL, as the
district's data), drawn as the cities' plates are: white letters on blue, Arabic over English,
in IBM Plex Sans Arabic (OFL, assets/fonts). One atlas per city, CELL_W x CELL_H a plate, and a
sidecar JSON from "name|name_ar" (as in the map data) to the plate's cell, read by
scenes/maps/styles/gulf_street.gd.

    python3 tools/maps/gulf_street_signs.py
"""
import json
import math
import os
import re

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
FONT = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Bold.ttf")
OUT = os.path.join(ROOT, "assets", "textures", "street_signs")
# Each district's play centre (CityMap._play_centre, the focus square) and how far round it.
CENTRES = {"abudhabi": (-106.55, -86.9), "riyadh_olaya": (-256.2, -117.45), "jeddah_hamra": (-297.75, -232.7)}
REACH = 320.0
CELL_W, CELL_H = 256, 80
COLS = 4
BLUE = (22, 66, 132)
ARABIC = re.compile(r"[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]")


def split(name, name_ar):
    """The Arabic and the Latin of a street's two names (OSM mixes them up now and then)."""
    latin = re.compile(r"[A-Za-z]")
    src_ar = name_ar if ARABIC.search(name_ar) else name
    ar = " ".join(w for w in src_ar.split() if not latin.search(w)) if ARABIC.search(src_ar) else ""
    src_en = name if name and not ARABIC.search(name) else name_ar
    en = " ".join(w for w in src_en.split() if not ARABIC.search(w)) if latin.search(src_en) else ""
    return ar.strip(), en.strip()


def fit(draw, text, size, width, height, **kw):
    while size > 9:
        font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
        box = draw.textbbox((0, 0), text, font=font, **kw)
        if box[2] - box[0] <= width and box[3] - box[1] <= height:
            return font, box
        size -= 1
    return font, box


def main():
    for city, pc in CENTRES.items():
        d = json.load(open(os.path.join(ROOT, "data", "maps", city + ".json")))
        g = json.load(open(os.path.join(ROOT, "data", "maps_grow", city + ".json")))
        keys = {}
        for s in d["streets"] + g["streets"]:
            n, na = s.get("name", ""), s.get("name_ar", "")
            if not (n or na):
                continue
            near = min(math.hypot(p[0] - pc[0], p[1] - pc[1]) for p in s["pts"])
            if near < REACH:
                keys["%s|%s" % (n, na)] = split(n, na)
        names = sorted(keys)
        # (One cell more, left white: what is drawn in plain colours samples it, so the plates and the
        # rest of the street's things share one material.)
        rows = max(1, math.ceil((len(names) + 1) / COLS))
        img = Image.new("RGB", (CELL_W * COLS, CELL_H * rows), BLUE)
        draw = ImageDraw.Draw(img)
        index = {}
        for i, key in enumerate(names):
            ar, en = keys[key]
            x, y = (i % COLS) * CELL_W, (i // COLS) * CELL_H
            draw.rectangle([x + 3, y + 3, x + CELL_W - 4, y + CELL_H - 4], outline=(240, 240, 240), width=2)
            # The Arabic in the upper band, the English in the lower (one name alone: across both).
            bands = [(ar, 34, "rtl", y + 7, 38), (en, 22, "ltr", y + 49, 23)] if ar and en \
                else [(ar or en, 36, "rtl" if ar else "ltr", y + 12, 54)]
            for text, size, direction, top, height in bands:
                font, box = fit(draw, text, size, CELL_W - 24, height, direction=direction)
                w, h = box[2] - box[0], box[3] - box[1]
                draw.text((x + (CELL_W - w) / 2 - box[0], top + (height - h) / 2 - box[1]), text, font=font, fill=(250, 250, 250), direction=direction)
            index[key] = i
        white = len(names)
        x, y = (white % COLS) * CELL_W, (white // COLS) * CELL_H
        draw.rectangle([x, y, x + CELL_W - 1, y + CELL_H - 1], fill=(255, 255, 255))
        img.save(os.path.join(OUT, city + ".png"))
        json.dump({"cols": COLS, "rows": rows, "white": white, "cells": index}, open(os.path.join(OUT, city + ".json"), "w"), ensure_ascii=False, indent=1)
        print(city, len(names), img.size)


if __name__ == "__main__":
    main()
