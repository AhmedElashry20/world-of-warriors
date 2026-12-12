#!/usr/bin/env python3
"""Draws the region map of the lobby's city picker (assets/ui/region/region.jpg) and the
countries' label points (data/ui/region_labels.json) from Natural Earth's 1:50m data.

Natural Earth is in the public domain (naturalearthdata.com/about/terms-of-use). Get the three
GeoJSON files from github.com/nvkelso/natural-earth-vector (geojson/):
  ne_50m_admin_0_countries.geojson, ne_50m_lakes.geojson, ne_50m_rivers_lake_centerlines.geojson

    python3 tools/maps/region_map.py <dir with the three files>

The projection is plain longitude/latitude with the longitude scaled by cos(KX_LAT), the frame
LON0..LON1 x LAT0..LAT1; scenes/main_menu/region_picker.gd uses the same numbers to place the pins.
"""
import json
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

# Keep in step with RegionPicker (scenes/main_menu/region_picker.gd).
LON0, LON1 = -9.0, 61.0
LAT0, LAT1 = 10.0, 41.0
KX_LAT = 26.0
W = 1600
SS = 2  # drawn at twice the size, then shrunk (smooth edges)

# The countries named on the map: those with a city in the game.
LABELLED = ["SAU", "EGY", "ARE", "SYR", "JOR", "LBN", "IRQ", "LBY", "DZA", "SDN"]
RIVERS = {"Nile", "Tigris", "Dicle", "Euphrates", "Firat", "Al Furat", "Shatt al Arab", "Abay",
          "Atbara", "El Bahr el Abyad", "El Bahr el Azraq", "Damietta Branch", "Rosetta Branch", "Jordan"}

SEA_TOP = (13, 27, 35)
SEA_BOTTOM = (9, 19, 26)
GRID = (40, 66, 78)
LAND = (176, 150, 108)
LAND_DARK = (150, 124, 86)
COAST = (226, 202, 150)
BORDER = (112, 92, 64)
RIVER = (64, 128, 158)
LAKE = (28, 58, 72)


def size():
    kx = math.cos(math.radians(KX_LAT))
    w_deg = (LON1 - LON0) * kx
    h_deg = LAT1 - LAT0
    return W, int(round(W * h_deg / w_deg))


def project(lon, lat, w, h):
    return ((lon - LON0) / (LON1 - LON0) * w, (LAT1 - lat) / (LAT1 - LAT0) * h)


def rings(geom):
    if geom is None:
        return []
    if geom["type"] == "Polygon":
        return [geom["coordinates"]]
    if geom["type"] == "MultiPolygon":
        return geom["coordinates"]
    return []


def lines(geom):
    if geom is None:
        return []
    if geom["type"] == "LineString":
        return [geom["coordinates"]]
    if geom["type"] == "MultiLineString":
        return geom["coordinates"]
    return []


def near(coords, pad=3.0):
    return any(LON0 - pad < c[0] < LON1 + pad and LAT0 - pad < c[1] < LAT1 + pad for c in coords)


def main(src, out_img, out_labels):
    w, h = size()
    big = (w * SS, h * SS)
    countries = json.load(open(os.path.join(src, "ne_50m_admin_0_countries.geojson"), encoding="utf-8"))
    lakes = json.load(open(os.path.join(src, "ne_50m_lakes.geojson"), encoding="utf-8"))
    rivers = json.load(open(os.path.join(src, "ne_50m_rivers_lake_centerlines.geojson"), encoding="utf-8"))

    # The sea: a dark gradient with a faint 5-degree grid.
    img = Image.new("RGB", big)
    px = img.load()
    for y in range(big[1]):
        t = y / (big[1] - 1)
        col = tuple(int(SEA_TOP[k] + (SEA_BOTTOM[k] - SEA_TOP[k]) * t) for k in range(3))
        for x in range(big[0]):
            px[x, y] = col
    d = ImageDraw.Draw(img)
    for lon in range(-5, 65, 5):
        x = project(lon, 0, *big)[0]
        d.line([(x, 0), (x, big[1])], fill=GRID, width=SS)
    for lat in range(10, 45, 5):
        y = project(0, lat, *big)[1]
        d.line([(0, y), (big[0], y)], fill=GRID, width=SS)

    # The land, as a mask (so it can be shaded and edged).
    mask = Image.new("L", big, 0)
    md = ImageDraw.Draw(mask)
    polys = []
    for f in countries["features"]:
        for poly in rings(f["geometry"]):
            outer = poly[0]
            if not near(outer):
                continue
            pts = [project(c[0], c[1], *big) for c in outer]
            md.polygon(pts, fill=255)
            polys.append((f["properties"]["ADM0_A3"], pts))
    for f in lakes["features"]:
        for poly in rings(f["geometry"]):
            if near(poly[0]):
                md.polygon([project(c[0], c[1], *big) for c in poly[0]], fill=0)

    # The land's colour: sand, a little darker inland (a soft shade from the coast in), with a
    # fine grain.
    rnd = random.Random(7)
    land = Image.new("RGB", big, LAND)
    lp = land.load()
    for y in range(0, big[1], 2):
        for x in range(0, big[0], 2):
            n = rnd.randint(-7, 7)
            col = (LAND[0] + n, LAND[1] + n, LAND[2] + n)
            for yy in (y, y + 1):
                for xx in (x, x + 1):
                    if xx < big[0] and yy < big[1]:
                        lp[xx, yy] = col
    # Broad patches, lighter and darker, as the deserts and the uplands read from far up.
    patches = Image.new("L", (48, 24))
    patches.putdata([rnd.randint(0, 255) for _ in range(48 * 24)])
    patches = patches.resize(big, Image.BICUBIC).filter(ImageFilter.GaussianBlur(12 * SS))
    light = Image.new("RGB", big, (196, 172, 128))
    land = Image.composite(light, land, patches.point(lambda v: max(0, v - 150)))
    inland = mask.filter(ImageFilter.GaussianBlur(28 * SS)).point(lambda v: max(0, (v - 128) * 2))
    dark = Image.new("RGB", big, LAND_DARK)
    land = Image.composite(dark, land, inland.point(lambda v: v // 2))
    # A soft glow of the sea along the coast.
    glow = mask.filter(ImageFilter.GaussianBlur(10 * SS))
    sea_glow = Image.new("RGB", big, (24, 48, 58))
    img = Image.composite(sea_glow, img, glow.point(lambda v: min(v, 255 - v) // 2))
    img = Image.composite(land, img, mask)
    d = ImageDraw.Draw(img)

    # Borders, thin and faint; the coast, a light line.
    for _, pts in polys:
        d.line(pts + [pts[0]], fill=BORDER, width=SS)
    edge = mask.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 40 else 0)
    img = Image.composite(Image.new("RGB", big, COAST), img, edge.filter(ImageFilter.MaxFilter(3)))
    d = ImageDraw.Draw(img)

    # Lakes and rivers.
    for f in lakes["features"]:
        for poly in rings(f["geometry"]):
            if near(poly[0]):
                d.polygon([project(c[0], c[1], *big) for c in poly[0]], fill=LAKE)
    for f in rivers["features"]:
        name = (f["properties"].get("name") or "").strip()
        if " ".join(name.split()) not in RIVERS:
            continue
        for line in lines(f["geometry"]):
            if near(line, 0.0):
                d.line([project(c[0], c[1], *big) for c in line], fill=RIVER, width=2 * SS, joint="curve")

    # A soft dark edge all round, so the eye stays on the middle.
    vig = Image.new("L", big, 0)
    ImageDraw.Draw(vig).rectangle([40 * SS, 30 * SS, big[0] - 40 * SS, big[1] - 30 * SS], fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(50 * SS))
    img = Image.composite(img, Image.new("RGB", big, SEA_BOTTOM), vig.point(lambda v: 90 + v * 165 // 255))
    img = img.resize((w, h), Image.LANCZOS)
    os.makedirs(os.path.dirname(out_img), exist_ok=True)
    img.save(out_img, quality=90)

    labels = []
    for f in countries["features"]:
        p = f["properties"]
        if p["ADM0_A3"] in LABELLED:
            labels.append({"id": p["ADM0_A3"], "en": p["NAME_EN"], "ar": p["NAME_AR"],
                           "lon": round(p["LABEL_X"], 3), "lat": round(p["LABEL_Y"], 3)})
    labels.sort(key=lambda l: l["id"])
    os.makedirs(os.path.dirname(out_labels), exist_ok=True)
    with open(out_labels, "w", encoding="utf-8") as fh:
        json.dump({"frame": [LON0, LAT0, LON1, LAT1], "size": [w, h], "countries": labels}, fh,
                  ensure_ascii=False, indent=1)
    print("region map %dx%d, %d labels" % (w, h, len(labels)))


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    main(sys.argv[1], os.path.join(root, "assets/ui/region/region.jpg"),
         os.path.join(root, "data/ui/region_labels.json"))
