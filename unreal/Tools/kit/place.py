"""Lays a style's pieces out on a city (Import/Cities/<city>/fronts.json): which house is what, its columns and
floors, what stands in each bay, where the walls are cut, what runs round them. Plain Python; every choice comes
from the building's own seed, so the same city always comes out the same.

The city's axes: x east, y up, z south; a building's outline runs counter-clockwise in (x, z); an edge from a to b
has its street on the side (d.z, -d.x) of its direction d. Seen from the street a piece's own x runs against d."""

import json
import math
import os
import random
import types

from . import mesh

HERE = os.path.dirname(os.path.abspath(__file__))
CITIES = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Import", "Cities")
CELL = 96.0                   # courses are merged by squares this big (metres)
STEP = 0.5                    # how finely a wall is felt for what stands before it


class Ground:
    """What stands where: the buildings' outlines in a grid."""

    SIZE = 10.0

    def __init__(self, buildings):
        self.buildings = buildings
        self.grid = {}
        for k, b in enumerate(buildings):
            xs, zs = [p[0] for p in b.poly], [p[1] for p in b.poly]
            for i in range(int(math.floor(min(xs) / self.SIZE)), int(math.floor(max(xs) / self.SIZE)) + 1):
                for j in range(int(math.floor(min(zs) / self.SIZE)), int(math.floor(max(zs) / self.SIZE)) + 1):
                    self.grid.setdefault((i, j), []).append(k)

    def high(self, x, z, but=None):
        """How high what stands at (x, z) is (0: nothing)."""
        out = 0.0
        for k in self.grid.get((int(math.floor(x / self.SIZE)), int(math.floor(z / self.SIZE))), ()):
            b = self.buildings[k]
            if b is but or b.top <= out:
                continue
            odd = False
            p = b.poly
            ax, az = p[-1]
            for bx, bz in p:
                if (az > z) != (bz > z) and x < ax + (z - az) / (bz - az) * (bx - ax):
                    odd = not odd
                ax, az = bx, bz
            if odd:
                out = b.top
        return out


class Building:
    def __init__(self, r, k):
        self.index = k
        self.poly = [tuple(p) for p in r["poly"]]
        self.height, self.levels, self.kind = r["height"], max(1, r["levels"]), r["kind"]
        self.look, self.own, self.name = r.get("look", ""), r.get("own", ""), r.get("name", "")
        self.wall, self.tint, self.seed, self.enter = r["wall"], tuple(r["tint"]), r["seed"], r["enter"]
        self.parapet, self.curtain = r.get("parapet", 0.7), bool(r.get("curtain"))
        self.houses, self.openings = r["houses"], r["openings"]
        self.top = self.height + self.parapet
        self.floor = self.height / self.levels
        self.stone = False                    # (set by City: its wall's material is dressed stone)


class City:
    def __init__(self, name):
        with open(os.path.join(CITIES, name, "fronts.json"), encoding="utf-8") as f:
            self.record = json.load(f)
        with open(os.path.join(CITIES, name, "city.json"), encoding="utf-8") as f:
            self.json = json.load(f)
        self.name = name
        self.looks = self.json["materials"]
        self.buildings = [Building(r, k) for k, r in enumerate(self.record["buildings"])]
        for b in self.buildings:
            b.stone = 0 <= b.wall < len(self.looks) and ("sandstone" in str(self.looks[b.wall]["textures"].get("albedo_tex")) or self.looks[b.wall]["params"].get("ashlar", 0) > 0)
        self.ground = Ground(self.buildings)
        # What import_city.py brings in: a circle round the match's ground.
        (cx, cz), (hx, hz) = self.json["play"]["centre"], self.json["play"]["half"]
        sx, sz = self.json["size"][0] / 2.0, self.json["size"][1] / 2.0
        x0, x1, z0, z1 = max(cx - hx, -sx), min(cx + hx, sx), max(cz - hz, -sz), min(cz + hz, sz)
        self.x, self.z, self.radius = (x0 + x1) / 2, (z0 + z1) / 2, math.hypot((x1 - x0) / 2, (z1 - z0) / 2) + 60.0


class Run:
    """A stretch of one edge that belongs to one house."""

    def __init__(self, b, i, t0, t1, tint):
        a, q = b.poly[i], b.poly[(i + 1) % len(b.poly)]
        self.b, self.i, self.a = b, i, a
        self.edge = math.dist(a, q)
        self.d = ((q[0] - a[0]) / self.edge, (q[1] - a[1]) / self.edge) if self.edge else (1.0, 0.0)
        self.out = (self.d[1], -self.d[0])
        self.t0, self.t1, self.tint = t0, t1, tint
        self.taken = []                       # (from, to along the edge, foot, head, is it a hole) of what stands on it
        self.near = self.far = None

    def at(self, t, out=0.0):
        return (self.a[0] + self.d[0] * t + self.out[0] * out, self.a[1] + self.d[1] * t + self.out[1] * out)

    def feel(self, ground):
        """What stands close before it (0.6 m) and a street's width away (3.5 m), every STEP metres."""
        n = max(1, int(round((self.t1 - self.t0) / STEP)))
        self.ts = [self.t0 + (self.t1 - self.t0) * (k + 0.5) / n for k in range(n)]
        self.near = [ground.high(*self.at(t, 0.6)) for t in self.ts]
        self.far = [ground.high(*self.at(t, 3.5)) if h == 0.0 else h for t, h in zip(self.ts, self.near)]

    def clear(self, lo, hi, y, far=False):
        """Whether nothing as high as y stands before it from lo to hi."""
        return all(h <= y for t, h in zip(self.ts, self.far if far else self.near) if lo - STEP * 0.5 <= t <= hi + STEP * 0.5)

    def free(self, y):
        """The stretches of it that show at height y: [(from, to)...]."""
        out, start = [], None
        half = (self.t1 - self.t0) / len(self.ts) * 0.5
        for t, h in zip(self.ts, self.near):
            if h <= y and start is None:
                start = t - half
            if h > y and start is not None:
                out.append((start, t - half))
                start = None
        if start is not None:
            out.append((start, self.t1))
        return [(a, b) for a, b in out if b - a > 0.3]


def weighted(rng, items):
    items = list(items.items()) if isinstance(items, dict) else list(items)
    total = sum(w for _, w in items)
    q = rng.random() * total
    for k, w in items:
        q -= w
        if q <= 0:
            return k
    return items[-1][0]


class Layout:
    """All that was decided."""

    def __init__(self):
        self.places = {}       # (piece's key, wall's material, cell) -> floats, 22 a place
        self.cuts, self.bands, self.walls, self.courses = [], [], {}, {}
        self.count = {}
        self.characters = {}


class Layer:
    """Lays out one city."""

    def __init__(self, style, city, near=None):
        """`near`: only what stands within (x, z, metres) of a place, for a look at it."""
        self.style, self.city, self.out = style, city, Layout()
        self.near = near
        names = ["ashlar", "ablaq", "brick"] + sorted(k for k in style.finishes if k not in ("ashlar", "ablaq", "brick"))
        self.bases = {k: len(city.looks) + i for i, k in enumerate(names)}

    def run(self):
        c = self.city
        x, z, r = self.near or (c.x, c.z, c.radius)
        for b in c.buildings:
            mx, mz = sum(p[0] for p in b.poly) / len(b.poly), sum(p[1] for p in b.poly) / len(b.poly)
            if min(math.dist((mx, mz), (x, z)), min(math.dist(p, (x, z)) for p in b.poly)) > r or b.own:
                continue
            self.building(b)
        return self.out

    # ---- one building

    def building(self, b):
        rng = random.Random(b.seed * 7919 + 13)
        n = len(b.poly)
        cut = {}
        for i, t0, t1, tint in b.houses:
            cut.setdefault(i, []).append((t0, t1, tuple(tint)))
        chosen = self.style.pick(b, self.city.record["city"]) if self.style.pick else None
        houses = []                           # [(character, [runs in order round the house])]
        main = []
        for i in range(n):
            edge = math.dist(b.poly[i], b.poly[(i + 1) % n])
            if edge < 0.05:
                continue
            if i in cut:
                for t0, t1, tint in cut[i]:
                    houses.append([Run(b, i, t0, t1, tint)])
            else:
                main.append(Run(b, i, 0.0, edge, b.tint))
        if main:
            houses.append(main)
        # (A long wall's house takes the end walls next to it, when nobody else has them.)
        for h, runs in enumerate(houses):
            for r in runs:
                r.feel(self.city.ground)
        for h, runs in enumerate(houses):
            hr = random.Random(b.seed * 31 + h * 977 + 5)
            fits = {k: v.weight for k, v in self.style.characters.items() if v.weight > 0 and (v.when is None or v.when(b))}
            name = chosen or (weighted(hr, fits) if fits else next(iter(self.style.characters)))
            self.out.characters[name] = self.out.characters.get(name, 0) + 1
            self.house(b, self.style.characters[name], runs, hr, h)
        self.slits(b, rng)

    def house(self, b, ch, runs, rng, number):
        s = types.SimpleNamespace(b=b, ch=ch, rng=rng, runs=runs, own={}, tint=None)
        paint = rng.choice(ch.paints)
        s.paint = tuple(max(0.01, min(1.0, c * rng.uniform(0.85, 1.18))) for c in paint)
        s.trim = tuple(max(0.02, min(1.0, c * k)) for c, k in zip(rng.choice(ch.trims), [rng.uniform(0.9, 1.08)] * 3))
        s.prayer = b.kind in ("mosque", "worship")
        s.pattern = weighted(rng, ch.columns)
        for r in runs:
            self.front(s, r)
        self.courses_of(s)
        self.finish(s)
        self.hang(s)

    # ---- one front

    def front(self, s, r):
        b, ch, rng = s.b, s.ch, s.rng
        L = r.t1 - r.t0
        mine = [o for o in b.openings if o["edge"] == r.i and r.t0 <= o["t"] <= r.t1]
        holes = [o for o in mine if o.get("hole")]
        r.columns, r.shops, r.doors = [], [], []
        # What Godot really opened comes first.
        for o in holes:
            if o["what"] == "door":
                self.put_role(s, r, "real_door", o["t"], o["y"], o["w"], o["h"], 0, exact=True)
                r.doors.append(o["t"])
            elif o["what"] == "window":
                self.put_role(s, r, "hole", o["t"], o["y"], o["w"], o["h"], o.get("floor", 1), exact=True)
            else:
                r.taken.append((o["t"] - o["w"] / 2, o["t"] + o["w"] / 2, o["y"], o["y"] + o["h"], True))
        for o in mine:
            if o["what"] == "portal":
                if r.clear(o["t"] - o["w"] / 2, o["t"] + o["w"] / 2, 1.0):
                    self.put_role(s, r, o["what"], o["t"], o["y"], o["w"], o["h"], 0, exact=True)
            elif o["what"] == "arch":
                self.arched(s, r, o, mine)
            elif o["what"] == "shop":
                self.put_role(s, r, "shopfront", o["t"], 0.0, o["w"], None, 0, exact=True)
        if s.prayer:
            self.prayer(s, r, mine)
            return
        # The columns: Godot's own where a soldier shoots from, else as wide as this house likes them.
        if any(o["what"] == "window" for o in holes):
            bay = self.city.record["bay"]
            count = max(1, int((r.edge - 1.0) / bay))
            w = r.edge / count
            r.columns = [((k + 0.5) * w, w) for k in range(count) if r.t0 + 0.6 < (k + 0.5) * w < r.t1 - 0.6]
        else:
            free = L - 2 * ch.margin
            if free >= 1.4:
                want = rng.uniform(*ch.bay)
                count = max(1, int(round(free / want)))
                if free / count < ch.bay[0] * 0.92 and count > 1:
                    count -= 1
                w = free / count
                r.columns = [(r.t0 + ch.margin + (k + 0.5) * w, w) for k in range(count)]
        n = len(r.columns)
        r.last = [0.0] * n                    # how high what stands in each column reaches
        open_ = sum(1 for h in r.far if h == 0.0) / len(r.far)
        # The ground floor.
        doors = [o for o in mine if o["what"] == "door" and not o.get("hole")]
        want_door = min((min(range(n), key=lambda k: abs(r.columns[k][0] - o["t"])) for o in doors[:1]), default=None) if n else None
        street = open_ > 0.6 and L > 3.0
        shops = street and rng.random() < ch.shops
        for k, (t, w) in enumerate(r.columns):
            if k == want_door and self.try_role(s, r, k, "door", 0, t, w):
                r.doors.append(t)
                continue
            if shops and rng.random() < 0.86 and self.try_role(s, r, k, "shop", 0, t, w):
                r.shops.append((t, w))
                continue
            if rng.random() < ch.lows:
                self.try_role(s, r, k, "low", 0, t, w)
        # The floors over it.
        for f in range(1, b.levels):
            pattern = ch.floors.get(f, s.pattern)
            if f == b.levels - 1 and ch.top and b.levels > 2:
                pattern = ch.top
            for k, (t, w) in enumerate(r.columns):
                letter = pattern[int(abs(k - (n - 1) / 2.0)) % len(pattern)]
                if any(o["what"] == "window" and o.get("floor", 1) == f and abs(o["t"] - t) < 0.8 for o in holes):
                    r.last[k] = max(r.last[k], f * b.floor + 2.7)
                    continue
                if letter == "-" or (letter == "W" and rng.random() < ch.blank):
                    continue
                role = {"W": "window", "B": "balcony", "R": "balcony", "M": "bay", "A": "arch"}[letter]
                if role in ("bay", "balcony") and not self.reaches(r, t, w, f * b.floor):
                    role = "window"
                if not self.try_role(s, r, k, role, f, t, w) and role != "window":
                    self.try_role(s, r, k, "window", f, t, w)

    def reaches(self, r, t, w, y):
        """Room for a bay or a balcony: nothing within a metre and a half of its face, nor at its sides."""
        g = self.city.ground
        half = min(w * 0.5, 1.4)
        for u in (-half, 0.0, half):
            for o in (0.5, 1.0, 1.7, 2.3):
                if g.high(*r.at(t + u, o)) > y - 0.8:
                    return False
        return True

    def prayer(self, s, r, mine):
        for o in mine:
            if o["what"] == "door" and not o.get("hole") and r.clear(o["t"] - 0.7, o["t"] + 0.7, 1.0):
                self.put_role(s, r, "door", o["t"], 0.0, None, None, 0)
                r.doors.append(o["t"])
            elif o["what"] == "window" and not o.get("hole") and r.clear(o["t"] - 0.6, o["t"] + 0.6, o["y"]):
                f = o.get("floor", 0)
                self.put_role(s, r, "window" if f else "low", o["t"], None, None, None, f)

    # ---- one bay

    def role_pieces(self, s, role):
        own = s.ch.roles.get(role)
        if own is None:
            return {p.name: p.weight for p in self.style.of_role(role) if p.weight > 0}
        return own

    def try_role(self, s, r, k, role, f, t, w):
        """The house's own piece for the role in column k, or another that fits; whether one did."""
        b, rng = s.b, s.rng
        items = {n: v for n, v in self.role_pieces(s, role).items() if self.style.pieces[n].floors[0] <= f <= self.style.pieces[n].floors[1]}
        if not items:
            return False
        if role not in s.own:
            s.own[role] = weighted(rng, items)
        first = s.own[role] if rng.random() >= s.ch.mix else weighted(rng, items)
        order = ([first] if first in items else []) + sorted((n for n in items if n != first), key=lambda n: -items[n])
        base = f * b.floor
        roof = b.height - (0.42 if f == b.levels - 1 else 0.12) if f == b.levels - 1 else base + b.floor - 0.10
        for name in order:
            p = self.style.pieces[name]
            if p.more.get("fill"):
                # A panel of a tower's skin: the whole of its column and its floor, edge to edge.
                if not r.clear(t - w * 0.5, t + w * 0.5, base + 0.5):
                    return False
                if self.taken(r, t - w * 0.5 + 0.06, t + w * 0.5 - 0.06, base + 0.06, base + b.floor - 0.06):
                    continue
                self.put(s, r, p, t, base, w / p.w, b.floor / p.h, f)
                r.last[k] = base + b.floor
                return True
            x0, y0, _, x1, y1, z1 = p.box
            half = max(-x0, x1)
            sx = min(p.stretch[1], max(p.stretch[0], min(1.0 + rng.uniform(-0.03, 0.05), (w - 0.06 - 2 * p.room) / (2 * half))))
            if half * sx * 2 > w + 0.02:
                continue
            sill = p.sill if p.sill is not None else s.ch.sill
            y = base + sill
            sy = 1.0
            if y + y1 > roof:
                sy = (roof - y) / y1
                if sy < 0.93:
                    y -= y1 * 0.93 - (roof - y)      # (a lower sill)
                    sy = 0.93
                    if y < base + min(0.0, sill) - 1e-6 or (sill > 0.3 and y < base + 0.3):
                        continue
            if y + y0 * sy < r.last[k] + 0.03 and f > 0:
                continue
            if not r.clear(t - half * sx, t + half * sx, y + max(0.0, y0)):
                return False                         # (a neighbour's wall stands there: nothing at all)
            if self.taken(r, t - half * sx, t + half * sx, y + y0 * sy, y + y1 * sy):
                continue
            self.put(s, r, p, t, y, sx, sy, f)
            r.last[k] = y + y1 * sy
            return True
        return False

    @staticmethod
    def taken(r, lo, hi, y0, y1):
        return any(lo < b and hi > a and y0 < d and y1 > c for a, b, c, d, _ in r.taken)

    def arched(self, s, r, o, mine):
        """The window of a house of prayer: the style's own for it, or the next where that has not the room."""
        items = self.role_pieces(s, "arch")
        first = s.own.setdefault("arch", weighted(s.rng, items)) if items else None
        t = o["t"]
        for name in sorted(items, key=lambda n: (n != first, -items[n])):
            p = self.style.pieces[name]
            w, h = p.more.get("of", (p.w, p.h))      # (the window it is drawn round)
            sx, sy = o["w"] / w, o["h"] / h
            half, y = p.w * sx * 0.5, o["y"] - p.more.get("down", 0.0) * sy
            if "of" in p.more and (t - half < r.t0 + 0.3 or t + half > r.t1 - 0.3 or y + p.h * sy > s.b.height - 0.5
                                   or any(q is not o and abs(q["t"] - t) < half + q["w"] / 2 + 0.25 for q in mine)):
                continue
            if r.clear(t - half, t + half, 1.0):
                self.put(s, r, p, t, y, sx, sy, 0)
                return

    def put_role(self, s, r, role, t, y, w, h, f, exact=False):
        items = self.role_pieces(s, role)
        if not items:
            return
        if role not in s.own:
            s.own[role] = weighted(s.rng, items)
        p = self.style.pieces[s.own[role]]
        if y is None:
            y = f * s.b.floor + (p.sill if p.sill is not None else s.ch.sill)
        self.put(s, r, p, t, y, w / p.w if w else 1.0, h / p.h if h else 1.0, f)

    def put(self, s, r, p, t, y, sx, sy, f):
        """Sets a piece down and cuts its hole."""
        b, rng = s.b, s.rng
        state = weighted(rng, p.states)
        thin = p.thin and b.enter and f <= 1
        key = p.key(state, rng.randrange(p.variants), thin)
        paint = s.paint
        if rng.random() < 0.07:
            paint = tuple(c * rng.uniform(0.7, 1.5) for c in rng.choice(s.ch.paints))      # (this one was painted anew)
        self.add(b, r, key, t, y, 0.0, sx, sy, rng.random(), s, paint)
        x0, y0, _, x1, y1, _ = p.box
        # (Along the edge a piece's x runs the other way.)
        r.taken.append((t - x1 * sx, t - x0 * sx, y + y0 * sy, y + y1 * sy, False))
        if p.cut and p.role not in ("hole", "real_door"):
            half = p.w * sx * 0.5
            self.out.cuts.append((r.a[0], r.a[1], r.d[0], r.d[1], r.edge, t - half, t + half, y, y + p.h * sy))
        if p.cut:
            r.taken.append((t - p.w * sx * 0.5, t + p.w * sx * 0.5, y, y + p.h * sy, True))

    def add(self, b, r, key, t, y, z, sx, sy, seed, s, paint=None, sz=1.0, spin=0.0):
        x, zz = r.at(t, z)
        ax, az = -r.d[0], -r.d[1]
        ox, oz = r.out
        if spin:
            c, q = math.cos(spin), math.sin(spin)
            ax, az, ox, oz = ax * c - ox * q, az * c - oz * q, ax * q + ox * c, az * q + oz * c
        cell = (int(math.floor(x / 300.0)), int(math.floor(zz / 300.0)))
        self.out.places.setdefault((key, b.wall, cell), []).extend(
            (ax * sx, 0.0, az * sx, 0.0, sy, 0.0, ox * sz, 0.0, oz * sz, x, y, zz) + tuple(r.tint) + (seed,) + tuple(paint or s.paint) + tuple(s.trim))
        self.out.count[key] = self.out.count.get(key, 0) + 1

    # ---- what runs round the house

    def height_of(self, b, anchor):
        if anchor == "top":
            return b.height
        if anchor == "cap":
            return b.top
        if anchor == "last":
            return (b.levels - 1) * b.floor if b.levels > 2 else None
        return anchor * b.floor if anchor < b.levels else None

    def courses_of(self, s):
        b = s.b
        n = len(b.poly)
        for name, anchor in s.ch.courses:
            c = self.style.courses[name]
            y = self.height_of(b, anchor)
            if y is None or (anchor == "cap" and b.parapet <= 0):
                continue
            lo, hi = y + min(p[1] for p in c.profile), y + max(p[1] for p in c.profile)
            # Stretches that show, less what stands across them; joined at corners into one path.
            pieces = []
            for r in s.runs:
                for u0, u1 in r.free(lo):
                    gaps = sorted((a, q) for a, q, y0, y1, hole in r.taken if y0 < hi - 0.02 and y1 > lo + 0.02 and (hole or anchor == 0))
                    at = u0
                    for g0, g1 in gaps:
                        if g0 > at + 0.05:
                            pieces.append((r, at, min(g0, u1)))
                        at = max(at, g1)
                        if at >= u1:
                            break
                    if at < u1 - 0.05:
                        pieces.append((r, at, u1))
            paths, now = [], []
            for r, u0, u1 in pieces:
                joined = now and now[-1][0].t1 == now[-1][2] and u0 == r.t0 and abs(now[-1][0].t1 - now[-1][0].edge) < 1e-6 and r.t0 == 0.0 and (now[-1][0].i + 1) % n == r.i
                if now and not joined:
                    paths.append(now)
                    now = []
                now = now + [(r, u0, u1)]
            if now:
                paths.append(now)
            if len(paths) > 1:                # (round the last corner to the first)
                (r0, a0, _), (r1, _, b1) = paths[0][0], paths[-1][-1]
                if a0 == r0.t0 == 0.0 and b1 == r1.t1 and abs(r1.t1 - r1.edge) < 1e-6 and (r1.i + 1) % n == r0.i:
                    paths[0] = paths.pop() + paths[0]
            for path in paths:
                self.course(s, c, path, y)

    def course(self, s, c, path, y):
        b = s.b
        n = len(b.poly)
        colour = {mesh.STONE: s.trim, mesh.STONE2: tuple(q * k for q, k in zip(s.trim, (0.74, 0.50, 0.38)))}.get(c.s, s.paint if c.s in (mesh.PAINT, mesh.CLOTH) else s.trim)
        (r0, u0, _), (r1, _, u1) = path[0], path[-1]
        closed = len(path) == n and (r1.i + 1) % n == r0.i and u0 == 0.0 and abs(u1 - r1.edge) < 1e-6 and len({q[0].i for q in path}) == n
        # (Along the edge's own direction the street is to the right seen from above: the profile's `out`.)
        pts = [r0.at(u0)] + [r.at(e) for r, _, e in path]
        if closed:
            pts.pop()
        turns = [None, None]
        if not closed:
            # Cut to a mitre where the wall turns on at an outer corner.
            if abs(u0) < 1e-6:
                turns[0] = self.beyond(b, r0.i, -1)
            if abs(u1 - r1.edge) < 1e-6:
                turns[1] = self.beyond(b, r1.i, 1)
        x, z = pts[0]
        key = (int(math.floor(x / CELL)), int(math.floor(z / CELL)))
        m = self.out.courses.get(key)
        if m is None:
            m = self.out.courses[key] = mesh.Mesh(b.seed)
        ox, oz = (key[0] + 0.5) * CELL, (key[1] + 0.5) * CELL
        strip(m, [(p[0] - ox, y, p[1] - oz) for p in pts], c.profile, c.s, colour, closed, turns)
        if c.piece:
            for r, a, e in path:
                left = int(round((e - a) / c.every))
                if left < 1:
                    continue
                step = (e - a) / left
                t = a
                for name, many in c.piece:        # (as many of the long ones as go in, then single ones)
                    p = self.style.pieces[name]
                    while left >= many:
                        self.add(b, r, p.key("", s.rng.randrange(p.variants), False), t + step * many * 0.5, y + c.down, c.out, step / c.every if many > 1 else 1.0, 1.0, s.rng.random(), s)
                        t += step * many
                        left -= many

    def beyond(self, b, i, way):
        """The direction of the edge before or after edge i when the corner between them is an outer one; else None."""
        n = len(b.poly)
        j = (i + way) % n
        a, q = b.poly[j], b.poly[(j + 1) % n]
        l = math.dist(a, q)
        p0, p1 = b.poly[i], b.poly[(i + 1) % n]
        e = math.dist(p0, p1)
        if l < 0.05 or e < 0.05:
            return None
        d, o = ((q[0] - a[0]) / l, (q[1] - a[1]) / l), ((p1[0] - p0[0]) / e, (p1[1] - p0[1]) / e)
        turn = (o[0] * d[1] - o[1] * d[0]) * way
        if turn < 0.05 or d[0] * o[0] + d[1] * o[1] < -0.8:
            return None
        return (d[0], 0.0, d[1])

    def finish(self, s):
        b = s.b
        for what, a0, a1 in s.ch.finish:
            y0, y1 = self.height_of(b, a0), self.height_of(b, a1)
            if y0 is None:
                continue
            y1 = b.top if y1 is None else y1
            for r in s.runs:
                self.out.bands.append((r.a[0], r.a[1], r.d[0], r.d[1], r.edge, r.t0, r.t1, y0 - (0.5 if a0 == 0 else 0.0), y1, float(self.bases[what])))
            if s.ch.frame and what == "brick":
                self.frame(s, y0, y1)

    def frame(self, s, y0, y1):
        """The concrete skeleton that brick was filled into: columns between the bays, a beam at each floor."""
        b, w = s.b, s.ch.frame
        for r in s.runs:
            if not r.columns:
                continue
            x, z = r.at(r.t0)
            key = (int(math.floor(x / CELL)), int(math.floor(z / CELL)))
            m = self.out.courses.setdefault(key, None) or mesh.Mesh(b.seed)
            self.out.courses[key] = m
            ox, oz = (key[0] + 0.5) * CELL, (key[1] + 0.5) * CELL
            shade = 0.25 * s.rng.uniform(0.85, 1.15)
            grey = tuple(shade * k for k in (1.0, 0.94, 0.84))
            posts = [r.t0 + w * 0.5] + [(a[0] + q[0]) * 0.5 for a, q in zip(r.columns, r.columns[1:])] + [r.t1 - w * 0.5]
            r.posts = posts
            for t in posts:
                if r.clear(t - w * 0.5, t + w * 0.5, y1 - 0.6):
                    self.block(m, r, t - w * 0.5, t + w * 0.5, y0, y1 - 0.02, 0.022, grey, ox, oz)
            f = int(round(y0 / b.floor))
            while f <= b.levels:
                y = f * b.floor
                for a, q in r.free(y):
                    self.block(m, r, a, q, y - 0.30, y + 0.0, 0.03, grey, ox, oz)
                f += 1

    @staticmethod
    def block(m, r, t0, t1, y0, y1, out, colour, ox, oz):
        """A slab lying on the wall, its corners taken off."""
        c = 0.012
        pts = [(t0, y0, 0.0), (t0 + c, y0 + c, out), (t1 - c, y0 + c, out), (t1, y0, 0.0), (t1, y1, 0.0), (t1 - c, y1 - c, out), (t0 + c, y1 - c, out), (t0, y1, 0.0)]
        P = []
        for t, y, z in pts:
            x, zz = r.at(t, z)
            P.append((x - ox, y, zz - oz))
        o, d = (r.out[0], 0.0, r.out[1]), (r.d[0], 0.0, r.d[1])
        k = 0.7
        for q, n in (((1, 2, 5, 6), o), ((0, 3, 2, 1), (o[0] * k, -k, o[2] * k)), ((7, 6, 5, 4), (o[0] * k, k, o[2] * k)), ((0, 1, 6, 7), (o[0] * k - d[0] * k, 0, o[2] * k - d[2] * k)), ((3, 4, 5, 2), (o[0] * k + d[0] * k, 0, o[2] * k + d[2] * k))):
            flat(m, [P[j] for j in q], [(pts[j][0], pts[j][1]) for j in q], n, mesh.CONCRETE, colour, 0.0 if n is o else 0.6)

    # ---- what people hung on it

    def hang(self, s):
        b, rng = s.b, s.rng
        for name, share, where in s.ch.extras:
            p = self.style.pieces[name]
            key = lambda: p.key(weighted(rng, p.states), rng.randrange(p.variants), False)      # noqa: E731
            for r in s.runs:
                street = [h == 0.0 for h in r.near]
                if where == "under":
                    for lo, hi, y0, y1, hole in list(r.taken):
                        if not hole or y0 < b.floor + 0.3 or rng.random() > share:
                            continue
                        t = (lo + hi) / 2 + rng.uniform(-0.12, 0.12)
                        y = y0 - (0.70 if name == "ac" else 0.08)
                        if self.taken(r, t - 0.5, t + 0.5, y + p.box[1] + 0.02, y0 - 0.21) or not r.clear(t - 0.6, t + 0.6, y - 0.5) or not self.reaches(r, t, 1.4, y - 0.4):
                            continue
                        self.add(b, r, key(), t, y, 0.0, 1.0, 1.0, rng.random(), s)
                        r.taken.append((t - 0.5, t + 0.5, y + p.box[1], y + p.box[4], False))
                elif where == "roof" and rng.random() < share and any(street):
                    for _ in range(rng.choice((1, 1, 2, 3))):
                        t = rng.uniform(r.t0 + 0.5, r.t1 - 0.5) if r.t1 - r.t0 > 1.4 else None
                        if t is not None and b.parapet > 0:
                            self.add(b, r, key(), t, b.top + 0.045, -0.13, 1.0, 1.0, rng.random(), s, spin=math.radians(self.south(r) + rng.uniform(-14, 14)))
                elif where == "corner" and rng.random() < share and r.t1 - r.t0 > 2.0:
                    t = r.t0 + 0.24 if rng.random() < 0.5 else r.t1 - 0.24
                    if r.clear(t - 0.1, t + 0.1, 0.5) and not self.taken(r, t - 0.12, t + 0.12, 0.2, b.height):
                        n = max(1, int(round((b.height - 0.1) / 3.6)))
                        for k in range(n):
                            self.add(b, r, key(), t, 0.05 + k * (b.height - 0.1) / n, 0.0, 1.0, (b.height - 0.1) / n / 3.6, rng.random(), s)
                elif where == "door":
                    for t in r.doors:
                        if rng.random() < share:
                            u = t + rng.choice((-1.25, 1.25))
                            if r.t0 + 0.3 < u < r.t1 - 0.3 and not self.taken(r, u - 0.15, u + 0.15, 2.3, 3.0):
                                self.add(b, r, key(), u, 2.85, 0.0, 1.0, 1.0, rng.random(), s)
                elif where == "foot" and rng.random() < share:
                    t = rng.uniform(r.t0 + 0.4, r.t1 - 0.4) if r.t1 - r.t0 > 1.2 else None
                    if t is not None and r.clear(t - 0.3, t + 0.3, 0.5) and not self.taken(r, t - 0.25, t + 0.25, 0.8, 2.6):
                        self.add(b, r, key(), t, 1.05, 0.0, 1.0, 1.0, rng.random(), s)
                        r.taken.append((t - 0.25, t + 0.25, 1.05, 2.8, False))
                elif where == "run" and rng.random() < share:
                    y = b.floor - rng.uniform(0.30, 0.42)
                    for a, q in r.free(1.0):
                        n = max(1, int(round((q - a) / 6.0)))
                        if q - a > 2.5:
                            for k in range(n):
                                self.add(b, r, key(), a + (q - a) * (k + 0.5) / n, y, 0.0, (q - a) / n / 6.0, 1.0, rng.random(), s)
                elif where == "shop":
                    for t, w in r.shops:
                        if rng.random() < share and self.reaches(r, t, 2.6, 1.5):
                            top = max((d for a, q, c, d, hole in r.taken if a < t < q and c < 1.0), default=2.6)
                            self.add(b, r, key(), t, min(top + 0.06, b.floor - 0.12), 0.0, min(1.08, (w - 0.1) / 2.75), 1.0, rng.random(), s)
                elif where == "quoins":
                    self.quoins(s, r, p, share)
                elif where == "columns" and rng.random() < share and b.parapet > 0:
                    for t in getattr(r, "posts", ()):
                        if rng.random() < 0.8:
                            self.add(b, r, key(), t, b.top + 0.04, 0.0, 1.0, 1.0, rng.random(), s)

    @staticmethod
    def south(r):
        """How far to turn what stands on this wall so that it looks south-east, where the satellites are (degrees)."""
        face = math.degrees(math.atan2(r.out[0], r.out[1]))
        return -((45.0 - face + 180.0) % 360.0 - 180.0)

    def quoins(self, s, r, p, share):
        """Corner stones where this wall meets the next of the same house at an outer corner, both showing."""
        if s.rng.random() > share and "quoins" not in s.own:
            s.own["quoins"] = False
        if s.own.get("quoins") is False:
            return
        s.own["quoins"] = True
        b = s.b
        n = len(b.poly)
        for q in s.runs:
            if (r.i + 1) % n != q.i or abs(r.t1 - r.edge) > 1e-6 or q.t0 != 0.0:
                continue
            after = self.beyond(b, r.i, 1)
            if after is None or abs(r.d[0] * after[0] + r.d[1] * after[2]) > 0.35:
                continue
            # Standing pillars of ten courses, one over another from the plinth to the cornice.
            foot, top = max(0.72, r.near[-1], q.near[0]), b.height - 0.64
            tall = p.box[4]
            rows = int(round((top - foot) / tall))
            for k in range(rows):
                y, sy = foot + (top - foot) * k / rows, (top - foot) / rows / tall
                # (On the first wall the corner is at the piece's x = 0; on the second it is seen in a mirror.)
                self.add(b, r, p.key("", 0, False), r.edge, y, 0.0, 1.0, sy, s.rng.random(), s)
                self.add(b, q, p.key("", 1, False), 0.0, y, 0.0, -1.0, sy, s.rng.random(), s)

    def slits(self, b, rng):
        """The narrow gap between two houses, closed a hand's depth behind their fronts."""
        g = self.city.ground
        n = len(b.poly)
        for i in range(n):
            for way in (1, -1):
                a, q = b.poly[i], b.poly[(i + 1) % n]
                e = math.dist(a, q)
                if e < 0.6:
                    continue
                d = ((q[0] - a[0]) / e * way, (q[1] - a[1]) / e * way)
                out = ((q[1] - a[1]) / e, -(q[0] - a[0]) / e)
                v = q if way > 0 else a
                # Past the corner along the wall's own line, a little behind it: how far to the next house?
                gap = None
                for k in range(1, 15):
                    u = 0.05 * k
                    h = g.high(v[0] + d[0] * u - out[0] * 0.25, v[1] + d[1] * u - out[1] * 0.25)
                    if h > 0.0:
                        gap = (u, h)
                        break
                if gap is None or gap[0] <= 0.05 or gap[1] == b.top or g.high(v[0] + d[0] * 0.03 + out[0] * 0.3, v[1] + d[1] * 0.03 + out[1] * 0.3) > 0.0:
                    continue
                if (b.index, gap[1]) in self.__dict__.setdefault("shut", set()):
                    continue
                self.shut.add((b.index, gap[1]))
                x, z = v[0] - out[0] * 0.12, v[1] - out[1] * 0.12
                p0, p1 = (x - d[0] * 0.05, z - d[1] * 0.05), (x + d[0] * gap[0], z + d[1] * gap[0])
                y1 = min(b.top, gap[1])
                w = self.out.walls.setdefault(b.wall, mesh.Part())
                j = w.count()
                for (px, pz), y in ((p0, -0.3), (p1, -0.3), (p1, y1), (p0, y1)):
                    w.v.extend((px, y, pz))
                    w.n.extend((out[0], 0.0, out[1]))
                    w.uv.extend((0.0, 0.0))
                    w.uv2.extend((0.0, 0.0))
                    w.c.extend(tuple(min(255, int(255 * k)) for k in b.tint) + (255,))
                w.i.extend((j, j + 1, j + 2, j, j + 2, j + 3))


# ---- courses' own mesh: what a corner carries is not as in a piece (it is not an instance): its colour (sRGB)
# in the vertex colour's rgb, the surface in its alpha, and in uv1 how open it is to the sky and how much an edge.

def srgb(c):
    return int(255 * max(0.0, min(1.0, c * 12.92 if c < 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)))


def part_of(m):
    if "solid" not in m.parts:
        m.parts["solid"] = mesh.Part()
    return m.parts["solid"]


def flat(m, pts, uv, n, s, colour, edge):
    part = part_of(m)
    j = part.count()
    rgba = tuple(srgb(c) for c in colour) + (s * 16,)
    n = mesh.unit(n)
    for p, q in zip(pts, uv):
        part.v.extend(p)
        part.n.extend(n)
        part.uv.extend(q)
        part.uv2.extend((1.0, edge))
        part.c.extend(rgba)
    part.i.extend((j, j + 1, j + 2, j, j + 2, j + 3))


PROFILES = {}


def openness(profile):
    """How much of the sky each corner of a moulding sees: less in its hollows and under its shelves."""
    out = []
    for k, (o, u) in enumerate(profile):
        shade = 1.0
        for (a0, b0), (a1, b1) in zip(profile, profile[1:]):
            a = max(a0, a1)
            above = min(b0, b1) - u
            if a > o + 0.012 and above > -0.004:
                shade = min(shade, 1.0 - 0.75 * min(1.0, (a - o) / (above + 0.06 + (a - o))))
        out.append(shade)
    return out


def strip(m, path, profile, s, colour, closed, turns):
    """`Mesh.sweep` along a level path, written for a whole city's worth of them."""
    part = part_of(m)
    key = id(profile)
    if key not in PROFILES:
        nor = []
        for a, c in zip(profile, profile[1:]):
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append(((c[1] - a[1]) / l, (a[0] - c[0]) / l))
        soft = openness(profile)
        run, segs = 0.0, []
        for j, (a, c) in enumerate(zip(profile, profile[1:])):
            na = nc = nor[j]
            ea = ec = 0.0
            if j:
                k = nor[j - 1][0] * nor[j][0] + nor[j - 1][1] * nor[j][1]
                na = mesh._mean(nor[j - 1], nor[j]) if k > 0.7 else nor[j]
                ea = 1.0 if k < 0.8 and nor[j - 1][0] * nor[j][1] - nor[j - 1][1] * nor[j][0] > 0 else 0.0
            if j + 1 < len(nor):
                k = nor[j + 1][0] * nor[j][0] + nor[j + 1][1] * nor[j][1]
                nc = mesh._mean(nor[j + 1], nor[j]) if k > 0.7 else nor[j]
                ec = 1.0 if k < 0.8 and nor[j][0] * nor[j + 1][1] - nor[j][1] * nor[j + 1][0] > 0 else 0.0
            l = math.hypot(c[0] - a[0], c[1] - a[1])
            segs.append((a, c, na, nc, run, run + l, ea, ec, soft[j], soft[j + 1]))
            run += l
        flat_ = profile if mesh.area(profile) > 0 else profile[::-1]
        PROFILES[key] = (segs, flat_, mesh.triangles(mesh.clean(flat_)), mesh.clean(flat_))
    segs, _, ends, ring = PROFILES[key]
    n = len(path)
    rgba = tuple(srgb(c) for c in colour) + (s * 16,)
    V, N, U, W, C, I = part.v, part.n, part.uv, part.uv2, part.c, part.i
    frames = []
    for i in range(n):
        before = mesh.unit(mesh.add(path[i], path[i - 1], -1)) if (i or closed) else turns[0]
        after = mesh.unit(mesh.add(path[(i + 1) % n], path[i], -1)) if (i < n - 1 or closed) else turns[1]
        a, c = before or after, after or before
        # (The street: to the right of the way the edge runs, seen from above with x to the right and z down.)
        ra, rc = (a[2], -a[0]), (c[2], -c[0])
        mx, mz = ra[0] + rc[0], ra[1] + rc[1]
        l = math.hypot(mx, mz) or 1.0
        mx, mz = mx / l, mz / l
        k = 1.0 / max(0.3, mx * ra[0] + mz * ra[1])
        frames.append((mx * k, mz * k))
    along = 0.0
    for i in range(n if closed else n - 1):
        p, q = path[i], path[(i + 1) % n]
        l = math.dist(p, q)
        if l < 1e-4:
            continue
        d = ((q[0] - p[0]) / l, (q[2] - p[2]) / l)
        ox, oz = d[1], -d[0]
        (ax, az), (bx, bz) = frames[i], frames[(i + 1) % n]
        for a, c, na, nc, ua, uc, ea, ec, sa, sc in segs:
            j = len(V) // 3
            V.extend((p[0] + ax * a[0], p[1] + a[1], p[2] + az * a[0], q[0] + bx * a[0], q[1] + a[1], q[2] + bz * a[0], q[0] + bx * c[0], q[1] + c[1], q[2] + bz * c[0], p[0] + ax * c[0], p[1] + c[1], p[2] + az * c[0]))
            N.extend((ox * na[0], na[1], oz * na[0]) * 2)
            N.extend((ox * nc[0], nc[1], oz * nc[0]) * 2)
            U.extend((ua, along, ua, along + l, uc, along + l, uc, along))
            W.extend((sa, ea, sa, ea, sc, ec, sc, ec))
            C.extend(rgba * 4)
            I.extend((j, j + 1, j + 2, j, j + 2, j + 3))
        along += l
    if not closed:
        for at, frame, look in ((path[0], frames[0], mesh.unit(mesh.add(path[0], path[1], -1))), (path[-1], frames[-1], mesh.unit(mesh.add(path[-1], path[-2], -1)))):
            j = len(V) // 3
            for a in ring:
                V.extend((at[0] + frame[0] * a[0], at[1] + a[1], at[2] + frame[1] * a[0]))
                N.extend(look)
                U.extend((a[0], a[1]))
                W.extend((0.9, 0.0))
                C.extend(rgba)
            for a, c, d in ends:
                I.extend((j + a, j + c, j + d))


# ---- a look at it without Unreal (see.py)

def scene(style, saved, seed, city):
    from . import build, see
    where, index = build.pieces(style)
    style_name = style.name
    if city:
        name, q = city
        c = City(name)
        x, z, tx, tz = q[:4]
        y, ty = (q[4], q[5]) if len(q) > 5 else (1.7, 5.0)
        reach = max(30.0, math.dist((x, z), (tx, tz)) * 1.6)
        layer = Layer(style, c, ((x + tx) / 2, (z + tz) / 2, reach))
        eye, to, fov = (x, y, z), (tx, ty, tz), 80
    else:
        c = street(style, seed)
        layer = Layer(style, c, (0, 0, 1e6))
        eye, to, fov = (-c.long * 0.42, 1.7, -9.0), (c.long * 0.04, 6.0, 0.0), 80
    out = layer.run()
    made, extra = [], []
    # The walls themselves, cut as the importer will cut them.
    for b in c.buildings:
        if layer.near and min(math.dist(p, layer.near[:2]) for p in b.poly) > layer.near[2]:
            continue
        m = mesh.Mesh(1)
        cut_walls(m, b, [k for k in out.cuts if any(abs(k[0] - p[0]) < 1e-6 and abs(k[1] - p[1]) < 1e-6 for p in b.poly)])
        m.wind()
        extra.append((m, tuple((k / 1.055 + 0.052) ** 2.4 * q for k, q in zip(b.tint, see.WALL_TINT))))
    ground = mesh.Mesh(2)
    ground.face([(-900, -0.02, -900), (900, -0.02, -900), (900, -0.02, 900), (-900, -0.02, 900)], mesh.CONCRETE, n=(0, 1, 0))
    extra.append((ground, (0.5, 0.5, 0.5)))
    for key, m in out.courses.items():
        q = mesh.Mesh(1)
        o = ((key[0] + 0.5) * CELL, 0.0, (key[1] + 0.5) * CELL)
        p = m.parts["solid"]
        v = p.v[:]
        for k in range(0, len(v), 3):
            v[k] += o[0]
            v[k + 2] += o[2]
        t = mesh.Part()
        t.v, t.n, t.uv, t.i = v, p.n, p.uv, p.i
        t.uv2 = mesh.array.array("f", bytes(4 * len(p.uv2)))
        t.c = p.c[:]
        for k in range(0, len(t.c), 4):
            t.c[k], t.c[k + 1], t.c[k + 2] = int(255 * p.uv2[k // 2 + 1] * 0.8), int(255 * p.uv2[k // 2]), 128
        q.parts["solid"] = t
        q.wind()
        extra.append((q, see.WALL_TINT))
    keys = sorted({k[0] for k in out.places})
    where2 = os.path.join(saved, style_name + "_scene")
    build.gather(where, index, keys, [("x%d" % i, m) for i, (m, _) in enumerate(extra)], where2)
    number = {k: i for i, k in enumerate(keys)}
    s = []
    for (key, _, _), f in out.places.items():
        for i in range(0, len(f), 22):
            s.append((number[key], f[i:i + 12], tuple((k / 1.055 + 0.052) ** 2.4 * q for k, q in zip(f[i + 12:i + 15], see.WALL_TINT)), f[i + 16:i + 19], f[i + 19:i + 22]))
    for i, (_, colour) in enumerate(extra):
        s.append((len(keys) + i, (1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0), colour, (0.2, 0.2, 0.2), see.TRIM_TINT))
    print("%d pieces placed, characters %s" % (sum(out.count.values()), out.characters))
    return where2, s, eye, to, fov


def cut_walls(m, b, cuts):
    """A building's walls with their holes (for the picture; in the engine WowFronts.cpp cuts the real ones)."""
    n = len(b.poly)
    for i in range(n):
        a, q = b.poly[i], b.poly[(i + 1) % n]
        e = math.dist(a, q)
        if e < 0.05:
            continue
        d, out = ((q[0] - a[0]) / e, (q[1] - a[1]) / e), None
        out = (d[1], -d[0])
        mine = [k[5:9] for k in cuts if abs(k[0] - a[0]) < 1e-6 and abs(k[1] - a[1]) < 1e-6 and abs(k[2] - d[0]) < 1e-6 and abs(k[3] - d[1]) < 1e-6]
        mine += [(o["t"] - o["w"] / 2, o["t"] + o["w"] / 2, o["y"], o["y"] + o["h"]) for o in b.openings if o["edge"] == i and o.get("hole")]
        rects = [(0.0, e, 0.0, b.top)]
        for u0, u1, y0, y1 in mine:
            left = []
            for r in rects:
                if u0 >= r[1] or u1 <= r[0] or y0 >= r[3] or y1 <= r[2]:
                    left.append(r)
                    continue
                left += [k for k in ((r[0], u0, r[2], r[3]), (u1, r[1], r[2], r[3]), (max(r[0], u0), min(r[1], u1), r[2], y0), (max(r[0], u0), min(r[1], u1), y1, r[3])) if k[1] - k[0] > 1e-5 and k[3] - k[2] > 1e-5]
            rects = left
        for u0, u1, y0, y1 in rects:
            P = [(a[0] + d[0] * u, y, a[1] + d[1] * u) for u, y in ((u0, y0), (u1, y0), (u1, y1), (u0, y1))]
            m.face(P, mesh.WALL, n=(out[0], 0, out[1]))
    roof = mesh.triangles(b.poly if mesh.area(b.poly) > 0 else b.poly[::-1])
    p = b.poly if mesh.area(b.poly) > 0 else b.poly[::-1]
    for t in roof:
        m.face([(p[k][0], b.height, p[k][1]) for k in t], mesh.WALL, n=(0, 1, 0))


def street(style, seed):
    """A made-up street of plots, a house of each character twice."""
    rng = random.Random(seed)
    c = City.__new__(City)
    c.name, c.looks = "street", [dict(textures={}, params={})]
    c.record = {"city": "", "bay": 3.0, "style": style.name}
    c.buildings = []
    x = 0.0
    names = [k for k, v in style.characters.items() if v.weight > 0]
    plots = names * 2
    total = 0.0
    ways = []
    for k in plots:
        w = rng.uniform(9, 15)
        ways.append(w)
        total += w
    x = -total / 2
    for k, (name, w) in enumerate(zip(plots, ways)):
        levels = rng.randint(4, 5)
        h = levels * rng.uniform(3.4, 3.7)
        # (The street runs along x on the side of smaller z.)
        poly = [[x + w - 0.02, 12.0], [x + 0.02, 12.0], [x + 0.02, 0.0], [x + w - 0.02, 0.0]]
        if mesh.area(poly) < 0:
            poly = poly[::-1]
        r = dict(poly=poly, height=h, levels=levels, kind="house", wall=0, tint=[rng.uniform(0.8, 0.98)] * 3, seed=rng.randrange(1 << 20), enter=False, houses=[], openings=[])
        b = Building(r, k)
        b.character = name
        c.buildings.append(b)
        x += w
    old = style.pick
    style.pick = lambda b, city: getattr(b, "character", None) or (old(b, city) if old else None)
    c.ground = Ground(c.buildings)
    c.x = c.z = 0.0
    c.radius, c.long = 1e6, total
    return c
