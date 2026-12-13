#!/usr/bin/env python3
"""The open lots round Al-Dirah dressed as Riyadh's vacant lots are (riyadh_city.gd draws them):
patches of packed, stony ground where cars stand, tyre tracks across the sand from the street,
heaps of broken block and concrete; outside the fighting area also a low block wall round the lot
(a gap for the gate) and a pickup or two parked on it.

    python3 tools/maps/riyadh_lots.py

adds "lots" to data/maps_grow/riyadh.json (riyadh_real.py calls add() as it writes the file).
Inside the fighting area only what lies flat (no collision there: nothing to hide behind that is
not solid); heaps there stay under RUBBLE_LOW.
"""
import gzip
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import riyadh_grow as G  # noqa: E402

RES = 2.0
SEED = 1453
# A lot: open ground at least CLEAR from any building, street or wall, LOT_MIN square metres of it.
CLEAR = 4.0
LOT_MIN = 1200.0
# Only round the fighting area (seen from the plane as it drops): its edge and this much past it.
REACH = 260.0
PLAY_HALF = 400.0
RUBBLE_LOW = 0.28
# The real map's squares and parks (left as they are) and car parks (tracks and packed ground, no
# rubble, no wall): riyadh_osm.py.
OSM = Path(__file__).resolve().parent / "data" / "riyadh_osm.json.gz"
WALL_INSET = 2.5
GATE = 6
PICKUP_GAP = 7.0  # metres between two pickups parked on one lot.0


class Grid:
    def __init__(self):
        self.w = int(2 * G.HALF[0] / RES)
        self.h = int(2 * G.HALF[1] / RES)
        self.img = Image.new("L", (self.w, self.h), 0)
        self.draw = ImageDraw.Draw(self.img)

    def px(self, p):
        return ((p[0] + G.HALF[0]) / RES, (p[1] + G.HALF[1]) / RES)

    def xz(self, c, r):
        return ((c + 0.5) * RES - G.HALF[0], (r + 0.5) * RES - G.HALF[1])

    def poly(self, pts, grow=0.0):
        self.draw.polygon([self.px(p) for p in pts], fill=255)
        if grow > 0.0:
            self.line(list(pts) + [pts[0]], grow * 2.0)

    def line(self, pts, width):
        q = [self.px(p) for p in pts]
        self.draw.line(q, fill=255, width=max(1, int(round(width / RES))))
        r = width / RES / 2
        for x, y in q:
            self.draw.ellipse([x - r, y - r, x + r, y + r], fill=255)


def depth_of(free):
    depth = np.zeros(free.shape, np.int32)
    cur = free.copy()
    k = 0
    while cur.any() and k < 30:
        k += 1
        depth[cur] = k
        nxt = cur.copy()
        nxt[1:, :] &= cur[:-1, :]
        nxt[:-1, :] &= cur[1:, :]
        nxt[:, 1:] &= cur[:, :-1]
        nxt[:, :-1] &= cur[:, 1:]
        cur = nxt
    return depth


def components(mask):
    """4-connected groups of True cells: a list of (rows, cols) arrays."""
    seen = np.zeros(mask.shape, bool)
    out = []
    h, w = mask.shape
    for r0, c0 in zip(*np.nonzero(mask)):
        if seen[r0, c0]:
            continue
        stack = [(r0, c0)]
        seen[r0, c0] = True
        cells = []
        while stack:
            r, c = stack.pop()
            cells.append((r, c))
            for rr, cc in ((r + 1, c), (r - 1, c), (r, c + 1), (r, c - 1)):
                if 0 <= rr < h and 0 <= cc < w and mask[rr, cc] and not seen[rr, cc]:
                    seen[rr, cc] = True
                    stack.append((rr, cc))
        out.append(np.array(cells))
    return out


def chaikin(pts, n=2):
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        out.append(pts[-1])
        pts = out
    return pts


def r2(v):
    return round(v, 2)


def add(grown, data):
    rng = random.Random(SEED)
    fx, fz = grown["focus"]
    grid = Grid()
    for b in data["buildings"] + grown["buildings"]:
        grid.poly(b["poly"], CLEAR)
    for s in data["streets"] + grown["streets"]:
        grid.line(s["pts"], float(s["width"]) + CLEAR * 2.0)
    for w in data.get("walls", []):
        grid.line(w["pts"], 2.0 + CLEAR * 2.0)
    park = Grid()
    with gzip.open(OSM, "rt", encoding="utf-8") as f:
        for o in json.load(f).get("open", []):
            if o["kind"] == "square":
                grid.poly(o["poly"], CLEAR)
            else:
                park.poly(o["poly"], 2.0)
    parked = np.asarray(park.img) > 0
    free = np.asarray(grid.img) == 0
    e = int(G.EDGE / RES) + 2
    free[:e, :] = free[-e:, :] = False
    free[:, :e] = free[:, -e:] = False
    depth = depth_of(free)

    def in_play(x, z, extra=0.0):
        return abs(x - fx) < PLAY_HALF + extra and abs(z - fz) < PLAY_HALF + extra

    def ok(x, z, d=1):
        c, r = int((x + G.HALF[0]) / RES), int((z + G.HALF[1]) / RES)
        return 0 <= r < depth.shape[0] and 0 <= c < depth.shape[1] and depth[r, c] >= d

    patches, tracks, rubble, walls, pickups = [], [], [], [], []
    lots = 0
    for cells in components(free):
        a = len(cells) * RES * RES
        if a < LOT_MIN:
            continue
        xs = (cells[:, 1] + 0.5) * RES - G.HALF[0]
        zs = (cells[:, 0] + 0.5) * RES - G.HALF[1]
        cx, cz = float(xs.mean()), float(zs.mean())
        if not in_play(cx, cz, REACH):
            continue
        lots += 1
        fought = in_play(cx, cz, 6.0)
        car_park = parked[cells[:, 0], cells[:, 1]].mean() > 0.5
        d = depth[cells[:, 0], cells[:, 1]]
        deep = cells[d >= 3]
        if len(deep) == 0:
            continue

        def pick(min_d):
            ok_cells = cells[d >= min_d]
            if len(ok_cells) == 0:
                return None
            r, c = ok_cells[rng.randrange(len(ok_cells))]
            x, z = grid.xz(c, r)
            return x + rng.uniform(-0.8, 0.8), z + rng.uniform(-0.8, 0.8), int(depth[r, c])

        # Packed ground where cars stand: a few stony patches.
        for _ in range(max(2, min(10, int(a / 1000)))):
            p = pick(4)
            if p is None:
                break
            x, z, dd = p
            rad = min(dd * RES - 1.5, rng.uniform(8.0, 20.0))
            if rad < 4.0:
                continue
            stretch = rng.uniform(0.55, 1.0)
            turn = rng.uniform(0.0, math.pi)
            ring = []
            for k in range(11):
                t = k / 11 * math.tau
                q = rad * rng.uniform(0.72, 1.0)
                lx, lz = math.cos(t) * q, math.sin(t) * q * stretch
                ring.append([r2(x + lx * math.cos(turn) - lz * math.sin(turn)), r2(z + lx * math.sin(turn) + lz * math.cos(turn))])
            patches.append(ring)
        # Tyre tracks in from the lot's edge (its shallowest cells: by the street).
        edge = cells[d <= 1]
        for _ in range(max(2, min(7, int(a / 1500)))):
            if len(edge) == 0:
                break
            r, c = edge[rng.randrange(len(edge))]
            start = grid.xz(c, r)
            way = [start]
            for _ in range(2):
                p = pick(3)
                if p:
                    way.append((p[0], p[1]))
            if len(way) < 2:
                continue
            way = chaikin(way, 3)
            if all(ok(x, z) for x, z in way[1:]):
                tracks.append([[r2(x), r2(z)] for x, z in way])
        # Heaps of broken block and concrete (not on a car park).
        for _ in range(0 if car_park else max(2, min(8, int(a / 1500)))):
            p = pick(3)
            if p is None:
                break
            x, z, _ = p
            low = fought
            for _ in range(rng.randint(10, 18)):
                ang, dist = rng.uniform(0, math.tau), rng.uniform(0.0, 2.6)
                sx, sz = (rng.uniform(0.3, 0.9), rng.uniform(0.25, 0.7)) if low else (rng.uniform(0.4, 1.2), rng.uniform(0.35, 1.0))
                sy = rng.uniform(0.12, RUBBLE_LOW) if low else rng.uniform(0.2, 0.75)
                rubble.append([r2(x + math.cos(ang) * dist), r2(z + math.sin(ang) * dist), r2(sx), r2(sy), r2(sz),
                               r2(rng.uniform(0, math.pi)), rng.randrange(4)])
        if fought:
            continue
        # Outside the fighting area: a low block wall round the lot, a gap for its gate, and a
        # pickup or two parked inside.
        x0, x1 = float(xs.min()) + WALL_INSET, float(xs.max()) - WALL_INSET
        z0, z1 = float(zs.min()) + WALL_INSET, float(zs.max()) - WALL_INSET
        if x1 - x0 > 16.0 and z1 - z0 > 16.0 and not car_park:
            sides = [((x0, z0), (x1, z0)), ((x1, z0), (x1, z1)), ((x1, z1), (x0, z1)), ((x0, z1), (x0, z0))]
            gate = rng.randrange(4)
            for i, (p0, p1) in enumerate(sides):
                n = max(1, int(math.dist(p0, p1) / 2.0))
                pts = [(p0[0] + (p1[0] - p0[0]) * k / n, p0[1] + (p1[1] - p0[1]) * k / n) for k in range(n + 1)]
                run = []
                for k, q in enumerate(pts):
                    mid = abs(k / n - 0.5) * math.dist(p0, p1) < GATE / 2.0
                    if ok(q[0], q[1]) and not (i == gate and mid):
                        run.append(q)
                    else:
                        if len(run) >= 2:
                            walls.append([r2(run[0][0]), r2(run[0][1]), r2(run[-1][0]), r2(run[-1][1])])
                        run = []
                if len(run) >= 2:
                    walls.append([r2(run[0][0]), r2(run[0][1]), r2(run[-1][0]), r2(run[-1][1])])
        here = []
        for _ in range(rng.choice([4, 5, 6, 7] if car_park else [1, 2, 2, 3])):
            for _try in range(12):
                p = pick(4)
                if p and all(math.dist(p, q) >= PICKUP_GAP for q in here):
                    here.append(p)
                    pickups.append([r2(p[0]), r2(p[1]), r2(rng.uniform(0, math.tau))])
                    break
    grown["lots"] = {"patches": patches, "tracks": tracks, "rubble": rubble, "walls": walls, "pickups": pickups}
    return lots


def main():
    data = json.loads(G.SRC.read_text())
    grown = json.loads(G.OUT.read_text())
    n = add(grown, data)
    G.OUT.write_text(json.dumps(grown, ensure_ascii=False, separators=(",", ":")))
    lt = grown["lots"]
    print(f"riyadh lots: {n} lots, {len(lt['patches'])} patches, {len(lt['tracks'])} tracks, "
          f"{len(lt['rubble'])} rubble pieces, {len(lt['walls'])} wall runs, {len(lt['pickups'])} pickups")


if __name__ == "__main__":
    main()
