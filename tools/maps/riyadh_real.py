#!/usr/bin/env python3
"""Grows Riyadh's district from the real city round it (the owner, Dec 12: landing in a city should
feel like the real place):

    python3 -I tools/maps/riyadh_real.py [--plan out.png]

writes data/maps_grow/riyadh.json, the same file (and form) riyadh_grow.py writes, but the land round
Al-Dirah is the real one: the buildings are Microsoft's footprints of Riyadh
(tools/maps/data/riyadh_footprints.json.gz, cut by riyadh_footprints.py; ODbL 1.0) and the streets
run where the real ones do, found as the open ground between those buildings (its middle line,
as wide as the gap). Only what the real map (OpenStreetMap) does not have already, and nothing in
the fighting area's middle (riyadh_grow.FOCUS, PLAY + KEEP_OFF), which stays as the real map has it.

The footprints come without heights or uses, so those are chosen the way riyadh_grow.py chooses
them: by the old town (mud houses of one or two storeys, near Al-Dirah's dense lanes) or modern
Riyadh further out (plaster villas, three or four storey blocks), shops along the wide streets, a
mosque in each square that has none. A footprint the machine traced as one block over a whole
row of houses (old Riyadh's houses wall to wall) is cut back into houses about 10-18 m across.
Fixed seed: the same file every run.
"""
import gzip
import json
import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import riyadh_grow as G  # noqa: E402
import riyadh_lots  # noqa: E402

ROOT = G.ROOT
FOOTPRINTS = ROOT / "tools/maps/data/riyadh_footprints.json.gz"
SEED = 1447
# The streets are found on a 2 m grid.
RES = 2.0
# A gap narrower than this between buildings is a passage, not a street.
LANE_MIN = 5.0
STREET_MAX = 16.0
# Further than this from any building is open ground.
OPEN = 30.0
# Wide enough for shops along it.
SHOP_STREET = 12.0
# A footprint bigger than this and not a plain rectangle is houses traced as one.
ROW_AREA = 420.0
HOUSE = (10.0, 18.0)
PIECE_MIN = 28.0
SHRINK = 0.2
# Streets shorter than this that end in nothing are cut off (the skeleton's whiskers).
SPUR = 26.0
# How far a new street's end may be carried on to meet a real one.
REACH_REAL = 14.0
# The real streets round the district (OpenStreetMap, riyadh_osm.py), their names kept; only the
# runs RUN_MIN long or more outside the real district and its streets.
OSM = Path(__file__).resolve().parent / "data" / "riyadh_osm.json.gz"
RUN_MIN = 12.0
# A house the real street map runs through (the footprints and the street map a few metres apart):
# left out when the street's carriageway covers more than this of it.
OSM_OVER = 0.08
# (Measured on the street less this much each side: the kerb and pavement a house may stand to.)
OSM_MARGIN = 1.5
# The footprints (traced from imagery) sit this far from the street map here: moved onto it (the
# shift that leaves the fewest street points inside a footprint, 24% to 17%).
FOOT_SHIFT = (0.0, 3.0)


def area(poly):
    return G.area(poly)


def signed_area(poly):
    s = 0.0
    for i in range(len(poly)):
        x0, z0 = poly[i]
        x1, z1 = poly[(i + 1) % len(poly)]
        s += x0 * z1 - x1 * z0
    return s / 2


def main_axis(poly):
    """The direction of the polygon's longest edge (its houses' rows run along it)."""
    best, ang = -1.0, 0.0
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        ln = math.hypot(b[0] - a[0], b[1] - a[1])
        if ln > best:
            best, ang = ln, math.atan2(b[1] - a[1], b[0] - a[0])
    return ang


def rect_fill(poly, ang):
    """How much of its box (turned along `ang`) the polygon fills: 1 for a rectangle."""
    c, s = math.cos(-ang), math.sin(-ang)
    r = [(x * c - z * s, x * s + z * c) for x, z in poly]
    xs = [p[0] for p in r]
    zs = [p[1] for p in r]
    box = (max(xs) - min(xs)) * (max(zs) - min(zs))
    return area(poly) / box if box > 0 else 0.0


def clip(poly, a, b, c, d):
    """Sutherland-Hodgman: the polygon cut to the convex quad a-b-c-d (any winding)."""
    quad = [a, b, c, d]
    if signed_area(quad) < 0:
        quad.reverse()
    out = list(poly)
    for i in range(4):
        p, q = quad[i], quad[(i + 1) % 4]
        if not out:
            break
        inside = lambda v: (q[0] - p[0]) * (v[1] - p[1]) - (q[1] - p[1]) * (v[0] - p[0]) >= 0
        src, out = out, []
        for j in range(len(src)):
            cur, prev = src[j], src[j - 1]
            if inside(cur):
                if not inside(prev):
                    out.append(cross(prev, cur, p, q))
                out.append(cur)
            elif inside(prev):
                out.append(cross(prev, cur, p, q))
    return out


def cross(a, b, p, q):
    r = (b[0] - a[0], b[1] - a[1])
    s = (q[0] - p[0], q[1] - p[1])
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-12:
        return b
    t = ((p[0] - a[0]) * s[1] - (p[1] - a[1]) * s[0]) / den
    return (a[0] + r[0] * t, a[1] + r[1] * t)


def shrink(poly, d):
    """Pulled in by about d towards its middle (a hair of air between neighbours' walls)."""
    cx, cz = G.centre(poly)
    out = []
    for x, z in poly:
        vx, vz = cx - x, cz - z
        n = math.hypot(vx, vz) or 1.0
        out.append((x + vx / n * d, z + vz / n * d))
    return out


def tidy(poly):
    out = []
    for p in poly:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.4:
            out.append(p)
    if len(out) > 2 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= 0.4:
        out.pop()
    return out


def pieces(poly, rng):
    """One footprint as buildings: whole when it is one building, else cut into houses."""
    a = area(poly)
    ang = main_axis(poly)
    fill = rect_fill(poly, ang)
    ux, uz = math.cos(ang), math.sin(ang)
    vx, vz = -uz, ux
    if a < ROW_AREA or (fill > 0.88 and a < 2600.0):
        us = [x * ux + z * uz for x, z in poly]
        long = max(us) - min(us)
        if fill > 0.8 and long > 36.0:
            # A long row (shops, flats) in buildings of their own, 14-26 m each.
            return [(p, area(p) >= 700.0) for p in row_cut(poly, ux, uz, vx, vz, rng)]
        # A near-rectangle is its box (the tracer's wobble off); a shape with a narrow slot in it
        # (a doorway would open into a slit) is its box when it nearly fills it, else left out.
        if fill >= 0.8:
            return [(obb(poly, ux, uz, vx, vz), a >= 700.0)]
        if notched(poly):
            return [(obb(poly, ux, uz, vx, vz), a >= 700.0)] if fill >= 0.6 else []
        return [(poly, False)]
    us = [x * ux + z * uz for x, z in poly]
    vs = [x * vx + z * vz for x, z in poly]
    out = []
    v = min(vs)
    while v < max(vs) - 1.0:
        dv = rng.uniform(*HOUSE)
        if max(vs) - (v + dv) < HOUSE[0] * 0.6:
            dv = max(vs) - v
        u = min(us)
        while u < max(us) - 1.0:
            du = rng.uniform(*HOUSE)
            if max(us) - (u + du) < HOUSE[0] * 0.6:
                du = max(us) - u
            corner = lambda s, t: (ux * s + vx * t, uz * s + vz * t)
            cell = [corner(u, v), corner(u + du, v), corner(u + du, v + dv), corner(u, v + dv)]
            piece = despike(tidy(clip(poly, *cell)))
            fill = area(piece) / (du * dv) if len(piece) >= 3 else 0.0
            # A house the outline nearly fills is its whole plot (a clean rectangle); one it only
            # touches is its cut shape when that is a plain outline, else nothing.
            if fill >= 0.75:
                out.append((cell, False))
            elif fill >= 0.3 and area(piece) >= PIECE_MIN and simple(piece) and not notched(piece):
                out.append((piece, False))
            u += du
        v += dv
    return out


def obb(poly, ux, uz, vx, vz):
    us = [x * ux + z * uz for x, z in poly]
    vs = [x * vx + z * vz for x, z in poly]
    corner = lambda s, t: (ux * s + vx * t, uz * s + vz * t)
    return [corner(min(us), min(vs)), corner(max(us), min(vs)), corner(max(us), max(vs)), corner(min(us), max(vs))]


def notched(poly):
    """True when the outline has a slot or bay narrower than 3 m cut into it."""
    k = 2.0
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    x0, z0 = min(xs) - 3, min(zs) - 3
    w = int((max(xs) - x0 + 3) * k) + 1
    h = int((max(zs) - z0 + 3) * k) + 1
    img = Image.new("L", (w, h), 0)
    ImageDraw.Draw(img).polygon([((x - x0) * k, (z - z0) * k) for x, z in poly], fill=255)
    closed = img.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(7))
    a = np.asarray(img) > 0
    c = np.asarray(closed) > 0
    return np.count_nonzero(c & ~a) > 0.03 * max(1, np.count_nonzero(a))


def row_cut(poly, ux, uz, vx, vz, rng):
    us = [x * ux + z * uz for x, z in poly]
    vs = [x * vx + z * vz for x, z in poly]
    u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
    out = []
    u = u0
    while u < u1 - 1.0:
        du = rng.uniform(14.0, 26.0)
        if u1 - (u + du) < 10.0:
            du = u1 - u
        corner = lambda s, t: (ux * s + vx * t, uz * s + vz * t)
        out.append([corner(u, v0), corner(u + du, v0), corner(u + du, v1), corner(u, v1)])
        u += du
    return out


def despike(poly):
    """Corners where the outline doubles back on itself (a cut's leftovers) taken out."""
    pts = list(poly)
    changed = True
    while changed and len(pts) > 3:
        changed = False
        for i in range(len(pts)):
            a, b, c = pts[i - 1], pts[i], pts[(i + 1) % len(pts)]
            v1 = (b[0] - a[0], b[1] - a[1])
            v2 = (c[0] - b[0], c[1] - b[1])
            n1, n2 = math.hypot(*v1), math.hypot(*v2)
            if n1 < 0.3 or n2 < 0.3 or (v1[0] * v2[0] + v1[1] * v2[1]) / (n1 * n2) < -0.95 or \
                    abs(v1[0] * v2[1] - v1[1] * v2[0]) / (n1 * n2) < 0.02:
                del pts[i]
                changed = True
                break
    return pts


def simple(poly):
    """No two edges cross (bar neighbours sharing a corner)."""
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            if G.seg_intersect(a, b, poly[j], poly[(j + 1) % n]):
                return False
    return True


# ------------------------------------------------------------------ the streets between them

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

    def poly(self, pts):
        self.draw.polygon([self.px(p) for p in pts], fill=255)

    def line(self, pts, width):
        q = [self.px(p) for p in pts]
        self.draw.line(q, fill=255, width=max(1, int(round(width / RES))))
        r = width / RES / 2
        for x, y in q:
            self.draw.ellipse([x - r, y - r, x + r, y + r], fill=255)


def erode_depth(free):
    """For every open cell, how many 4-neighbour erosions it lasts (its distance to the nearest
    taken cell, in cells)."""
    depth = np.zeros(free.shape, np.int32)
    cur = free.copy()
    k = 0
    while cur.any() and k < 40:
        k += 1
        depth[cur] = k
        nxt = cur.copy()
        nxt[1:, :] &= cur[:-1, :]
        nxt[:-1, :] &= cur[1:, :]
        nxt[:, 1:] &= cur[:, :-1]
        nxt[:, :-1] &= cur[:, 1:]
        nxt[0, :] = nxt[-1, :] = False
        nxt[:, 0] = nxt[:, -1] = False
        cur = nxt
    return depth


def thin(img):
    """Zhang-Suen thinning of a boolean image: its one-cell-wide middle lines."""
    im = np.pad(img.astype(np.uint8), 1)
    changed = True
    while changed:
        changed = False
        for step in (0, 1):
            p2 = im[:-2, 1:-1]
            p3 = im[:-2, 2:]
            p4 = im[1:-1, 2:]
            p5 = im[2:, 2:]
            p6 = im[2:, 1:-1]
            p7 = im[2:, :-2]
            p8 = im[1:-1, :-2]
            p9 = im[:-2, :-2]
            c = im[1:-1, 1:-1]
            nb = [p2, p3, p4, p5, p6, p7, p8, p9]
            b = sum(n.astype(np.int32) for n in nb)
            seq = nb + [p2]
            a = sum(((seq[i] == 0) & (seq[i + 1] == 1)).astype(np.int32) for i in range(8))
            if step == 0:
                m = (p2 * p4 * p6 == 0) & (p4 * p6 * p8 == 0)
            else:
                m = (p2 * p4 * p8 == 0) & (p2 * p6 * p8 == 0)
            kill = (c == 1) & (b >= 2) & (b <= 6) & (a == 1) & m
            if kill.any():
                changed = True
                im[1:-1, 1:-1][kill] = 0
    return im[1:-1, 1:-1].astype(bool)


NB = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def links(on, p):
    """A skeleton cell's neighbours: beside it, or corner to corner where no cell beside both
    already joins them (a staircase's cells are a line, not a knot of forks)."""
    r, c = p
    out = []
    for dr, dc in NB:
        q = (r + dr, c + dc)
        if q not in on:
            continue
        if dr and dc and ((r, c + dc) in on or (r + dr, c) in on):
            continue
        out.append(q)
    return out


def trace(skel):
    """The skeleton as runs of cells between its ends and forks."""
    on = set(zip(*np.nonzero(skel)))
    adj = {p: links(on, p) for p in on}
    deg = {p: len(n) for p, n in adj.items()}
    nodes = {p for p, d in deg.items() if d != 2}
    used = set()
    runs = []
    for n in nodes:
        for q in adj[n]:
            if (n, q) in used:
                continue
            run = [n, q]
            used.add((n, q))
            used.add((q, n))
            prev, cur = n, q
            while cur not in nodes:
                nxt = [s for s in adj[cur] if s != prev]
                if not nxt:
                    break
                used.add((cur, nxt[0]))
                used.add((nxt[0], cur))
                prev, cur = cur, nxt[0]
                run.append(cur)
            runs.append(run)
    # Rings with no fork (a street round a block on its own).
    done = {p for run in runs for p in run}
    for p in sorted(on - done):
        if p in done:
            continue
        ring = [p]
        done.add(p)
        prev, cur = None, p
        while True:
            nxt = [s for s in adj[cur] if s != prev and s not in done]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            ring.append(cur)
            done.add(cur)
        if len(ring) > 3:
            runs.append(ring + [ring[0]])
    return runs, deg


def prune(runs, deg):
    """Whiskers off: a short run with a loose end (a skeleton cell with one neighbour). A short run
    between two forks is a crossing's joint and stays."""
    return [run for run in runs
            if not ((deg.get(run[0], 2) == 1 or deg.get(run[-1], 2) == 1) and len(run) * RES < SPUR)]


def streets(grid_taken, real_streets):
    free = np.asarray(grid_taken.img) == 0
    # Not past the district's edge.
    e = int(G.EDGE / RES) + 1
    free[:e, :] = free[-e:, :] = False
    free[:, :e] = free[:, -e:] = False
    depth = erode_depth(free)
    # Only gaps wide enough for a street have a middle line.
    wide = depth * RES >= LANE_MIN / 2
    skel = thin(wide)
    # The middle of open ground (a sand lot, a car park) is no street: only the lines between
    # buildings are kept, so a street runs along a lot's edge, not across it.
    skel &= depth * RES <= OPEN
    runs, deg = trace(skel)
    runs = prune(runs, deg)
    out = []
    for run in runs:
        pts = [grid_taken.xz(c, r) for r, c in run]
        if len(pts) < 2:
            continue
        # As wide as the gap where it is narrow (its lower quarter), a metre of pavement each side.
        ds = sorted(depth[r, c] * RES for r, c in run)
        gap = 2 * ds[len(ds) // 4] - RES
        # A neighbourhood street stays under 9 m (no rows of palms and lamps: those line Riyadh's
        # wide streets, not its lanes); only a really wide gap is a wide street.
        if gap - 2.0 >= 14.0 and len(run) * RES >= 60.0:
            width = round(min(gap - 2.0, STREET_MAX), 1)
        else:
            width = round(min(max(gap - 2.0, LANE_MIN), 8.5), 1)
        pts = G.dedupe(dp(pts, 3.0))
        if len(pts) < 2:
            continue
        out.append({"pts": [[round(x, 2), round(z, 2)] for x, z in pts], "width": width,
                    "kind": "secondary" if width >= SHOP_STREET else "residential", "name": "", "name_ar": "", "src": "gen"})
    reach_real(out, real_streets)
    return out


def dp(pts, tol):
    """Douglas-Peucker on a run of points (a ring's two halves done apart)."""
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    dx, dz = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dz)
    if n < 1e-6:
        far = max(range(len(pts)), key=lambda i: math.hypot(pts[i][0] - a[0], pts[i][1] - a[1]))
        if far == 0:
            return [a]
        return dp(pts[:far + 1], tol)[:-1] + dp(pts[far:], tol)
    worst, at = -1.0, 0
    for i in range(1, len(pts) - 1):
        d = abs((pts[i][0] - a[0]) * dz - (pts[i][1] - a[1]) * dx) / n
        if d > worst:
            worst, at = d, i
    if worst <= tol:
        return [a, b]
    return dp(pts[:at + 1], tol)[:-1] + dp(pts[at:], tol)


def nearest_on(p, pts):
    best = (1e9, None)
    for j in range(len(pts) - 1):
        a, b = pts[j], pts[j + 1]
        dx, dz = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dz * dz
        t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
        q = (a[0] + dx * t, a[1] + dz * t)
        d = math.hypot(p[0] - q[0], p[1] - q[1])
        if d < best[0]:
            best = (d, q)
    return best


def reach_real(gen, real_streets):
    """A new street that stops short of a real one (the real street's ground was kept off the
    search) is carried on across its middle line, so riyadh_grow.join_to_real gives both a corner."""
    for g in gen:
        pts = [tuple(p) for p in g["pts"]]
        for end in (0, -1):
            p = pts[end]
            best = (1e9, None)
            for s in real_streets:
                d, q = nearest_on(p, s["pts"])
                if d < best[0] - float(s["width"]) / 2:
                    best = (d - float(s["width"]) / 2, q)
            if best[1] is None or best[0] > REACH_REAL:
                continue
            q = best[1]
            dx, dz = q[0] - p[0], q[1] - p[1]
            n = math.hypot(dx, dz) or 1.0
            past = (q[0] + dx / n * 1.0, q[1] + dz / n * 1.0)
            if end == 0:
                pts.insert(0, past)
            else:
                pts.append(past)
        g["pts"] = [[round(a, 2), round(b, 2)] for a, b in pts]


def trim(piece, mask):
    """A four-cornered house cut back from one side until `mask` covers none of it: the side that
    loses least; None when what is left is too small (under PIECE_MIN or half the house)."""
    if len(piece) != 4:
        return None
    o = piece[0]
    ux, uz = piece[1][0] - o[0], piece[1][1] - o[1]
    lu = math.hypot(ux, uz)
    vx, vz = piece[3][0] - o[0], piece[3][1] - o[1]
    lv = math.hypot(vx, vz)
    if lu < 1.0 or lv < 1.0:
        return None
    ux, uz, vx, vz = ux / lu, uz / lu, vx / lv, vz / lv

    def rect(u0, u1, v0, v1):
        c = lambda s, t: (o[0] + ux * s + vx * t, o[1] + uz * s + vz * t)
        return [c(u0, v0), c(u1, v0), c(u1, v1), c(u0, v1)]

    best = None
    for side in range(4):
        lo, hi = 0.0, (lu if side < 2 else lv) - 2.0
        if hi <= 0.0:
            continue

        def cut(t):
            return rect(t if side == 0 else 0.0, lu - t if side == 1 else lu,
                        t if side == 2 else 0.0, lv - t if side == 3 else lv)
        if covered(mask, cut(hi)) > 0.0:
            continue
        for _ in range(8):
            mid = (lo + hi) / 2.0
            if covered(mask, cut(mid)) > 0.0:
                lo = mid
            else:
                hi = mid
        r = cut(hi)
        a = area(r)
        if best is None or a > best[0]:
            best = (a, r)
    if best is None or best[0] < PIECE_MIN or best[0] < 0.5 * lu * lv:
        return None
    return best[1]


def inside(p, poly):
    x, z = p
    c = False
    for i in range(len(poly)):
        a, b = poly[i - 1], poly[i]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            c = not c
    return c


# ------------------------------------------------------------------ what each building is

def street_near(c, wide_mask):
    x, y = int((c[0] + G.HALF[0]) / RES), int((c[1] + G.HALF[1]) / RES)
    if 0 <= y < wide_mask.shape[0] and 0 <= x < wide_mask.shape[1]:
        return bool(wide_mask[y, x])
    return False


def dress(poly, whole_block, shop_front, rng):
    c = G.centre(poly)
    is_old = rng.random() < G.old_share(*c)
    a = area(poly)
    if shop_front and rng.random() < 0.6 and a >= 60:
        kind, levels = "commercial", rng.choice([2, 2, 3])
    elif whole_block:
        # Flats: a row of them stepped, not one height (2 to 5 floors, as the real blocks are).
        kind, levels = "house", rng.choice([2, 3, 3, 4, 4, 5])
    elif is_old:
        kind, levels = "house", rng.choice([1, 2, 2, 2])
    elif a > 260:
        kind, levels = "house", rng.choice([2, 3, 3, 4])
    else:
        kind, levels = "house", rng.choice([1, 2, 2, 2, 3])
    # (A four-cornered shop row is cut into shops of their own height; any other shape whole.)
    if kind == "commercial" and len(poly) == 4:
        parts = G.split(poly, kind, levels, is_old, rng)
    else:
        parts = [(poly, levels, G.look_of(kind, levels, is_old, rng))]
    for part, lv, look in parts:
        yield part, kind, lv, look


def covered(mask, poly):
    """How much of the polygon the mask already covers (0..1)."""
    q = [mask.px(p) for p in poly]
    x0 = max(0, int(min(a for a, _ in q)) - 1)
    y0 = max(0, int(min(b for _, b in q)) - 1)
    x1 = min(mask.w, int(max(a for a, _ in q)) + 2)
    y1 = min(mask.h, int(max(b for _, b in q)) + 2)
    if x1 <= x0 or y1 <= y0:
        return 1.0
    tmp = Image.new("L", (x1 - x0, y1 - y0), 0)
    ImageDraw.Draw(tmp).polygon([(a - x0, b - y0) for a, b in q], fill=255)
    own = np.asarray(tmp) > 0
    n = own.sum()
    return float(np.count_nonzero(mask.array()[y0:y1, x0:x1][own])) / n if n else 1.0


def load_osm():
    with gzip.open(OSM, "rt", encoding="utf-8") as f:
        return json.load(f)


def osm_streets(data, osm):
    """The real map's streets outside the real district: cut where they run into it or along one
    of its streets (each cut end carried a step on into the real street it meets)."""
    hx, hz = data["size"][0] / 2.0, data["size"][1] / 2.0
    real = G.Mask()
    for st in data["streets"]:
        real.line(st["pts"], float(st["width"]) + 2.0)
    arr = real.array()

    def on_real(p):
        x, y = real.px(p)
        return 0 <= int(y) < real.h and 0 <= int(x) < real.w and arr[int(y), int(x)] > 0

    def out_of_reach(p):
        return abs(p[0]) > G.HALF[0] - G.EDGE or abs(p[1]) > G.HALF[1] - G.EDGE

    def cut(p):
        return (abs(p[0]) < hx and abs(p[1]) < hz) or out_of_reach(p) or on_real(p)

    out = []
    for st in osm["streets"]:
        pts = st["pts"]
        samples = []
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            n = max(1, int(math.dist(a, b) / 2.0) + 1)
            for k in range(n):
                t = k / n
                samples.append(((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), k == 0))
        samples.append((tuple(pts[-1]), True))
        gone = [cut(p) for p, _ in samples]
        i = 0
        while i < len(samples):
            if gone[i]:
                i += 1
                continue
            j = i
            while j + 1 < len(samples) and not gone[j + 1]:
                j += 1
            lo, hi = i, j
            if i > 0 and on_real(samples[i - 1][0]):
                lo = i - 1
            if j + 1 < len(samples) and on_real(samples[j + 1][0]):
                hi = j + 1
            run = [samples[k][0] for k in range(lo, hi + 1) if k in (lo, hi) or samples[k][1]]
            run = G.dedupe(run)
            if len(run) >= 2 and sum(math.dist(run[k], run[k + 1]) for k in range(len(run) - 1)) >= RUN_MIN:
                kind = st["kind"]
                out.append({"pts": [[round(x, 2), round(z, 2)] for x, z in run], "width": float(st["width"]),
                            "kind": "residential" if kind == "living_street" else kind,
                            "name": st["name"], "name_ar": st["name_ar"], "src": "osm"})
            i = j + 1
    return out


def osm_places(data, osm):
    """The real map's mosques and public buildings round the district, as it draws them."""
    hx, hz = data["size"][0] / 2.0, data["size"][1] / 2.0
    out = []
    for pl in osm["places"]:
        poly = pl["poly"]
        if any(abs(x) < hx + 5 and abs(z) < hz + 5 for x, z in poly) or \
                any(abs(x) > G.HALF[0] - G.EDGE or abs(z) > G.HALF[1] - G.EDGE for x, z in poly):
            continue
        if G.in_play(G.centre(poly)) or area(poly) < 30.0:
            continue
        out.append(pl)
    return out


def main():
    rng = random.Random(SEED)
    data = json.loads(G.SRC.read_text())
    with gzip.open(FOOTPRINTS, "rt") as f:
        prints = json.load(f)
    fx, fz = G.FOCUS
    k = G.PLAY + G.KEEP_OFF
    keep = [(fx - k, fz - k), (fx + k, fz - k), (fx + k, fz + k), (fx - k, fz + k)]
    real_streets = json.loads(json.dumps(data["streets"]))
    osm = load_osm()
    osm_gen = osm_streets(data, osm)
    places = osm_places(data, osm)

    taken = G.Mask()
    for b in data["buildings"]:
        taken.poly(b["poly"])
        taken.line(b["poly"] + [b["poly"][0]], 2.0)
    for s in data["streets"]:
        taken.line(s["pts"], float(s["width"]) + 1.0)
    for w in data.get("walls", []):
        taken.line(w["pts"], 4.0)
    taken.poly(keep)

    # The real buildings round it: whole, or cut into houses; what overlaps the real map is left out.
    shapes = []
    for poly in prints:
        poly = [(x + FOOT_SHIFT[0], z + FOOT_SHIFT[1]) for x, z in poly]
        if area(poly) < 20.0 or G.in_play(G.centre(poly)):
            continue
        for piece, whole_block in pieces(poly, rng):
            piece = tidy(shrink(piece, SHRINK))
            if len(piece) < 3 or area(piece) < PIECE_MIN * 0.8:
                continue
            if taken.free(piece):
                shapes.append((piece, whole_block))
    for piece, _ in shapes:
        taken.poly(piece)

    grid = Grid()
    for b in data["buildings"]:
        grid.poly(b["poly"])
    for piece, _ in shapes:
        grid.poly(piece)
    for s in data["streets"]:
        if s["kind"] in ("footway", "path", "steps", "track", "pedestrian"):
            continue
        grid.line(s["pts"], float(s["width"]) + 2.0)
    for st in osm_gen:
        grid.line(st["pts"], float(st["width"]) + 2.0)
    for pl in places:
        grid.poly(pl["poly"])
    for w in data.get("walls", []):
        grid.line(w["pts"], 4.0)
    grid.poly(keep)
    traced = streets(grid, real_streets + osm_gen)
    G.join_to_real(osm_gen, real_streets)
    G.join_to_real(traced, real_streets + osm_gen)
    gen_streets = osm_gen + traced

    # Shops face the wide streets: the ground within 8 m of one.
    shop = Grid()
    side = Grid()
    for s in gen_streets + real_streets:
        if float(s["width"]) >= SHOP_STREET or s["kind"] in ("primary", "secondary", "tertiary", "trunk"):
            shop.line(s["pts"], float(s["width"]) + 24.0)
        elif float(s["width"]) >= 8.0 and s["kind"] not in ("footway", "path", "steps", "pedestrian"):
            side.line(s["pts"], float(s["width"]) + 24.0)
    shop_mask = np.asarray(shop.img) > 0
    side_mask = np.asarray(side.img) > 0

    # A new street laid over a building (the gap measured wider than it is): the building goes.
    # (A wide street keeps its whole width: cars park along its edges.)
    road = G.Mask()
    wide = G.Mask()
    for s in gen_streets:
        if s["src"] != "osm":
            road.line(s["pts"], float(s["width"]))
        if float(s["width"]) >= SHOP_STREET:
            wide.line(s["pts"], float(s["width"]) + 1.0)
    real_road = G.Mask()
    osm_road = G.Mask()
    for st in osm_gen:
        osm_road.line(st["pts"], float(st["width"]) + 0.5)
        real_road.line(st["pts"], max(3.0, float(st["width"]) - OSM_MARGIN * 2.0))
    place_mask = G.Mask()
    for pl in places:
        place_mask.poly(pl["poly"])
        place_mask.line(pl["poly"] + [pl["poly"][0]], 3.0)
    built = []
    dropped = {}
    for pl in places:
        kind = pl["kind"] if pl["kind"] in ("mosque", "house", "commercial", "fort", "public", "worship") else "house"
        b = {"poly": [[round(x, 2), round(z, 2)] for x, z in pl["poly"]], "levels": pl["levels"], "height": pl["height"],
             "kind": kind, "name": pl["name"], "name_ar": pl["name_ar"], "src": "osm"}
        if kind in ("house", "commercial"):
            b["look"] = G.look_of(kind, pl["levels"], False, rng)
        built.append(b)
    for piece, whole_block in shapes:
        if covered(real_road, piece) > OSM_OVER:
            # A house the real street runs into: its end on the street cut back to the kerb.
            piece = trim(piece, osm_road) or piece
        why = ("road" if covered(road, piece) > 0.12 else "wide" if covered(wide, piece) > 0.0 else
               "osm" if covered(real_road, piece) > OSM_OVER else "place" if covered(place_mask, piece) > 0.0 else "")
        if why:
            dropped[why] = dropped.get(why, 0) + 1
            continue
        # A shop row on a wide street most often, now and then on a neighbourhood one (the corner
        # grocery, the barber).
        front = street_near(G.centre(piece), shop_mask) or (street_near(G.centre(piece), side_mask) and rng.random() < 0.3)
        for part, kind, lv, look in dress(piece, whole_block, front, rng):
            built.append({"poly": [[round(x, 2), round(z, 2)] for x, z in part], "levels": lv,
                          "height": G.level_height(lv), "kind": kind, "name": "", "name_ar": "", "src": "gen", "look": look})
    # The real map's mosques mapped as a point: the house there is the mosque, with its name.
    for pt in osm["points"]:
        for bd in built:
            if bd["kind"] == "house" and bd["src"] == "gen" and inside(pt["at"], bd["poly"]):
                bd.update({"kind": "mosque", "levels": 1, "height": 9.0, "name": pt["name"], "name_ar": pt["name_ar"]})
                bd.pop("look", None)
                break
    nm = G.mosques(data, built, rng)
    print("left out:", dropped)

    changed = {i: s["pts"] for i, s in enumerate(real_streets) if s["pts"] != data["streets"][i]["pts"]}
    out = {"size": [G.HALF[0] * 2, G.HALF[1] * 2], "focus": [fx, fz], "seed": SEED,
           "street_corners": {str(i): p for i, p in changed.items()},
           "streets": gen_streets, "buildings": built}
    riyadh_lots.add(out, data)
    G.OUT.parent.mkdir(parents=True, exist_ok=True)
    G.OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    kinds = {}
    for b in built:
        kinds[b["kind"]] = kinds.get(b["kind"], 0) + 1
    print(f"riyadh real: {len(built)} buildings {kinds}, {nm} mosques, {len(gen_streets)} streets ({len(osm_gen)} real, "
          f"{sum(1 for x in osm_gen if x['name_ar'] or x['name'])} named), {len(places)} real places, "
          f"{len(changed)} real streets joined; {G.OUT.relative_to(ROOT)} {G.OUT.stat().st_size // 1024} KB")
    if "--plan" in sys.argv:
        G.plan(data, real_streets, gen_streets, built, sys.argv[sys.argv.index("--plan") + 1])


if __name__ == "__main__":
    main()
