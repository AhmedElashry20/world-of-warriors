"""What the shops behind the glass sell, thing by thing, in the streets' shapes (kit.py), with the labels of
goods_sheet.swift. Set down in the shop's own metres, as the first version's shops were drawn (tools/assets/blender/own):
x to the right, y in from the street, z up. Used by indoors.py. Every design and name here is our own."""

import math
import random

from kit import TAU, Shape, Turn, cross, rgb, shade, unit

R = random.Random(7)
# The label sheet, 16 by 16: which of its squares each kind of thing has.
KINDS = {"box": (0, 64), "tin": (64, 32), "bottle": (96, 32), "spine": (128, 32), "book": (160, 32), "screen": (192, 16), "case": (208, 16), "cure": (224, 32)}


def label(kind, k=None):
    """A square of the sheet: (left, top, right, bottom)."""
    first, n = KINDS[kind]
    i = first + (R.randrange(n) if k is None else k % n)
    e = 0.0012
    return (i % 16 / 16 + e, i // 16 / 16 + e, (i % 16 + 1) / 16 - e, (i // 16 + 1) / 16 - e)


class Shop:
    """One shop being built: its shape, and the lamps that light it: (place, length, width, colour, strength)."""

    def __init__(self, name):
        self.s = Shape(name, "wood")
        self.lamps = []
        self.loose = []

    def free(self):
        """What is drawn inside `with` stands or hangs by itself in the room: a picture of its own shows what is behind it
        (bare()), and how thick it is goes into the depths, so that one can look past it (Shaders/WowCity.ush, WowShop)."""
        shop = self

        class Held:
            def __enter__(self):
                self.was = {k: len(x.i) for k, x in shop.s.sections.items()}

            def __exit__(self, *_):
                shop.loose.append({k: (self.was.get(k, 0), len(x.i)) for k, x in shop.s.sections.items() if len(x.i) > self.was.get(k, 0)})

        return Held()

    def bare(self, name):
        """The same shop without what stands free in it."""
        s = Shape(name, "wood")
        for k, x in self.s.sections.items():
            y = s.sections[k] = type(x)()
            for rows in ("v", "n", "uv", "uv2", "c"):
                setattr(y, rows, getattr(x, rows))
            at = 0
            for lo, hi in sorted(o[k] for o in self.loose if k in o):
                y.i.extend(x.i[at:lo])
                at = hi
            y.i.extend(x.i[at:])
        s.sections = {k: x for k, x in s.sections.items() if x.i}
        return s

    # ---- Places

    @staticmethod
    def turn(at, rot=(0.0, 0.0, 0.0)):
        """A thing's own axes (x, up, towards one) in the shape's, for one stood at `at` and turned about x, y and z in that order."""
        (cx, sx), (cy, sy), (cz, sz) = [(math.cos(a), math.sin(a)) for a in rot]

        def way(v):
            x, y, z = v
            y, z = y * cx - z * sx, y * sx + z * cx
            x, z = x * cy + z * sy, -x * sy + z * cy
            x, y = x * cz - y * sz, x * sz + y * cz
            return (x, z, -y)
        return Turn(way((1, 0, 0)), way((0, 0, 1)), way((0, -1, 0)), (at[0], at[2], -at[1]))

    def box(self, at, size, what, rot=(0.0, 0.0, 0.0), bevel=None):
        """A box standing on `at`. `what`: (stuff, colour), or (stuff, colour, a label for its front and sides)."""
        w, d, h = size
        s = self.s
        s.of(what[0], what[1])
        with s.go(self.turn((at[0], at[1], at[2] + h / 2), rot)):
            if len(what) < 3:
                b = min(0.006, 0.12 * min(size)) if bevel is None else bevel
                s.box((0, 0, 0), (w, h, d), b, skip="")
                return
            u0, v0, u1, v1 = what[2]
            x, y, z = w / 2, h / 2, d / 2
            e = (u1 - u0) * 0.1
            face = ((u0, v1), (u1, v1), (u1, v0), (u0, v0))
            edge = ((u0, v1), (u0 + e, v1), (u0 + e, v0), (u0, v0))
            s.quad((-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z), uv=face)
            # (Its sides: the front again if it is as deep as wide, or a strip of its edge.)
            side = face if d > 0.6 * w else edge
            s.quad((x, -y, z), (x, -y, -z), (x, y, -z), (x, y, z), uv=side)
            s.quad((-x, -y, -z), (-x, -y, z), (-x, y, z), (-x, y, -z), uv=side)
            top = ((u0, v0 + e * 0.5), (u1, v0 + e * 0.5), (u1, v0), (u0, v0))
            s.quad((-x, y, z), (x, y, z), (x, y, -z), (-x, y, -z), uv=top)

    def lathe(self, profile, at, what, size, sides=18, rot=(0.0, 0.0, 0.0), crease=35.0):
        """A turned thing from (radius, height), `size`: (radius, height) it is stretched to. A label goes round it twice."""
        s = self.s
        s.of(what[0], what[1])
        r, h = size
        p = [(a * r, b * h) for a, b in profile]
        with s.go(self.turn(at, rot)):
            if len(what) < 3:
                s.lathe(p, sides, crease)
                return
            u0, v0, u1, v1 = what[2]
            lo, hi = min(b for _, b in p), max(b for _, b in p)
            turn = R.uniform(-0.12, 0.12)
            for (r0, y0), (r1, y1) in zip(p, p[1:]):
                n = unit((y1 - y0, r0 - r1, 0))
                for half in (0, 1):
                    m = sides // 2
                    # (Its front is the middle of a half: a label is read from the street.)
                    ring = []
                    for i in range(m + 1):
                        a = math.pi * (half + i / m) + turn
                        c, q = math.cos(a), math.sin(a)
                        t = i / m if half == 1 else 1 - i / m
                        u = u0 + (u1 - u0) * (1 - i / m)
                        for rr, y in ((r0, y0), (r1, y1)):
                            ring.append(s.corner((rr * c, y, rr * q), (n[0] * c, n[1], n[0] * q), (u, v1 + (v0 - v1) * (y - lo) / (hi - lo))))
                    for i in range(m):
                        s.face(ring[2 * i], ring[2 * i + 2], ring[2 * i + 3], ring[2 * i + 1])

    def egg(self, at, size, what, rot=(0.0, 0.0, 0.0), sides=12, rings=8, dent=0.0):
        """A ball drawn out: `size` its three half-widths (across, in, up)."""
        s = self.s
        s.of(what[0], what[1])
        a, b, c = size[0], size[2], size[1]          # (own axes: x, up, towards one)
        with s.go(self.turn(at, rot)):
            rows = []
            for j in range(rings + 1):
                f = math.pi * j / rings
                y, w = -math.cos(f), math.sin(f)
                row = []
                for i in range(sides + 1):
                    t = TAU * i / sides
                    p = (w * math.cos(t), y * (1 - dent * math.exp(-(1 - abs(y)) * 9)), w * math.sin(t))
                    row.append(s.corner((p[0] * a, p[1] * b, p[2] * c), unit((p[0] / a, p[1] / b, p[2] / c)), (t * a, f * b)))
                rows.append(row)
            for r0, r1 in zip(rows, rows[1:]):
                for i in range(sides):
                    s.face(r0[i], r0[i + 1], r1[i + 1], r1[i])

    # ---- Things

    def tin(self, at, r=0.042, h=0.115, k=None):
        self.lathe([(1, 0.05), (1, 0.95)], at, ("goods", (1, 1, 1), label("tin", k)), (r * 0.97, h), 16)
        for z0, z1 in ((0.0, 0.05), (0.95, 1.0)):
            self.lathe([(0, z0), (1, z0), (1, z1), (0.9, z1), (0.88, z1 - 0.02), (0, z1 - 0.02)], at, ("metal", (0.78, 0.78, 0.8)), (r, h), 16)

    def bottle(self, at, r=0.038, h=0.27, col=None, k=None):
        col = col or R.choice([(0.55, 0.12, 0.05), (0.85, 0.5, 0.05), (0.15, 0.4, 0.15), (0.78, 0.8, 0.82), (0.3, 0.12, 0.05)])
        self.lathe([(0, 0), (0.95, 0), (1, 0.04), (1, 0.55), (0.9, 0.66), (0.42, 0.8), (0.36, 0.9)], at, ("glass", col), (r, h), 16)
        self.lathe([(0.44, 0.9), (0.46, 0.91), (0.46, 0.99), (0.4, 1.0), (0, 1.0)], at, ("plastic", R.choice([(0.8, 0.1, 0.08), (0.95, 0.95, 0.93), (0.1, 0.3, 0.6), (0.85, 0.65, 0.15)])), (r, h), 12)
        self.lathe([(1.012, 0.14), (1.012, 0.5)], at, ("goods", (1, 1, 1), label("bottle", k)), (r, h), 16)

    def jar(self, at, r=0.06, h=0.18, col=(0.6, 0.3, 0.1), lid=(0.75, 0.6, 0.25), fill="grain"):
        self.lathe([(0, 0), (0.92, 0), (1, 0.05), (1, 0.72), (0.8, 0.82), (0.8, 0.84)], at, (fill, col), (r, h), 18)
        self.lathe([(0.86, 0.83), (0.9, 0.84), (0.9, 0.99), (0.84, 1.0), (0, 1.0)], at, ("brass" if lid[0] > lid[2] * 1.5 and lid[1] > 0.4 else "enamel", lid), (r, h), 18)
        w = r * 0.9
        self.box((at[0], at[1] - r * 0.98, at[2] + h * 0.22), (w, 0.003, h * 0.26), ("paper", (0.94, 0.9, 0.8)))
        self.box((at[0], at[1] - r * 0.98 - 0.002, at[2] + h * 0.32), (w * 0.7, 0.003, h * 0.045), ("paper", (0.25, 0.12, 0.08)))

    def sack(self, at, r=0.25, h=0.5, col=(0.72, 0.62, 0.46), fill=(0.7, 0.3, 0.08)):
        self.lathe([(0, 0), (0.85, 0), (1.0, 0.12), (1.05, 0.42), (0.97, 0.78), (0.9, 0.9), (1.0, 0.95), (1.07, 0.99), (1.03, 1.04), (0.93, 1.0), (0.87, 0.92)], at, ("sack", col), (r * R.uniform(0.95, 1.05), h), 26, (0, 0, R.uniform(0, 6)), 80.0)
        self.heap((at[0], at[1], at[2] + h * 0.9), r * 0.88, r * 0.5, fill)
        # The seller's scoop, and the price on a stick.
        if R.random() < 0.5:
            self.egg((at[0] + r * 0.2, at[1] - r * 0.25, at[2] + h * 0.9 + r * 0.36), (0.07, 0.035, 0.02), ("brass", (0.7, 0.55, 0.3)), (0.5, 0, R.uniform(-0.6, 0.6)))
        self.box((at[0] - r * 0.3, at[1] + r * 0.1, at[2] + h * 0.9 + r * 0.3), (0.012, 0.004, 0.16), ("wood", (0.7, 0.55, 0.35)))
        self.box((at[0] - r * 0.3, at[1] + r * 0.1 - 0.004, at[2] + h * 0.9 + r * 0.3 + 0.1), (0.13, 0.004, 0.08), ("print", (1, 1, 1), card()))

    def heap(self, at, r, h, col):
        self.lathe([(1, 0), (0.86, 0.17), (0.6, 0.47), (0.32, 0.8), (0.12, 0.97), (0, 1.0)], at, ("grain", col), (r, h), 24, crease=80.0)

    def melon(self, at, r):
        """A watermelon, lying: dark, with paler bands of uneven width from end to end."""
        s = self.s
        s.of("skin", (1, 1, 1))
        off, wave = R.uniform(0, 6), R.uniform(0.7, 1.3)

        def look(u, v):
            k = 0.5 + 0.5 * math.sin(TAU * u * 9 + 0.7 * math.sin(v * 17 * wave + off) + 0.4 * math.sin(v * 41 + 5 * u))
            k = min(1.0, max(0.0, (k - 0.35) * 2.2))
            return tuple(a + (b - a) * k for a, b in zip((0.06, 0.15, 0.05), (0.36, 0.52, 0.2)))
        with s.go(self.turn((at[0], at[1], at[2] + r), (R.uniform(0.9, 2.2), R.uniform(-0.3, 0.3), R.uniform(0, 6)))):
            s.sheet(lambda u, v: (r * math.sin(math.pi * v) * math.cos(TAU * u), -r * 1.12 * math.cos(math.pi * v), -r * math.sin(math.pi * v) * math.sin(TAU * u)), 54, 24, col=look)

    def pile(self, at, w, d, kind, layers=2, tilt=0.0):
        """Fruit in a tray `w` by `d`, heaped a little to the middle."""
        col, r, long_ = FRUIT[kind]
        ct, st = math.cos(tilt), math.sin(tilt)
        for k in range(layers):
            nx, ny = max(1, int(w / (2 * r * (long_ if long_ > 1.6 else 1.02)))), max(1, int(d / (2 * r * 1.02)))
            for i in range(nx):
                for j in range(ny):
                    x = (i + 0.5 + 0.5 * (k % 2) * (nx > 1)) / nx * w - w / 2 + R.uniform(-0.12, 0.12) * r
                    y = (j + 0.5 + 0.5 * (k % 2) * (ny > 1)) / ny * d - d / 2 + R.uniform(-0.12, 0.12) * r
                    if abs(x) > w / 2 - r * 0.5 or abs(y) > d / 2 - r * 0.5 or (k and R.random() < 0.18 * k):
                        continue
                    z = r * (0.9 + 1.55 * k) + 0.25 * r * (1 - (2 * x / w) ** 2)
                    c = tuple(min(1, max(0, v * R.uniform(0.82, 1.15))) for v in col)
                    rot = (R.uniform(-0.5, 0.5), R.uniform(-0.5, 0.5), R.uniform(0, 6)) if long_ < 1.6 else (R.uniform(-0.15, 0.15), 0, R.uniform(-0.2, 0.2))
                    n = (14, 9) if r > 0.03 else (12, 8)
                    self.egg((at[0] + x, at[1] + y * ct - z * st, at[2] + z * ct + y * st), (r * long_, r, r), ("leather" if kind in ("orange", "lemon", "potato") else "plastic", c), rot, *n, dent=0.12 if kind in ("apple", "tomato", "orange") else 0.0)

    def crate(self, at, w=0.5, d=0.36, h=0.16, kind="orange", layers=2, tilt=0.0, col=(0.62, 0.45, 0.27)):
        ct, st = math.cos(tilt), math.sin(tilt)

        def put(p, size):
            x, y, z = p
            self.box((at[0] + x, at[1] + y * ct - z * st, at[2] + z * ct + y * st - size[2] / 2), size, ("wood", shade(col, R.uniform(0.86, 1.12))), (tilt, 0, 0))
        for q in (-1, 1):
            for k in range(3):
                put((0, q * d / 2, h * (0.2 + 0.32 * k)), (w, 0.012, h * 0.24))
                put((q * w / 2, 0, h * (0.2 + 0.32 * k)), (0.012, d, h * 0.24))
            for e in (-1, 1):
                put((q * (w / 2 - 0.012), e * (d / 2 - 0.012), h * 0.5), (0.03, 0.03, h))
        put((0, 0, 0.01), (w, d, 0.012))
        z0 = h * (0.45 if FRUIT[kind][1] < 0.05 else 0.1)
        self.pile((at[0], at[1] - z0 * st, at[2] + z0 * ct), w - 0.03, d - 0.03, kind, layers, tilt)
        # What it costs, on a card stuck in it.
        x, y, z = w * 0.28, d * 0.1, h * 1.25
        q = (at[0] + x, at[1] + y * ct - z * st, at[2] + z * ct + y * st)
        self.box(q, (0.01, 0.004, 0.14), ("wood", (0.75, 0.6, 0.4)))
        self.box((q[0], q[1] - 0.005, q[2] + 0.09), (0.15, 0.004, 0.09), ("print", (1, 1, 1), card()))

    def bolt(self, at, long_=1.0, r=0.06, col=None, upright=True, lean=0.0):
        """A roll of cloth on its card: a loose end hangs from some."""
        col = col or R.choice(CLOTH)
        rot = (lean, 0, 0) if upright else (0, math.pi / 2, 0)
        self.lathe([(0.55, 0.004), (0.98, 0.0), (1.0, 0.01), (1.0, 0.99), (0.98, 1.0), (0.55, 0.996)], at, ("carpet_plain", col), (r, long_), 20, rot)
        self.lathe([(0.25, -0.006), (0.52, -0.006), (0.55, 0.004)], at, ("carton", (0.7, 0.56, 0.4)), (r, long_), 14, rot)
        self.lathe([(0.55, 0.996), (0.52, 1.006), (0.25, 1.006)], at, ("carton", (0.7, 0.56, 0.4)), (r, long_), 14, rot)
        if upright:
            self.box((at[0], at[1] - r * 1.02, at[2] + long_ * 0.62), (r * 0.9, 0.003, 0.09), ("paper", (0.95, 0.93, 0.88)))

    def folded(self, at, w=0.32, d=0.26, h=0.05, col=None, yaw=0.0):
        """A length of cloth folded: its front edge is round."""
        col = col or R.choice(CLOTH)
        s = self.s
        s.of("carpet_plain", shade(col, R.uniform(0.9, 1.06)))
        half = h * 0.46
        # (Up over the front from below, then back along the top.)
        prof = [(d * 0.5 - half + half * math.sin(a), -half * math.cos(a)) for a in (math.pi * i / 6 for i in range(7))]
        with s.go(self.turn((at[0], at[1], at[2] + h / 2), (0, 0, yaw + R.uniform(-0.03, 0.03)))):
            rows = []
            for x in (-w / 2, w / 2):
                row = [s.corner((x, y, z), unit((0, y, z - (d * 0.5 - half))), (x, z + y)) for z, y in prof]
                rows.append(row)
            for i in range(6):
                s.face(rows[0][i], rows[1][i], rows[1][i + 1], rows[0][i + 1])
            z0, z1 = -d / 2, prof[-1][0]
            s.quad((-w / 2, half, z1), (w / 2, half, z1), (w / 2, half, z0), (-w / 2, half, z0))
            for x, q in ((-w / 2, 1), (w / 2, -1)):
                k = [s.corner((x, y, z), (-q, 0, 0), (z, y)) for z, y in [(z0, -half)] + prof + [(z0, half)]]
                s.face(*(k if q > 0 else k[::-1]))

    def garment(self, at, w=0.46, h=0.95, col=None, sleeves=True, turn=0.0, trim=None):
        """A dress or a shirt on its hanger, `at` its hook; `trim`: a band down its front and at its hem."""
        col = col or R.choice(CLOTH)
        s = self.s
        half = [(0.1, 0.0), (0.46, -0.05), (0.4, -0.22), (0.36, -0.42), (0.42, -0.7), (0.5, -1.0)]
        wave = R.uniform(0, 6)

        def put(u, v, side):
            t = 2 * u - 1
            k = v * (len(half) - 1)
            j = min(len(half) - 2, int(k))
            f = k - j
            wide, y = (half[j][q] * (1 - f) + half[j + 1][q] * f for q in (0, 1))
            deep = side * (0.05 + 0.05 * abs(y)) * math.sqrt(max(0.0, 1 - t * t)) + 0.02 * math.sin(t * 15 + wave) * (-y)
            return (wide * t * w, (y + 0.02 * (1 - abs(t)) * (y == 0.0)) * h, deep)
        with s.go(self.turn((at[0], at[1], at[2] - 0.08), (0, 0, turn))):
            s.of("carpet_plain", col)
            s.sheet(lambda u, v: put(u, 1 - v, 1), 26, 12, uv=lambda u, v: (u * w, v * h))
            s.sheet(lambda u, v: put(1 - u, 1 - v, -1), 26, 12, uv=lambda u, v: (u * w, v * h))
            if trim:
                s.of("carpet_plain", trim)
                s.sheet(lambda u, v: tuple(a + b for a, b in zip(put(0.46 + 0.08 * u, 1 - v, 1), (0, 0, 0.004))), 3, 12, uv=lambda u, v: (u * 0.04, v * h))
                s.sheet(lambda u, v: tuple(a + b for a, b in zip(put(u, 1 - 0.04 * v, 1), (0, 0, 0.004))), 26, 1, uv=lambda u, v: (u * w, v * 0.04))
            if sleeves:
                s.of("carpet_plain", shade(col, 0.95))
                for q in (-1, 1):
                    s.tube([(q * w * 0.4, -0.06 * h, 0), (q * w * 0.52, -0.2 * h, 0.01), (q * w * 0.58, -0.38 * h, 0.03), (q * w * 0.6, -0.56 * h, 0.05)], [0.05, 0.055, 0.052, 0.062], 9)
            s.of("wood", (0.4, 0.26, 0.15))
            s.tube([(-w * 0.42, -0.02, 0), (0, 0.035, 0), (w * 0.42, -0.02, 0)], 0.007, 6)
            s.of("metal", (0.8, 0.8, 0.82))
            s.tube([(0, 0.03, 0), (0, 0.07, 0), (0.014, 0.088, 0), (0.0, 0.1, 0), (-0.012, 0.09, 0)], 0.0022, 5)

    def loaf(self, at, r=0.1, kind="flat"):
        brown = R.uniform(0.85, 1.12)
        if kind == "flat":
            self.egg((at[0], at[1], at[2] + 0.012), (r, r, 0.014), ("bread", shade((0.86, 0.68, 0.42), brown)), (R.uniform(-0.05, 0.05), 0, R.uniform(0, 6)), 16, 6)
        elif kind == "long":
            self.egg((at[0], at[1], at[2] + 0.03), (0.035, r * 1.7, 0.032), ("bread", shade((0.8, 0.52, 0.24), brown)), (0, 0, R.uniform(-0.1, 0.1)), 10, 10)
        else:
            self.egg((at[0], at[1], at[2] + 0.03), (r * 0.55, r * 0.55, 0.04), ("bread", shade((0.78, 0.48, 0.2), brown)), (0, 0, 0), 12, 7)

    def lantern(self, at, r=0.1, h=0.34, col=(0.72, 0.5, 0.18), light=(1.0, 0.72, 0.36), chain=0.0):
        """A pierced brass lantern with coloured panes, lit."""
        self.lathe([(0, 0), (0.7, 0), (0.75, 0.06), (0.55, 0.1), (0.95, 0.22)], at, ("brass", col), (r, h), 8, crease=10.0)
        self.lathe([(1.0, 0.56), (0.8, 0.64), (0.45, 0.72), (0.5, 0.76), (0.25, 0.86), (0.08, 0.92), (0.08, 1.0), (0, 1.0)], at, ("brass", col), (r, h), 8, crease=10.0)
        for k in range(8):
            a = k / 8 * TAU
            self.box((at[0] + math.cos(a) * r * 0.96, at[1] + math.sin(a) * r * 0.96, at[2] + h * 0.21), (0.008, 0.008, h * 0.36), ("brass", col))
        self.lathe([(0.88, 0.22), (0.93, 0.56)], at, ("lit2", light), (r, h), 8, crease=10.0)
        if chain:
            self.box((at[0], at[1], at[2] + h), (0.008, 0.008, chain), ("brass", (0.5, 0.4, 0.2)))

    # ---- Boards and counters

    def shelf(self, x0, x1, y, z0, z1, rows, depth=0.32, col=(0.55, 0.38, 0.22), stuff="wood", thick=0.024, back=None):
        """Boards along a wall at `y` (their back edge); returns each board's top and the clear height over it."""
        gap = (z1 - z0) / rows
        out = []
        for k in range(rows + 1):
            self.box(((x0 + x1) / 2, y - depth / 2, z0 + gap * k), (x1 - x0, depth, thick), (stuff, col), bevel=0.003)
            if k < rows:
                out.append((z0 + gap * k + thick, gap - thick))
        n = max(1, round((x1 - x0) / 1.1))
        for k in range(n + 1):
            self.box((x0 + (x1 - x0) * k / n, y - depth / 2, z0), (thick, depth, z1 - z0 + thick), (stuff, col), bevel=0.003)
        if back:
            self.box(((x0 + x1) / 2, y - 0.006, z0), (x1 - x0, 0.01, z1 - z0), (stuff, back))
        # The shelves' lip, where the prices go.
        for k in range(rows):
            for i in range(int((x1 - x0) / 0.45)):
                if R.random() < 0.6:
                    self.box((x0 + 0.25 + i * 0.45 + R.uniform(-0.06, 0.06), y - depth - 0.002, z0 + gap * k - 0.006), (0.055, 0.003, 0.034), ("paper", R.choice([(0.96, 0.95, 0.9), (0.98, 0.86, 0.3), (0.96, 0.95, 0.9)])))
        return out

    def fill(self, x0, x1, y, z, room, what, depth=0.3):
        """One board filled from x0 to x1 with `what` (places one thing at a place, in a clear height; gives its width)."""
        x = x0 + 0.02
        while x < x1 - 0.05:
            x += what((x, y - depth * 0.55, z), room)


def card():
    """One of the printed sheet's price cards."""
    from sheets import CARDS
    return R.choice(CARDS)


FRUIT = {"orange": ((0.93, 0.48, 0.06), 0.040, 1.0), "apple": ((0.72, 0.09, 0.07), 0.038, 1.0), "lemon": ((0.94, 0.82, 0.14), 0.030, 1.3),
         "tomato": ((0.82, 0.14, 0.06), 0.036, 1.0), "cucumber": ((0.2, 0.42, 0.13), 0.022, 3.4), "aubergine": ((0.17, 0.06, 0.16), 0.040, 2.2),
         "pomegranate": ((0.68, 0.16, 0.14), 0.050, 1.0), "pepper": ((0.32, 0.55, 0.12), 0.034, 1.4), "potato": ((0.66, 0.5, 0.28), 0.036, 1.4),
         "onion": ((0.6, 0.24, 0.3), 0.037, 1.0), "melon": ((0.3, 0.45, 0.16), 0.12, 1.15), "mango": ((0.9, 0.6, 0.12), 0.045, 1.35), "guava": ((0.72, 0.78, 0.32), 0.036, 1.0)}
CLOTH = [(0.55, 0.08, 0.1), (0.1, 0.22, 0.42), (0.86, 0.8, 0.68), (0.12, 0.35, 0.28), (0.72, 0.48, 0.12), (0.36, 0.12, 0.34), (0.2, 0.2, 0.22), (0.8, 0.45, 0.42), (0.3, 0.5, 0.58), (0.93, 0.92, 0.9)]
POT = [(0, 0), (0.55, 0), (0.6, 0.04), (0.95, 0.3), (1.0, 0.45), (0.8, 0.68), (0.42, 0.8), (0.38, 0.9), (0.5, 1.0), (0.46, 1.0), (0.3, 0.9)]
BOWL = [(0, 0.0), (0.45, 0.0), (0.5, 0.05), (0.85, 0.55), (1.0, 1.0), (0.96, 1.0), (0.8, 0.55), (0.45, 0.12), (0, 0.1)]
