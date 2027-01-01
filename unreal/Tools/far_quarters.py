"""The city that goes on round a district, seen from its roofs, from the plane and under the parachute: quarters
between wide roads, each with streets of its own way, blocks of houses wall to wall, cars along the kerbs, trees,
a mosque; towers' estates and villas among them. Used by Tools/make_horizon.py (plain Python). Our own work,
drawn from numbers; where the map says how much is built and how high (data/maps/<city>_skyline.json,
OpenStreetMap, ODbL), the houses follow it. Metres from the district's middle: x east, y up, z south.

A corner's alpha says what a flat thing is (Shaders/WowFar.ush, WowFarHouse): 255 a house or its roof, and below
that the ground: STREET, KERB (cars stand along it: u metres along, v 0 to 1 across), YARD, GREEN, and LEAF, a
tree's crown. All of those have GROUND for their v, less what v itself is: the maps' own older boxes, drawn by the
same material, have any alpha at all (it follows their height there), and none has a v like that."""

import math
import random

STREET, KERB, YARD, GREEN, LEAF = 220, 60, 100, 140, 180
GROUND = -2000.0             # (whole numbers stay whole in a shape's half-precision places up to 2048)

# What a city's quarters are, one part against another: old and close, blocks of flats on a grid, villas in
# gardens, estates of slabs; and how green it is.
FABRIC = {
    "cairo": ((5, 5, 0, 2), 0.18), "cairo_downtown": ((3, 6, 0, 2), 0.25), "damascus": ((5, 4, 0, 1), 0.25), "amman": ((1, 7, 2, 0), 0.25), "beirut": ((2, 7, 0, 1), 0.35),
    "baghdad": ((3, 4, 4, 1), 0.45), "khartoum": ((1, 2, 7, 0), 0.30), "algiers": ((3, 4, 1, 3), 0.40), "tripoli": ((2, 4, 4, 1), 0.35),
    "jeddah": ((2, 5, 3, 0), 0.20), "jeddah_hamra": ((0, 5, 5, 0), 0.25), "riyadh": ((1, 3, 7, 0), 0.22), "riyadh_olaya": ((0, 3, 7, 0), 0.25), "riyadh_kafd": ((0, 2, 8, 1), 0.25),
    "dubai": ((1, 5, 4, 0), 0.25), "deira": ((1, 6, 3, 0), 0.20), "dubai_downtown": ((0, 3, 5, 2), 0.35), "dubai_marina": ((0, 2, 6, 2), 0.35), "doha_westbay": ((0, 3, 7, 1), 0.28),
    "abudhabi": ((0, 6, 3, 1), 0.40), "capital_cbd": ((0, 1, 1, 7), 0.15),
}
PITCH = 680.0           # from one wide road to the next
ROAD = 17.0             # half of it
DETAIL = 2100.0         # every house for itself so far; then two and three together
CARS, TREES = 1900.0, 2300.0
TAR, EARTH = (84, 80, 74), (150, 132, 104)
FLOOR = 3.3


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def cut(poly, a, b, keep):
    """What of a convex outline lies `keep` or more to the inner (left) side of the line from a to b."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    long = math.hypot(dx, dz) or 1.0
    side = lambda p: ((p[1] - a[1]) * dx - (p[0] - a[0]) * dz) / long - keep       # noqa: E731
    out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        s, t = side(p), side(q)
        if s >= 0:
            out.append(p)
        if (s >= 0) != (t >= 0):
            k = s / (s - t)
            out.append((p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k))
    return out


def holds(poly, p, keep=0.0):
    for a, b in zip(poly, poly[1:] + poly[:1]):
        dx, dz = b[0] - a[0], b[1] - a[1]
        if ((p[1] - a[1]) * dx - (p[0] - a[0]) * dz) < keep * (math.hypot(dx, dz) or 1.0):
            return False
    return True


class Quarters:
    """`of(x, z)`: the shape a thing standing there goes into; `free(x, z)`: whether anything may stand there;
    `known(x, z)`: how much is built there and how high, as the map has it, or None; `prism`, `lathe`, `paint`:
    Tools/make_horizon.py's."""

    def __init__(self, name, sprawl, noise, of, free, known, ground, colours, tools, palms):
        self.name, self.noise, self.of, self.free, self.known, self.ground, self.colours = name, noise, of, free, known, ground, colours
        self.reach, self.built, (self.low, self.high), self.odd = sprawl
        self.kinds, self.green = FABRIC.get(name, ((1, 5, 3, 1), 0.25))
        self.prism, self.lathe, self.paint = tools
        self.palms = palms
        self.houses = self.trees = self.blocks = self.mosques = 0
        self.turn = math.radians(18.0) * (2.0 * noise.at(3.3, 8.8) - 1.0)      # (the whole city's lie)

    # ---- The plan.
    def node(self, i, j):
        r = random.Random("%s node %d %d" % (self.name, i, j))
        x, z = (i + r.uniform(-0.17, 0.17)) * PITCH, (j + r.uniform(-0.17, 0.17)) * PITCH
        c, s = math.cos(self.turn), math.sin(self.turn)
        return x * c - z * s, x * s + z * c

    def make(self):
        n = int(self.reach / PITCH) + 2
        for i in range(-n, n):
            for j in range(-n, n):
                self.quarter(i, j)

    def quarter(self, i, j):
        # (Its corners so that what is inside lies to the left of each side, as cut() and holds() take it.)
        quad = [self.node(i, j), self.node(i + 1, j), self.node(i + 1, j + 1), self.node(i, j + 1)]
        x, z = sum(p[0] for p in quad) / 4.0, sum(p[1] for p in quad) / 4.0
        d = math.hypot(x, z)
        if d > self.reach:
            return
        r = random.Random("%s quarter %d %d" % (self.name, i, j))
        # Towards the edge of the city whole quarters are not built yet.
        out = smooth((d - self.reach * 0.5) / (self.reach * 0.5))
        share = self.built * (1.0 - 0.65 * out) * (0.75 + 0.5 * smooth((self.noise.at(x / 1500.0, z / 1500.0) - 0.22) / 0.4))
        if r.random() < out * 0.75:
            return
        kind = r.choices(range(4), self.kinds)[0]
        if out > 0.4 and kind == 0:
            kind = 1
        long, deep, street = ((62, 34, 6.5), (104, 48, 13.0), (110, 46, 14.0), (128, 92, 15.0))[kind]
        long, deep = long * r.uniform(0.9, 1.15), deep * r.uniform(0.92, 1.12)
        a, b = quad[0], quad[1] if r.random() < 0.7 else quad[3]
        turn = math.atan2(b[1] - a[1], b[0] - a[0]) + r.choice((0.0, 0.0, 0.0, 0.14, -0.14))
        u, v = (math.cos(turn), math.sin(turn)), (-math.sin(turn), math.cos(turn))
        inner = quad
        for p, q in zip(quad, quad[1:] + quad[:1]):
            inner = cut(inner, p, q, ROAD)
            if len(inner) < 3:
                return
        # How high it is: one quarter low, another high.
        h = self.low + (self.high - self.low) * r.random() ** 1.7
        h = min(h, 10.5) if kind == 2 else max(h, 24.0) if kind == 3 else h
        at = [((p[0] - x) * u[0] + (p[1] - z) * u[1], (p[0] - x) * v[0] + (p[1] - z) * v[1]) for p in inner]
        u0, u1, v0, v1 = min(p[0] for p in at), max(p[0] for p in at), min(p[1] for p in at), max(p[1] for p in at)
        place = lambda a, b: (x + u[0] * a + v[0] * b, z + u[1] * a + v[1] * b)       # noqa: E731
        # The roads and the streets: one sheet under all of it where the ground is level and free, else each block's own.
        probe = [(p[0] + (q[0] - p[0]) * k / 4.0, p[1] + (q[1] - p[1]) * k / 4.0) for p, q in zip(quad, quad[1:] + quad[:1]) for k in range(4)] + [(x, z)]
        probe += [((p[0] + x) / 2, (p[1] + z) / 2) for p in quad]
        level = all(self.free(*p) for p in probe) and all(abs(self.ground(*p)) < 0.05 for p in probe)
        mosque = (r.random() < 0.9 and d < 6000.0, r.uniform(0.25, 0.75), r.uniform(0.25, 0.75))
        cells = []
        rows, cols = int((v1 - v0) / (deep + street)) + 1, int((u1 - u0) / (long + street)) + 1
        for row in range(rows):
            for col in range(cols):
                a, b = u0 + col * (long + street), v0 + row * (deep + street)
                block = [(a, b), (a + long, b), (a + long, b + deep), (a, b + deep)]
                for p, q in zip(at, at[1:] + at[:1]):
                    block = cut(block, p, q, 0.0)
                    if len(block) < 3:
                        break
                if len(block) < 3 or abs(sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(block, block[1:] + block[:1]))) / 2.0 < 260.0:
                    continue
                cells.append((row, col, a, b, block))
        if not cells:
            return
        pick = min(cells, key=lambda c: abs(c[0] - rows * mosque[1]) + abs(c[1] - cols * mosque[2])) if mosque[0] else None
        made = 0
        for cell in cells:
            _, _, a, b, block = cell
            mx, mz = sum(p[0] for p in block) / len(block), sum(p[1] for p in block) / len(block)
            wx, wz = place(mx, mz)
            corners = [place(*p) for p in block]
            if not self.free(wx, wz) or not all(self.free(*p) for p in corners):
                if level and self.free(wx, wz):
                    self.sheet(self.of(wx, wz), corners, 0.55, EARTH, YARD)
                continue
            y = self.ground(wx, wz)
            heights = [self.ground(*p) for p in corners]
            if max(heights) - min(heights) > 15.0:
                continue
            told = self.known(wx, wz)
            fill, high = (min(1.0, told[0] * 2.3), told[1] or h) if told else (share, h)
            empty = r.random() > (0.35 + 0.65 * fill if told and told[0] > 0.02 else 0.06 + 0.92 * min(1.0, share * 1.25))
            if told and told[0] <= 0.02 and r.random() < 0.8:
                empty = True
            shape = self.of(wx, wz)
            self.blocks += 1
            made += 1
            if not level:
                wide = street / 2.0 + 0.5
                grown = [(p[0] + math.copysign(wide, p[0] - mx), p[1] + math.copysign(wide, p[1] - mz)) for p in block]
                self.sheet(shape, [place(*p) for p in grown], 0.30, TAR, STREET)
            green = empty and r.random() < self.green * 1.6
            tone = r.uniform(0.9, 1.1)
            self.sheet(shape, corners, 0.55, [int(k * tone) for k in ((62, 74, 34) if green else EARTH if empty else (140, 129, 110))], GREEN if green else YARD)
            if d < CARS and kind != 0:
                self.kerbs(shape, block, place, r)
            if cell is pick and not (told and told[1] > 60):
                self.mosque(wx, wz, y, r, turn)
                self.grow(block, place, r, d, 0.5)
                continue
            if empty:
                self.grow(block, place, r, d, 1.2 if green else 0.12)
                continue
            # (A high part of the town as the map has it keeps its height; its houses still differ.)
            (self.close, self.close, self.villas, self.slabs)[kind](block, a, b, long, deep, place, turn, max(high, self.low) if told else high, r, d, kind)
            self.grow(block, place, r, d, self.green * (1.0 if kind in (2, 3) else 0.5))
        if level and made:
            self.sheet(self.of(x, z), quad, 0.30, TAR, STREET)
        elif made:
            # (Where the sheet cannot lie whole: the wide roads' halves by lengths, as far as they are free.)
            for p, q in zip(quad, quad[1:] + quad[:1]):
                long = math.hypot(q[0] - p[0], q[1] - p[1])
                ux, uz = (q[0] - p[0]) / long, (q[1] - p[1]) / long
                steps = max(1, int(long / 36.0))
                for k in range(steps):
                    a, b = long * k / steps, long * (k + 1) / steps
                    strip = [(p[0] + ux * t - uz * o, p[1] + uz * t + ux * o) for t, o in ((a, 0.0), (b, 0.0), (b, ROAD), (a, ROAD))]
                    if all(self.free(*c) for c in strip) and max(self.ground(*c) for c in strip) - min(self.ground(*c) for c in strip) < 12.0:
                        self.sheet(self.of(*strip[0]), strip, 0.28, TAR, STREET)

    # ---- Inside a district of today (Tools/modern/places): what the map has the streets of and not the houses.
    def fronts(self, plan, share=0.85):
        """Houses along those streets, each on a lot of its own, wherever the plan has nothing: not in the square
        that is played in, nor by it."""
        cell, (cx, cz), half = 3.0, plan["centre"], max(plan["half"]) + 45.0
        full = set()

        def line(pts, wide):
            n = int(wide / cell) + 1
            for (ax, az), (bx, bz) in zip(pts, pts[1:]):
                long = math.hypot(bx - ax, bz - az)
                for k in range(int(long / cell) + 1):
                    x, z = ax + (bx - ax) * k * cell / max(long, cell), az + (bz - az) * k * cell / max(long, cell)
                    if abs(x - cx) > 1120.0 or abs(z - cz) > 1120.0:
                        continue
                    i, j = int(x // cell), int(z // cell)
                    full.update((i + a, j + b) for a in range(-n, n + 1) for b in range(-n, n + 1) if (a * a + b * b) * cell * cell <= wide * wide)

        def area(ring, grow):
            line(ring + ring[:1], grow)
            z0, z1 = min(p[1] for p in ring), max(p[1] for p in ring)
            for row in range(int(z0 // cell), int(z1 // cell) + 1):
                z = (row + 0.5) * cell
                cuts = sorted(a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in zip(ring, ring[1:] + ring[:1]) if (a[1] > z) != (b[1] > z))
                for a, b in zip(cuts[::2], cuts[1::2]):
                    full.update((col, row) for col in range(max(int(a // cell), -400), min(int(b // cell), 400) + 1))

        for r in plan["roads"]:
            line(r["line"], (r.get("wide") or 6.8) / 2.0 + 4.0)
        for r in plan["foot"]:
            line(r["line"], 3.5)
        for r in plan["rails"]:
            line(r["line"], 9.0)
        for kind, grow in (("buildings", 7.0), ("parts", 7.0), ("water", 8.0), ("green", 2.0), ("coast", 8.0)):
            for b in plan.get(kind, []):
                ring = b.get("ring") or b.get("line") if isinstance(b, dict) else b
                if ring and len(ring) > 2:
                    area([tuple(p) for p in ring], grow)
        for x, z in [(t[0], t[1]) for t in plan.get("trees", [])]:
            full.add((int(x // cell), int(z // cell)))
        r = random.Random(self.name + " fronts")
        stood = 0
        for road in plan["roads"]:
            if road.get("tunnel") or road.get("bridge") or road["kind"] not in ("residential", "unclassified", "living_street", "tertiary", "secondary", "service"):
                continue
            big = road["kind"] in ("tertiary", "secondary")
            pts, off = road["line"], (road.get("wide") or 6.8) / 2.0 + 7.5
            for (ax, az), (bx, bz) in zip(pts, pts[1:]):
                long = math.hypot(bx - ax, bz - az)
                if long < 16.0:
                    continue
                ux, uz = (bx - ax) / long, (bz - az) / long
                for side in (1.0, -1.0):
                    s = 3.0
                    while s < long - 14.0:
                        w, l = (r.uniform(20, 30), r.uniform(17, 24)) if big else (r.uniform(15, 21), r.uniform(15, 20))
                        if s + w > long + 4.0:
                            break
                        place = lambda a, b, s=s, side=side: (ax + ux * (s + a) - uz * side * (off + b), az + uz * (s + a) + ux * side * (off + b))       # noqa: E731
                        mid = place(w / 2, l / 2)
                        cells = {(int(p[0] // cell), int(p[1] // cell)) for p in (place(w * i / 7.0, l * j / 7.0) for i in range(8) for j in range(8))}
                        if max(abs(mid[0] - cx), abs(mid[1] - cz)) < half or max(abs(mid[0] - cx), abs(mid[1] - cz)) > 1075.0 or cells & full:
                            s += 4.0
                            continue
                        full |= {(i + a, j + b) for i, j in cells for a in (-1, 0, 1) for b in (-1, 0, 1)}
                        if r.random() < share:
                            high = r.uniform(13.0, 24.0) if big else r.uniform(6.6, 11.5)
                            at = [place(0, 0), place(w, 0), place(w, l), place(0, l)]
                            self.sheet(self.of(*mid), [place(-1.5, -3.0), place(w + 1.5, -3.0), place(w + 1.5, l + 3.0), place(-1.5, l + 3.0)], 0.20, (150, 138, 118), YARD)
                            c, tone = r.choice(self.colours), r.uniform(0.85, 1.12)
                            c = [min(255, int(k * tone)) for k in c]
                            self.prism(self.of(*mid), at, -0.5, round(high / FLOOR) * FLOOR + 0.9, c)
                            a, b = r.uniform(1, w - 6), r.uniform(1, l - 5)
                            self.prism(self.of(*mid), [place(a, b), place(a + 4.6, b), place(a + 4.6, b + 3.4), place(a, b + 3.4)], round(high / FLOOR) * FLOOR + 0.9, round(high / FLOOR) * FLOOR + 3.6, c, False)
                            stood += 1
                            if r.random() < 0.5:
                                self.tree(*place(r.uniform(1, w), -1.5), r)
                        s += w + r.uniform(2.5, 5.0)
        return stood

    # ---- What lies flat.
    def sheet(self, shape, poly, up, colour, what):
        shape.add([(p[0], self.ground(*p) + up, p[1]) for p in poly], (0.0, 1.0, 0.0), [(0.0, GROUND)] * len(poly), [min(255, max(0, int(k))) for k in self.light(colour)], what)

    @staticmethod
    def light(colour):
        """A colour as it is written, made plain light (as the skyline's corners hold it)."""
        return [255 * (k / 255.0 / 12.92 if k <= 10 else ((k / 255.0 + 0.055) / 1.055) ** 2.4) for k in colour]

    def kerbs(self, shape, block, place, r):
        """Strips along the block where cars stand."""
        mx, mz = sum(p[0] for p in block) / len(block), sum(p[1] for p in block) / len(block)
        for p, q in zip(block, block[1:] + block[:1]):
            long = math.hypot(q[0] - p[0], q[1] - p[1])
            if long < 14.0:
                continue
            n = ((q[1] - p[1]) / long, -(q[0] - p[0]) / long)
            if n[0] * ((p[0] + q[0]) / 2 - mx) + n[1] * ((p[1] + q[1]) / 2 - mz) < 0:
                n = (-n[0], -n[1])
            k = 4.0 / long
            p, q = (p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k), (q[0] + (p[0] - q[0]) * k, q[1] + (p[1] - q[1]) * k)
            o = r.randint(0, 20) * 5.6
            at = [place(*p), place(*q), place(q[0] + n[0] * 2.3, q[1] + n[1] * 2.3), place(p[0] + n[0] * 2.3, p[1] + n[1] * 2.3)]
            shape.add([(s[0], self.ground(*s) + 0.62, s[1]) for s in at], (0.0, 1.0, 0.0), [(o, GROUND), (o + long - 8.0, GROUND), (o + long - 8.0, GROUND - 1.0), (o, GROUND - 1.0)], [int(c) for c in self.light(TAR)], KERB)

    def grow(self, block, place, r, d, much):
        """Trees about a block's edge, and within it where it is a garden."""
        if d > TREES or much <= 0.0:
            return
        mx, mz = sum(p[0] for p in block) / len(block), sum(p[1] for p in block) / len(block)
        for p, q in zip(block, block[1:] + block[:1]):
            long = math.hypot(q[0] - p[0], q[1] - p[1])
            for k in range(int(long / 11.0)):
                if r.random() > much * 0.7:
                    continue
                t, inw = (k + r.uniform(0.2, 0.8)) * 11.0 / long, r.uniform(0.03, 0.10) if much < 1.0 else r.uniform(0.05, 0.9)
                a, b = p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t
                self.tree(*place(a + (mx - a) * inw, b + (mz - b) * inw), r)

    def tree(self, x, z, r):
        y, w, h = self.ground(x, z), r.uniform(1.6, 3.0), r.uniform(4.2, 7.5)
        palm = r.random() < min(1.0, self.palms * 5.0)
        w, low, h = (w * 0.85, h * 0.78, h * 1.25) if palm else (w, h * 0.22, h)
        mid = h * (0.93 if palm else 0.6)
        c = [int(k * r.uniform(0.75, 1.2)) for k in self.light((84, 96, 52) if palm else (66, 82, 42))]
        ring = [(x + w * math.cos(t), y + mid, z + w * math.sin(t)) for t in [r.uniform(0, 1.5) + k * math.pi / 2 for k in range(4)]]
        shape = self.of(x, z)
        top, foot = (x, y + h, z), (x, y + low, z)
        for k in range(4):
            p, q = ring[k], ring[(k + 1) % 4]
            n = [(a[0] - x, w * 0.5, a[2] - z) for a in (p, q)]
            n = [tuple(s / math.sqrt(sum(t * t for t in m)) for s in m) for m in n]
            shape.add([p, q, top], [n[0], n[1], (0.0, 1.0, 0.0)], [(0.0, GROUND)] * 3, c, LEAF)
            if not palm:
                shape.add([p, q, foot], [n[0], n[1], (0.0, 0.2, 0.98)], [(0.0, GROUND)] * 3, [int(s * 0.6) for s in c], LEAF)
        self.trees += 1

    # ---- What stands.
    def house(self, poly, place, high, r, d, roof=True):
        at = [place(*p) for p in poly]
        x, z = sum(p[0] for p in at) / 4.0, sum(p[1] for p in at) / 4.0
        if not self.free(x, z):
            return
        y = self.ground(x, z)
        high = max(FLOOR, round(high / FLOOR) * FLOOR) + 0.9
        c, tone = r.choice(self.colours), r.uniform(0.80, 1.12)
        c = [min(255, int(k * tone)) for k in c]
        self.prism(self.of(x, z), at, y - (6.0 if y > 0.05 else 0.5), y + high, c)
        self.houses += 1
        if roof and d < 1900.0 and r.random() < 0.7:
            # (The stair's head on the roof.)
            (a, b), (e, f) = poly[0], poly[2]
            s, t = a + (e - a) * r.uniform(0.15, 0.65), b + (f - b) * r.uniform(0.15, 0.6)
            self.prism(self.of(x, z), [place(s, t), place(s + 4.6, t), place(s + 4.6, t + 3.4), place(s, t + 3.4)], y + high, y + high + 2.7, c, False)

    def close(self, block, a, b, long, deep, place, turn, high, r, d, kind):
        """Houses wall to wall in two rows, back to back."""
        well = r.uniform(0.0, 2.0) if kind == 0 else r.uniform(2.0, 7.0)
        wide = (11.0, 20.0) if kind == 0 else (16.0, 30.0)
        if d > DETAIL:
            wide = (wide[0] * 2.2, wide[1] * 2.2) if d < 4200.0 else (long * 0.9, long)
        depth = (deep - well) / 2.0
        for row in range(2):
            z0 = b + row * (depth + well)
            s = a
            while s < a + long - wide[0] * 0.6:
                w = min(r.uniform(*wide), a + long - s)
                if a + long - s - w < wide[0] * 0.6:
                    w = a + long - s
                back = r.uniform(0.0, 1.6) if kind else 0.0
                poly = [(s, z0 + (back if row == 0 else 0.0)), (s + w, z0 + (back if row == 0 else 0.0)), (s + w, z0 + depth - (back if row else 0.0)), (s, z0 + depth - (back if row else 0.0))]
                s += w
                if r.random() < 0.06 or not all(holds(block, p, -0.4) for p in poly):
                    continue
                h = high * r.uniform(0.72, 1.22) + (r.uniform(8, 26) * self.odd if r.random() < 0.07 else 0.0)
                self.house(poly, place, h, r, d)

    def villas(self, block, a, b, long, deep, place, turn, high, r, d, kind):
        """Houses in gardens behind walls."""
        lot = 22.0 if d < DETAIL else 36.0 if d < 5000.0 else 55.0
        n = max(1, int(long / lot))
        lot = long / n
        for row in range(2):
            for k in range(n):
                if r.random() < 0.08:
                    continue
                s, t = a + k * lot, b + row * deep / 2.0
                e = [r.uniform(1.5, 3.5), r.uniform(1.5, 3.5), r.uniform(1.5, 4.5), r.uniform(1.5, 5.0)]
                poly = [(s + e[0], t + e[2]), (s + lot - e[1], t + e[2]), (s + lot - e[1], t + deep / 2.0 - e[3]), (s + e[0], t + deep / 2.0 - e[3])]
                if all(holds(block, p, -0.4) for p in poly):
                    self.house(poly, place, min(high, 11.0) * r.uniform(0.8, 1.15) if high < 20 else high * r.uniform(0.7, 1.1), r, d)

    def slabs(self, block, a, b, long, deep, place, turn, high, r, d, kind):
        """An estate: long slabs in rows, ground between them."""
        rows = 3
        for row in range(rows):
            t = b + (row + 0.5) * deep / rows
            for s, e in ((a + 3.0, a + long * 0.47), (a + long * 0.53, a + long - 3.0)):
                if r.random() < 0.12:
                    continue
                poly = [(s, t - 6.5), (e, t - 6.5), (e, t + 6.5), (s, t + 6.5)]
                if all(holds(block, p, -0.4) for p in poly):
                    self.house(poly, place, high * r.uniform(0.85, 1.15), r, d)

    def mosque(self, x, z, y, r, turn):
        """The quarter's own: a hall, its dome, a minaret."""
        shape = self.of(x, z)
        c, s = math.cos(turn), math.sin(turn)
        at = lambda a, b: (x + a * c - b * s, z + a * s + b * c)       # noqa: E731
        w, k = r.uniform(10.0, 15.0), r.choice((0, 1, 2))
        pale, dome = self.paint(r.choice(("#e0d8c6", "#d8cdb4", "#e6e0d2"))), self.paint(r.choice(("#5f8f86", "#cfc6b2", "#7d9a8c", "#b9a77c", "#dcd6c8")))
        self.prism(shape, [at(-w, -w), at(w, -w), at(w, w), at(-w, w)], y - 0.5, y + 8.5, pale, False)
        q = w * 0.52
        self.lathe(shape, x, z, [(q, y + 8.5), (q, y + 11.0)], 10, pale)
        self.lathe(shape, x, z, [(q * math.cos(t), y + 11.0 + q * 1.1 * math.sin(t)) for t in (0.0, 0.5, 0.95, 1.3)] + [(0.0, y + 11.0 + q * 1.2)], 10, dome)
        mx, mz = at(w - 2.0, -w - 1.0)
        tall = r.uniform(26.0, 40.0)
        self.lathe(shape, mx, mz, [(2.0, y - 0.5), (1.7, y + tall * 0.62), (2.7, y + tall * 0.64), (2.7, y + tall * 0.67), (1.3, y + tall * 0.68), (1.2, y + tall * 0.9), (0.0, y + tall)], 8 if k else 6, pale)
        self.mosques += 1
