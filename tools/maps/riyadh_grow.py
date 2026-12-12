#!/usr/bin/env python3
"""Grows Riyadh's district (data/maps/riyadh.json, Al-Dirah from OpenStreetMap) into a bigger city:

    python3 -I tools/maps/riyadh_grow.py [--plan out.png]

writes data/maps_grow/riyadh.json: the district's new size, the fighting area's middle (kept where
it was: the real heart, Al Masmak and the lanes round it, stays as the map has it), and generated
streets and buildings (src "gen") for the land round it, which CityMap.load_data adds to the
district's own (see scenes/maps/styles/riyadh_city.gd). Nothing is generated inside the fighting
area; outside it:
  - Riyadh's street grid (north-south avenues about every 120 m, east-west streets about every
    60 m, every fourth of each a wide commercial street) on the land past the real map, cut where
    it meets a real building and joined to the real streets where it crosses them;
  - along every street, real and new: Najdi houses of one or two storeys near the old town (the
    real district's own bounds), villas and three or four storey blocks further out, rows of
    shops on the wide streets, and a mosque in each 250 m square that has none.
Chosen by a fixed seed: the same file every run. The real streets crossed get a corner at the
crossing (so the waypoint graph links them).
"""
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "data/maps/riyadh.json"
OUT = ROOT / "data/maps_grow/riyadh.json"
SEED = 1446
# The grown district: about twice the real one each way (the lead's safe limit).
HALF = (900.0, 850.0)
# The fighting area as the game works it out for the real district (CityMap._densest_square:
# (-35.35, -174.55), half 180): nothing generated in it, nor within KEEP_OFF of it.
FOCUS = (-35.35, -174.55)
PLAY = 180.0
KEEP_OFF = 25.0
CELL = 1.0
GRID_X = 120.0
GRID_Z = 60.0
STREET_W = 8.5
AVENUE_W = 16.0
SETBACK = 2.0
GAP = 3.0
MOSQUE_CELL = 320.0
# How much of a lot's street is old mud houses: most by the real old town (the fighting area), fewer
# going out (Riyadh's newer quarters ring Al-Dirah), so the blocks seen from the fighting area mix
# old and new. (share by the fighting area's edge, share far out, metres between)
OLD_SHARE = (0.6, 0.08, 280.0)


def old_share(x, z):
    d = math.hypot(max(abs(x - FOCUS[0]) - PLAY, 0.0), max(abs(z - FOCUS[1]) - PLAY, 0.0))
    t = min(max((d - 30.0) / OLD_SHARE[2], 0.0), 1.0)
    return OLD_SHARE[0] + (OLD_SHARE[1] - OLD_SHARE[0]) * t
EDGE = 12.0


def level_height(levels):
    return round(0.8 + 3.4 * levels, 1)


class Mask:
    """The ground at 1 m: what is taken (buildings, streets, the fighting area) by PIL drawing."""

    def __init__(self):
        self.w = int(2 * HALF[0] / CELL)
        self.h = int(2 * HALF[1] / CELL)
        self.img = Image.new("L", (self.w, self.h), 0)
        self.draw = ImageDraw.Draw(self.img)
        self.arr = None

    def px(self, p):
        return ((p[0] + HALF[0]) / CELL, (p[1] + HALF[1]) / CELL)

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

    def free(self, pts):
        """True when the polygon covers no taken cell and lies inside the grown district."""
        for x, z in pts:
            if abs(x) > HALF[0] - EDGE or abs(z) > HALF[1] - EDGE:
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
    """A rectangle (four corners, either winding) pushed out by d on every side."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    out = []
    for x, z in pts:
        vx, vz = x - cx, z - cz
        n = math.hypot(vx, vz) or 1.0
        # (A corner of a rectangle: out along both edges is out sqrt(2) along the diagonal.)
        out.append((x + vx / n * d * 1.4142, z + vz / n * d * 1.4142))
    return out


def seg_intersect(a, b, c, d):
    """Where segments ab and cd cross, or None."""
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


def in_play(p, extra=0.0):
    return abs(p[0] - FOCUS[0]) < PLAY + KEEP_OFF + extra and abs(p[1] - FOCUS[1]) < PLAY + KEEP_OFF + extra


def real_bounds(data):
    xs = [p[0] for b in data["buildings"] for p in b["poly"]]
    zs = [p[1] for b in data["buildings"] for p in b["poly"]]
    return min(xs), min(zs), max(xs), max(zs)


def grid_streets(data, rng):
    """Riyadh's grid on the land past the real map, cut at real buildings, joined to real streets."""
    block = Mask()
    for b in data["buildings"]:
        block.poly(grow_poly(b["poly"], 0) if len(b["poly"]) == 4 else b["poly"])
    for w in data.get("walls", []):
        block.line(w["pts"], 4.0)
    # The old town's lanes (the real map's dense part, the north-west quarter of the real
    # district) keep their own maze: no grid through them.
    for b in data["buildings"]:
        block.line(b["poly"] + [b["poly"][0]], 16.0)
    fx, fz = FOCUS
    k = PLAY + KEEP_OFF
    block.poly([(fx - k, fz - k), (fx + k, fz - k), (fx + k, fz + k), (fx - k, fz + k)])
    near_real = Mask()
    for s in data["streets"]:
        near_real.line(s["pts"], float(s["width"]) + 14.0)
    arr = block.array()
    real = near_real.array()
    # Not a perfect chessboard: each line a little off its place, and now and then one left out
    # (a longer block, or a big plot), never an avenue.
    xs = [round(GRID_X * i + (rng.uniform(-14, 14) if i % 4 else 0.0), 1) for i in range(-int(HALF[0] // GRID_X), int(HALF[0] // GRID_X) + 1)]
    zs = [round(GRID_Z * i + (rng.uniform(-9, 9) if i % 4 else 0.0), 1) for i in range(-int(HALF[1] // GRID_Z), int(HALF[1] // GRID_Z) + 1)]
    lines = []
    for i, x in enumerate(xs):
        if i % 4 == 0 or rng.random() > 0.12:
            lines.append(("x", x, i - int(HALF[0] // GRID_X)))
    for i, z in enumerate(zs):
        if i % 4 == 0 or rng.random() > 0.18:
            lines.append(("z", z, i - int(HALF[1] // GRID_Z)))
    out = []
    for axis, v, i in lines:
        wide = i % 4 == 0
        width = AVENUE_W if wide else STREET_W
        lim = HALF[1] if axis == "x" else HALF[0]
        lim -= EDGE + 4.0
        steps = np.arange(-lim, lim + 0.5, 1.0)
        runs = []
        cur = []
        for t in steps:
            p = (v, t) if axis == "x" else (t, v)
            cx, cz = int((p[0] + HALF[0]) / CELL), int((p[1] + HALF[1]) / CELL)
            # (The street's own width clear of buildings, not only its middle line.)
            r = int(width / 2 + 3)
            if axis == "x":
                bad = np.any(arr[cz, max(0, cx - r):cx + r + 1])
                along_real = np.all(real[cz, max(0, cx - r):cx + r + 1] > 0)
            else:
                bad = np.any(arr[max(0, cz - r):cz + r + 1, cx])
                along_real = np.all(real[max(0, cz - r):cz + r + 1, cx] > 0)
            if bad:
                if cur:
                    runs.append(cur)
                cur = []
            else:
                cur.append((t, along_real))
        if cur:
            runs.append(cur)
        for run in runs:
            # Runs lying along a real street (beside it the whole way) are left out: a second
            # street beside the first.
            share = sum(1 for _, a in run if a) / len(run)
            if len(run) < 40 or share > 0.6:
                continue
            t0, t1 = run[0][0], run[-1][0]
            # Corners at every grid crossing on the way (shared nodes), the ends exact.
            cross = xs if axis == "z" else zs
            ts = [t0] + [c for c in cross if t0 + 1.0 < c < t1 - 1.0] + [t1]
            pts = [((v, t) if axis == "x" else (t, v)) for t in ts]
            out.append({"pts": [[round(a, 2), round(b, 2)] for a, b in pts], "width": width,
                        "kind": "secondary" if wide else "residential", "name": "", "name_ar": "", "src": "gen"})
    return out


def join_to_real(gen, real_streets):
    """Where a new street crosses or ends within reach of a real one: a shared corner there."""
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
        # Ends near a real street (stopped short of it by a building's or a crossing's margin):
        # carried on to it when it is close and nothing is in the way of so short a stretch.
        g["pts"] = [[p[0], p[1]] for p in dedupe(new)]
    for s in real_streets:
        adds = s.pop("_add", [])
        if not adds:
            continue
        pts = [list(p) for p in s["pts"]]
        for j, u, q in sorted(adds, key=lambda x: (x[0], x[1]), reverse=True):
            pts.insert(j + 1, q)
        s["pts"] = [list(p) for p in dedupe([tuple(p) for p in pts])]


def dedupe(pts):
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.5:
            out.append(p)
    return out


def lots(data, streets, taken, rng, rb):
    """Buildings along the streets, both sides, until the frontage is used."""
    built = []
    for s in streets:
        if s["kind"] in ("footway", "path", "steps", "track", "pedestrian"):
            continue
        w = float(s["width"])
        wide = s["kind"] in ("primary", "secondary", "tertiary", "primary_link", "trunk")
        pts = s["pts"]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            dx, dz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dz)
            if ln < 12:
                continue
            ux, uz = dx / ln, dz / ln
            for side in (1, -1):
                nx, nz = -uz * side, ux * side
                t = 4.0 + rng.random() * 4.0
                while t < ln - 8.0:
                    mx, mz = a[0] + ux * t, a[1] + uz * t
                    if in_play((mx, mz), 20.0):
                        t += 10.0
                        continue
                    # Now and then an empty plot (sand, a car park: open ground between the blocks).
                    if rng.random() < 0.07:
                        t += rng.uniform(15, 30)
                        continue
                    # The old town: round the real district's dense lanes (its north-west), not the
                    # whole of the real map (its east and south are modern Riyadh already).
                    is_old = rng.random() < old_share(mx, mz)
                    if wide and rng.random() < 0.55:
                        kind, front, depths, levels = "commercial", rng.uniform(22, 40), (14, 11), rng.choice([2, 2, 3])
                    elif is_old:
                        kind, front, depths, levels = "house", rng.uniform(9, 16), (16, 13, 10), rng.choice([1, 2, 2, 2])
                    elif rng.random() < 0.35:
                        kind, front, depths, levels = "house", rng.uniform(16, 26), (24, 20, 16), rng.choice([3, 3, 4])
                    else:
                        kind, front, depths, levels = "house", rng.uniform(14, 22), (22, 18, 14), 2
                    front = min(front, ln - 4.0 - t)
                    if front < 8.0:
                        break
                    off = w / 2 + SETBACK + 1.5
                    placed = False
                    for depth in depths:
                        p0 = (mx + nx * off, mz + nz * off)
                        p1 = (p0[0] + ux * front, p0[1] + uz * front)
                        p2 = (p1[0] + nx * depth, p1[1] + nz * depth)
                        p3 = (p0[0] + nx * depth, p0[1] + nz * depth)
                        poly = [p0, p1, p2, p3]
                        if taken.free(poly):
                            taken.poly(grow_poly(poly, GAP / 2 + 0.2))
                            for part, lv, look in split(poly, kind, levels, is_old, rng):
                                built.append({"poly": [[round(x, 2), round(z, 2)] for x, z in part], "levels": lv,
                                              "height": level_height(lv), "kind": kind, "name": "", "name_ar": "", "src": "gen", "look": look})
                            placed = True
                            break
                    t += (front + GAP) if placed else 6.0
    return built


def look_of(kind, levels, is_old, rng):
    """The wall finish: the old town mud plaster; further out modern Riyadh's cream and white
    plaster villas, limestone-clad blocks and shop rows."""
    r = rng.random()
    if is_old:
        return "mud" if r < 0.85 else "cream"
    if kind == "commercial":
        return "stone" if r < 0.6 else "cream"
    if levels >= 3:
        return "stone" if r < 0.45 else ("cream" if r < 0.85 else "white")
    return "cream" if r < 0.5 else ("white" if r < 0.75 else "mud")


def split(poly, kind, levels, is_old, rng):
    """A shop row in two to four shops of their own height and finish (one long block of the same
    height read as a barracks); anything else whole."""
    if kind != "commercial":
        return [(poly, levels, look_of(kind, levels, is_old, rng))]
    p0, p1, p2, p3 = poly
    front = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    n = max(1, min(4, int(front // 9)))
    cuts = sorted(rng.uniform(0.2, 0.8) for _ in range(n - 1)) if n > 1 else []
    # (Kept at least 6 m wide each: evenly spaced, nudged a little.)
    cuts = [(i + 1) / n + (c - 0.5) * 0.25 / n for i, c in enumerate(cuts)]
    ts = [0.0] + cuts + [1.0]
    out = []
    for i in range(len(ts) - 1):
        a, b = ts[i], ts[i + 1]
        q0 = (p0[0] + (p1[0] - p0[0]) * a, p0[1] + (p1[1] - p0[1]) * a)
        q1 = (p0[0] + (p1[0] - p0[0]) * b, p0[1] + (p1[1] - p0[1]) * b)
        q3 = (p3[0] + (p2[0] - p3[0]) * a, p3[1] + (p2[1] - p3[1]) * a)
        q2 = (p3[0] + (p2[0] - p3[0]) * b, p3[1] + (p2[1] - p3[1]) * b)
        lv = max(1, min(4, levels + rng.choice([-1, 0, 0, 1])))
        out.append(([q0, q1, q2, q3], lv, look_of(kind, lv, is_old, rng)))
    return out


def mosques(data, built, rng):
    """A mosque in every MOSQUE_CELL square that has a good-sized new building and no mosque yet."""
    have = set()
    for b in data["buildings"] + built:
        if b["kind"] == "mosque":
            c = centre(b["poly"])
            have.add((math.floor(c[0] / MOSQUE_CELL), math.floor(c[1] / MOSQUE_CELL)))
    by_cell = {}
    for b in built:
        if b["kind"] != "house":
            continue
        c = centre(b["poly"])
        key = (math.floor(c[0] / MOSQUE_CELL), math.floor(c[1] / MOSQUE_CELL))
        a = area(b["poly"])
        if a > 250 and (key not in by_cell or a > area(by_cell[key]["poly"])):
            by_cell[key] = b
    n = 0
    for key, b in sorted(by_cell.items()):
        if key in have:
            continue
        b["kind"] = "mosque"
        b.pop("look", None)
        b["levels"] = 1
        b["height"] = 9.0
        n += 1
    return n


def centre(poly):
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def area(poly):
    s = 0.0
    for i in range(len(poly)):
        x0, z0 = poly[i]
        x1, z1 = poly[(i + 1) % len(poly)]
        s += x0 * z1 - x1 * z0
    return abs(s) / 2


def main():
    rng = random.Random(SEED)
    data = json.loads(SRC.read_text())
    rb = real_bounds(data)
    gen_streets = grid_streets(data, rng)
    real_streets = json.loads(json.dumps(data["streets"]))
    join_to_real(gen_streets, real_streets)
    taken = Mask()
    for b in data["buildings"]:
        taken.poly(b["poly"])
        taken.line(b["poly"] + [b["poly"][0]], 2 * GAP)
    for s in real_streets + gen_streets:
        taken.line(s["pts"], float(s["width"]) + 2 * SETBACK)
    for w in data.get("walls", []):
        taken.line(w["pts"], 4.0)
    fx, fz = FOCUS
    k = PLAY + KEEP_OFF
    taken.poly([(fx - k, fz - k), (fx + k, fz - k), (fx + k, fz + k), (fx - k, fz + k)])
    # The real streets first (their frontage is the old town's), then the new.
    built = lots(data, real_streets, taken, rng, rb) + lots(data, gen_streets, taken, rng, rb)
    nm = mosques(data, built, rng)
    # The real streets that gained a corner are written whole (replacing the real one by index).
    changed = {i: s["pts"] for i, s in enumerate(real_streets) if s["pts"] != data["streets"][i]["pts"]}
    out = {"size": [HALF[0] * 2, HALF[1] * 2], "focus": [FOCUS[0], FOCUS[1]], "seed": SEED,
           "street_corners": {str(i): p for i, p in changed.items()},
           "streets": gen_streets, "buildings": built}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {}
    for b in built:
        kinds[b["kind"]] = kinds.get(b["kind"], 0) + 1
    print(f"riyadh grown: {len(built)} buildings {kinds}, {nm} mosques, {len(gen_streets)} streets, "
          f"{len(changed)} real streets joined; {OUT.relative_to(ROOT)} {OUT.stat().st_size // 1024} KB")
    if "--plan" in sys.argv:
        plan(data, real_streets, gen_streets, built, sys.argv[sys.argv.index("--plan") + 1])


def plan(data, real_streets, gen_streets, built, path):
    S = 1000 / (2 * max(HALF))
    img = Image.new("RGB", (int(2 * HALF[0] * S), int(2 * HALF[1] * S)), (235, 225, 205))
    g = ImageDraw.Draw(img)
    P = lambda p: ((p[0] + HALF[0]) * S, (p[1] + HALF[1]) * S)
    fx, fz = FOCUS
    g.rectangle([P((fx - PLAY, fz - PLAY)), P((fx + PLAY, fz + PLAY))], outline=(220, 0, 0), width=2)
    for s in real_streets:
        g.line([P(p) for p in s["pts"]], fill=(90, 90, 90), width=max(1, int(s["width"] * S)))
    for s in gen_streets:
        g.line([P(p) for p in s["pts"]], fill=(130, 130, 150), width=max(1, int(s["width"] * S)))
    for b in data["buildings"]:
        g.polygon([P(p) for p in b["poly"]], fill=(120, 70, 40))
    col = {"house": (205, 140, 70), "commercial": (80, 120, 200), "mosque": (40, 160, 90)}
    for b in built:
        g.polygon([P(p) for p in b["poly"]], fill=col[b["kind"]])
    img.save(path)


if __name__ == "__main__":
    main()
