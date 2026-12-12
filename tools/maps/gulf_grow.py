#!/usr/bin/env python3
"""Grows the Gulf districts (data/maps/dubai.json = Al Fahidi / Bastakiya, data/maps/deira.json =
Deira's souqs) into big cities, the way tools/maps/riyadh_grow.py grows Riyadh:

    python3 -I tools/maps/gulf_grow.py dubai|deira [--plan out.png]

writes data/maps_grow/<city>.json, which scenes/maps/styles/gulf.gd adds to the district when it is
loaded:
  - OpenStreetMap's own Bur Dubai and Deira round the district (tools/maps/gulf_osm.py, cut once
    with `--osm <osm.json>`): the real streets with their names, the real buildings, their mosques
    and where the shops are; then
  - the real ground round the district (tools/maps/gulf_real.py): Microsoft's building footprints
    and the other district's own buildings and streets (Deira across the creek from Al Fahidi),
    streets along the gaps between the footprints, and the water: Dubai Creek, its mouth by
    Infinity Bridge and the Gulf, worked out from where nothing stands (Al Shindagha's land and
    the creek's narrows by Al Ras drawn by hand). The importer's own outline was cut by the
    district's box and dropped by the map as a flood, so there was none.
  - the district's own gaps filled (a lot along a real street where nothing stands, and the
    insides of the blocks): the old coral-stone houses round the fighting area's middle, the
    1970s-90s blocks of three to seven floors elsewhere.
  - where the footprints are missing: a street grid (turned to the district's own streets) cut at
    the water and the real buildings and joined to the real streets where it crosses them, lined
    with blocks, shop rows on the wide streets, and towers in the outer band (Dubai's newer
    city); a mosque in each 320 m square that has none.
Every building is a map building (src "gen", "gulf": coral | block | shops | tower, "look" for
the plaster). Chosen by a fixed seed: the same file every run.

Needs numpy, Pillow, shapely, scipy and scikit-image (pip install shapely scipy scikit-image).
The first run for a city takes `--tile <Microsoft tile .csv.gz>` (see gulf_real.py).
"""
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from shapely.geometry import Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gulf_osm  # noqa: E402
import gulf_real  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SEED = 971

# Per city: the grown size (half, m), the fighting area's middle (CityMap._densest_square for the
# real district, kept), the coral quarter's reach round it, the band of towers at the outer edge,
# how many generated buildings at most, and the creek's bank inside the real district (the
# corniche road, set back) closed round the water side.
CITIES = {
    "dubai": {"half": (800.0, 650.0), "focus": (-52.35, -16.35), "coral": 260.0, "towers": 160.0, "max": 1900},
    "deira": {"half": (1000.0, 850.0), "focus": (-273.65, 257.85), "coral": 170.0, "towers": 150.0, "max": 2200},
}
PLAY = 180.0
CELL = 1.0
EDGE = 12.0
GRID = (100.0, 64.0)
STREET_W = 9.0
AVENUE_W = 18.0
SETBACK = 2.0
GAP = 2.0
MOSQUE_CELL = 320.0
# (Painted render, cream and white, as Deira's and Bur Dubai's blocks are: no bare sandstone.)
LOOKS = {"block": ["cream", "white", "white", "cream", "cream"], "shops": ["cream", "white", "white"],
         "tower": ["glass", "glass", "white", "stone"]}


def level_height(kind, levels):
    return round(0.9 + {"coral": 3.6, "tower": 3.4}.get(kind, 3.3) * levels, 1)


class Mask:
    """The ground at 1 m: what is taken (buildings, streets, water)."""

    def __init__(self, half):
        self.half = half
        self.w = int(2 * half[0] / CELL)
        self.h = int(2 * half[1] / CELL)
        self.img = Image.new("L", (self.w, self.h), 0)
        self.draw = ImageDraw.Draw(self.img)
        self.arr = None

    def px(self, p):
        return ((p[0] + self.half[0]) / CELL, (p[1] + self.half[1]) / CELL)

    def poly(self, pts, v=255):
        self.draw.polygon([self.px(p) for p in pts], fill=v)
        self.arr = None

    def line(self, pts, width, v=255):
        q = [self.px(p) for p in pts]
        self.draw.line(q, fill=v, width=max(1, int(round(width / CELL))))
        r = width / CELL / 2
        for x, y in q:
            self.draw.ellipse([x - r, y - r, x + r, y + r], fill=v)
        self.arr = None

    def array(self):
        if self.arr is None:
            self.arr = np.asarray(self.img)
        return self.arr

    def taken_at(self, p, r):
        x, y = self.px(p)
        x0, y0 = max(0, int(x - r)), max(0, int(y - r))
        x1, y1 = min(self.w, int(x + r) + 1), min(self.h, int(y + r) + 1)
        if x1 <= x0 or y1 <= y0:
            return True
        return bool(np.any(self.array()[y0:y1, x0:x1]))

    def free(self, pts):
        for x, z in pts:
            if abs(x) > self.half[0] - EDGE or abs(z) > self.half[1] - EDGE:
                return False
        q = [self.px(p) for p in pts]
        x0 = max(0, int(min(a for a, _ in q)) - 1)
        y0 = max(0, int(min(b for _, b in q)) - 1)
        x1 = min(self.w, int(max(a for a, _ in q)) + 2)
        y1 = min(self.h, int(max(b for _, b in q)) + 2)
        if x1 <= x0 or y1 <= y0:
            return False
        tmp = Image.new("L", (x1 - x0, y1 - y0), 0)
        ImageDraw.Draw(tmp).polygon([(a - x0, b - y0) for a, b in q], fill=255)
        own = np.asarray(tmp) > 0
        return not np.any(self.array()[y0:y1, x0:x1][own])


def grow_poly(pts, d):
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    out = []
    for x, z in pts:
        vx, vz = x - cx, z - cz
        n = math.hypot(vx, vz) or 1.0
        out.append((x + vx / n * d * 1.4142, z + vz / n * d * 1.4142))
    return out


def seg_intersect(a, b, c, d):
    r = (b[0] - a[0], b[1] - a[1])
    s = (d[0] - c[0], d[1] - c[1])
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / den
    u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / den
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return (a[0] + r[0] * t, a[1] + r[1] * t), t, u
    return None


def dedupe(pts):
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.5:
            out.append(p)
    return out


def centre(poly):
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def area(poly):
    s = 0.0
    for i in range(len(poly)):
        x0, z0 = poly[i]
        x1, z1 = poly[(i + 1) % len(poly)]
        s += x0 * z1 - x1 * z0
    return abs(s) / 2


def real_box(data):
    w, h = data["size"]
    return (-w / 2, -h / 2, w / 2, h / 2)


# --- Streets --------------------------------------------------------------------

def street_angle(data):
    """The district's streets' main way (length-weighted, folded to a quarter turn)."""
    hist = np.zeros(90)
    for s in data["streets"]:
        if s["kind"] in ("footway", "path", "steps", "service"):
            continue
        p = s["pts"]
        for i in range(len(p) - 1):
            dx, dz = p[i + 1][0] - p[i][0], p[i + 1][1] - p[i][1]
            ln = math.hypot(dx, dz)
            a = int(math.degrees(math.atan2(dz, dx)) % 90)
            hist[a] += ln
    sm = np.convolve(np.r_[hist[-5:], hist, hist[:5]], np.ones(11), "valid")
    return math.radians(int(np.argmax(sm)))


def grid_streets(data, cfg, block, rng, ang, skip=lambda p: False):
    """A grid turned by `ang` on the land past the real district, cut at whatever `block` holds."""
    half = cfg["half"]
    ca, sa = math.cos(ang), math.sin(ang)
    to_w = lambda u, v: (u * ca - v * sa, u * sa + v * ca)
    reach = math.hypot(*half)
    out = []
    for axis, step in (("u", GRID[0]), ("v", GRID[1])):
        n = int(reach // step) + 1
        for i in range(-n, n + 1):
            wide = i % 4 == 0
            if not wide and rng.random() < 0.12:
                continue
            c = step * i + (0.0 if wide else rng.uniform(-10, 10))
            width = AVENUE_W if wide else STREET_W
            runs, cur = [], []
            t = -reach
            while t <= reach:
                p = to_w(c, t) if axis == "u" else to_w(t, c)
                inside = abs(p[0]) < half[0] - EDGE - 4 and abs(p[1]) < half[1] - EDGE - 4
                if inside and not block.taken_at(p, width / 2 + 3) and not skip(p):
                    cur.append(t)
                else:
                    if cur:
                        runs.append(cur)
                    cur = []
                t += 1.0
            if cur:
                runs.append(cur)
            for run in runs:
                if len(run) < 50:
                    continue
                t0, t1 = run[0], run[-1]
                cross_step = GRID[1] if axis == "u" else GRID[0]
                k0 = math.ceil((t0 + 1) / cross_step)
                k1 = math.floor((t1 - 1) / cross_step)
                ts = [t0] + [k * cross_step for k in range(k0, k1 + 1)] + [t1]
                pts = [to_w(c, t) if axis == "u" else to_w(t, c) for t in ts]
                out.append({"pts": [[round(a, 2), round(b, 2)] for a, b in dedupe(pts)], "width": width,
                            "kind": "secondary" if wide else "residential", "name": "", "name_ar": "", "src": "gen"})
    return out


def join_to_real(gen, real_streets):
    for g in gen:
        pts = [tuple(p) for p in g["pts"]]
        new = [pts[0]]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            hits = []
            for s in real_streets:
                rp = s["pts"]
                for j in range(len(rp) - 1):
                    h = seg_intersect(a, b, tuple(rp[j]), tuple(rp[j + 1]))
                    if h:
                        hits.append((h[1], h[0], s, j, h[2]))
            for t, p, s, j, u in sorted(hits, key=lambda x: x[0]):
                q = [round(p[0], 2), round(p[1], 2)]
                new.append(tuple(q))
                s.setdefault("_add", []).append((j, u, q))
            new.append(b)
        g["pts"] = [[p[0], p[1]] for p in dedupe(new)]
    for s in real_streets:
        adds = s.pop("_add", [])
        if not adds:
            continue
        pts = [list(p) for p in s["pts"]]
        for j, u, q in sorted(adds, key=lambda x: (x[0], x[1]), reverse=True):
            pts.insert(j + 1, q)
        s["pts"] = [list(p) for p in dedupe([tuple(p) for p in pts])]


# --- Buildings ------------------------------------------------------------------

def kind_at(p, cfg, real, wide, rng):
    """What a lot at p is: towers in the outer band (Dubai's newer city), the coral quarter round
    the fighting area's middle, shop rows on the wide streets, the 1970s-90s blocks elsewhere."""
    half = cfg["half"]
    fx, fz = cfg["focus"]
    edge = min(half[0] - abs(p[0]), half[1] - abs(p[1]))
    d = math.hypot(p[0] - fx, p[1] - fz)
    if not real and edge < cfg["towers"] and rng.random() < (0.6 if wide else 0.3):
        return "tower"
    if d < cfg["coral"] and rng.random() < 0.85:
        return "coral"
    if wide and rng.random() < 0.55:
        return "shops"
    return "block"


SPEC = {
    "coral": {"front": (9, 15), "depths": (15, 12, 10, 8), "levels": [1, 2, 2, 2, 2, 3]},
    "block": {"front": (14, 22), "depths": (20, 16, 13, 10), "levels": [3, 3, 4, 4, 5, 5, 6, 7]},
    "shops": {"front": (18, 30), "depths": (16, 13, 10), "levels": [2, 3, 3, 4]},
    "tower": {"front": (22, 32), "depths": (28, 24, 20), "levels": [10, 12, 14, 16, 18, 22, 26, 30, 36]},
}


def make(poly, kind, rng):
    sp = SPEC[kind]
    lv = rng.choice(sp["levels"])
    b = {"poly": [[round(x, 2), round(z, 2)] for x, z in poly], "levels": lv, "height": level_height(kind, lv),
         "kind": "commercial" if kind == "shops" else "house", "name": "", "name_ar": "", "src": "gen", "gulf": kind}
    if kind != "coral":
        b["look"] = rng.choice(LOOKS[kind])
    return b


def in_real(p, rb, m=0.0):
    return rb[0] - m < p[0] < rb[2] + m and rb[1] - m < p[1] < rb[3] + m


def lots(streets, taken, cfg, rng, rb, room, real, skip=lambda p: False):
    built = []
    for s in streets:
        if len(built) >= room:
            break
        if s["kind"] in ("path", "steps", "track", "cycleway"):
            continue
        w = float(s["width"])
        wide = s["kind"] in ("primary", "secondary", "tertiary", "trunk")
        foot = s["kind"] in ("footway", "pedestrian")
        pts = s["pts"]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            dx, dz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dz)
            if ln < 10:
                continue
            ux, uz = dx / ln, dz / ln
            for side in (1, -1):
                nx, nz = -uz * side, ux * side
                t = 2.0 + rng.random() * 3.0
                while t < ln - 8.0 and len(built) < room:
                    mx, mz = a[0] + ux * t, a[1] + uz * t
                    if real != in_real((mx, mz), rb, -5.0) or (not real and skip((mx, mz))):
                        t += 8.0
                        continue
                    if not real and rng.random() < 0.06:
                        t += rng.uniform(15, 30)
                        continue
                    kind = kind_at((mx, mz), cfg, real, wide, rng)
                    sp = SPEC[kind]
                    front = min(rng.uniform(*sp["front"]), ln - 3.0 - t)
                    if front < sp["front"][0] * 0.75:
                        break
                    off = w / 2 + (0.6 if foot else SETBACK + 0.5)
                    placed = False
                    for depth in sp["depths"]:
                        p0 = (mx + nx * off, mz + nz * off)
                        p1 = (p0[0] + ux * front, p0[1] + uz * front)
                        p2 = (p1[0] + nx * depth, p1[1] + nz * depth)
                        p3 = (p0[0] + nx * depth, p0[1] + nz * depth)
                        poly = [p0, p1, p2, p3]
                        if taken.free(poly):
                            gap = rng.uniform(8, 16) if kind == "tower" else (0.4 if kind == "coral" else GAP)
                            taken.poly(grow_poly(poly, gap / 2 + 0.2))
                            built.append(make(poly, kind, rng))
                            placed = True
                            break
                    t += (front + (rng.uniform(8, 14) if kind == "tower" else 0.6)) if placed else 2.5
    return built


def fill_blocks(taken, cfg, rng, rb, room, ang, real=True, skip=None, dense=lambda p: False):
    """The real district's block insides: rows of lots with a sikka (lane) between each two rows,
    turned to the district's streets; the nearest the fighting area's middle first."""
    built = []
    tile = 60.0
    ca, sa = math.cos(ang), math.sin(ang)
    fx, fz = cfg["focus"]
    tiles = []
    x = rb[0]
    while x < rb[2]:
        z = rb[1]
        while z < rb[3]:
            tiles.append((x + tile / 2, z + tile / 2))
            z += tile
        x += tile
    tiles.sort(key=lambda m: (m[0] - fx) ** 2 + (m[1] - fz) ** 2)
    for mx, mz in tiles:
        if len(built) >= room:
            break
        if (skip and in_real((mx, mz), skip, tile / 2)) or dense((mx, mz)):
            continue
        kind = kind_at((mx, mz), cfg, real, False, rng)
        if kind == "shops":
            kind = "block"
        sp = SPEC[kind]
        deep = sp["depths"][1]
        u = -tile * 0.6
        while u < tile * 0.6 and len(built) < room:
            fr = rng.uniform(*sp["front"])
            v = -tile * 0.6
            while v < tile * 0.6 and len(built) < room:
                dp = rng.uniform(deep * 0.7, deep)
                p0 = (mx + ca * u - sa * v, mz + sa * u + ca * v)
                poly = [p0, (p0[0] + ca * fr, p0[1] + sa * fr), (p0[0] + ca * fr - sa * dp, p0[1] + sa * fr + ca * dp),
                        (p0[0] - sa * dp, p0[1] + ca * dp)]
                if all(in_real(p, rb, -EDGE) for p in poly) and taken.free(grow_poly(poly, 1.6)):
                    taken.poly(grow_poly(poly, 0.3))
                    if rng.random() > 0.1:
                        built.append(make(poly, kind, rng))
                v += dp + 3.2
            u += fr + (3.2 if rng.random() < 0.35 or kind != "coral" else 0.4)
    return built


def mosques(data, built):
    have = set()
    for b in data["buildings"] + built:
        if b["kind"] == "mosque":
            c = centre(b["poly"])
            have.add((math.floor(c[0] / MOSQUE_CELL), math.floor(c[1] / MOSQUE_CELL)))
    by_cell = {}
    for b in built:
        if b["kind"] != "house" or b["gulf"] not in ("block", "coral"):
            continue
        c = centre(b["poly"])
        key = (math.floor(c[0] / MOSQUE_CELL), math.floor(c[1] / MOSQUE_CELL))
        a = area(b["poly"])
        # (A plain, near-rectangular one: a mosque's hall, not a courtyard block bent round.)
        g = Polygon(b["poly"])
        if g.area < 0.88 * g.convex_hull.area:
            continue
        if 220 < a < 900 and (key not in by_cell or a > area(by_cell[key]["poly"])):
            by_cell[key] = b
    n = 0
    for key, b in sorted(by_cell.items()):
        if key in have:
            continue
        b["kind"] = "mosque"
        b["gulf"] = "mosque"
        b.pop("look", None)
        b["levels"] = 1
        b["height"] = 9.0
        n += 1
    return n


def main():
    city = sys.argv[1]
    cfg = CITIES[city]
    half = cfg["half"]
    if "--tile" in sys.argv:
        gulf_real.extract(city, half, sys.argv[sys.argv.index("--tile") + 1])
    if "--osm" in sys.argv:
        gulf_osm.cut(city, half, sys.argv[sys.argv.index("--osm") + 1])
    osm = gulf_osm.load(city)
    rng = random.Random(SEED + sum(map(ord, city)))
    data = json.loads((ROOT / f"data/maps/{city}.json").read_text())
    rb = real_box(data)
    fps = gulf_real.footprints(city)
    wet = gulf_real.water(city, half, fps)
    ang = street_angle(data)
    real_streets = json.loads(json.dumps(data["streets"]))
    # Microsoft's footprints round the district, and the streets along their gaps; where they
    # are missing (the footprints are thin in places), the grid and its blocks as before.
    near, near_streets = gulf_real.neighbour(city, half, rb, wet, rng, LOOKS)
    # OpenStreetMap's own streets and buildings next (tools/maps/gulf_osm.py: their names, the
    # mosques, the shops), then Microsoft's footprints where the map has none.
    osm_st = gulf_osm.streets(osm, half, rb, wet, real_streets + near_streets)
    roads = real_streets + near_streets + osm_st
    osm_b = gulf_osm.buildings(osm, half, data, rb, wet, near, rng, cfg["towers"], level_height, LOOKS, roads)
    ms = gulf_osm.uncrossed(gulf_real.buildings(city, half, fps, data, rb, wet, rng, cfg["towers"], level_height, LOOKS, near + osm_b), roads)
    for i in gulf_osm.with_shops(osm, ms):
        ms[i]["shops"] = 1
    fp = near + osm_b + ms
    dens = gulf_real.density(half, [b["poly"] for b in fp] + [b["poly"] for b in data["buildings"] if len(b["poly"]) >= 3])
    dense = lambda p: gulf_real.dense_at(dens, p)
    gap = near_streets + osm_st + gulf_real.gap_streets(half, fp + data["buildings"], wet, rb, real_streets, dens, near_streets + osm_st)
    # Grid streets stay off the water (a quay's width), the buildings, the real district and the
    # ground the footprints hold.
    block = Mask(half)
    for g in wet:
        block.poly(list(g.buffer(14).exterior.coords))
    for b in data["buildings"] + fp:
        block.poly(b["poly"])
        block.line(b["poly"] + [b["poly"][0]], 14.0)
    for s in gap:
        block.line(s["pts"], s["width"] + 30.0)
    block.poly([(rb[0] - 10, rb[1] - 10), (rb[2] + 10, rb[1] - 10), (rb[2] + 10, rb[3] + 10), (rb[0] - 10, rb[3] + 10)])
    grid = grid_streets(data, cfg, block, rng, ang, dense)
    gen_streets = gap + grid
    join_to_real(grid, real_streets)
    taken = Mask(half)
    for g in wet:
        taken.poly(list(g.buffer(8).exterior.coords))
    # (Kept 3.5 m off the real buildings: their doorways open onto that, and stay clear from the street.)
    for b in data["buildings"]:
        taken.poly(b["poly"])
        taken.line(b["poly"] + [b["poly"][0]], 2 * 3.5)
    for b in fp:
        taken.poly(grow_poly(b["poly"], GAP))
    for s in real_streets + gen_streets:
        foot = s["kind"] in ("footway", "pedestrian", "path", "steps")
        taken.line(s["pts"], float(s["width"]) + (1.0 if foot else 2 * SETBACK))
    room = cfg["max"]
    # The real district first (its own streets' gaps, then its blocks' insides), then the land
    # round it the footprints leave empty.
    built = lots(real_streets, taken, cfg, rng, rb, room, True)
    built += fill_blocks(taken, cfg, rng, rb, room - len(built), ang)
    inner = len(built)
    built += lots(real_streets + gen_streets, taken, cfg, rng, rb, room - len(built), False, dense)
    whole = (-half[0] + EDGE, -half[1] + EDGE, half[0] - EDGE, half[1] - EDGE)
    built += fill_blocks(taken, cfg, rng, whole, room - len(built), ang, False, rb, dense)
    built = fp + built
    nm = mosques(data, built)
    changed = {i: s["pts"] for i, s in enumerate(real_streets) if s["pts"] != data["streets"][i]["pts"]}
    out = {"size": [half[0] * 2, half[1] * 2], "focus": list(cfg["focus"]), "seed": SEED,
           # (Each edge cut to 40 m at most: CityMap._water_ring drops a ring whose closing line is long.)
           "water": [{"poly": [[round(x, 1), round(z, 1)] for x, z in list(g.segmentize(40.0).exterior.coords)[:-1]], "creek": True}
                     for g in wet],
           "street_corners": {str(i): p for i, p in changed.items()},
           "streets": gen_streets, "buildings": built,
           # The district's own buildings with a shop inside on OpenStreetMap (indices).
           "real_shops": gulf_osm.with_shops(osm, data["buildings"]),
           # The city round it out to gulf_real.RING m, for the skyline: [x, z, width, depth, angle, height].
           "far": gulf_real.far_ring(half, fps, wet, json.loads((ROOT / f"data/maps/{city}_skyline.json").read_text()))}
    path = ROOT / f"data/maps_grow/{city}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {}
    for b in built:
        kinds[b["gulf"]] = kinds.get(b["gulf"], 0) + 1
    print(f"{city} OpenStreetMap: {len(osm_st)} streets ({sum(1 for x in osm_st if x['name'] or x['name_ar'])} named), "
          f"{len(osm_b)} buildings ({sum(1 for b in osm_b if b['kind'] == 'mosque')} mosques, {sum(1 for b in built if b.get('shops'))} with shops), "
          f"{len(out['real_shops'])} of the district's own with shops; {len(ms)} Microsoft footprints")
    print(f"{city} grown: {len(built)} buildings ({len(fp)} footprints, {inner} inside the real district) {kinds}, "
          f"{nm} mosques, {len(gap)} gap streets + {len(grid)} grid streets, {len(changed)} real streets joined, "
          f"{len(wet)} waters ({sum(len(g.exterior.coords) for g in wet)} points), grid {math.degrees(ang):.0f} deg; "
          f"{len(out['far'])} far boxes; {path.relative_to(ROOT)} {path.stat().st_size // 1024} KB")
    if "--plan" in sys.argv:
        plan(cfg, data, real_streets, gen_streets, built, wet, sys.argv[sys.argv.index("--plan") + 1])


def plan(cfg, data, real_streets, gen_streets, built, wet, path):
    half = cfg["half"]
    S = 1200 / (2 * max(half))
    img = Image.new("RGB", (int(2 * half[0] * S), int(2 * half[1] * S)), (235, 225, 205))
    g = ImageDraw.Draw(img)
    P = lambda p: ((p[0] + half[0]) * S, (p[1] + half[1]) * S)
    for w in wet:
        g.polygon([P(p) for p in w.exterior.coords], fill=(90, 150, 200))
    fx, fz = cfg["focus"]
    for s in real_streets:
        g.line([P(p) for p in s["pts"]], fill=(90, 90, 90), width=max(1, int(s["width"] * S)))
    for s in gen_streets:
        g.line([P(p) for p in s["pts"]], fill=(130, 130, 150), width=max(1, int(s["width"] * S)))
    for b in data["buildings"]:
        g.polygon([P(p) for p in b["poly"]], fill=(120, 70, 40))
    col = {"coral": (225, 190, 120), "block": (205, 140, 70), "shops": (80, 120, 200), "tower": (150, 60, 160), "mosque": (40, 160, 90)}
    for b in built:
        g.polygon([P(p) for p in b["poly"]], fill=col[b["gulf"]])
    g.rectangle([P((fx - PLAY, fz - PLAY)), P((fx + PLAY, fz + PLAY))], outline=(220, 0, 0), width=2)
    rb = real_box(data)
    g.rectangle([P((rb[0], rb[1])), P((rb[2], rb[3]))], outline=(0, 0, 0), width=1)
    img.save(path)


if __name__ == "__main__":
    main()
