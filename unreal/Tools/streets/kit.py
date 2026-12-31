"""Shapes for the streets' things, worked out in plain Python: boxes with worn edges, turned pots,
bent tubes, hanging cloth, heaps of fruit. Metres; y up; a thing's front looks along +z, its middle on
the ground at the origin. Tools/make_streets.py writes them out for Unreal.

What a corner carries besides its place: `uv` in metres (a texture's own size is the material's
business) or a place on a printed sheet; `uv2` = (how much of its colour the instance's paint gives,
how much the wind moves it); its colour, sRGB, and in the fourth byte which look it has (looks.py)."""

import array
import json
import math
import random

import looks

TAU = 2 * math.pi


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def size(a):
    return math.sqrt(dot(a, a))


def unit(a):
    s = size(a) or 1.0
    return (a[0] / s, a[1] / s, a[2] / s)


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def rgb(text):
    """'#c8a060' as three numbers."""
    return tuple(int(text[i:i + 2], 16) / 255.0 for i in (1, 3, 5))


def shade(c, k):
    return tuple(min(1.0, x * k) for x in c)


class Turn:
    """A place, a way round and a size: three columns and an origin."""

    def __init__(self, x=(1, 0, 0), y=(0, 1, 0), z=(0, 0, 1), o=(0, 0, 0)):
        self.x, self.y, self.z, self.o = x, y, z, o

    def point(self, p):
        return tuple(self.x[i] * p[0] + self.y[i] * p[1] + self.z[i] * p[2] + self.o[i] for i in range(3))

    def way(self, d):
        # (Sizes are even or nearly so: a normal turns as a direction does.)
        return unit(tuple(self.x[i] * d[0] + self.y[i] * d[1] + self.z[i] * d[2] for i in range(3)))

    def then(self, inner):
        o = self.point(inner.o)
        f = lambda d: tuple(self.x[i] * d[0] + self.y[i] * d[1] + self.z[i] * d[2] for i in range(3))  # noqa: E731
        return Turn(f(inner.x), f(inner.y), f(inner.z), o)


def at(x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
    """Set down at a place: turned about y by `yaw`, then tipped about x by `pitch`, about z by `roll` (degrees)."""
    a, b, c = math.radians(yaw), math.radians(pitch), math.radians(roll)
    cy, sy, cp, sp, cr, sr = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(c), math.sin(c)

    def turned(v):
        x, y, z = v
        x, y = x * cr - y * sr, x * sr + y * cr
        y, z = y * cp - z * sp, y * sp + z * cp
        x, z = x * cy + z * sy, -x * sy + z * cy
        return (x * scale, y * scale, z * scale)

    return Turn(turned((1, 0, 0)), turned((0, 1, 0)), turned((0, 0, 1)), (x, y, z))


def curve(pts, n=4):
    """A bent wire through a few points, made smooth: `n` pieces between every two."""
    out = []
    for k in range(len(pts) - 1):
        a, b, c, d = pts[max(0, k - 1)], pts[k], pts[k + 1], pts[min(len(pts) - 1, k + 2)]
        for j in range(n):
            t = j / n
            out.append(tuple(0.5 * (2 * b[i] + (c[i] - a[i]) * t + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * t * t + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * t ** 3) for i in range(len(b))))
    return out + [tuple(pts[-1])]


class Section:
    def __init__(self):
        self.v, self.n, self.uv, self.uv2, self.c, self.i = [], [], [], [], [], []


class Shape:
    def __init__(self, name="", surface="wood", nanite=True):
        self.name, self.surface, self.nanite = name, surface, nanite
        self.sections = {}
        self.solid = []
        self.bulbs = []        # where light bulbs hang (with a colour)
        self.vapour = []       # where steam or smoke rises: (x, y, z, "steam" | "smoke")
        self.now = Turn()
        self.mat, self.col, self.paint, self.sway = "wood", (1, 1, 1), 0.0, 0.0
        self.rand = random.Random(name)

    # ---- What the next faces are made of, and where they go.

    def of(self, mat, col=None, paint=0.0, sway=0.0):
        self.mat, self.paint, self.sway = mat, paint, sway
        if col is not None:
            self.col = rgb(col) if isinstance(col, str) else col
        return self

    def go(self, turn):
        """Everything drawn inside `with` is set down by `turn`."""
        shape = self

        class Held:
            def __enter__(self):
                self.was = shape.now
                shape.now = shape.now.then(turn)
                return shape

            def __exit__(self, *_):
                shape.now = self.was

        return Held()

    def corner(self, p, n, uv, col=None, sway=None):
        s = self.sections.get(self.mat)
        if s is None:
            s = self.sections[self.mat] = Section()
        s.v.append(self.now.point(p))
        s.n.append(self.now.way(n))
        s.uv.append(uv)
        s.uv2.append((self.paint, self.sway if sway is None else sway))
        s.c.append(tuple(col or self.col)[:3])
        return len(s.v) - 1

    def face(self, *k):
        s = self.sections[self.mat].i
        for j in range(1, len(k) - 1):
            s += (k[0], k[j], k[j + 1])

    def quad(self, a, b, c, d, n=None, uv=None):
        n = n or unit(cross(sub(b, a), sub(d, a)))
        w, h = size(sub(b, a)), size(sub(d, a))
        uv = uv or ((0, 0), (w, 0), (w, h), (0, h))
        self.face(*[self.corner(p, n, t) for p, t in zip((a, b, c, d), uv)])

    # ---- Boxes

    def box(self, c, s, bevel=0.004, uv=None, skip=""):
        """`c` its middle, `s` its sizes. The edges are worn round (`bevel`); its grain runs along its
        longest side. `skip`: faces left out, of "xXyYzZ" (small: the lower one)."""
        hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
        b = min(bevel, hx * 0.45, hy * 0.45, hz * 0.45)
        shift = uv or (self.rand.random() * 3, self.rand.random() * 3)
        long_ = max(range(3), key=lambda k: s[k])
        ins = {}

        def edge(axis, sign, u, v):
            """A corner of the face `axis`,`sign`, drawn in by the bevel."""
            key = (axis, sign, u, v)
            if key not in ins:
                h = (hx, hy, hz)
                p = [0, 0, 0]
                o = [k for k in range(3) if k != axis]
                p[axis] = sign * h[axis]
                p[o[0]] = u * (h[o[0]] - b)
                p[o[1]] = v * (h[o[1]] - b)
                n = [0, 0, 0]
                n[axis] = sign
                q = (c[0] + p[0], c[1] + p[1], c[2] + p[2])
                along, across = (o[0], o[1]) if o[0] == long_ else (o[1], o[0]) if o[1] == long_ else (o[0], o[1])
                ins[key] = self.corner(q, n, (p[along] + shift[0] + axis * 0.37, p[across] + shift[1] + axis * 0.21))
            return ins[key]

        names = "xXyYzZ"
        for axis in range(3):
            for sign in (-1, 1):
                if names[axis * 2 + (sign > 0)] in skip:
                    continue
                self.face(edge(axis, sign, -1, -1), edge(axis, sign, 1, -1), edge(axis, sign, 1, 1), edge(axis, sign, -1, 1))
        if b < 0.0012:
            return self
        lone = lambda a, s_: names[a * 2 + (s_ > 0)] in skip  # noqa: E731
        for a1, a2, a3 in ((0, 1, 2), (0, 2, 1), (1, 2, 0)):
            for s1 in (-1, 1):
                for s2 in (-1, 1):
                    if lone(a1, s1) or lone(a2, s2):
                        continue

                    def on(axis, sign, other, osign, w):
                        o = [k for k in range(3) if k != axis]
                        uvs = {other: osign, a3: w}
                        return edge(axis, sign, uvs[o[0]], uvs[o[1]])

                    self.face(on(a1, s1, a2, s2, -1), on(a1, s1, a2, s2, 1), on(a2, s2, a1, s1, 1), on(a2, s2, a1, s1, -1))
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    if not (lone(0, sx) or lone(1, sy) or lone(2, sz)):
                        self.face(edge(0, sx, sy, sz), edge(1, sy, sx, sz), edge(2, sz, sx, sy))
        return self

    def beam(self, a, b, wide, tall, bevel=0.004, up=(0, 1, 0)):
        """A squared timber from `a` to `b`."""
        d = sub(b, a)
        long_ = size(d)
        z = unit(d)
        x = unit(cross(up, z)) if abs(dot(up, z)) < 0.98 else (1, 0, 0)
        y = cross(z, x)
        with self.go(Turn(x, y, z, mix(a, b, 0.5))):
            self.box((0, 0, 0), (wide, tall, long_), bevel)
        return self

    # ---- Round things

    def lathe(self, profile, sides=20, crease=35.0, closed=False, uv=None, col=None):
        """`profile`: (radius, height) from the bottom up, turned about y. Edges sharper than `crease`
        degrees stay sharp. `col(k)`: the colour at a ring."""
        ways = []
        for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
            s = math.hypot(r1 - r0, y1 - y0) or 1.0
            ways.append(((y1 - y0) / s, -(r1 - r0) / s))
        run = 0.0
        last = None
        sharp = math.cos(math.radians(crease))
        for k, w in enumerate(ways):
            (r0, y0), (r1, y1) = profile[k], profile[k + 1]
            step = math.hypot(r1 - r0, y1 - y0)
            before = ways[k - 1] if k else None
            after = ways[k + 1] if k + 1 < len(ways) else None
            n0 = w if before is None or before[0] * w[0] + before[1] * w[1] < sharp else unit((before[0] + w[0], before[1] + w[1], 0))
            n1 = w if after is None or after[0] * w[0] + after[1] * w[1] < sharp else unit((after[0] + w[0], after[1] + w[1], 0))
            rings = []
            for j, (r, y, n, v) in enumerate(((r0, y0, n0, run), (r1, y1, n1, run + step))):
                if j == 0 and last is not None and n0 is not w:
                    rings.append(last)
                    continue
                ring = []
                around = max(r0, r1, 0.01) * TAU
                for i in range(sides + 1):
                    a = TAU * i / sides
                    ca, sa = math.cos(a), math.sin(a)
                    ring.append(self.corner((r * ca, y, r * sa), (n[0] * ca, n[1], n[0] * sa), (around * i / sides, v) if uv is None else (uv[0], uv[1]), col(k + j) if col else None))
                rings.append(ring)
            for i in range(sides):
                self.face(rings[0][i], rings[0][i + 1], rings[1][i + 1], rings[1][i])
            last = rings[1]
            run += step
        return self

    def disc(self, r, y, up=True, sides=20, col=None):
        n = (0, 1 if up else -1, 0)
        k = [self.corner((r * math.cos(TAU * i / sides), y, r * math.sin(TAU * i / sides)), n, (r * math.cos(TAU * i / sides), r * math.sin(TAU * i / sides)), col) for i in range(sides)]
        self.face(*k)
        return self

    def pole(self, a, b, r, sides=10, r1=None, caps=True):
        """A round pole from `a` to `b`."""
        d = sub(b, a)
        y = unit(d)
        x = unit(cross(y, (0.0, 0.0, 1.0) if abs(y[2]) < 0.9 else (1.0, 0.0, 0.0)))
        z = cross(x, y)
        r1 = r if r1 is None else r1
        with self.go(Turn(x, y, z, a)):
            self.lathe([(r, 0.0), (r1, size(d))], sides)
            if caps:
                self.disc(r1, size(d), True, sides)
                self.disc(r, 0.0, False, sides)
        return self

    def tube(self, pts, r, sides=8, close=False, caps=True, sway=None):
        """A bent pipe or a rope through `pts`. `r`: a number, or one for each point."""
        rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
        n = len(pts)
        rings = []
        side = None
        run = 0.0
        for i, p in enumerate(pts):
            a = pts[(i - 1) % n] if close or i else p
            b = pts[(i + 1) % n] if close or i < n - 1 else p
            t = unit(sub(b, a))
            if side is None:
                side = unit(cross(t, (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)))
            else:
                side = unit(sub(side, mul(t, dot(side, t))))
            up = cross(t, side)
            if i:
                run += size(sub(p, pts[i - 1]))
            ring = []
            for k in range(sides + 1):
                g = TAU * k / sides
                o = add(mul(side, math.cos(g)), up, math.sin(g))
                ring.append(self.corner(add(p, o, rs[i]), o, (run, rs[i] * TAU * k / sides), sway=sway[i] if sway else None))
            rings.append(ring)
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if close else [])
        for a, b in pairs:
            for k in range(sides):
                self.face(a[k], a[k + 1], b[k + 1], b[k])
        if caps and not close:
            for p, q, ring in ((pts[0], pts[1], 0), (pts[-1], pts[-2], -1)):
                n_ = unit(sub(p, q))
                x = unit(cross(n_, (0.0, 1.0, 0.0) if abs(n_[1]) < 0.9 else (1.0, 0.0, 0.0)))
                y = cross(n_, x)
                self.face(*[self.corner(add(add(p, x, rs[ring] * math.cos(TAU * k / sides)), y, rs[ring] * math.sin(TAU * k / sides)), n_, (0, 0), sway=sway[ring] if sway else None) for k in range(sides)])
        return self

    def ball(self, c, r, sides=10, rings=6, squash=1.0, dent=0.0):
        """A fruit, a knob: `dent` draws its poles in."""
        s = []
        for j in range(rings + 1):
            f = math.pi * j / rings
            y, w = -math.cos(f), math.sin(f)
            pull = 1.0 - dent * math.exp(-((1 - abs(y)) * 9.0))
            s.append((w * r, y * r * squash * pull))
        with self.go(at(*c)):
            self.lathe(s, sides, crease=180.0)
        return self

    # ---- Sheets

    def sheet(self, f, nu, nv, two=False, uv=None, sway=None, col=None, thick=0.0):
        """A surface: `f(u, v)` its place, u and v 0 to 1. `uv(u, v)`: its place on the picture. `two`: its
        back too. `sway(u, v)`: how much the wind moves it there."""
        if two and looks.material(self.mat)[0] in ("cloth", "rug", "banner", "fall"):
            two = False      # (their materials show both sides)
        p = [[f(i / nu, j / nv) for i in range(nu + 1)] for j in range(nv + 1)]
        for back in ((False, True) if two or thick else (False,)):
            rows = []
            for j in range(nv + 1):
                row = []
                for i in range(nu + 1):
                    du = sub(p[j][min(i + 1, nu)], p[j][max(i - 1, 0)])
                    dv = sub(p[min(j + 1, nv)][i], p[max(j - 1, 0)][i])
                    n = unit(cross(du, dv))
                    q = add(p[j][i], n, -thick) if back and thick else p[j][i]
                    u, v = i / nu, j / nv
                    row.append(self.corner(q, mul(n, -1) if back else n, uv(u, v) if uv else (u, v), col(u, v) if col else None, sway(u, v) if sway else None))
                rows.append(row)
            for a, b in zip(rows, rows[1:]):
                for i in range(nu):
                    self.face(a[i], a[i + 1], b[i + 1], b[i])
        if thick:
            # Its edge, all the way round (unless it closes on itself).
            rim = [(0, i) for i in range(nu)] + [(j, nu) for j in range(nv)] + [(nv, i) for i in range(nu, 0, -1)] + [(j, 0) for j in range(nv, 0, -1)]
            mid = p[nv // 2][nu // 2]
            for k, (j, i) in enumerate(rim):
                j2, i2 = rim[(k + 1) % len(rim)]
                a, b = p[j][i], p[j2][i2]
                if size(sub(b, a)) < 1e-5:
                    continue
                n = unit(cross(sub(p[j][min(i + 1, nu)], p[j][max(i - 1, 0)]), sub(p[min(j + 1, nv)][i], p[max(j - 1, 0)][i])))
                out = unit(cross(sub(b, a), n))
                if dot(out, sub(mid, a)) > 0:
                    out = mul(out, -1)
                self.quad(a, b, add(b, n, -thick), add(a, n, -thick), out)
        return self

    def wrapped(self, f, nu, nv, uv=None, col=None, sway=None, shut=False, bands=None):
        """A surface that closes on itself: `f(a, v)`, a round it (radians, going round as `lathe` does not: outwards is its
        front), v 0 to 1. Its shading runs on over the seam. `shut`: drawn to a point at both ends. `bands(i)`:
        the colour of its i-th column where they change sharply (`col` is then what that is multiplied by)."""
        e, ev, rows = math.pi / nu, 0.5 / nv, []
        for j in range(nv + 1):
            v, end, row = j / nv, shut and j in (0, nv), []
            for i in range(nu + 1):
                a = -TAU * (i % nu) / nu
                if end:
                    n = (0.0, -1.0 if j == 0 else 1.0, 0.0)
                else:
                    n = unit(cross(sub(f(a - e, v), f(a + e, v)), sub(f(a, min(1.0, v + ev)), f(a, max(0.0, v - ev)))))
                u = i / nu
                put = lambda c: self.corner(f(0.0 if end else a, v), n, uv(u, v) if uv else (u, v), c, sway(u, v) if sway else None)  # noqa: E731,B023
                if bands:
                    k = col(u, v)
                    row.append(tuple(put(tuple(x * k for x in bands(j_ % nu))) for j_ in (i - 1, i)))
                else:
                    c = put(col(u, v) if col else None)
                    row.append((c, c))
            rows.append(row)
        for lo, hi in zip(rows, rows[1:]):
            for i in range(nu):
                self.face(lo[i][1], lo[i + 1][0], hi[i + 1][0], hi[i][1])
        return self

    def plate(self, outline, z0, z1, uv=None):
        """A flat piece cut to `outline` ((x, y) round it, a star from its middle), from `z0` to `z1` thick."""
        n = len(outline)
        mx, my = sum(p[0] for p in outline) / n, sum(p[1] for p in outline) / n
        for z, w in ((z1, 1), (z0, -1)):
            c = self.corner((mx, my, z), (0, 0, w), uv(mx, my) if uv else (mx, my))
            k = [self.corner((x, y, z), (0, 0, w), uv(x, y) if uv else (x, y)) for x, y in outline]
            for i in range(n):
                self.face(c, k[i], k[(i + 1) % n])
        if abs(z1 - z0) > 1e-4:
            for i in range(n):
                a, b = outline[i], outline[(i + 1) % n]
                d = unit((b[0] - a[0], b[1] - a[1], 0))
                nn = (d[1], -d[0], 0)
                if nn[0] * ((a[0] + b[0]) / 2 - mx) + nn[1] * ((a[1] + b[1]) / 2 - my) < 0:
                    nn = mul(nn, -1)
                self.quad((a[0], a[1], z0), (b[0], b[1], z0), (b[0], b[1], z1), (a[0], a[1], z1), nn, [uv(*a), uv(*b), uv(*b), uv(*a)] if uv else None)
        return self

    # ---- Another shape in this one, and what stops a bullet

    def put(self, other, turn=None, tint=None):
        """`other` whole, set down by `turn`; `tint` takes the place of what its instance's paint would give."""
        t = self.now.then(turn or Turn())
        for mat, s in other.sections.items():
            mine = self.sections.get(mat)
            if mine is None:
                mine = self.sections[mat] = Section()
            base = len(mine.v)
            mine.v += [t.point(p) for p in s.v]
            mine.n += [t.way(n) for n in s.n]
            mine.uv += s.uv
            if tint:
                mine.uv2 += [(0.0, b) for _, b in s.uv2]
                mine.c += [tuple(c[k] * (1 + (tint[k] - 1) * a) for k in range(3)) for c, (a, _) in zip(s.c, s.uv2)]
            else:
                mine.uv2 += s.uv2
                mine.c += s.c
            mine.i += [k + base for k in s.i]
        self.bulbs += [(t.point(p), c) for p, c in other.bulbs]
        self.vapour += [(t.point(p), k) for p, k in other.vapour]
        return self

    def stop(self, c, s, yaw=0.0):
        """A box that stops soldiers and bullets: its middle, its sizes, its turn about y."""
        self.solid.append([round(v, 3) for v in (*c, *s, yaw)])
        return self

    def bulb(self, p, col=(1.0, 0.72, 0.42)):
        self.bulbs.append((self.now.point(p), col))
        return self

    def steam(self, p, kind="steam"):
        self.vapour.append((self.now.point(p), kind))
        return self

    def shelter(self, x, z0, z1, y=2.5):
        """What stands within `x` of the middle, between `z0` and `z1`, below `y`, has a roof over it: no rain falls there and no sand (a solid thing's
        sway, which it has no use for, says so: Shaders/WowStreets.ush, WowStreet)."""
        for stuff, k in self.sections.items():
            if stuff in looks.NUMBER:
                k.uv2 = [(a, 1.0 if abs(p[0]) < x and z0 < p[2] < z1 and p[1] < y else b) for (a, b), p in zip(k.uv2, k.v)]
        return self

    def bounds(self):
        v = [p for s in self.sections.values() for p in s.v]
        return [min(p[k] for p in v) for k in range(3)], [max(p[k] for p in v) for k in range(3)]


def write(shapes, path):
    """`path`.json and `path`.bin, as UWowStreetLibrary::MakeMeshes reads them. The parts one Unreal material
    draws are written as one, each corner with its look's number."""
    out = []
    with open(path + ".bin", "wb") as f:
        for s in shapes:
            sections = []
            groups = {}
            for stuff, x in s.sections.items():
                mat, number = looks.material(stuff)
                groups.setdefault(mat, []).append((x, number))
            for mat, parts in groups.items():
                sections.append({"material": mat, "at": f.tell(), "vertices": sum(len(x.v) for x, _ in parts), "indices": sum(len(x.i) for x, _ in parts)})
                for rows, kind in (("v", "f"), ("n", "f"), ("uv", "f"), ("uv2", "f")):
                    array.array(kind, [n for x, _ in parts for r in getattr(x, rows) for n in r]).tofile(f)
                array.array("B", [v for x, number in parts for r in x.c for v in (*[max(0, min(255, int(n * 255 + 0.5))) for n in r], number * 8 + 4)]).tofile(f)
                base, order = 0, array.array("i")
                for x, _ in parts:
                    order.extend(k + base for k in x.i)
                    base += len(x.v)
                order.tofile(f)
            lo, hi = s.bounds()
            out.append({"name": s.name, "surface": s.surface, "nanite": s.nanite, "solid": s.solid, "sections": sections,
                        "low": [round(v, 3) for v in lo], "high": [round(v, 3) for v in hi],
                        "bulbs": [[*[round(v, 3) for v in p], *c] for p, c in s.bulbs], "vapour": [[*[round(v, 3) for v in p], k] for p, k in s.vapour]})
    with open(path + ".json", "w", encoding="utf-8") as f:
        json.dump({"meshes": out}, f)
