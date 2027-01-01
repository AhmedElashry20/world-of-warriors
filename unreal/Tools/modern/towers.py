"""The houses of a modern district: which face each has (by what the map says of its stuff, colour, height and name),
its walls, ledges, fins, balconies and roof, and the halls at its foot where the match goes in and out."""

import math
import random

import numpy
import shapely
import shapely.ops
from shapely.geometry import LineString, Point, Polygon

import shapes as sh
from shapes import CONCRETE, GLASS, GRANITE, LED, MARBLE, PAINT, PLASTER, ROOF, STEEL, TERRAZZO

# The faces, one material each (Tools/modern_materials.py): how the shader draws it (`kind`: 0 a hung wall of glass,
# 1 a plastered wall with windows, 2 bands of glass, 3 stone, 4 louvres before a garage, 5 a lit shop front), one
# pane's width and one floor's height (metres), and its numbers there.
FACES = [
    dict(name="clear", kind=0, pane=1.5, floor=3.8, glass="#5f7c88", frame="#a9b0b4", mirror=0.55, band=0.24, mullion=0.06, lit=0.42, warm=0.35),
    dict(name="blue", kind=0, pane=1.5, floor=3.9, glass="#4a7391", frame="#8d979e", mirror=0.62, band=0.20, mullion=0.05, lit=0.45, warm=0.2),
    dict(name="dark", kind=0, pane=1.35, floor=3.6, glass="#39424a", frame="#2c3036", mirror=0.50, band=0.22, mullion=0.07, lit=0.36, warm=0.7),
    dict(name="bronze", kind=0, pane=1.5, floor=3.7, glass="#6d5a45", frame="#5b4a3a", mirror=0.55, band=0.26, mullion=0.07, lit=0.36, warm=0.8),
    dict(name="burj", kind=0, pane=1.4, floor=3.7, glass="#8794a0", frame="#c9ced2", mirror=0.72, band=0.17, mullion=0.11, lit=0.30, warm=0.75),
    dict(name="homes", kind=1, pane=3.9, floor=3.4, glass="#47565e", frame="#4a4f54", mirror=0.35, band=0.10, mullion=0.06, lit=0.34, warm=0.9),
    dict(name="old_town", kind=1, pane=3.2, floor=3.6, glass="#3f4a4e", frame="#5a4632", mirror=0.25, band=0.24, mullion=0.05, lit=0.36, warm=1.0),
    dict(name="ribbon", kind=2, pane=1.8, floor=3.8, glass="#52707f", frame="#8b9298", mirror=0.50, band=0.36, mullion=0.05, lit=0.44, warm=0.3),
    dict(name="stone", kind=3, pane=1.2, floor=0.6, glass="#404a50", frame="#7d776c", mirror=0.1, band=0.0, mullion=0.012, lit=0.0, warm=0.5),
    dict(name="garage", kind=4, pane=3.0, floor=3.2, glass="#23262a", frame="#a8acae", mirror=0.1, band=0.22, mullion=0.05, lit=0.8, warm=0.2),
    dict(name="shop", kind=5, pane=3.0, floor=4.4, glass="#5b6a70", frame="#33373b", mirror=0.25, band=0.12, mullion=0.05, lit=0.95, warm=0.6),
]
FACE = {f["name"]: i for i, f in enumerate(FACES)}

HALL = 5.2          # the ground floor's height, where it is open
ARCADE = 4.0        # how far its glass stands back behind the columns
WALK = 0.12         # the pavement's height over the road
INNER = 9.0         # a hall's depth
HOMES = ("apartments", "residential", "house", "villa", "detached", "terrace")
# Which of the 64 names on the sheet (Tools/modern/signs.swift, in its order) each kind of shop window may have over it
# (WowShopRoom's kinds in Shaders/WowModern.ush: clothes, bags and gifts, a café, telephones and offices, a grocer, perfumes).
NAMES = ((6, 37, 38, 39, 40, 47), (13, 15, 16, 35, 36, 62), (0, 3, 4, 10, 11, 17, 18, 19, 20, 21, 22, 23, 24, 42, 52, 54, 55, 56), (8, 29, 30, 43, 44, 45, 46, 61), (2, 7, 12, 31, 53, 58, 60), (1, 5, 9, 14, 48, 59, 63))


def name_for(rand, seed, shop):
    """A name for the shop that stands `shop` bays (of three panes) along a front with this seed: the shader counts the same way."""
    return rand.choice(NAMES[(seed + shop) % len(NAMES)]) + 64 * rand.randrange(2)


# Towers whose outline changes on the way up (by the map's own name for them): its face; how far round it has turned at the
# top (degrees); how much thinner its waist is, and how far up that waist lies; and whether a net of steel runs over it.
# Or `breadth`: how broad it is, part by part of the way up, to the map's outline. (By pictures of them, not measured.)
FORMS = {
    "Tornado Tower": dict(face="clear", turn=0.0, waist=0.30, at=0.62, net=True),
    "Al Bidda Tower": dict(face="blue", turn=60.0, waist=0.12, at=0.55, net=False),
    "Cayan Tower": dict(face="homes", turn=90.0, waist=0.0, at=0.5, net=False),
    "PIF Tower": dict(face="clear", turn=0.0, breadth=((0.0, 0.86), (0.30, 1.0), (0.62, 0.95), (1.0, 0.66)), net=False),
    "The Iconic Tower": dict(face="bronze", turn=0.0, breadth=((0.0, 1.0), (0.07, 0.88), (0.45, 0.80), (0.86, 0.70), (0.94, 0.60), (1.0, 0.40)), net=False, fins=True),
}
WHITE_WALLS = ("#ece9e2", "#e6dfd0", "#ddd2bf", "#e9e6df", "#d9cdb8", "#efece6")
GLASS_TONES = ("#ffffff", "#e8eef2", "#dfe8ea", "#f4efe6", "#d9e2ea")


def lightness(text):
    r, g, b = sh.rgb(text)
    return (r * 0.3 + g * 0.59 + b * 0.11) / 255.0


def hue_blue(text):
    r, g, b = sh.rgb(text)
    return b - r


class House:
    """One solid of the plan: an outline standing from `low` to `high`."""

    def __init__(self, shape, low, high, spec, of=None):
        self.shape, self.low, self.high, self.spec, self.of = shape, low, high, spec, of if of is not None else spec
        self.rand = random.Random(spec.get("id", 0) * 7 + int(low * 10))
        self.hall = False
        self.works = bool(spec.get("works") or self.of.get("works"))

    @property
    def tall(self):
        return self.high - self.low

    def name(self):
        return "%s %s %s %s" % (self.spec.get("en", ""), self.of.get("en", ""), self.spec.get("kind", ""), self.of.get("kind", ""))

    def face(self, flags):
        """(the face's name, the colour of what is solid in it)."""
        s, r, words = self.spec, self.rand, self.name().lower()
        colour = s.get("colour") or self.of.get("colour")
        stuff = str(s.get("of") or self.of.get("of") or "").lower()
        if "burj khalifa" in words:
            return "burj", "#c8ced3"
        if "parking" in words or "garage" in words:
            return "garage", colour or "#cfcbc2"
        if "souk" in words or "palace" in words or "old town" in words or (colour or "").lower() in ("#d8c3a5",) or "souq" in words:
            return "old_town", colour or "#d8c3a5"
        if "glass" in stuff or "metal" in stuff and lightness(colour or "#808080") < 0.7:
            if colour and lightness(colour) < 0.36:
                return "dark", colour
            if colour and hue_blue(colour) > 18:
                return "blue", "#cfd8de"
            if colour and hue_blue(colour) < -30:
                return "bronze", "#c9b79c"
            return "clear", "#d7dcdf"
        homes = self.of.get("kind") in HOMES or s.get("kind") in HOMES or any(k in words for k in ("resid", "burj views", "loft", "point", "heights", "boulevard", "blvd", "claren", "south ridge", "vista", "address"))
        if colour:
            if lightness(colour) > 0.62 and hue_blue(colour) < 24:
                return "homes", colour
            if hue_blue(colour) > 18:
                return "blue", "#cfd8de"
            return ("dark" if lightness(colour) < 0.4 else "ribbon"), colour
        if homes and self.high > 12:
            return "homes", r.choice(WHITE_WALLS)
        if self.high < 7.5:
            return "stone", r.choice(WHITE_WALLS)
        if self.high > 60 and r.random() < (self.of.get("glassy") or 0.0):
            return r.choice(("clear", "blue", "blue", "dark", "clear", "ribbon", "bronze")), r.choice(WHITE_WALLS)
        if self.high > 60:
            return r.choice(("clear", "blue", "homes", "homes", "ribbon", "dark")), r.choice(WHITE_WALLS)
        return r.choice(("ribbon", "homes", "ribbon", "clear")), r.choice(WHITE_WALLS)


def tidy(ring, holes=()):
    """An outline without its slivers; the largest piece when it crosses itself."""
    p = Polygon(ring, [h for h in holes if len(h) > 2])
    if not p.is_valid:
        p = p.buffer(0)
    p = max(sh.polygons(p), key=lambda q: q.area, default=None)
    if p is None:
        return None
    p = p.simplify(0.12)
    return shapely.geometry.polygon.orient(p) if p.is_valid and p.area > 3 else None


def read(plan, inside):
    """The plan's houses as solids: by their parts where the map has them, whole where not, with what the parts leave
    of an outline as the block they stand on. `inside`: the drawn square."""
    out = []
    parts = []
    for s in plan["parts"]:
        p = tidy(s["ring"], s["holes"])
        if p is not None and inside.contains(p.representative_point()) and s["kind"] != "roof":
            parts.append((p, s))
    tree = shapely.STRtree([p for p, _ in parts])
    used = set()
    for b in plan["buildings"]:
        b["glassy"] = plan.get("glassy", 0.0)
        p = tidy(b["ring"], b["holes"])
        if p is None or not inside.contains(p.representative_point()) or b["kind"] == "roof":
            continue
        mine = [int(k) for k in tree.query(p) if int(k) not in used and p.contains(parts[int(k)][0].representative_point())]
        own = b.get("high") or (b["levels"] * 3.6 + 1.0 if b.get("levels") else None)
        if not mine:
            guess = plan.get("guess")
            if b.get("faith") and not own:
                own = random.Random(b["id"]).uniform(7.0, 10.0)
            if guess and not own and b["kind"] in guess["kinds"] and guess["area"][0] < p.area < guess["area"][1] and math.hypot(p.centroid.x - guess["round"][0], p.centroid.y - guess["round"][1]) < guess["round"][2]:
                own = random.Random(b["id"]).randint(*guess["levels"]) * 3.9 + 1.0
            high = own or (3.6 if p.area < 45 else random.Random(b["id"]).uniform(5, 9) if p.area < 500 else random.Random(b["id"]).uniform(9, 20))
            if b.get("works") and not own:
                high = random.Random(b["id"]).uniform(40, 130)
            out.append(House(p, b.get("low", 0.0), max(high, 3.0), b))
            continue
        used.update(mine)
        stand = []
        for k in mine:
            q, s = parts[k]
            high = s.get("high") or (s["levels"] * 3.6 + 1.0 if s.get("levels") else (own or 12.0))
            low = min(s.get("low", 0.0), high - 1.0)
            stand.append(House(q, low, high, s, b))
        ground = [h for h in stand if h.low < 3.0]
        lowest = min([h.high for h in stand] + [h.low for h in stand if h.low > 6.0])
        left = p.difference(shapely.union_all([h.shape.buffer(0.05) for h in ground])) if ground else p
        lifted = [h for h in stand if h.low >= 3.0]
        for q in sh.polygons(left, 60.0):
            q = q.buffer(-0.6, join_style="mitre").buffer(0.6, join_style="mitre")
            for q in sh.polygons(q, 60.0):
                if "Burj Khalifa" in b.get("en", ""):
                    high = 14.0
                else:
                    high = min(h.low for h in lifted if h.low > 6) if any(h.low > 6 for h in lifted) else own if own and own < 0.7 * max(h.high for h in stand) else min(lowest, random.Random(b["id"]).choice((12.6, 16.2, 19.8)))
                out.append(House(tidy(q.exterior.coords, [i.coords for i in q.interiors]) or q, 0.0, max(high, 5.0), dict({k: v for k, v in b.items() if k not in ("of", "levels")}, block=True), b))
        out += stand
    # (Parts whose house the map does not have.)
    out += [House(p, min(s.get("low", 0.0), (s.get("high") or 9.0) - 1.0), s.get("high") or (s.get("levels") or 3) * 3.6, s) for k, (p, s) in enumerate(parts) if k not in used]
    return out


class Builder:
    """Walls, roofs and halls into one mesh a house; what is set out by the hundred (balconies, columns, chillers) into `places`."""

    def __init__(self, book, stuff, face0, places, solid, boxes, play):
        self.book, self.stuff, self.face0, self.places, self.solid, self.boxes, self.play = book, stuff, face0, places, solid, boxes, play
        self.loot, self.stand, self.rooms, self.lines = [], [], [], []

    def put(self, name, x, y, z, turn=0.0, size=(1.0, 1.0, 1.0), paint=(1.0, 1.0, 1.0, 1.0)):
        self.places.setdefault(name, []).append((x, y, z, turn, size, paint))

    def sign(self, x, y, z, turn, wide, high, kind, pick):
        """A lit board on a wall (Shaders/WowSigns.ush). `kind`: 0 a shop's name, 1 an upright screen, 2 a wide one."""
        self.put("sign", x, y, z, turn, (wide, high, 1.0), ((pick % 128 + 0.5) / 128.0, kind / 4.0, wide / high / 32.0, high / 64.0))

    def screen(self, h, a, b, n, run, y0, y1, out):
        """A wall of light on a long face near the match's ground, now and then."""
        if h.rand.random() > 0.55 or y1 - y0 < 6.0:
            return
        wide = min(run * 0.6, 26.0 if y1 - y0 > 40 else 14.0, (y1 - y0 - 1.2) * 2.0)
        high = wide / 2.0
        y = y0 + max(0.8, min(6.0, (y1 - y0 - high) * 0.4)) + high / 2
        x, z = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        turn = math.degrees(math.atan2(n[0], n[1]))
        self.put("screen_body", x + n[0] * (out / 2 - 0.02), y, z + n[1] * (out / 2 - 0.02), turn, (wide + 0.3, high + 0.3, out))
        self.sign(x + n[0] * (out + 0.01), y, z + n[1] * (out + 0.01), turn, wide, high, 2, h.rand.randrange(128))

    def mosque(self, h, skins, solid, index):
        """A house of prayer: closed, plain and pale, its dome and its minaret; nothing of the street's trade on it."""
        s = skins.setdefault(self.stuff, sh.Skin())
        pale = (232, 226, 212)
        sh.skirt(s, h.shape, WALK, h.high, PLASTER, pale)
        sh.flat(s, h.shape, h.high, PLASTER, pale)
        for p in sh.polygons(h.shape.buffer(-0.02), 20.0)[:1]:
            c, r = p.representative_point() if not p.contains(p.centroid) else p.centroid, min(min_width(p) * 0.30, 9.0)
            sh.turned(s, c.x, h.high, c.y, [(r * 1.02, 0), (r * 1.02, r * 0.45), (r * 0.98, r * 0.5)] + [(r * math.cos(t) ** 0.85, r * 0.5 + r * 1.12 * math.sin(t)) for t in [k * math.pi / 22 for k in range(1, 11)]] + [(0.05, r * 1.66), (0.04, r * 1.9)], PLASTER, (224, 220, 208), 32)
            x, z = max(p.exterior.coords, key=lambda q: q[0] - q[1])
            sh.turned(s, x, WALK, z, [(1.7, 0), (1.6, 14), (2.2, 14.6), (2.2, 15.6), (1.35, 15.7), (1.25, 25), (1.8, 25.6), (1.8, 26.4), (1.0, 26.5), (0.95, 30), (1.15, 31), (0.6, 33), (0.05, 34.4), (0.04, 35.6)], PLASTER, pale, 16)
        self.solid.add(h.shape, WALK, h.high, False)
        self.book.mesh("House_%04d" % index, skins, self.origin(h), self.field(h))

    def rose(self, h, skins, index):
        """A closed mosque of folded stone, as the desert's rose of sand: its walls and its roof are leaning triangles, and
        two square minarets stand beside it."""
        s = skins.setdefault(self.stuff, sh.Skin())
        r, stone, y0, y1 = random.Random(h.spec.get("id", 0)), (226, 214, 192), WALK, h.high
        ring = [p for a, b, _, run in sh.edges(Polygon(h.shape.exterior)) for p in [(a[0] + (b[0] - a[0]) * k / max(1, round(run / 9.0)), a[1] + (b[1] - a[1]) * k / max(1, round(run / 9.0))) for k in range(max(1, round(run / 9.0)))]]
        mid, n = h.shape.centroid, len(ring)
        at = lambda p, k, y: (mid.x + (p[0] - mid.x) * k, y, mid.y + (p[1] - mid.y) * k)      # noqa: E731
        low = [at(p, 1.0, y0) for p in ring]
        belt = [at(((p[0] + q[0]) / 2, (p[1] + q[1]) / 2), r.uniform(1.03, 1.12), y0 + (y1 - y0) * r.uniform(0.38, 0.60)) for p, q in zip(ring, ring[1:] + ring[:1])]
        high = [at(p, r.uniform(0.90, 1.0), y1 * r.uniform(0.86, 1.0)) for p in ring]
        inner = [at(((p[0] + q[0]) / 2, (p[1] + q[1]) / 2), r.uniform(0.45, 0.58), y1 * r.uniform(1.04, 1.18)) for p, q in zip(ring, ring[1:] + ring[:1])]
        tip = (mid.x, y1 * 1.12, mid.y)

        def leaf(a, b, c, glass=False):
            m = numpy.cross(numpy.subtract(b, a), numpy.subtract(c, a))
            long_ = float(numpy.linalg.norm(m)) or 1.0
            if float(numpy.dot(m, numpy.subtract(numpy.mean((a, b, c), axis=0), (mid.x, y1 * 0.4, mid.y)))) < 0:
                long_ = -long_
            m = tuple(m / long_)
            shade = r.uniform(0.94, 1.03)
            uv = [((p[0] + p[2]) * 0.7, p[1]) for p in (a, b, c)]
            s.quad(a, b, c, c, m, (uv[0], uv[1], uv[2], uv[2]), (float(PLASTER), 0.0), tuple(int(min(255, v * shade)) for v in stone) + (255,))
            if glass:
                # A window of its own shape, sunk in the fold's middle.
                g = numpy.mean((a, b, c), axis=0)
                p = [tuple(g + (numpy.array(q) - g) * 0.42 + numpy.array(m) * 0.03) for q in (a, b, c)]
                s.quad(p[0], p[1], p[2], p[2], m, (uv[0], uv[1], uv[2], uv[2]), (float(GLASS), 0.25), (150, 170, 176, 255))

        for i in range(n):
            j = (i + 1) % n
            leaf(low[i], low[j], belt[i])
            leaf(low[i], belt[i], high[i], i % 2 == 0)
            leaf(low[j], high[j], belt[i], i % 3 == 0)
            leaf(high[i], belt[i], high[j])
            leaf(high[i], high[j], inner[i])
            leaf(high[j], inner[j], inner[i])
            leaf(inner[i], inner[j], tip)
        far = sorted(ring, key=lambda p: math.hypot(p[0] - mid.x, p[1] - mid.y), reverse=True)
        spots = [far[0], max(far[1:], key=lambda p: math.dist(p, far[0]) if math.dist(p, far[0]) < 34 else -1)]
        for x, z in ((mid.x + (p[0] - mid.x) * 1.0, mid.y + (p[1] - mid.y) * 1.0) for p in spots):
            for (r0, a), (r1, b) in zip(((2.3, 0.0), (1.9, 22.0), (2.3, 23.5), (1.5, 44.0), (1.9, 45.5), (0.9, 58.0)), ((1.9, 22.0), (2.3, 23.5), (1.5, 44.0), (1.9, 45.5), (0.9, 58.0), (0.05, 62.0))):
                c = [[(x + i * q, WALK + y, z + k * q) for i, k in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for q, y in ((r0, a), (r1, b))]
                for i in range(4):
                    j = (i + 1) % 4
                    m = numpy.cross(numpy.subtract(c[0][j], c[0][i]), numpy.subtract(c[1][i], c[0][i]))
                    m = m / (float(numpy.linalg.norm(m)) or 1.0)
                    if m[0] * (c[0][i][0] + c[0][j][0] - 2 * x) + m[2] * (c[0][i][2] + c[0][j][2] - 2 * z) < 0:
                        m = -m
                    s.quad(c[0][i], c[0][j], c[1][j], c[1][i], tuple(m), ((0, a), (2 * r0, a), (2 * r1, b), (0, b)), (float(PLASTER), 0.0), stone + (255,))
            self.solid.add(Polygon([(x - 2.2, z - 2.2), (x + 2.2, z - 2.2), (x + 2.2, z + 2.2), (x - 2.2, z + 2.2)]), WALK, WALK + 58.0, False)
        self.solid.add(h.shape.buffer(0.4), WALK, h.high, False)
        self.book.mesh("House_%04d" % index, skins, self.origin(h), 0.45)

    def waves(self, h, skins, index):
        """A station behind white waves: glass, and before it a net of curved ribs that swells and sinks along its walls."""
        s = skins.setdefault(self.stuff, sh.Skin())
        white, ring = (236, 235, 230), Polygon(h.shape.exterior).exterior
        count, rows, y0, y1 = max(24, round(ring.length / 5.2)), max(4, round(h.high / 3.4)), WALK, h.high
        mid = h.shape.centroid
        sh.skirt(s, h.shape.buffer(-0.6), y0, y1 - 1.0, GLASS, (120, 146, 156), 0.35)
        ways = []
        for i in range(2 * count):
            p, q = ring.interpolate(i / (2 * count), normalized=True), ring.interpolate((i + 0.2) / (2 * count), normalized=True)
            d = math.hypot(q.x - p.x, q.y - p.y) or 1.0
            n = ((q.y - p.y) / d, -(q.x - p.x) / d)
            if h.shape.contains(Point(p.x + n[0] * 0.3, p.y + n[1] * 0.3)):
                n = (-n[0], -n[1])
            ways.append((p.x, p.y, n))

        def node(i, k):
            x, z, n = ways[i % (2 * count)]
            t = k / rows
            out = 1.3 + 1.5 * (1 + math.sin(i / (2 * count) * math.pi * 2 * round(ring.length / 62.0) + t * 2.6)) * (0.35 + 0.65 * math.sin(math.pi * min(1.0, t * 1.1)))
            return x + n[0] * out, y0 + (y1 - y0) * t, z + n[1] * out

        for k in range(rows):
            for i in range(k % 2, 2 * count, 2):
                if k == 0 and i % 16 in (4, 5, 6):
                    continue        # (its doors)
                for j in (i - 1, i + 1):
                    sh.bar(s, node(i, k), node(j, k + 1), 0.62, 0.34, PAINT, white)
        for i in range(2 * count):
            sh.bar(s, node(i, rows), node(i + 1, rows), 0.9, 0.7, PAINT, white)
            a, b = node(i, rows), node(i + 1, rows)
            c, d = (ways[i][0], y1, ways[i][1]), (ways[(i + 1) % (2 * count)][0], y1, ways[(i + 1) % (2 * count)][1])
            s.quad(a, b, d, c, (0.0, 1.0, 0.0), ((0, 0), (2, 0), (2, 2), (0, 2)), (float(PAINT), 0.0), white + (255,))
        sh.flat(s, h.shape, y1, PAINT, (222, 222, 216))
        self.solid.add(h.shape, WALK, h.high, False)
        self.book.mesh("House_%04d" % index, skins, self.origin(h), self.field(h))

    def house(self, h, near, others, index):
        """`others`: the solids that touch it (their walls hide its own)."""
        name, colour = h.face(None)
        if h.spec.get("en") in FORMS:
            name = FORMS[h.spec["en"]]["face"]
        skins = {}
        skin = lambda m: skins.setdefault(m, sh.Skin())       # noqa: E731
        seed = h.rand.randint(0, 255)
        if h.of.get("faith") or h.of.get("kind") in ("mosque", "church") or h.of.get("use") == "place_of_worship":
            return self.rose(h, skins, index) if h.of.get("form") == "rose" else self.mosque(h, skins, sh.rgb(colour), index)
        if h.of.get("form") == "waves":
            return self.waves(h, skins, index)
        if h.works and h.tall > 20:
            self.unfinished(h, skin, near)
            return self.book.mesh("House_%04d" % index, skins, self.origin(h), self.field(h))
        face = FACES[FACE[name]]
        solid = sh.rgb(colour)
        floor = face["floor"]
        base = max(h.low, WALK if h.low < 1.0 else h.low)
        levels = h.spec.get("levels")
        if levels and name not in ("stone", "garage") and 2.9 < h.tall / max(1, levels - (h.spec.get("low", 0) and 1)) < 4.6:
            floor = h.tall / levels
        foot = base
        deep = min_width(h.shape)
        if near and not h.of.get("shut") and h.low < 1.0 and h.high > HALL + 3.0 and h.shape.area > 160.0 and deep > 9.0 and name != "burj":
            foot = WALK + HALL
            self.halls(h, name, solid, seed, skin, deep, index)
        elif h.low < 1.0 and h.high > 9.0:
            foot = WALK + 4.4
            self.front(h, skin, solid, seed, base, foot, others)
        top = h.high
        crown = 1.3 if h.tall < 30 else 3.2 if name in ("homes", "old_town", "ribbon") else 4.6
        if h.tall < 9:
            crown = 0.6
        wall_top = top
        m = self.face0 + FACE[name]
        form = FORMS.get(h.spec.get("en")) if h.low < 1.0 else None
        if form:
            self.formed(h, form, name, skin, solid, foot, floor, crown, seed, near)
            return self.book.mesh("House_%04d" % index, skins, self.origin(h), self.field(h))
        for a, b, n, run in sh.edges(h.shape):
            y0 = max(foot, self.hidden(a, b, n, others, h))
            if y0 > wall_top - 0.3:
                continue
            panes = max(1, round(run / face["pane"]))
            wide = run / panes
            if run < face["pane"] * 0.45:
                sh.wall(skin(self.stuff), a, b, n, y0, wall_top, (0, run, y0, wall_top), (float(PLASTER if face["kind"] in (1, 2) else PAINT), 0.0), solid)
            else:
                sh.wall(skin(m), a, b, n, y0, wall_top, (0.0, panes, (y0 - foot) / floor, (wall_top - foot) / floor), (wide, floor), solid + (seed,))
            self.dress(h, name, face, skin, solid, a, b, n, run, y0, wall_top - crown, foot, floor, wide, panes, near)
            if run > 15.0 and h.low < 1.0 and h.shape.distance(self.play) < 260.0 and (name in ("stone", "garage") or name in ("clear", "blue", "dark", "ribbon", "bronze") and h.rand.random() < 0.3):
                self.screen(h, a, b, n, run, y0, wall_top - crown, 0.25 if name in ("stone", "garage") else 0.75)
        self.solid.add(h.shape, foot if h.hall else base, top - crown + 0.05, h.low >= 3.0 or h.hall)
        # The underside of what stands over the street or its own hall, and its roof behind the parapet.
        if h.low >= 3.0:
            sh.flat(skin(self.stuff), h.shape, h.low, PAINT, (214, 214, 210), up=False)
        self.roof(h, name, skin, solid, top, crown, near)
        self.book.mesh("House_%04d" % index, skins, self.origin(h), self.field(h))

    def formed(self, h, form, name, skin, solid, foot, floor, crown, seed, near):
        """A tower that turns or narrows as it rises (FORMS): a storey at a time, each a little further round."""
        face, s, wall = FACES[FACE[name]], skin(self.stuff), skin(self.face0 + FACE[name])
        mid = h.shape.centroid
        storeys = max(2, round((h.high - foot) / floor))
        step = (h.high - foot) / storeys

        def way(t):
            """(cosine, sine) of its turn and its breadth, `t` of the way up."""
            a = math.radians(form["turn"] * t)
            if form.get("breadth"):
                k = float(numpy.interp(t, [q[0] for q in form["breadth"]], [q[1] for q in form["breadth"]]))
            else:
                k = 1.0 - form["waist"] * (1.0 - ((t - form["at"]) / max(form["at"], 1.0 - form["at"])) ** 2)
            return math.cos(a) * k, math.sin(a) * k

        def moved(p, t, out=0.0):
            c, d = way(t)
            x, z = p[0] - mid.x, p[1] - mid.y
            x, z = x * c - z * d, x * d + z * c
            r = math.hypot(x, z) or 1.0
            return mid.x + x * (1 + out / r), foot + (h.high - foot) * t, mid.y + z * (1 + out / r)

        def solid_at(t):
            return Polygon([(q[0], q[2]) for q in (moved(p, t) for p in list(h.shape.exterior.coords)[:-1])]).buffer(0)

        for a, b, n, run in sh.edges(Polygon(h.shape.exterior)):
            panes = max(1, round(run / face["pane"]))
            pieces = max(1, round(run / 6.0))
            at = lambda k: (a[0] + (b[0] - a[0]) * k / pieces, a[1] + (b[1] - a[1]) * k / pieces)      # noqa: E731
            for i in range(pieces):
                p, q = at(i), at(i + 1)
                u0, u1 = panes * i / pieces, panes * (i + 1) / pieces
                for k in range(storeys):
                    low, high = k / storeys, (k + 1) / storeys
                    c = [moved(p, low), moved(q, low), moved(q, high), moved(p, high)]
                    e, f = [c[1][j] - c[0][j] for j in range(3)], [c[3][j] - c[0][j] for j in range(3)]
                    m = (e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0])
                    long_ = math.sqrt(sum(v * v for v in m)) or 1.0
                    if m[0] * (c[0][0] - mid.x) + m[2] * (c[0][2] - mid.y) < 0:
                        long_ = -long_
                    wall.quad(*c, [v / long_ for v in m], ((u0, k), (u1, k), (u1, k + 1), (u0, k + 1)), (run / panes, step), tuple(solid) + (seed,))
            if name == "homes" and run > 6.5:
                # A ledge a storey, so that its turning shows.
                for k in range(1, storeys):
                    t = k / storeys
                    p, q, po, qo = moved(a, t), moved(b, t), moved(a, t, 0.55), moved(b, t, 0.55)
                    c = tuple(solid) + (255,)
                    for y, up in ((0.0, -1), (0.14, 1)):
                        lift = lambda v: (v[0], v[1] + y, v[2])      # noqa: E731
                        s.quad(lift(p), lift(q), lift(qo), lift(po), (0, up, 0), ((0, 0), (run, 0), (run, 0.55), (0, 0.55)), (float(PLASTER), 0.0), c)
                    d = math.hypot(qo[0] - po[0], qo[2] - po[2]) or 1.0
                    g = ((qo[2] - po[2]) / d, -(qo[0] - po[0]) / d)
                    if g[0] * (po[0] - mid.x) + g[1] * (po[2] - mid.y) < 0:
                        g = (-g[0], -g[1])
                    sh.wall(s, (po[0], po[2]), (qo[0], qo[2]), g, po[1], po[1] + 0.14, (0, run, 0, 0.14), (float(PLASTER), 0.0), solid)
        if form["net"]:
            line, count, rows = Polygon(h.shape.exterior).exterior, 14, max(4, round((h.high - foot) / 16.0))
            node = lambda i, k: moved(line.interpolate((i % count + (0.5 if k % 2 else 0.0)) / count, normalized=True).coords[0], k / rows, 0.35)      # noqa: E731
            for k in range(rows):
                for i in range(count):
                    for j in ((i, i - 1) if k % 2 == 0 else (i, i + 1)):
                        sh.bar(s, node(i, k), node(j, k + 1), 0.55, 0.40, PAINT, (222, 226, 228))
        if form.get("fins"):
            # Ribs of bronze from its foot to its crown, where they stand free over the roof and lean together.
            ring, count, rows = Polygon(h.shape.exterior).exterior, 20, max(6, round((h.high - foot) / 22.0))
            for i in range(count):
                p = ring.interpolate(i / count, normalized=True).coords[0]
                for k in range(rows):
                    sh.bar(s, moved(p, k / rows, 0.45), moved(p, (k + 1) / rows, 0.45), 1.1, 0.9, STEEL, (176, 142, 96))
                a, b = moved(p, 1.0, 0.45), moved(p, 1.0, -3.5)
                sh.bar(s, a, (b[0], h.high + 22.0, b[2]), 0.9, 0.7, STEEL, (190, 156, 108))
        bands = max(1, round((h.high - foot) / 24.0))
        for k in range(bands):
            y0, y1 = foot + (h.high - foot) * k / bands, foot + (h.high - foot) * (k + 1) / bands
            for p in sh.polygons(solid_at((k + 0.5) / bands), 10.0):
                self.solid.add(p, y0, y1 - (crown - 0.05 if k == bands - 1 else 0.0), True)
        cap = House(max(sh.polygons(solid_at(1.0)), key=lambda p: p.area), h.low, h.high, h.spec, h.of)
        self.roof(cap, name, skin, solid, h.high, crown, near)

    def field(self, h):
        """Finer by the match's ground, coarse for what is only ever seen from it."""
        away = h.shape.distance(self.play)
        return 0.45 if away < 40 else 0.9 if away < 200 else 1.6 if away < 600 else 3.0

    def origin(self, h):
        c = h.shape.centroid
        return round(c.x, 1), 0.0, round(c.y, 1)

    def hidden(self, a, b, n, others, h):
        """How high the neighbour that stands against this wall hides it."""
        out = 0.0
        for k in (0.25, 0.5, 0.75):
            p = Point(a[0] + (b[0] - a[0]) * k + n[0] * 0.35, a[1] + (b[1] - a[1]) * k + n[1] * 0.35)
            here = max([o.high for o in others if o.low <= h.low + 0.5 and o.high > h.low and o.shape.contains(p)] + [0.0])
            out = here if k == 0.25 else min(out, here)
        return out - 0.02 if out else 0.0

    def dress(self, h, name, face, skin, solid, a, b, n, run, y0, y1, foot, floor, wide, panes, near):
        """What stands out from a wall: fins, ledges, balconies."""
        s = skin(self.stuff)
        dx, dz = (b[0] - a[0]) / run, (b[1] - a[1]) / run
        turn = math.degrees(math.atan2(n[0], n[1]))
        tall = y1 - y0
        if tall < 3.0 or run < 1.2:
            return

        def fin(at, deep, thick, stuff, colour, top=None):
            p, q = (a[0] + dx * (at - thick / 2), a[1] + dz * (at - thick / 2)), (a[0] + dx * (at + thick / 2), a[1] + dz * (at + thick / 2))
            po, qo = (p[0] + n[0] * deep, p[1] + n[1] * deep), (q[0] + n[0] * deep, q[1] + n[1] * deep)
            t = top or y1
            sh.wall(s, po, qo, n, y0, t, (0, thick, y0, t), (float(stuff), 0.0), colour)
            sh.wall(s, p, po, (-dx, -dz), y0, t, (0, deep, y0, t), (float(stuff), 0.0), colour)
            sh.wall(s, qo, q, (dx, dz), y0, t, (0, deep, y0, t), (float(stuff), 0.0), colour)

        def ledge(y, deep, thick, stuff, colour):
            po, qo = (a[0] + n[0] * deep, a[1] + n[1] * deep), (b[0] + n[0] * deep, b[1] + n[1] * deep)
            w = (float(stuff), 0.0)
            sh.wall(s, po, qo, n, y, y + thick, (0, run, 0, thick), w, colour)
            c = tuple(colour) + (255,)
            s.quad((a[0], y + thick, a[1]), (b[0], y + thick, b[1]), (qo[0], y + thick, qo[1]), (po[0], y + thick, po[1]), (0, 1, 0), ((0, 0), (run, 0), (run, deep), (0, deep)), w, c)
            s.quad((a[0], y, a[1]), (b[0], y, b[1]), (qo[0], y, qo[1]), (po[0], y, po[1]), (0, -1, 0), ((0, 0), (run, 0), (run, deep), (0, deep)), w, c)

        if name == "burj":
            for k in range(panes + (1 if run > 3 else 0)):
                fin(k * wide, 0.26, 0.09, STEEL, (205, 210, 214), h.high)
            return
        first = math.ceil((y0 - foot) / floor - 1e-3)
        last = int((y1 - foot) / floor)
        if name in ("clear", "blue", "dark", "bronze"):
            style = h.spec.get("id", 0) % 4
            tone = {"clear": (188, 194, 198), "blue": (166, 176, 184), "dark": (58, 62, 68), "bronze": (112, 90, 68)}[name]
            if style in (0, 2):
                step = 1 if run < 30 else 2
                for k in range(0, panes + 1, step):
                    fin(k * wide, 0.32 if style == 0 else 0.18, 0.08, PAINT, tone)
            if style in (1, 2) and run > 3:
                for k in range(first, last + 1, 1 if style == 1 else 4):
                    ledge(foot + k * floor - 0.05, 0.42 if style == 1 else 0.6, 0.10, PAINT, tone)
        elif name == "ribbon" and run > 3:
            for k in range(first, last + 1):
                ledge(foot + k * floor + face["band"] * floor - 0.06, 0.30, 0.08, PAINT, (150, 154, 158))
        elif name in ("homes", "old_town") and run > 6.5 and tall > 6:
            style = h.spec.get("id", 0) // 3 % 3
            kind = ("balcony_glass", "balcony_bars", "balcony_wall")[style] if name == "homes" else "balcony_bars"
            paint = tuple(v / 255.0 for v in solid) + (1.0,)
            edge = int(round(run * 10))
            for k in range(max(first, 1), last):
                y = foot + k * floor
                for i in range(panes):
                    # (The same bays all the way up, some of them joined; a tower's corner bays always.)
                    pick = (i * 7 + edge) % 5
                    if name == "old_town" and (pick != 1 or (k + i) % 2) or name == "homes" and pick in (0, 3) and i not in (0, panes - 1):
                        continue
                    at = (i + 0.5) * wide
                    self.put(kind, a[0] + dx * at, y, a[1] + dz * at, turn, (wide * (0.94 if name == "homes" else 0.7), 1.0, 1.0 if name == "homes" else 0.7), paint)

    def roof(self, h, name, skin, solid, top, crown, near):
        s = skin(self.stuff)
        roof = top - crown
        inner = h.shape.buffer(-0.35, join_style="mitre", mitre_limit=2.0)
        pale = (196, 190, 178) if name in ("homes", "old_town", "stone") else (150, 150, 148)
        if not sh.polygons(inner, 2.0):
            return sh.flat(s, h.shape, top, ROOF, pale)
        sh.flat(s, inner, roof, ROOF, pale)
        sh.flat(s, h.shape.difference(inner), top, PAINT if name in ("clear", "blue", "dark", "bronze", "burj") else PLASTER, solid)
        for p in sh.polygons(inner, 2.0):
            for a, b, n, run in sh.edges(p):
                sh.wall(s, b, a, (-n[0], -n[1]), roof, top, (0, run, roof, top), (float(PLASTER), 0.0), [int(v * 0.95) for v in solid])
        if h.tall > 60 and name != "burj":
            # A line of light round the crown.
            sh.band(s, h.shape, 0.10, top - 0.5, top - 0.38, LED, (255, 232, 200) if name in ("homes", "ribbon", "bronze") else (200, 226, 255), 0.9)
        area = h.shape.area
        if name == "burj" and area < 200:
            return
        # The lift's house and what cools it.
        core = h.shape.buffer(-max(3.0, min_width(h.shape) * 0.3))
        for p in sh.polygons(core, 20.0)[:1]:
            box = p.minimum_rotated_rectangle.intersection(p)
            for q in sh.polygons(box, 12.0)[:1]:
                high = roof + (3.2 if h.tall < 40 else 5.6)
                sh.flat(s, q, high, ROOF, pale)
                sh.skirt(s, q, roof, high, PAINT if h.tall > 40 else PLASTER, [int(v * 0.92) for v in solid])
                if h.high > 110:
                    self.put("beacon", q.centroid.x, high, q.centroid.y)
        ring = h.shape.buffer(-2.6).difference(core.buffer(1.6))
        if area > 5000:
            self.lights_of_roof(h, s, roof, ring)
        n = 0
        rect = list(h.shape.minimum_rotated_rectangle.exterior.coords)
        along = math.atan2(rect[1][1] - rect[0][1], rect[1][0] - rect[0][0])
        c, d = math.cos(along), math.sin(along)
        x0, z0, x1, z1 = h.shape.bounds
        reach = int(max(x1 - x0, z1 - z0) / 7) + 1
        mid = h.shape.centroid
        most = min(150, int(area / 260)) if area > 4000 else 10 if h.tall > 30 else 6
        spots = [(i, j) for i in range(-reach, reach + 1) for j in range(-reach, reach + 1)]
        h.rand.shuffle(spots)
        for i, j in spots:
            if n >= most:
                break
            x, z = mid.x + i * 7.0 * c - j * 4.6 * d, mid.y + i * 7.0 * d + j * 4.6 * c
            foot = Polygon([(x + u * c - v * d, z + u * d + v * c) for u, v in ((-2.3, -1.2), (2.3, -1.2), (2.3, 1.2), (-2.3, 1.2))])
            if ring.contains(foot):
                small = area < 420 or (i + j) % 4 == 0
                self.put("vent" if small else "chiller", x, roof, z, -math.degrees(along), (1.0, 1.0, 1.0))
                n += 1
        if h.high > 90 and sh.polygons(h.shape.buffer(-3.0), 30.0) and name != "burj":
            e = max(sh.edges(h.shape.buffer(-3.0)), key=lambda k: k[3])
            self.put("cradle", (e[0][0] + e[1][0]) / 2, roof, (e[0][1] + e[1][1]) / 2, math.degrees(math.atan2(e[2][0], e[2][1])))

    def lights_of_roof(self, h, s, roof, ring):
        """A great flat roof has ridges of glass over the halls below, and paths between them."""
        rect = list(h.shape.minimum_rotated_rectangle.exterior.coords)
        long_ = max(zip(rect, rect[1:]), key=lambda k: math.dist(*k))
        t = math.atan2(long_[1][1] - long_[0][1], long_[1][0] - long_[0][0])
        c, d = math.cos(t), math.sin(t)
        x0, z0, x1, z1 = h.shape.bounds
        reach, mid = int(max(x1 - x0, z1 - z0) / 2 / 26) + 2, h.shape.centroid
        shapely.prepare(ring)
        for i in range(-reach, reach + 1):
            for j in range(-reach, reach + 1):
                x, z = mid.x + i * 34.0 * c - j * 22.0 * d, mid.y + i * 34.0 * d + j * 22.0 * c
                at = lambda u, v: (x + u * c - v * d, z + u * d + v * c)      # noqa: E731
                if (i * 5 + j * 3) % 7 == 0 or not ring.contains(Polygon([at(-12, -2.2), at(12, -2.2), at(12, 2.2), at(-12, 2.2)])):
                    continue
                for side in (1, -1):
                    a, b = at(-11, 1.8 * side), at(11, 1.8 * side)
                    e, f = at(-11, 0), at(11, 0)
                    n = (-d * 0.55 * side, 0.83, c * 0.55 * side)
                    s.quad((a[0], roof + 0.5, a[1]), (b[0], roof + 0.5, b[1]), (f[0], roof + 1.7, f[1]), (e[0], roof + 1.7, e[1]), n, ((0, 0), (22, 0), (22, 2.2), (0, 2.2)), (float(GLASS), 0.0), (120, 150, 162, 255))
                    sh.wall(s, *((a, b) if side > 0 else (b, a)), (-d * side, c * side), roof, roof + 0.5, (0, 22, 0, 0.5), (float(PAINT), 0.0), (214, 214, 210))
                for u, way in ((-11, -1), (11, 1)):
                    a, b, e = at(u, -1.8), at(u, 1.8), at(u, 0)
                    s.quad((a[0], roof + 0.5, a[1]), (b[0], roof + 0.5, b[1]), (e[0], roof + 1.7, e[1]), (e[0], roof + 1.7, e[1]), (c * way, 0, d * way), ((0, 0), (3.6, 0), (1.8, 1.2), (1.8, 1.2)), (float(PAINT), 0.0), (214, 214, 210, 255))
                    sh.wall(s, *((a, b) if way < 0 else (b, a)), (c * way, d * way), roof, roof + 0.5, (0, 3.6, 0, 0.5), (float(PAINT), 0.0), (214, 214, 210))
                for u in range(-11, 12, 2):
                    for side in (1, -1):
                        p, q = at(u, 1.82 * side), at(u, 0)
                        sh.bar(s, (p[0], roof + 0.52, p[1]), (q[0], roof + 1.73, q[1]), 0.05, 0.05, PAINT, (226, 226, 222))

    def front(self, h, skin, solid, seed, y0, y1, others):
        """A street front of shops, glazed and closed: the houses past the match's ground."""
        m = self.face0 + FACE["shop"]
        named = h.shape.distance(self.play) < 420.0
        for a, b, n, run in sh.edges(h.shape):
            if self.hidden(a, b, n, others, h) > y1:
                continue
            if named and run > 5.0:
                turn = math.degrees(math.atan2(n[0], n[1]))
                for k in range(max(1, int(run / 9.0))):
                    at = (k + 0.5) * run / max(1, int(run / 9.0)) / run
                    self.sign(a[0] + (b[0] - a[0]) * at + n[0] * 0.04, y0 + 3.63, a[1] + (b[1] - a[1]) * at + n[1] * 0.04, turn, 3.6, 0.84, 0, name_for(h.rand, seed, int(at * max(1, round(run / 3.0)) / 3.0)))
            panes = max(1, round(run / 3.0))
            if run < 1.4:
                sh.wall(skin(self.stuff), a, b, n, y0, y1, (0, run, y0, y1), (float(GRANITE), 0.0), solid)
            else:
                sh.wall(skin(m), a, b, n, y0, y1, (0.0, panes, 0.0, 1.0), (run / panes, y1 - y0), solid + (seed,))
        self.solid.add(h.shape, y0, y1, False)

    def halls(self, h, name, solid, seed, skin, deep, index):
        """The ground floor, open: columns at the pavement, glass and doorways behind them, shops and a lobby inside
        round the lifts' core."""
        h.hall = True
        s, y0, y1 = skin(self.stuff), WALK, WALK + HALL
        r = h.rand
        back = ARCADE if deep > 24.0 else 0.0
        inner = h.shape.buffer(-back, join_style="mitre", mitre_limit=2.0) if back else h.shape
        inner = max(sh.polygons(inner, 60.0), key=lambda q: q.area, default=None)
        if inner is None:
            inner, back = h.shape, 0.0
        inner = inner.simplify(0.3)
        core = inner.buffer(-INNER, join_style="mitre", mitre_limit=2.0)
        core = [p.simplify(0.4) for p in sh.polygons(core, 36.0)]
        ceiling = y0 + 4.3
        floor = [(206, 200, 190), (188, 186, 182), (214, 204, 186), (150, 146, 142)][index % 4]
        room = inner.difference(shapely.union_all(core)) if core else inner
        f = skin(self.stuff - 1)
        sh.flat(f, inner, y0 + 0.012, TERRAZZO, floor)
        sh.flat(s, room, ceiling, PLASTER, (240, 239, 236), up=False, glow=1.0)
        arcade = h.shape.difference(inner) if back else None
        if arcade is not None:
            sh.flat(s, arcade, y1, PAINT, (206, 200, 190), up=False)
            sh.flat(s, arcade.buffer(0), y0 + 0.006, GRANITE, (182, 176, 166))
        # The columns along the street.
        if back:
            for a, b, n, run in sh.edges(h.shape):
                if run < 3.0:
                    continue
                count = max(1, round(run / 7.6))
                turn = math.degrees(math.atan2(n[0], n[1]))
                for k in range(count + 1):
                    if k == count and run > 9:
                        continue
                    at = min(max(run * k / count, 0.55), run - 0.55)
                    x, z = a[0] + (b[0] - a[0]) / run * at - n[0] * 0.55, a[1] + (b[1] - a[1]) / run * at - n[1] * 0.55
                    self.put("column", x, y0, z, turn, (1, 1, 1), tuple(v / 255.0 for v in solid) + (1.0,))
                    self.stand.append((x - n[0] * 1.6, z - n[1] * 1.6))
                for k in range(count):
                    at = run * (k + 0.5) / count
                    x, z = a[0] + (b[0] - a[0]) / run * at - n[0] * back / 2, a[1] + (b[1] - a[1]) / run * at - n[1] * back / 2
                    if h.shape.contains(Point(x, z)):
                        self.put("downlight", x, y1, z)
                        self.lines.append((x, y1 - 0.1, z, 0))
        # The glass line: bays of shop window, every third or so a way in.
        shop = self.face0 + FACE["shop"]
        ways = []
        for a, b, n, run in sh.edges(shapely.Polygon(inner.exterior)):
            dx, dz = (b[0] - a[0]) / run, (b[1] - a[1]) / run
            turn = math.degrees(math.atan2(n[0], n[1]))
            doors = [] if run < 5.0 else [run / 2] if run < 17 else [run * (k + 0.5) / max(2, round(run / 13.0)) for k in range(max(2, round(run / 13.0)))]
            at = lambda t, o=0.0: (a[0] + dx * t + n[0] * o, a[1] + dz * t + n[1] * o)      # noqa: E731
            left, front = 0.0, r.randrange(256)
            for d in doors + [None]:
                right = run if d is None else d - 1.5
                if right - left > 0.05:
                    p, q = at(left), at(right)
                    panes = max(1, round((right - left) / 3.0))
                    if right - left > 1.3:
                        sh.wall(skin(shop), p, q, n, y0, y1, (0.0, panes, 0.0, 1.0), ((right - left) / panes, HALL), solid + (front,))
                    else:
                        sh.wall(s, p, q, n, y0, y1, (0, right - left, 0, HALL), (float(GRANITE), 0.0), solid)
                    # (From within: a wall with a band of light at its head.)
                    sh.wall(s, at(right, -0.16), at(left, -0.16), (-n[0], -n[1]), y0, ceiling, (0, right - left, 0, 4.3), (float(PLASTER), 1.0), (232, 228, 220))
                    self.boxes.append(((p[0] + q[0]) / 2 - n[0] * 0.08, (y0 + y1) / 2, (p[1] + q[1]) / 2 - n[1] * 0.08, right - left, HALL, 0.18, turn))
                if d is not None:
                    x, z = at(d, -0.08)
                    self.put("doorway", x, y0, z, turn)
                    self.sign(*(lambda q: (q[0], y0 + 3.3 + (HALL - 3.3) / 2, q[1]))(at(d, 0.03)), turn, 2.9, 1.25, 0, name_for(r, front := r.randrange(256), 0))
                    p, q = at(d - 1.5), at(d + 1.5)
                    sh.wall(s, p, q, n, y0 + 3.3, y1, (0, 3, 0, HALL - 3.3), (float(PAINT), 0.0), (62, 66, 70))
                    sh.wall(s, at(d + 1.5, -0.16), at(d - 1.5, -0.16), (-n[0], -n[1]), y0 + 3.3, ceiling, (0, 3, 0, 1.0), (float(PLASTER), 1.0), (232, 228, 220))
                    for t, m in ((d - 1.5, 1), (d + 1.5, -1)):
                        sh.wall(s, at(t, -0.16) if m > 0 else at(t), at(t) if m > 0 else at(t, -0.16), (dx * m, dz * m), y0, y1, (0, 0.16, 0, HALL), (float(STEEL), 0.0), (90, 94, 98))
                    self.boxes.append((at(d, -0.08)[0], (y0 + 3.0 + y1) / 2, at(d, -0.08)[1], 3.0, HALL - 3.0, 0.18, turn))
                    ways.append((at(d, 1.6), at(d, -2.2)))
                    self.stand += [at(d, 1.8), at(d, -2.4)]
                    left = d + 1.5
        for p in core:
            for a, b, n, run in sh.edges(p):
                sh.wall(s, a, b, n, y0, ceiling, (0, run, 0, 4.3), (float(MARBLE), 0.0), (206, 196, 180))
                sh.wall(s, (a[0] + n[0] * 0.01, a[1] + n[1] * 0.01), (b[0] + n[0] * 0.01, b[1] + n[1] * 0.01), n, ceiling - 0.14, ceiling - 0.08, (0, run, 0, 0.06), (float(LED), 1.0), (255, 226, 186))
            self.solid.add(p, y0, ceiling, False)
        # Rooms: walls from the glass to the core, a passage left along the core.
        walls = []
        if core and inner.area > 500:
            line = LineString(inner.exterior.coords)
            count = max(2, int(line.length / 24.0))
            whole = shapely.union_all(core)
            for k in range(count):
                p = line.interpolate((k + 0.12) * line.length / count)
                q = shapely.ops.nearest_points(p, whole)[1]
                run = p.distance(q)
                if run < 6.0 or run > 15.0 or any(LineString(w).distance(p) < 7 for w in walls) or any(math.hypot(p.x - o[0], p.y - o[1]) < 3.4 for o, _ in ways):
                    continue
                dx, dz = (q.x - p.x) / run, (q.y - p.y) / run
                end = run - 2.4
                a, b = (p.x + dx * 0.1, p.y + dz * 0.1), (p.x + dx * end, p.y + dz * end)
                nx, nz = -dz, dx
                for side in (1, -1):
                    c, d = ((a, b) if side > 0 else (b, a))
                    o = 0.08 * side
                    sh.wall(s, (c[0] + nx * o, c[1] + nz * o), (d[0] + nx * o, d[1] + nz * o), (nx * side, nz * side), y0, ceiling, (0, end, 0, 4.3), (float(PLASTER), 1.0), (228, 222, 212))
                sh.wall(s, (b[0] + nx * 0.08, b[1] + nz * 0.08), (b[0] - nx * 0.08, b[1] - nz * 0.08), (dx, dz), y0, ceiling, (0, 0.16, 0, 4.3), (float(STEEL), 0.0), (90, 94, 98))
                self.boxes.append(((a[0] + b[0]) / 2, (y0 + ceiling) / 2, (a[1] + b[1]) / 2, end, ceiling - y0, 0.18, math.degrees(math.atan2(nx, nz))))
                walls.append((a, b))
        self.furnish(h, room, inner, core, walls, ways, ceiling, y0, r)

    def furnish(self, h, room, inner, core, walls, ways, ceiling, y0, r):
        """Each stretch of the hall has its trade: a lobby, a café, a food shop, clothes; nothing in a way in or against a wall it would cut."""
        free = room.buffer(-0.45)
        for a, b in walls:
            free = free.difference(LineString((a, b)).buffer(0.5))
        for o, i in ways:
            free = free.difference(LineString((o, i)).buffer(1.6, cap_style="flat"))
        lights = 0
        line = inner.exterior
        whole = shapely.union_all(core) if core else None
        trades = ["lobby", "food", "clothes", "cafe", "clothes", "food"]
        first = r.randrange(6)
        step, at, taken = 3.4, 1.7, []
        wall_lines = [LineString(w) for w in walls]

        def fits(name, x, z, turn, w, d):
            c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            foot = Polygon([(x + u * c + v * s, z - u * s + v * c) for u, v in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))])
            if not free.contains(foot) or any(foot.distance(t) < 1.0 for t in taken):
                return False
            taken.append(foot)
            self.put(name, x, y0 + 0.012, z, turn)
            return True

        while at < line.length:
            p, q = line.interpolate(at), line.interpolate(min(at + 0.2, line.length - 0.01))
            run = p.distance(q) or 1.0
            tx, tz = (q.x - p.x) / run, (q.y - p.y) / run
            # (Which way is in.)
            nx, nz = -tz, tx
            if not inner.contains(Point(p.x + nx * 0.5, p.y + nz * 0.5)):
                nx, nz = -nx, -nz
            into, along = math.degrees(math.atan2(-nx, -nz)), math.degrees(math.atan2(tx, tz))
            trade = trades[(first + int(at / 21.0)) % 6]
            spot = lambda d: (p.x + nx * d, p.y + nz * d)      # noqa: E731
            if trade == "lobby":
                if int(at / step) % 3 == 0:
                    fits("reception", *spot(6.6), into, 4.4, 1.6)
                fits("sofa", *spot(1.6), into + 180, 2.4, 1.0)
                fits("low_table", *spot(3.0), into, 1.3, 0.8)
                fits("pot", *spot(5.0), at * 40, 0.8, 0.8)
            elif trade == "food":
                fits("gondola", *spot(3.2), along, 3.7, 1.0)
                fits("fridge", *spot(8.2), into, 2.6, 0.8)
            elif trade == "clothes":
                fits("rack", *spot(1.5 if int(at / step) % 2 else 2.6), into + 90 * (int(at / step) % 2), 1.9, 0.6)
                fits("table_goods", *spot(4.4), into, 1.9, 1.1)
                fits("rack", *spot(7.2), into, 1.9, 0.6)
            else:
                fits("cafe_set", *spot(1.9), at * 33, 2.2, 2.2)
                fits("cafe_set", *spot(4.4), at * 51, 2.2, 2.2)
                fits("counter", *spot(7.2), into, 3.6, 1.0)
            for d in (2.4, 6.2):
                x, z = spot(d)
                if room.buffer(-0.7).contains(Point(x, z)) and not any(w.distance(Point(x, z)) < 0.5 for w in wall_lines):
                    self.put("ceiling_light", x, ceiling, z, along + 90 if trade == "food" else along)
                    lights += 1
                    if lights % 5 == 1:
                        self.lines.append((x, ceiling - 0.3, z, 1))
            x, z = spot(5.6)
            if free.contains(Point(x, z)) and int(at / step) % 3 == 1:
                self.loot.append((x, y0, z))
            at += step

    def unfinished(self, h, skin, near):
        """A tower still going up: its frame, floor by floor, glazed as far as they have come, and the crane."""
        s = skin(self.stuff)
        grey = (166, 162, 154)
        floors = int(h.tall / 3.8)
        glazed = floors // 3
        core = h.shape.buffer(-min_width(h.shape) * 0.32)
        for k in range(floors + 1):
            y = h.low + k * 3.8
            sh.slab(s, h.shape, y - 0.28 if k else 0.0, y + (0.02 if k else 0.2), CONCRETE, grey)
        top = h.low + floors * 3.8
        for p in sh.polygons(core, 10.0):
            sh.skirt(s, p, 0.0, top + 5.0, CONCRETE, [int(v * 0.92) for v in grey])
            sh.flat(s, p, top + 5.0, CONCRETE, grey)
        for a, b, n, run in sh.edges(h.shape.buffer(-0.7, join_style="mitre")):
            for k in range(max(1, round(run / 7.0))):
                t = (k + 0.5) / max(1, round(run / 7.0))
                x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                sh.box(s, x - 0.4, x + 0.4, 0.2, top, z - 0.4, z + 0.4, CONCRETE, grey, 0, "xXzZ")
        name, _ = h.face(None)
        face = FACES[FACE[name]]
        m = self.face0 + FACE[name]
        for a, b, n, run in sh.edges(h.shape.buffer(0.12, join_style="mitre")):
            panes = max(1, round(run / face["pane"]))
            sh.wall(skin(m), a, b, n, h.low + 7.6, h.low + glazed * 3.8, (0.0, panes, 0.0, glazed - 2), (run / panes, 3.8), (190, 196, 200, 40))
            for k in range(glazed, floors):
                if run > 3:      # nets along the open floors
                    y = h.low + k * 3.8
                    sh.wall(s, a, b, n, y + 0.02, y + 1.2, (0, run, 0, 1.2), (float(PAINT), 0.0), (60, 130, 90) if k % 7 else (214, 120, 40))
        self.solid.add(h.shape, WALK, h.high, False)
        x0, z0, x1, z1 = h.shape.bounds
        x, z = x1 + 3.0, (z0 + z1) / 2
        high = h.high + 24.0
        self.put("tower_crane", x, 0.0, z, 0, (1.0, high / 40.0, 1.0))
        self.put("crane_jib", x, high, z, h.rand.uniform(0, 360))


def min_width(p):
    r = list(p.minimum_rotated_rectangle.exterior.coords)
    return min(math.hypot(r[1][0] - r[0][0], r[1][1] - r[0][1]), math.hypot(r[2][0] - r[1][0], r[2][1] - r[1][1]))
