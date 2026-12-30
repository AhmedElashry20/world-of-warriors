"""Makes the date palms of every city: a trunk in its cut leaf bases, a crown of fronds whose every
leaflet is there, the dry ones hanging under it and the dates on their strands. Two heights, those of
the Godot game's palms (their collision stays), two crowns each.
    python3 unreal/Tools/make_palms.py          (plain Python, some seconds)
Writes glTF to unreal/Import/Desert; Tools/import_palms.py brings it in. All of it is our own work.

A crown's picture place says what each face is: u = kind + how far along it (0 a live leaflet, 1 a dry
one, 2 a frond's rib, 3 a date, 4 its strand), v = a number of the frond's own."""

import math
import random

from make_desert import write

UP = (0.0, 1.0, 0.0)
GOLDEN = math.pi * (3 - math.sqrt(5))


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    s = math.sqrt(a[0] ** 2 + a[1] ** 2 + a[2] ** 2) or 1.0
    return (a[0] / s, a[1] / s, a[2] / s)


class Shape:
    def __init__(self):
        self.v, self.n, self.uv, self.f = [], [], [], []

    def point(self, p, n, u, w):
        self.v.append(p)
        self.n.append(n)
        self.uv.append((u, w))
        return len(self.v) - 1

    def tube(self, pts, radii, sides, u0, u1, w):
        """A round thing along `pts`: its ribs, stalks and strands."""
        rings = []
        for i, (p, r) in enumerate(zip(pts, radii)):
            t = unit(add(pts[min(i + 1, len(pts) - 1)], pts[max(i - 1, 0)], -1.0))
            s = unit(cross(t, (0.31, 0.9, 0.28) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.1)))
            b = cross(t, s)
            ring = []
            for k in range(sides):
                a = 2 * math.pi * k / sides
                o = add((s[0] * math.cos(a), s[1] * math.cos(a), s[2] * math.cos(a)), b, math.sin(a))
                ring.append(self.point(add(p, o, r), o, u0 + (u1 - u0) * i / (len(pts) - 1), w))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                self.f += [(a[k], a[j], b[j]), (a[k], b[j], b[k])]


def lean_at(y, tall, lean):
    """The trunk's middle at a height: it leaves the ground at a slant and straightens."""
    t = y / tall
    return lean[0] * (1 - (1 - t) ** 1.8), lean[1] * (1 - (1 - t) ** 1.8)


def trunk(name, seed, tall, lean, foot, top):
    pick = random.Random(seed)
    s = Shape()

    def wide(y):
        t = y / tall
        return foot + (top - foot) * min(1.0, t * 1.4) + 0.10 * math.exp(-y / 0.22)

    # The bole under the bases.
    rows, cols = int(tall / 0.2), 18
    grid = []
    for i in range(rows + 1):
        y = tall * i / rows - (0.25 if i == 0 else 0.0)
        ox, oz = lean_at(max(y, 0.0), tall, lean)
        row = []
        for k in range(cols + 1):
            a = 2 * math.pi * k / cols
            r = wide(max(y, 0.0)) * (0.93 + 0.05 * math.sin(3 * a + i * 0.9) * pick.random())
            row.append(s.point((ox + math.cos(a) * r, y, oz + math.sin(a) * r), (math.cos(a), 0.1, math.sin(a)), 2.0 * k / cols, y / 1.0))
        grid.append(row)
    for a, b in zip(grid, grid[1:]):
        for k in range(cols):
            s.f += [(a[k], b[k + 1], a[k + 1]), (a[k], b[k], b[k + 1])]
    # The leaf bases, cut off short, spiralling up: each a wedge standing out from the trunk.
    y, k = 0.1, 0
    while y < tall - 0.05:
        a = k * GOLDEN + pick.uniform(-0.09, 0.09)
        r, t = wide(y), y / tall
        ox, oz = lean_at(y, tall, lean)
        out, side = (math.cos(a), 0.0, math.sin(a)), (-math.sin(a), 0.0, math.cos(a))
        worn = 0.45 + 0.55 * min(1.0, t * 1.6)               # (the oldest, by the foot, are worn flat)
        w, h = pick.uniform(0.070, 0.092) * (r / 0.2) ** 0.5, pick.uniform(0.13, 0.18)
        d = pick.uniform(0.045, 0.085) * worn * (1.6 if t > 0.9 else 1.0)
        base = (ox, y, oz)

        def at(across, up, off):
            q = add(add(base, out, (r * 0.95 + off)), side, across)
            return (q[0], q[1] + up, q[2])

        lo = [at(-w * 0.75, 0.0, -0.01), at(w * 0.75, 0.0, -0.01)]
        hi = [at(-w * 0.62, h, d), at(w * 0.62, h * pick.uniform(0.86, 1.1), d)]
        back = [at(-w * 0.55, h * 1.02, -0.02), at(w * 0.55, h * 1.02, -0.02)]
        u0, v0 = pick.random(), pick.random() * 4
        face = unit(add(out, UP, -0.25))
        for quad, nor in (((lo[0], lo[1], hi[1], hi[0]), face), ((hi[0], hi[1], back[1], back[0]), unit(add(UP, out, 0.3))),
                          ((lo[1], back[1], hi[1]), side), ((lo[0], hi[0], back[0]), (-side[0], 0.0, -side[2]))):
            ids = [s.point(q, nor, u0 + (0.16 if j in (1, 2) else 0.0), v0 + (0.16 if j in (2, 3) else 0.0)) for j, q in enumerate(quad)]
            s.f += [(ids[0], ids[2], ids[1])] + ([(ids[0], ids[3], ids[2])] if len(ids) == 4 else [])
        y += 0.0215 * (r / 0.2) ** -0.6
        k += 1
    write(name, s.v, facing(s), s.n, s.uv)


def facing(s):
    """The faces, each turned to look the way its corners' normals do."""
    out = []
    for a, b, c in s.f:
        p, q, r = s.v[a], s.v[b], s.v[c]
        m = cross(add(q, p, -1.0), add(r, p, -1.0))
        n = add(add(s.n[a], s.n[b]), s.n[c])
        out.append((a, b, c) if m[0] * n[0] + m[1] * n[1] + m[2] * n[2] >= 0 else (a, c, b))
    return out


def frond(s, pick, heart, turn, rise, long, bend, dry, number):
    """One frond: its rib bowed by its own weight, a hundred and some leaflets in their four planes."""
    steps = 14
    pts, p, radius = [], heart, 0.0
    twist = pick.uniform(-0.25, 0.25)
    for i in range(steps + 1):
        t = i / steps
        pts.append(p)
        e = rise - bend * t ** 1.45
        a = turn + twist * t * t
        p = add(p, (math.cos(e) * math.cos(a), math.sin(e), math.cos(e) * math.sin(a)), long / steps)
    s.tube(pts, [0.034 * (1 - i / steps) ** 0.8 + 0.004 for i in range(steps + 1)], 5, 2.0, 2.98, number)

    def along(t):
        k = min(int(t * steps), steps - 1)
        f = t * steps - k
        return add((pts[k][0] * (1 - f), pts[k][1] * (1 - f), pts[k][2] * (1 - f)), pts[k + 1], f), unit(add(pts[k + 1], pts[k], -1.0))

    count = 74 if not dry else 46
    planes = (0.10, 0.62, -0.28, 0.36)
    for i in range(count):
        t = 0.13 + 0.87 * (i + 0.5 * pick.random()) / count
        q, way = along(min(t, 0.999))
        side = unit(cross(way, UP))
        over = cross(side, way)
        size = 0.44 * math.sin(math.pi * min(1.0, 0.22 + 0.72 * t)) ** 0.7
        if t < 0.24:
            size *= 0.25 + 3.0 * (t - 0.13)                  # (the spines by the foot)
        for hand in (-1.0, 1.0):
            if dry and pick.random() < 0.18:
                continue
            open_ = (1.0 - 0.55 * t) * pick.uniform(0.85, 1.1)
            lift = planes[(i + (hand > 0)) % 4] + pick.uniform(-0.12, 0.12) - (0.9 if dry else 0.0)
            d = add(add((way[0] * math.cos(open_), way[1] * math.cos(open_), way[2] * math.cos(open_)), side, hand * math.sin(open_) * math.cos(lift)), over, math.sin(open_) * math.sin(lift))
            d = unit(d)
            length = size * pick.uniform(0.86, 1.1)
            wide = (0.013 if not dry else 0.009) * (0.55 + size)
            flat = unit(cross(d, over if abs(d[1]) < 0.97 else side))
            nor = unit(add(add(cross(flat, d), over, 0.6), UP, 0.35))
            nor = nor if nor[1] > -0.2 or dry else (-nor[0], -nor[1], -nor[2])
            droop = (0.10 if not dry else 0.35) * length
            kind = 1.0 if dry else 0.0
            row = []
            for u, w in ((0.02, 0.5), (0.32, 1.0), (0.68, 0.8)):
                m = add(add(q, d, length * u), UP, -droop * u * u)
                row.append((s.point(add(m, flat, wide * w), nor, kind + u * 0.98, number), s.point(add(m, flat, -wide * w), nor, kind + u * 0.98, number)))
            tip = s.point(add(add(q, d, length), UP, -droop), nor, kind + 0.98, number)
            for (a, b), (c, e2) in zip(row, row[1:]):
                s.f += [(a, b, e2), (a, e2, c)]
            s.f.append((row[2][0], row[2][1], tip))


def dates(s, pick, heart, turn, number):
    """A bunch: its stalk out and over, strands down from its end, the dates close along them."""
    reach, drop = pick.uniform(0.55, 0.8), pick.uniform(0.25, 0.5)
    c, z = math.cos(turn), math.sin(turn)
    stalk = [add(heart, (c * reach * t, 0.42 * math.sin(math.pi * 0.62 * t) - drop * t * t, z * reach * t)) for t in (k / 6 for k in range(7))]
    s.tube(stalk, [0.02] * 7, 5, 4.0, 4.9, number)
    end = stalk[-1]
    for _ in range(26):
        a, spread, long = pick.uniform(0, 2 * math.pi), pick.uniform(0.02, 0.17), pick.uniform(0.42, 0.72)
        line = [add(end, (math.cos(a) * spread * math.sin(t * 1.9), -long * t, math.sin(a) * spread * math.sin(t * 1.9))) for t in (k / 4 for k in range(5))]
        s.tube(line, [0.0035] * 5, 3, 4.0, 4.9, number)
        for k in range(11):
            t = 0.2 + 0.8 * k / 11
            i = min(int(t * 4), 3)
            f = t * 4 - i
            m = add((line[i][0] * (1 - f), line[i][1] * (1 - f), line[i][2] * (1 - f)), line[i + 1], f)
            b = pick.uniform(0, 6.28)
            m = add(m, (math.cos(b) * 0.013, 0.0, math.sin(b) * 0.013))
            r, tall, tone = 0.0125, 0.021, 3.0 + pick.random() * 0.98
            ring = [s.point(add(m, (math.cos(g) * r, 0.0, math.sin(g) * r)), (math.cos(g), 0.0, math.sin(g)), tone, number) for g in (0.0, 1.571, 3.142, 4.712)]
            top, low = s.point(add(m, UP, tall), UP, tone, number), s.point(add(m, UP, -tall), (0.0, -1.0, 0.0), tone, number)
            for g in range(4):
                s.f += [(ring[g], top, ring[(g + 1) % 4]), (ring[g], ring[(g + 1) % 4], low)]


def crown(name, seed, tall, lean, live, hung, bunches, long):
    pick = random.Random(seed)
    s = Shape()
    ox, oz = lean_at(tall, tall, lean)
    for k in range(live + hung):
        turn = k * GOLDEN + pick.uniform(-0.12, 0.12)
        dry = k >= live
        t = k / max(1, live - 1)                              # 0 the youngest, in the middle, 1 the oldest
        if dry:
            rise, bend, y = pick.uniform(-0.75, -0.35), pick.uniform(0.5, 0.9), -0.22
        else:
            rise, bend, y = 1.50 - 1.62 * t ** 0.85 + pick.uniform(-0.08, 0.08), 0.42 + 0.72 * t + pick.uniform(-0.08, 0.12), 0.18 - 0.34 * t
        r = 0.05 + 0.10 * min(t, 1.0)
        size = long * (pick.uniform(0.9, 1.06) if not dry else pick.uniform(0.7, 0.9)) * (0.62 + 0.38 * min(1.0, t * 3.5))
        frond(s, pick, (ox + math.cos(turn) * r, tall + y, oz + math.sin(turn) * r), turn, rise, size, bend, dry, (k * 0.6180339) % 1.0)
    for k in range(bunches):
        dates(s, pick, (ox, tall - 0.12, oz), k * 2 * math.pi / bunches + pick.uniform(-0.3, 0.3), pick.random())
    write(name, s.v, facing(s) if bunches else s.f, s.n, s.uv)


def pit(name, half=0.86, wide=0.15, high=0.145, seed=9):
    """What a street's palm stands in: four kerb stones a side with their edges knocked off, and the earth
    within, dished by the watering and heaped a little at the trunk. u: 0 stone, 1 earth; v: metres along."""
    pick, s = random.Random(seed), Shape()
    for k in range(4):
        a = k * math.pi / 2
        out, along = (math.sin(a), 0.0, math.cos(a)), (math.cos(a), 0.0, -math.sin(a))
        for q in range(4):
            u0, u1 = -half + q * half / 2 + 0.004, -half + (q + 1) * half / 2 - 0.004
            up, off = high + pick.uniform(-0.006, 0.006), pick.uniform(-0.006, 0.006)
            chip = pick.uniform(0.012, 0.022)
            line = [(half + off, -0.35), (half + off, up - chip), (half + off - chip, up), (half + off - wide + chip, up), (half + off - wide, up - chip), (half + off - wide, -0.05)]
            for (d0, y0), (d1, y1) in zip(line, line[1:]):
                n = unit(add(add((0.0, 0.0, 0.0), out, y1 - y0), UP, d0 - d1))
                c = []
                for d, y in ((d0, y0), (d1, y1)):
                    for u in (u0, u1):
                        # (Mitred at the corners.)
                        edge = d if abs(u) > half - 0.01 else abs(u)
                        c.append(s.point(add(add(add((0.0, 0.0, 0.0), out, d), along, math.copysign(edge, u)), UP, y), n, 0.0, k * 2.0 + u + half))
                s.f += [(c[0], c[1], c[3]), (c[0], c[3], c[2])]
    n, inner = 14, half - wide + 0.02
    ground = []
    for i in range(n + 1):
        for j in range(n + 1):
            x, z = (i / n * 2 - 1) * inner, (j / n * 2 - 1) * inner
            r = math.hypot(x, z)
            y = 0.075 + 0.07 * math.exp(-(r / 0.3) ** 2) - 0.03 * math.exp(-((r - 0.48) / 0.14) ** 2) + pick.uniform(-0.009, 0.009)
            ground.append((x, y, z))
    first = len(s.v)
    for i in range(n + 1):
        for j in range(n + 1):
            a, b = ground[max(i - 1, 0) * (n + 1) + j], ground[min(i + 1, n) * (n + 1) + j]
            c, d = ground[i * (n + 1) + max(j - 1, 0)], ground[i * (n + 1) + min(j + 1, n)]
            s.point(ground[i * (n + 1) + j], unit(cross(add(d, c, -1.0), add(b, a, -1.0))), 1.0, 0.5)
    for i in range(n):
        for j in range(n):
            a, b, c, d = (first + (i + g) * (n + 1) + j + h for g, h in ((0, 0), (1, 0), (1, 1), (0, 1)))
            s.f += [(a, b, c), (a, c, d)]
    write(name, s.v, facing(s), s.n, s.uv)


if __name__ == "__main__":
    pit("PalmPit")
    for size, tall, lean, foot, top in ((0, 8.5, (-0.34, -0.12), 0.235, 0.185), (1, 6.0, (-0.52, 0.22), 0.26, 0.205)):
        trunk("PalmTrunk_%d" % size, 40 + size, tall, lean, foot, top)
        crown("PalmCrown_%d_0" % size, 50 + size, tall, lean, 62, 9, 7, 3.9)
        crown("PalmCrown_%d_1" % size, 60 + size, tall, lean, 54, 15, 0, 3.7)
