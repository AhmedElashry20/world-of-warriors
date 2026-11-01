#!/usr/bin/env python3
"""The Arab world's land as a picture, for the world map: each country in its own sand colour on its
true land (its border cut back to the coast), everything else (the seas, and the countries outside
the Arab world, which the owner left empty) one colour.

    python3 -I tools/maps/world_raster.py data/world/arab_world.json assets/world/arab_world.png

The borders in OpenStreetMap run out to sea (12 nautical miles of territorial water); the land is
what the sea cannot reach: the sea is filled from outside, held back by the coastline and the
borders on land (world_merge.py's "coast" and "land_borders"), and a country's pixels it reaches are
its waters. The picture is on ArabWorld's projection, KM_PER_PX kilometres a pixel; where it sits is
written into the JSON ("raster"). Data: OpenStreetMap, ODbL 1.0.
"""
import json
import math
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

KM_PER_PX = 1.0
## The picture is made at KM_PER_PX and saved at OUT_KM_PER_PX (smoothed down).
OUT_KM_PER_PX = 2.0
CENTRE = (25.0, 20.0)
KM_LAT = 110.57
OUTSIDE = (38, 56, 70)
## Earth tones far enough apart to tell neighbours by.
PALETTE = [(226, 201, 150), (196, 176, 128), (236, 216, 178), (208, 168, 120), (222, 190, 160), (190, 186, 140)]


def project(lat, lon):
    k = math.cos(math.radians(CENTRE[0])) * KM_LAT
    return (lon - CENTRE[1]) * k, -(lat - CENTRE[0]) * KM_LAT


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    world = json.loads(src.read_text(encoding="utf-8"))
    xs, ys = [], []
    for c in world["countries"]:
        for r in c["rings"]:
            for lat, lon in r:
                x, y = project(lat, lon)
                xs.append(x)
                ys.append(y)
    pad = 60.0
    x0, y0 = min(xs) - pad, min(ys) - pad
    w = int((max(xs) + pad - x0) / KM_PER_PX)
    h = int((max(ys) + pad - y0) / KM_PER_PX)
    print("picture %d x %d at %.1f km a pixel" % (w, h, KM_PER_PX), flush=True)

    def px(lat, lon):
        x, y = project(lat, lon)
        return (x - x0) / KM_PER_PX, (y - y0) / KM_PER_PX

    # Which country each pixel is in (0: none).
    owner = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(owner)
    for i, c in enumerate(world["countries"]):
        for r in c["rings"]:
            d.polygon([px(*q) for q in r], fill=i + 1)
    # What holds the sea back.
    wall = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(wall)
    for line in world["coast"] + world["land_borders"]:
        d.line([px(*q) for q in line], fill=255, width=2)
    # The sea, from a corner (the outside is one open space round everything).
    walls = wall.tobytes()
    sea = bytearray(w * h)
    todo = deque([0])
    sea[0] = 1
    while todo:
        i = todo.popleft()
        x = i % w
        for j in (i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w, i + w):
            if 0 <= j < w * h and not sea[j] and not walls[j]:
                sea[j] = 1
                todo.append(j)
    owners = np.frombuffer(owner.tobytes(), dtype=np.uint8).reshape(h, w)
    wet = np.frombuffer(bytes(sea), dtype=np.uint8).reshape(h, w)
    is_land = (owners > 0) & (wet == 0)
    # Neighbours in different colours (greedy, the biggest countries first): two countries are
    # neighbours where their land touches.
    n = len(world["countries"])
    near = [set() for _ in range(n + 1)]
    lo = np.where(is_land, owners, 0)
    for a, b in ((lo[:, :-1], lo[:, 1:]), (lo[:-1, :], lo[1:, :])):
        edge = (a != b) & (a > 0) & (b > 0)
        for x, y in set(zip(a[edge].tolist(), b[edge].tolist())):
            near[x].add(y)
            near[y].add(x)
    pick = [0] * (n + 1)
    sizes = np.bincount(lo.ravel(), minlength=n + 1)
    for o in sorted(range(1, n + 1), key=lambda o: -sizes[o]):
        taken = {pick[x] for x in near[o]}
        pick[o] = next(k for k in range(len(PALETTE)) if k not in taken)
    # (Outside the Arab lands clear, so the map's own sea shows through: no edge to the picture.)
    colours = np.array([OUTSIDE + (0,)] + [PALETTE[pick[o]] + (255,) for o in range(1, n + 1)], dtype=np.uint8)
    rgb = colours[np.where(is_land, owners, 0)]
    land = np.bincount(owners[is_land].ravel(), minlength=len(world["countries"]) + 1)
    img = Image.fromarray(rgb, "RGBA")
    k = OUT_KM_PER_PX / KM_PER_PX
    img = img.resize((int(w / k), int(h / k)), Image.LANCZOS)
    out.parent.mkdir(parents=True, exist_ok=True)
    img.save(out, optimize=True)
    world["raster"] = {"file": "res://" + str(out), "origin_km": [x0, y0], "km_per_px": OUT_KM_PER_PX}
    for i, c in enumerate(world["countries"]):
        c["land_km2"] = int(land[i + 1] * KM_PER_PX * KM_PER_PX)
    src.write_text(json.dumps(world, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    for c in world["countries"]:
        print("%s %-24s land %9d km2" % (c["iso"], c["name"], c["land_km2"]))
    print("saved %s (%d x %d)" % (out, img.width, img.height))


if __name__ == "__main__":
    main()
