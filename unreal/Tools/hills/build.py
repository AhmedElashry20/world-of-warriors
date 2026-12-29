"""What a slope needs built, in the map's own metres with the heights already in them: steps in the steep lanes with
their railings, walls that hold the banks beside the streets, and what makes a place itself (places.py)."""

import array
import math
import random

from . import places
from .plan import NOBODY
from .surface import STAIR_FROM, WALL_OUT

STONE, STEP, METAL, RUIN = "MI_hill_wall", "MI_hill_step", "MI_hill_metal", "MI_hill_ruin"      # Tools/relief_materials.py
PLAIN = (128, 128, 128, 255)       # a vertex colour: 128 leaves the stone its own; with the last at 0 it is paint
RISER = 0.165
PAINTS = ((196, 58, 44, 0), (232, 150, 42, 0), (238, 204, 70, 0), (70, 142, 78, 0), (44, 120, 166, 0), (104, 70, 140, 0))


class Mesh:
    def __init__(self):
        self.v, self.n, self.uv = (array.array("f") for _ in range(3))
        self.c, self.i = array.array("B"), array.array("i")

    def corner(self, p, n, uv, c):
        self.v.extend(p)
        self.n.extend(n)
        self.uv.extend(uv)
        self.c.extend(c)
        return len(self.v) // 3 - 1


class Site:
    """The meshes by material, and the faces to collide with."""

    def __init__(self, it):
        self.it, self.meshes, self.solid = it, {}, array.array("f")

    def of(self, name):
        return self.meshes.setdefault(name, Mesh())

    def quad(self, name, a, b, c, d, out, colour=PLAIN, solid=True, normals=None):
        """A face a-b-c-d round, looking towards `out`."""
        m = self.of(name)
        u = [b[k] - a[k] for k in range(3)]
        w = [d[k] - a[k] for k in range(3)]
        n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]
        size = math.sqrt(sum(k * k for k in n))
        if size < 1e-6:
            u = [c[k] - a[k] for k in range(3)]
            n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]]
            size = math.sqrt(sum(k * k for k in n)) or 1.0
        way = 1.0 if sum(n[k] * out[k] for k in range(3)) >= 0 else -1.0
        n = [way * k / size for k in n]
        at = [m.corner(p, normals[k] if normals else n, (0.0, 0.0), colour) for k, p in enumerate((a, b, c, d))]
        m.i.extend((at[0], at[1], at[2], at[0], at[2], at[3]))
        if solid:
            # (Clockwise from outside, as the Godot builder's are.)
            if way > 0:
                a, b, c, d = d, c, b, a
            for t in ((a, b, c), (a, c, d)):
                for p in t:
                    self.solid.extend(p)

    def box(self, name, middle, along, half, low, high, colour=PLAIN, solid=True, top=True, lean=0.0):
        """A block standing upright: `along` its long side's direction (x, z), `half` its half sizes, its top drawn in by `lean`."""
        (dx, dz), (hx, hz) = along, half
        ring = [(1, 1), (1, -1), (-1, -1), (-1, 1)]

        def at(p, y, k):
            return (middle[0] + dx * p[0] * hx * k - dz * p[1] * hz * k, y, middle[1] + dz * p[0] * hx * k + dx * p[1] * hz * k)
        for k in range(4):
            p, q = ring[k], ring[(k + 1) % 4]
            o = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            out = (dx * o[0] - dz * o[1], 0.0, dz * o[0] + dx * o[1])
            self.quad(name, at(p, low, 1), at(q, low, 1), at(q, high, 1 - lean), at(p, high, 1 - lean), out, colour, solid)
        if top:
            self.quad(name, *(at(p, high, 1 - lean) for p in ring), (0, 1, 0), colour, solid)

    def round(self, name, x, z, rings, sides=20, colour=PLAIN, solid=True, flutes=0, turn=None, cap=True):
        """A turned shape about an upright line: `rings` [(radius, y)] from its foot up. `turn`: a function that puts a
        point (local, about the foot's middle) in its place, for one that has fallen."""
        put = turn or (lambda p: (x + p[0], p[1], z + p[2]))
        many = sides * (4 if flutes else 1)
        last = None
        for r, y in rings:
            row = []
            for k in range(many + 1):
                a = 2 * math.pi * k / many
                rr = r * (1.0 - (0.045 * (0.5 - 0.5 * math.cos(a * flutes)) if flutes else 0.0))
                row.append((rr * math.cos(a), y, rr * math.sin(a)))
            if last:
                m = self.of(name)
                tilt = (last[1][0] - r) / max(abs(y - last[1][1]), 0.02)
                first = []
                for k in range(many + 1):
                    a = 2 * math.pi * k / many
                    n = (math.cos(a), tilt, math.sin(a))
                    if turn:
                        o, e = put((0, 0, 0)), put(n)
                        n = tuple(e[q] - o[q] for q in range(3))
                    s = math.sqrt(sum(q * q for q in n)) or 1.0
                    n = tuple(q / s for q in n)
                    first.append((m.corner(put(last[0][k]), n, (0, 0), colour), m.corner(put(row[k]), n, (0, 0), colour)))
                for k in range(many):
                    a, b, c, d = first[k][0], first[k + 1][0], first[k + 1][1], first[k][1]
                    m.i.extend((a, b, c, a, c, d))
            last = (row, (r, y))
        if cap:
            m = self.of(name)
            o, e = put((0, last[1][1], 0)), put((0, last[1][1] + 1, 0))
            n = tuple(e[q] - o[q] for q in range(3))
            mid = m.corner(o, n, (0, 0), colour)
            at = [m.corner(put(p), n, (0, 0), colour) for p in last[0]]
            for k in range(many):
                m.i.extend((mid, at[k], at[k + 1]))
        if solid:
            r = max(q for q, _ in rings) * 0.92
            y0, y1 = rings[0][1], rings[-1][1]
            eight = [(r * math.cos(k * math.pi / 4), r * math.sin(k * math.pi / 4)) for k in range(8)]
            for k in range(8):
                p, q = eight[k], eight[(k + 1) % 8]
                a, b, c, d = put((p[0], y0, p[1])), put((q[0], y0, q[1])), put((q[0], y1, q[1])), put((p[0], y1, p[1]))
                for t in ((a, b, c), (a, c, d)):
                    for w in t:
                        self.solid.extend(w)
            top = [put((p[0], y1, p[1])) for p in eight]
            for k in range(1, 7):
                for w in (top[0], top[k], top[k + 1]):
                    self.solid.extend(w)

    def pipe(self, name, a, b, r, colour=PLAIN):
        d = [b[k] - a[k] for k in range(3)]
        long = math.sqrt(sum(k * k for k in d)) or 1.0
        d = [k / long for k in d]
        u = (-d[2], 0.0, d[0]) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        s = math.sqrt(sum(k * k for k in u)) or 1.0
        u = [k / s for k in u]
        w = [d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0]]
        m, rows = self.of(name), []
        for p in (a, b):
            row = []
            for k in range(7):
                q = k * math.pi / 3
                n = [u[j] * math.cos(q) + w[j] * math.sin(q) for j in range(3)]
                row.append(m.corner([p[j] + n[j] * r for j in range(3)], n, (0, 0), colour))
            rows.append(row)
        for k in range(6):
            m.i.extend((rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[0][k], rows[1][k + 1], rows[1][k]))


def ease(v, a, b):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def wild(it):
    """By grid, how wild the ground is at each corner: 0 where people have paved it, 1 earth, stones and dry grass."""
    out = []
    for level, g in enumerate(it.surface.grids):
        w, n = g.nx + 1, len(g.h)
        if level > 1:
            # (Far off: what is steep.)
            a = array.array("f", bytes(4 * n))
            for j in range(1, g.nz):
                for i in range(1, g.nx):
                    k = j * w + i
                    a[k] = ease(math.hypot(g.h[k + 1] - g.h[k - 1], g.h[k + w] - g.h[k - w]) / (2 * g.cell), 0.10, 0.28)
            out.append(a)
            continue
        # How far each corner is from a house: a brush fire over the squares.
        far, front = array.array("f", [99.0]) * n, []
        for k, x, z in g.corners():
            if it.houses.at(x, z) != NOBODY and it.houses.at(x, z) not in it.gone:
                far[k] = 0.0
                front.append(k)
        step = 0
        while front and step * g.cell < 16:
            step += 1
            ahead = []
            for k in front:
                for q in (k - 1, k + 1, k - w, k + w):
                    if 0 <= q < n and far[q] > step * g.cell:
                        far[q] = step * g.cell
                        ahead.append(q)
            front = ahead
        off = it.surface.off[level]
        a = array.array("f", bytes(4 * n))
        for j in range(g.nz + 1):
            for i in range(w):
                k = j * w + i
                steep = 0.0
                if 0 < i < g.nx and 0 < j < g.nz:
                    steep = math.hypot(g.h[k + 1] - g.h[k - 1], g.h[k + w] - g.h[k - w]) / (2 * g.cell)
                room = ease(off[k], 1.2, 4.5) * max(ease(far[k], 5.0, 13.0), ease(far[k], 1.0, 4.0) * ease(steep, 0.16, 0.34))
                a[k] = max(room, ease(steep, 0.55, 0.85) * ease(off[k], 0.5, 1.5))
        for f in it.spec.get("paved", ()):
            for k, x, z in g.corners():
                d = math.hypot(x - f["at"][0], z - f["at"][1])
                if d < f["r"] + 4:
                    a[k] *= ease(d, f["r"], f["r"] + 4)
        out.append(a)
    return out


def across(s, q, side):
    """The direction out of a street's `side` at its point q."""
    a, b = s.pts[max(q - 1, 0)], s.pts[min(q + 1, len(s.pts) - 1)]
    n = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
    return -(b[1] - a[1]) / n * side, (b[0] - a[0]) / n * side


def along(s, t):
    """(x, z, direction x, z) at `t` metres along a street."""
    k = 0
    while k < len(s.at) - 2 and s.at[k + 1] < t:
        k += 1
    a, b, long = s.pts[k], s.pts[k + 1], max(s.at[k + 1] - s.at[k], 0.01)
    f = min(max((t - s.at[k]) / long, 0.0), 1.0)
    return a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, (b[0] - a[0]) / long, (b[1] - a[1]) / long


def steps(site):
    """Stairs where a foot's lane is steeper than a slope one walks up easily. The way under them stays the slope's own,
    half a step below their noses, so that nobody stumbles and no camera shakes."""
    it, made = site.it, 0
    g = it.surface.grids[0]
    taken = {}
    for s in it.surface.streets:
        if not s.foot or s.long < 2.5:
            continue
        paint = s.kind == "steps" and s.long > 9 and s.number % 5 == 2 and it.spec.get("painted", True)
        slope = s.slopes()
        most = STAIR_FROM * 0.45 if s.kind == "steps" else STAIR_FROM
        k = 0
        while k < len(slope):
            if abs(slope[k]) < most:
                k += 1
                continue
            e = k
            while e < len(slope) and abs(slope[e]) >= most * 0.8 and (slope[e] > 0) == (slope[k] > 0):
                e += 1
            t0, t1 = s.at[k], s.at[e]
            x, z, _, _ = along(s, (t0 + t1) / 2)
            if g.holds(x, z) and t1 - t0 > 1.5:
                rise = abs(s.h[e] - s.h[k])
                n = max(2, int(rise / RISER + 0.5))
                deep = (t1 - t0) / n
                rail = []
                for q in range(n):
                    ta, tb = t0 + deep * q, t0 + deep * (q + 1)
                    x, z, dx, dz = along(s, (ta + tb) / 2)
                    cell = (int(x // 0.6), int(z // 0.6))
                    if taken.get(cell, s.number) != s.number:
                        continue              # (another lane's stair is there)
                    taken[cell] = s.number
                    y = it.height(x, z) + 0.01
                    sides = []
                    for hand in (1, -1):
                        w = s.width / 2 + 0.1
                        while w > 0.6 and it.houses.within(x - dz * hand * w, z + dx * hand * w) != NOBODY:
                            w -= 0.25
                        sides.append(w)
                    mid = (sides[0] - sides[1]) / 2
                    c = (x - dz * mid, z + dx * mid)
                    half = (deep / 2 + 0.012, (sides[0] + sides[1]) / 2)
                    shade = 118 + (q * 37 + s.number * 13) % 22
                    low = y - rise / n - 0.32
                    site.box(STEP, c, (dx, dz), (half[0] - 0.02, half[1]), low, y - 0.035, PAINTS[q % len(PAINTS)] if paint else (shade - 14, shade - 14, shade - 14, 255), solid=False, top=False)
                    site.box(STEP, c, (dx, dz), half, y - 0.045, y, (shade, shade, shade, 255), solid=False)
                    made += 1
                    hand = 1 if s.number % 2 else -1
                    w = sides[0] if hand > 0 else sides[1]
                    rail.append((x - dz * hand * (w - 0.10), y, z + dx * hand * (w - 0.10)))
                if len(rail) > 8:
                    hue = ((70, 96, 88, 0), (52, 74, 104, 0), (120, 112, 96, 0))[s.number % 3]
                    gap = max(2, int(1.5 / deep + 0.5))
                    posts = rail[::gap] + ([rail[-1]] if (len(rail) - 1) % gap else [])
                    for a in posts:
                        site.pipe(METAL, (a[0], a[1] - 0.15, a[2]), (a[0], a[1] + 0.94, a[2]), 0.022, hue)
                    for a, b in zip(posts, posts[1:]):
                        if math.hypot(a[0] - b[0], a[2] - b[2]) < 4.0:
                            for up in (0.94, 0.5):
                                site.pipe(METAL, (a[0], a[1] + up, a[2]), (b[0], b[1] + up, b[2]), 0.024 if up > 0.9 else 0.016, hue)
            k = max(e, k + 1)
    return made


def banks(site):
    """The walls that hold the land over a street, and the street over the land: dressed stone, a coping on it."""
    it, made = site.it, 0
    f = it.surface
    for s in f.streets:
        for side in (1, -1):
            b = s.banks[side]
            q = 0
            while q < len(b):
                if b[q] is None:
                    q += 1
                    continue
                e = q
                while e + 1 < len(b) and b[e + 1] is not None and (b[e + 1] > 0) == (b[q] > 0):
                    e += 1
                line = []
                for k in range(q, e + 1):
                    ox, oz = across(s, k, side)
                    at = s.width / 2 + f.SIDE + 0.1
                    x, z = s.pts[k][0] + ox * at, s.pts[k][1] + oz * at
                    heights = [it.height(x + ox * d, z + oz * d) for d in (0.4, 1.2, 2.0, 2.8)]
                    street = s.h[k]
                    if b[k] > 0:
                        line.append((x, z, ox, oz, street - 0.5, max(min(max(heights) + 0.3, street + WALL_OUT), street + 0.6)))
                    else:
                        line.append((x, z, ox, oz, min(heights) - 0.6, street + 0.92))
                for a, c in zip(line, line[1:]):
                    d = math.hypot(c[0] - a[0], c[1] - a[1])
                    if d < 0.05 or d > 9:
                        continue
                    wall(site, STONE, a[:2], c[:2], 0.22, (a[4], c[4]), (a[5], c[5]), True)
                    made += 1
                for a in (line[0], line[-1]):
                    site.box(STONE, a[:2], (1.0, 0.0), (0.32, 0.32), a[4], a[5] + 0.14)
                q = e + 1
    return made


def wall(site, name, a, b, half, low, high, coping=False, colour=PLAIN):
    """A wall from a to b, its foot and top each a height at either end."""
    long = math.hypot(b[0] - a[0], b[1] - a[1])
    d = ((b[0] - a[0]) / long, (b[1] - a[1]) / long)
    o = (-d[1] * half, d[0] * half)
    n = (-d[1], 0.0, d[0])
    for side in (1, -1):
        p, q = (a[0] + o[0] * side, a[1] + o[1] * side), (b[0] + o[0] * side, b[1] + o[1] * side)
        site.quad(name, (p[0], low[0], p[1]), (q[0], low[1], q[1]), (q[0], high[1], q[1]), (p[0], high[0], p[1]), (n[0] * side, 0, n[2] * side), colour)
    ends = [((a[0] + o[0], a[1] + o[1]), (a[0] - o[0], a[1] - o[1]), low[0], high[0], (-d[0], 0, -d[1])), ((b[0] + o[0], b[1] + o[1]), (b[0] - o[0], b[1] - o[1]), low[1], high[1], (d[0], 0, d[1]))]
    for p, q, y0, y1, out in ends:
        site.quad(name, (p[0], y0, p[1]), (q[0], y0, q[1]), (q[0], y1, q[1]), (p[0], y1, p[1]), out, colour)
    k = 1.25 if coping else 1.0
    up = 0.09 if coping else 0.0
    c = [(a[0] + o[0] * k, high[0] + up, a[1] + o[1] * k), (b[0] + o[0] * k, high[1] + up, b[1] + o[1] * k), (b[0] - o[0] * k, high[1] + up, b[1] - o[1] * k), (a[0] - o[0] * k, high[0] + up, a[1] - o[1] * k)]
    pale = tuple(min(255, int(v * 1.1)) for v in colour[:3]) + (colour[3],)
    site.quad(name, *c, (0, 1, 0), pale if coping else colour)
    if coping:
        for p, q, side in ((c[0], c[1], 1), (c[3], c[2], -1)):
            site.quad(name, (p[0], p[1] - up, p[2]), (q[0], q[1] - up, q[2]), q, p, (n[0] * side, 0, n[2] * side), pale, solid=False)
    return d


def everything(it):
    site = Site(it)
    it.told = {"steps": steps(site), "banks": banks(site)}
    it.told.update(places.make(site, random.Random(11)))
    return site.meshes, site.solid
