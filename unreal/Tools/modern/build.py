"""Builds a modern district from its plan (plan.py): Import/Cities/<name>/city.json, city.bin and map.json, in the form
Tools/import_city.py reads. Needs shapely, mapbox_earcut and numpy (tools only, nothing of them is in the game):

    <python with those> Tools/modern/build.py dubai_downtown

What it makes: houses as solids with a face each (towers.py), carriageways with kerbs, lanes and crossings, granite
pavements, lawns, the lake with its steps, bridges and the elevated railway, street furniture (things.py); what stops
bodies; where people walk, start and find things."""

import json
import math
import os
import random
import sys
import time

import shapely
import shapely.ops
from shapely.geometry import LineString, Point, Polygon, box

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import shapes as sh  # noqa: E402
import things  # noqa: E402
import plots  # noqa: E402,F401 (its shapes add themselves to things.SHAPES)
import towers  # noqa: E402
from shapes import (ASPHALT, BED, BLOCKS, CONCRETE, KERB, LAWN, LED, PAINT, PLASTER, ROAD_PAINT, SAND, SLABS, STEEL, TACTILE)  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
WALK = towers.WALK
LANE = 3.4
CELL = 48.0
# What of the street's things bounced light and far shadows know of, and how finely (metres).
# What runs on the raised lines: how high its rail's top is, metres a second, seconds between two, carriages, how long each is, and their shapes.
TRAINS = {
    "subway": (9.83, 18.0, 70.0, 5, 17.4, "metro_end", "metro_mid"),
    "monorail": (8.75, 11.0, 60.0, 4, 13.0, "mono_end", "mono_mid"),
}
FIELDS = dict(kiosk=0.12, shelter=0.15, hedge_long=0.2, planter=0.12, planter_bloom=0.12, column=0.15, reception=0.12, tree_ficus=0.5, tree_neem=0.5, tree_young=0.4, yacht_large=0.35, yacht=0.3, sand_heap=0.3, spoil_heap=0.3, boulders=0.2, jersey=0.12, pipes=0.2, block_pallet=0.15, container=0.25, site_cabin=0.25, shrub=0.3, bench_stone=0.12, counter=0.12, gondola=0.15, tower_crane=1.0)
BIG = ("motorway", "trunk", "primary", "secondary", "tertiary")
WHITE, YELLOW = (232, 232, 226), (226, 176, 52)


class Solid:
    """What stops bodies and bullets: upright faces and level ones."""

    def __init__(self):
        self.s = sh.Skin()

    def add(self, shape, y0, y1, under=False):
        sh.skirt(self.s, shape, y0, y1, 0, (255, 255, 255))
        sh.flat(self.s, shape, y1, 0, (255, 255, 255))
        if under:
            sh.flat(self.s, shape, y0, 0, (255, 255, 255), up=False)

    def level(self, shape, y):
        sh.flat(self.s, shape, y, 0, (255, 255, 255))

    def faces(self):
        """Nine numbers a face, clockwise from outside as the test bed's are."""
        import numpy
        v = numpy.frombuffer(self.s.v, "f4").reshape(-1, 3)
        n = numpy.frombuffer(self.s.n, "f4").reshape(-1, 3)
        i = numpy.frombuffer(self.s.i, "i4").reshape(-1, 3).copy()
        cross = numpy.cross(v[i[:, 2]] - v[i[:, 0]], v[i[:, 1]] - v[i[:, 0]])
        flip = (cross * n[i[:, 0]]).sum(1) < 0
        i[flip] = i[flip][:, (0, 2, 1)]
        keep = (cross ** 2).sum(1) > 1e-8
        return v[i[keep]].reshape(-1).astype("f4")


def union(list_):
    return shapely.union_all([g for g in list_ if g is not None and not g.is_empty])


def cells(shape, inside=None):
    """A wide shape in squares of the city: halved until a piece is one square's."""
    todo = [(shape, *(int(math.floor(v / CELL)) for v in shape.bounds))] if not shape.is_empty else []
    while todo:
        piece, i0, j0, i1, j1 = todo.pop()
        if piece.is_empty:
            continue
        if i0 == i1 and j0 == j1:
            yield (i0, j0), piece
            continue
        wide = i1 - i0 >= j1 - j0
        m = (i0 + i1 + 1) // 2 if wide else (j0 + j1 + 1) // 2
        for one in ((i0, j0, m - 1, j1), (m, j0, i1, j1)) if wide else ((i0, j0, i1, m - 1), (i0, m, i1, j1)):
            r = (one[0] * CELL, one[1] * CELL, (one[2] + 1) * CELL, (one[3] + 1) * CELL)
            try:
                part = shapely.clip_by_rect(piece, *r)
            except shapely.errors.GEOSException:     # (a sliver at its edge)
                part = None
            if part is None or not part.is_valid:
                part = piece.intersection(box(*r))
            todo.append((part, *one))


class Pieces:
    """A wide shape in squares, to ask only what lies near."""

    def __init__(self, shape):
        self.all = [p for _, p in cells(shape)]
        self.tree = shapely.STRtree(self.all)

    def about(self, shape):
        near = [self.all[int(k)] for k in self.tree.query(shape)]
        return near[0] if len(near) == 1 else shapely.union_all(near)


class City:
    def __init__(self, name):
        with open(os.path.join(HERE, "places", name + ".json"), encoding="utf-8") as f:
            self.plan = json.load(f)
        self.name = name
        self.rand = random.Random(name)
        p = self.plan
        (cx, cz), (hx, hz) = p["centre"], p["half"]
        self.play = box(cx - hx, cz - hz, cx + hx, cz + hz)
        half = p.get("drawn", 1080.0)
        self.inside = box(cx - half, cz - half, cx + half, cz + half)
        self.near = self.play.buffer(60.0)
        self.places, self.solid, self.boxes, self.book = {}, Solid(), [], sh.Book()
        self.ground = {}           # a square of the city: its skins by material
        self.lamps = []
        self.said = time.time()

    def say(self, text):
        print("%5.1f s  %s" % (time.time() - self.said, text), flush=True)

    def put(self, name, x, y, z, turn=0.0, size=(1.0, 1.0, 1.0), paint=(1.0, 1.0, 1.0, 1.0)):
        self.places.setdefault(name, []).append((x, y, z, turn, size, paint))

    def lay(self, shape, y, kind, colour, material):
        """A level ground: drawn, and stood on."""
        for at, piece in cells(shape):
            sh.flat(self.ground.setdefault(at, {}).setdefault(material, sh.Skin()), piece, y, kind, colour)
            if shapely.dwithin(self.play, piece, 320.0):
                self.solid.level(piece, y)

    # ---- The ground.

    def streets(self):
        p, inside = self.plan, self.inside
        ways = [(LineString(r["line"]), r) for r in p["roads"]]
        ways = [(line, r) for line, r in ways if line.intersects(inside)]
        self.houses = towers.read(p, inside)
        footprints = union([h.shape for h in self.houses if h.low < 3.0])
        low = [(line, r) for line, r in ways if not r.get("bridge") and not r.get("tunnel")]
        self.low = low
        lifted = [(line, r) for line, r in ways if r.get("bridge")]
        road = union([line.buffer(r["wide"] / 2, cap_style="round" if r["kind"] != "service" else "flat") for line, r in low])
        road = road.buffer(2.4, quad_segs=6).buffer(-2.4, quad_segs=6).simplify(0.03).intersection(inside).difference(footprints.buffer(0.4))
        water = union([Polygon(w["ring"], w["holes"]).buffer(0) for w in p["water"] if len(w["ring"]) > 2] + [self.sea()]).intersection(inside)
        water = water.difference(footprints).difference(road.buffer(1.0))
        water = union(sh.polygons(water.simplify(0.15), 6.0))
        paths = [(LineString(f["line"]), f) for f in p["foot"] if not f.get("inside")]
        decks = union([line.buffer(max(f["wide"], 4.0) / 2, cap_style="flat") for line, f in paths if f.get("bridge")] + [line.buffer(2.0, cap_style="flat") for line, f in paths if not f.get("bridge")]).intersection(water)
        decks = union(sh.polygons(decks, 6.0))
        walks = union([line.buffer(f["wide"] / 2) for line, f in paths] + [Polygon(f["line"]).buffer(0) for _, f in paths if f.get("area") and len(f["line"]) > 3])
        green = union([Polygon(g["ring"], g["holes"]).buffer(0) for g in p["green"] if len(g["ring"]) > 2]).intersection(inside)
        green = green.difference(union([road.buffer(0.9), water, footprints.buffer(1.0), walks.buffer(0.2)]))
        green = union(sh.polygons(green.buffer(-0.4).buffer(0.4).simplify(0.1), 8.0))
        paved = union([road.buffer(4.5), walks, footprints.buffer(7.0), water.buffer(6.0)])
        paved = paved.buffer(14.0, quad_segs=4).buffer(-14.0, quad_segs=4).intersection(inside)
        kerb = road.buffer(0.22, quad_segs=3).difference(road).difference(footprints).intersection(inside)
        paved = paved.difference(union([road, kerb, water, green]))
        paved = union(sh.polygons(paved, 0.3))
        sand = inside.difference(union([paved, road, kerb, water, green]))
        # Bare plots among the houses that the map says nothing of: small ones are paved, larger ones planted.
        bare = [q for q in sh.polygons(sand) if q.distance(self.play) < 160.0 and q.area < 9000.0]
        paved = union([paved] + [q for q in bare if q.area < 1600.0])
        green = union([green] + [q for q in bare if q.area >= 1600.0])
        sand = sand.difference(union(bare).buffer(0.01))
        # The great roads' verges are watered and planted, as they are in these cities; the desert begins behind them.
        great = [(line, r) for line, r in low if r["kind"] in ("motorway", "trunk", "primary", "motorway_link", "trunk_link", "primary_link") and self.play.distance(line) < 800.0]
        verge = union([line.buffer(r["wide"] / 2 + (15.0 if "link" not in r["kind"] else 9.0), cap_style="flat") for line, r in great]).buffer(5.0, quad_segs=3).buffer(-5.0, quad_segs=3)
        verge = union(sh.polygons(verge.intersection(sand).buffer(-0.8).buffer(0.8, quad_segs=3).simplify(0.2), 60.0))
        green, sand = union([green, verge]), sand.difference(verge.buffer(0.01))
        self.great, self.verge = great, verge
        # The strip along the carriageways is laid in small blocks, the rest in slabs.
        strip = road.buffer(2.2).intersection(paved)
        slabs = paved.difference(strip)
        self.road, self.water, self.green, self.paved, self.sand, self.decks, self.footprints, self.walks = road, water, green, paved, sand, decks, footprints, walks
        self.say("ground cut: road %d m2, paved %d, green %d, water %d, sand %d" % tuple(k.area for k in (road, paved, green, water, sand)))
        f = self.FLOOR
        self.lay(road, 0.0, ASPHALT, (255, 255, 255), f)
        self.lay(slabs, WALK, SLABS, (255, 255, 255), f)
        self.lay(strip, WALK, BLOCKS, (255, 255, 255), f)
        self.lay(kerb, WALK + 0.005, KERB, (255, 255, 255), f)
        self.lay(green, WALK + 0.03, LAWN, (255, 255, 255), f)
        # (A hand's breadth on under the paving: it lies lower, and between the two one looked through the ground.)
        self.lay(sand.buffer(0.1, join_style="mitre").difference(union([road, kerb, water, green])).intersection(inside), WALK - 0.02, SAND, (255, 255, 255), f)
        self.edge(road, 0.0, WALK + 0.005, KERB, inward=True)
        # A line of stone round each lawn, a finger over it.
        rim = green.buffer(0.13, join_style="mitre", mitre_limit=2.0).difference(green.buffer(-0.02)).difference(union([road, kerb, water, footprints]))
        self.lay(rim, WALK + 0.06, KERB, (238, 234, 226), f)
        self.edge(green.buffer(-0.02), WALK + 0.03, WALK + 0.06, KERB, inward=True)
        # The lake: two steps down to a tiled bed, so that who is in it can come out.
        first, second = water.buffer(-0.55), water.buffer(-1.1)
        self.lay(water.difference(first), -0.18, KERB, (235, 230, 220), f)
        self.lay(first.difference(second), -0.48, KERB, (225, 222, 214), f)
        self.lay(second, -0.80, BED, (255, 255, 255), f)
        for shape, y0, y1 in ((water, -0.18, WALK), (first, -0.48, -0.18), (second, -0.80, -0.48)):
            self.edge(shape, y0, y1, KERB, inward=True)
        for at, piece in cells(water):
            sh.flat(self.ground.setdefault(at, {}).setdefault(self.WATER, sh.Skin()), piece, -0.30, 0, (0, 0, 0))
        for q in sh.polygons(decks):
            sh.slab(self.cell(q.centroid)[self.THING], q, WALK - 0.35, WALK, CONCRETE, (214, 208, 196))
            self.solid.add(q, WALK - 0.35, WALK)
        self.marks(low, road)
        self.raised(lifted, ways)
        self.railway()

    def sea(self):
        """What the coast's lines cut from the drawn ground on their right hand."""
        lines = [LineString(q) for q in self.plan.get("coast", ()) if len(q) > 1]
        lines = [q for q in lines if q.intersects(self.inside)]
        if not lines:
            return Polygon()
        wet = []
        for piece in shapely.get_parts(shapely.polygonize([shapely.union_all([q.intersection(self.inside) for q in lines] + [self.inside.exterior])])):
            sea = land = 0.0
            for line in lines:
                for a, b in zip(line.coords, line.coords[1:]):
                    run = math.hypot(b[0] - a[0], b[1] - a[1])
                    if run < 0.5:
                        continue
                    # (z is to the south, so the right hand of (dx, dz) is (-dz, dx).)
                    m, n = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), (-(b[1] - a[1]) / run * 0.2, (b[0] - a[0]) / run * 0.2)
                    sea += run * piece.contains(Point(m[0] + n[0], m[1] + n[1]))
                    land += run * piece.contains(Point(m[0] - n[0], m[1] - n[1]))
            if sea > land:
                wet.append(piece)
        self.say("the sea: %d pieces, %d m2" % (len(wet), sum(q.area for q in wet)))
        return union(wet)

    def cell(self, p):
        c = self.ground.setdefault((int(p.x // CELL), int(p.y // CELL)), {})
        c.setdefault(self.THING, sh.Skin())
        c.setdefault(self.FLOOR, sh.Skin())
        return c

    def edge(self, shape, y0, y1, kind, inward):
        """The upright face round a sunk shape, seen from within it."""
        x0, z0, x1, z1 = self.inside.bounds
        for a, b, n, run in sh.edges(shape):
            m = Point((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            if not (x0 + 0.5 < m.x < x1 - 0.5 and z0 + 0.5 < m.y < z1 - 0.5):
                continue
            s = self.cell(m)[self.FLOOR]
            sh.wall(s, b, a, (-n[0], -n[1]), y0, y1, (0, run, 0, y1 - y0), (float(kind), 0.0), (255, 255, 255))
            if y1 - y0 > 0.2 and shapely.dwithin(self.play, m, 320.0):
                sh.wall(self.solid.s, b, a, (-n[0], -n[1]), y0, y1, (0, run, 0, 1), (0.0, 0.0), (255, 255, 255))

    def marks(self, low, road):
        """Lanes, edges and crossings, painted."""
        ends = {}
        for line, r in low:
            if r["kind"] == "service":
                continue
            for k, q in enumerate(line.coords):
                e = ends.setdefault((round(q[0], 1), round(q[1], 1)), [0, 0.0])
                e[0] += 1 if k in (0, len(line.coords) - 1) else 2
                e[1] = max(e[1], r["wide"])
        joints = union([Point(k).buffer(v[1] / 2 + 3.0) for k, v in ends.items() if v[0] > 2])
        crossings = [LineString(f["line"]) for f in self.plan["foot"] if f.get("cross")]
        clear = union([joints] + [c.buffer(3.2, cap_style="flat") for c in crossings])
        safe = road.buffer(-0.12)
        near = self.play.buffer(420.0)
        painted = []
        for line, r in low:
            if r["kind"] == "service" or line.length < 9 or not line.intersects(near):
                continue
            wide = r["wide"]
            lanes = max(1, round(wide / LANE))
            for k in range(1, lanes):
                off = -wide / 2 + wide * k / lanes
                part = line.offset_curve(off) if abs(off) > 0.05 else line
                middle = not r.get("one_way") and lanes % 2 == 0 and k == lanes // 2
                for one in (part.geoms if part.geom_type == "MultiLineString" else [part]):
                    if one.is_empty:
                        continue
                    if middle:
                        painted.append((one.buffer(0.07, cap_style="flat"), WHITE))
                        continue
                    at = 1.0
                    while at + 2.0 < one.length:
                        painted.append((shapely.ops.substring(one, at, at + 2.0).buffer(0.065, cap_style="flat"), WHITE))
                        at += 6.0
            for side in (-1, 1):
                part = line.offset_curve(side * (wide / 2 - 0.28))
                if not part.is_empty:
                    painted.append((part.buffer(0.06, cap_style="flat"), YELLOW if r["kind"] in ("motorway", "trunk") else WHITE))
        for c in crossings:
            if not c.intersects(near):
                continue
            for part in ([c.intersection(road)] if c.intersects(road) else []):
                for one in (part.geoms if hasattr(part, "geoms") else [part]):
                    if one.geom_type != "LineString" or one.length < 2.4:
                        continue
                    a, b = one.coords[0], one.coords[-1]
                    run = math.hypot(b[0] - a[0], b[1] - a[1])
                    dx, dz = (b[0] - a[0]) / run, (b[1] - a[1]) / run
                    k = 0.5
                    while k + 0.5 < run:
                        m = (a[0] + dx * (k + 0.25), a[1] + dz * (k + 0.25))
                        painted.append((LineString(((m[0] - dz * 1.7, m[1] + dx * 1.7), (m[0] + dz * 1.7, m[1] - dx * 1.7))).buffer(0.25, cap_style="flat"), None))
                        k += 1.0
        clear = Pieces(clear)
        safe = Pieces(safe)
        n = 0
        for shape, colour in painted:
            if colour is not None:
                shape = shape.difference(clear.about(shape))
            shape = shape.intersection(safe.about(shape))
            for q in sh.polygons(shape, 0.04):
                sh.flat(self.cell(q.centroid)[self.THING], q, 0.006, ROAD_PAINT, colour or WHITE)
                n += 1
        # The ribbed yellow tiles where one steps off the pavement.
        ribbon = road.buffer(0.95).difference(road.buffer(0.3))
        for c in crossings:
            if c.intersects(near):
                q = ribbon.intersection(c.buffer(1.5, cap_style="flat")).intersection(self.paved)
                for one in sh.polygons(q, 0.2):
                    sh.flat(self.cell(one.centroid)[self.FLOOR], one, WALK + 0.006, TACTILE, (255, 255, 255))
        self.crossings = crossings
        self.say("%d marks on the roads" % n)

    def raised(self, lifted, ways):
        """Flyovers: a deck on piers, coming down to the street where the map joins it to one."""
        ground = set()
        for line, r in ways:
            if not r.get("bridge"):
                ground.update((round(q[0], 1), round(q[1], 1)) for q in line.coords)
        up = {}
        for line, r in lifted:
            for q in line.coords:
                k = (round(q[0], 1), round(q[1], 1))
                up[k] = max(up.get(k, 0.0), 0.0 if k in ground else 6.4 * max(1, r.get("layer", 1)))
        # (Down over eighty metres, not in one step.)
        chains = [[(round(q[0], 1), round(q[1], 1)) for q in line.coords] for line, _ in lifted]
        for _ in range(60):
            for c in chains:
                for a, b in list(zip(c, c[1:])) + list(zip(c[::-1], c[::-1][1:])):
                    d = math.dist(a, b)
                    up[b] = min(up[b], up[a] + d * 0.075)
        for (line, r), c in zip(lifted, chains):
            half = r["wide"] / 2 + 0.5
            s = self.cell(line.interpolate(0.5, normalized=True))
            pts = []
            for a, b in zip(line.coords, line.coords[1:]):
                n = max(1, int(math.dist(a, b) / 12.0))
                ya, yb = up[(round(a[0], 1), round(a[1], 1))], up[(round(b[0], 1), round(b[1], 1))]
                pts += [(a[0] + (b[0] - a[0]) * k / n, ya + (yb - ya) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n)]
            pts.append((line.coords[-1][0], up[c[-1]], line.coords[-1][1]))
            sides = []
            for k, q in enumerate(pts):
                a, b = pts[max(0, k - 1)], pts[min(len(pts) - 1, k + 1)]
                d = math.hypot(b[0] - a[0], b[2] - a[2]) or 1.0
                sides.append((-(b[2] - a[2]) / d, (b[0] - a[0]) / d))
            travelled = 0.0
            for k in range(len(pts) - 1):
                (x0, y0, z0), (x1, y1, z1), (ax, az), (bx, bz) = pts[k], pts[k + 1], sides[k], sides[k + 1]
                if not self.inside.contains(Point(x0, z0)) or max(y0, y1) < 0.05:
                    continue
                y0, y1 = y0 + 0.02, y1 + 0.02
                l0, l1, r0, r1 = (x0 + ax * half, y0, z0 + az * half), (x1 + bx * half, y1, z1 + bz * half), (x0 - ax * half, y0, z0 - az * half), (x1 - bx * half, y1, z1 - bz * half)
                white = (255, 255, 255, 255)
                grey = (186, 182, 174, 255)
                uv = ((0, 0), (1, 0), (1, 1), (0, 1))
                s[self.FLOOR].quad(l0, l1, r1, r0, (0, 1, 0), [(q[0], q[2]) for q in (l0, l1, r1, r0)], (float(ASPHALT), 0.0), white)
                for q in ((l0, l1, r1), (l0, r1, r0)):
                    k0 = self.solid.s.count()
                    for w in q:
                        self.solid.s.corner(w, (0, 1, 0), (0, 0), (0.0, 0.0), white)
                    self.solid.s.i.extend((k0, k0 + 1, k0 + 2))
                drop = lambda q, d: (q[0], max(q[1] - d, 0.0), q[2])      # noqa: E731
                lift = lambda q, d: (q[0], q[1] + d, q[2])               # noqa: E731
                t = s[self.THING]
                for p0, p1, n in ((l0, l1, (ax, 0, az)), (r0, r1, (-ax, 0, -az))):
                    t.quad(drop(p0, 1.3), drop(p1, 1.3), lift(p1, 0.9), lift(p0, 0.9), n, uv, (float(CONCRETE), 0.0), grey)
                    m = (-n[0], 0, -n[2])
                    i0, i1 = (p0[0] - n[0] * 0.3, p0[1], p0[2] - n[2] * 0.3), (p1[0] - n[0] * 0.3, p1[1], p1[2] - n[2] * 0.3)
                    t.quad(i0, i1, lift(i1, 0.9), lift(i0, 0.9), m, uv, (float(CONCRETE), 0.0), grey)
                    t.quad(lift(p0, 0.9), lift(p1, 0.9), lift(i1, 0.9), lift(i0, 0.9), (0, 1, 0), uv, (float(CONCRETE), 0.0), grey)
                t.quad(drop(l0, 1.3), drop(l1, 1.3), drop(r1, 1.3), drop(r0, 1.3), (0, -1, 0), uv, (float(CONCRETE), 0.0), grey)
                run = math.hypot(x1 - x0, z1 - z0)
                travelled += run
                if travelled > 28.0 and y0 > 3.5 and not self.road.contains(Point(x0, z0)):
                    travelled = 0.0
                    sh.tube(t, (x0, 0.0, z0), (x0, y0 - 1.2, z0), 0.85, 0.85, CONCRETE, grey[:3], 14, ends=False)
                    sh.bar(t, (x0 + ax * half * 0.8, y0 - 1.6, z0 + az * half * 0.8), (x0 - ax * half * 0.8, y0 - 1.6, z0 - az * half * 0.8), 1.5, 0.9, CONCRETE, grey[:3])
                if self.rand.random() < run / 34.0 and y0 > 2:
                    self.put("lamp_tall", l0[0] - ax * 0.15, y0, l0[2] - az * 0.15, math.degrees(math.atan2(-ax, -az)))
        self.say("%d flyovers" % len(lifted))

    def railway(self):
        """The metro on its viaduct, and the station's golden shell."""
        for r in self.plan["rails"]:
            if not r["bridge"] or r["kind"] not in ("subway", "light_rail", "monorail"):
                continue
            line = LineString(r["line"]).intersection(self.inside)
            for one in (line.geoms if hasattr(line, "geoms") else [line]):
                if one.is_empty or one.length < 5:
                    continue
                n = max(1, int(one.length / 10.0))
                pts = [one.interpolate(k * one.length / n) for k in range(n + 1)]
                for k, (a, b) in enumerate(zip(pts, pts[1:])):
                    s = self.cell(a)[self.THING]
                    if r["kind"] == "monorail":
                        # One beam on slim posts, for a train that rides astride it.
                        sh.bar(s, (a.x, 8.0, a.y), (b.x, 8.0, b.y), 0.85, 1.5, PLASTER, (222, 219, 212), 0.75)
                        if k % 2 == 0 and not self.road.contains(a) and not self.footprints.contains(a):
                            sh.tube(s, (a.x, 0, a.y), (a.x, 7.3, a.y), 0.55, 0.48, PLASTER, (222, 219, 212), 14, 0.75, ends=False)
                            self.boxes.append((a.x, 3.6, a.y, 1.0, 7.2, 1.0, 0.0))
                        continue
                    p, q = (a.x, 9.4, a.y), (b.x, 9.4, b.y)
                    sh.bar(s, p, q, 4.6, 0.5, CONCRETE, (206, 202, 194))
                    d = math.hypot(b.x - a.x, b.y - a.y)
                    nx, nz = -(b.y - a.y) / d, (b.x - a.x) / d
                    for e in (2.2, -2.2):
                        sh.bar(s, (a.x + nx * e, 10.1, a.y + nz * e), (b.x + nx * e, 10.1, b.y + nz * e), 0.25, 1.0, CONCRETE, (206, 202, 194))
                    for e in (0.72, -0.72):
                        sh.bar(s, (a.x + nx * e, 9.75, a.y + nz * e), (b.x + nx * e, 9.75, b.y + nz * e), 0.08, 0.16, STEEL, (120, 112, 104))
                    if k % 3 == 0 and not self.road.contains(a):
                        sh.tube(s, (a.x, 0, a.y), (a.x, 9.2, a.y), 0.9, 0.9, CONCRETE, (206, 202, 194), 14, ends=False)

    def lines_of_trains(self):
        """The raised lines as their trains run them (World/WowTrains): each from end to end over the drawn ground, its rail's
        height, and where along it a station of the map's lies."""
        out = []
        for kind, (rail, speed, every, count, long_, end, mid) in TRAINS.items():
            pieces = [LineString(r["line"]) for r in self.plan["rails"] if r["kind"] == kind and not r["tunnel"] and len(r["line"]) > 1]
            if not pieces:
                continue
            raised = union([LineString(r["line"]).buffer(1.0) for r in self.plan["rails"] if r["kind"] == kind and r["bridge"]])
            joined = shapely.ops.linemerge(pieces)
            for line in getattr(joined, "geoms", [joined]):
                for q in getattr(line.intersection(self.inside), "geoms", [line.intersection(self.inside)]):
                    if q.geom_type != "LineString" or q.length < count * long_ * 2.2 or q.intersection(raised).length < 0.9 * q.length:
                        continue
                    ring = q.is_ring
                    q = q.simplify(0.05)
                    # (Bends rounded as rails are, and corners a few metres apart.)
                    n = max(2, round(q.length / 6.0))
                    pts = [q.interpolate(k / n, normalized=True) for k in range(n + 1)]
                    for _ in range(3):
                        inner = [Point((a.x + 2 * b.x + c.x) / 4, (a.y + 2 * b.y + c.y) / 4) for a, b, c in zip(pts, pts[1:], pts[2:])]
                        ends = Point((pts[-2].x + 2 * pts[0].x + pts[1].x) / 4, (pts[-2].y + 2 * pts[0].y + pts[1].y) / 4) if ring else None
                        pts = [ends or pts[0], *inner, ends or pts[-1]]
                    q = LineString(pts)
                    stops = sorted(round(q.project(Point(s["at"])), 1) for s in self.plan["stations"] if q.distance(Point(s["at"])) < 45.0)
                    stops = [v for k, v in enumerate(stops) if k == 0 or v - stops[k - 1] > 150.0]
                    out.append(dict(kind=kind, line=[[round(p.x, 2), round(p.y, 2)] for p in pts], rail=rail, ring=ring, stops=stops, speed=speed, every=every, count=count, long=long_, end=end, mid=mid))
        self.say("trains: " + (", ".join("%s %.0f m%s, %d stops" % (o["kind"], LineString(o["line"]).length, " ring" if o["ring"] else "", len(o["stops"])) for o in out) or "none"))
        return out

    # ---- What stands in the streets.

    def furnish(self):
        r, play, near = self.rand, self.play, self.near
        p = self.plan
        ok = self.paved.difference(union([self.footprints.buffer(1.0), self.water.buffer(0.5)]))
        shapely.prepare(ok)
        cross = union([c.buffer(3.0) for c in self.crossings] + [Point(0, 1e5).buffer(1)])
        shapely.prepare(cross)
        for g in (self.road, self.water, self.footprints, self.green, self.paved, self.decks, play, near):
            shapely.prepare(g)
        rim, lawn_edge, wide_ok = self.road.boundary, self.green.boundary, ok.buffer(0.3)
        for g in (rim, lawn_edge, wide_ok):
            shapely.prepare(g)
        taken = {}

        def free(x, z, reach):
            for i in range(int((x - reach - 3.5) // 4), int((x + reach + 3.5) // 4) + 1):
                for j in range(int((z - reach - 3.5) // 4), int((z + reach + 3.5) // 4) + 1):
                    for a, b, c in taken.get((i, j), ()):
                        if math.hypot(a - x, b - z) < reach + c:
                            return False
            return True

        def put(name, x, z, turn, reach, y=WALK, test=True, **more):
            q = Point(x, z)
            if test and (not ok.contains(q) or cross.contains(q)) or not free(x, z, reach):
                return False
            taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, reach))
            self.put(name, x, y, z, turn, **more)
            return True

        def face(nx, nz):
            return math.degrees(math.atan2(nx, nz))

        # The map's own first: lights, stops, trees.
        for x, z in p["signals"]:
            q = Point(x, z)
            if not near.contains(q) and self.play.distance(q) > 350:
                continue
            a = shapely.ops.nearest_points(q, self.paved)[1]
            d = math.hypot(a.x - x, a.y - z) or 1.0
            ux, uz = (a.x - x) / d, (a.y - z) / d
            line, _ = min(((l, w) for l, w in self.low if w["kind"] != "service"), key=lambda e: e[0].distance(q))
            t = line.project(q)
            e, f = line.interpolate(max(0, t - 1)), line.interpolate(min(line.length, t + 1))
            dx, dz = f.x - e.x, f.y - e.y
            # (Its arm reaches over the lanes: its own +x. It looks at who comes along them.)
            turn = math.degrees(math.atan2(uz, -ux))
            put("signal", a.x + ux * 0.6, a.y + uz * 0.6, turn, 0.4, test=False)
        for x, z in p["stops"]:
            q = Point(x, z)
            if self.play.distance(q) > 250:
                continue
            a = shapely.ops.nearest_points(q, self.road)[0 if self.road.contains(q) else 1]
            b = shapely.ops.nearest_points(a, self.paved)[1]
            c = shapely.ops.nearest_points(q, self.road.boundary)[1]
            for reach in (2.6, 3.4, 4.4):
                for k in range(8):
                    t = k * math.pi / 4
                    w = Point(c.x + math.cos(t) * reach, c.y + math.sin(t) * reach)
                    if ok.contains(w.buffer(1.4)) and not shapely.dwithin(self.road, w, 1.6):
                        put("shelter", w.x, w.y, face(c.x - w.x, c.y - w.y), 2.9)
                        break
                else:
                    continue
                break
        trees = {0: [], 1: []}
        shade, green_hand = p.get("shade", 0.35), random.Random(23)

        def plant(x, y, z, which, palm=False):
            """A palm, or (as often as `shade` says) a tree that gives shade."""
            if palm or green_hand.random() >= shade:
                trees[which].append((x, y, z))
            else:
                k = green_hand.uniform(0.85, 1.25)
                self.put(green_hand.choice(("tree_ficus", "tree_ficus", "tree_neem", "tree_neem", "tree_young")), x, y, z, green_hand.uniform(0, 360), size=(k, k * green_hand.uniform(0.92, 1.1), k))

        for x, z, palm in p["trees"]:
            q = Point(x, z)
            if not self.road.contains(q) and not self.water.contains(q) and not self.footprints.contains(q) and free(x, z, 1.2):
                taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 0.5))
                plant(x, WALK, z, 0 if len(trees[0]) % 3 else 1, palm)
        # Along the carriageways: tall lamps, palms between them, seats, hedges, screens.
        edge = self.road.boundary
        n = 0
        for one in (edge.geoms if hasattr(edge, "geoms") else [edge]):
            if one.length < 20:
                continue
            step, k = 3.0, 0
            for k in range(int(one.length / step)):
                a, b = one.interpolate(k * step), one.interpolate(min(k * step + 0.3, one.length))
                d = play.distance(a)
                if d > 480 or not self.inside.contains(a):
                    continue
                dx, dz = b.x - a.x, b.y - a.y
                run = math.hypot(dx, dz) or 1.0
                nx, nz = -dz / run, dx / run
                if self.road.contains(Point(a.x + nx * 0.4, a.y + nz * 0.4)):
                    nx, nz = -nx, -nz
                turn = face(-nx, -nz)
                at = lambda e: (a.x + nx * e, a.y + nz * e)      # noqa: E731
                big = shapely.dwithin(self.big, a, 1.0)
                m = k % 12
                if m == 0 and big:
                    x, z = at(0.75)
                    if put("lamp_tall", x, z, turn, 0.5):
                        self.lamps.append((x - nx * 2.0, WALK + 8.8, z - nz * 2.0))
                elif m == 0:
                    x, z = at(0.75)
                    if put("lamp_low", x, z, turn, 0.4):
                        self.lamps.append((x, WALK + 3.2, z))
                elif m in (4, 8) and big:
                    x, z = at(1.3)
                    if ok.contains(Point(x, z)) and free(x, z, 1.4) and not cross.contains(Point(x, z)):
                        taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 0.7))
                        trees[(k // 4) % 2].append((x, WALK, z))
                elif d < 160:
                    x, z = at(1.0 if m != 6 else 1.6)
                    if m == 2 and big:
                        put(self.rand.choice(("planter", "planter_bloom")), x, z, turn, 1.3)
                    elif m == 6 and big:
                        put("bench", x, z, turn + 180, 1.3)
                    elif m == 7 and k % 24 == 7:
                        put("bin", *at(0.9), turn + 180, 0.6)
                    elif m == 10 and k % 36 == 10 and big:
                        put("totem", *at(1.2), turn + 90, 0.8)
                    elif m == 3 and k % 60 == 3:
                        put("charger", *at(0.8), turn, 0.5)
                    elif m == 9 and k % 84 == 9:
                        put("scooters", *at(1.5), turn, 1.6)
                n += 1
        # Bollards where the crossings meet the pavement.
        for c in self.crossings:
            for q in (Point(c.coords[0]), Point(c.coords[-1])):
                if near.contains(q):
                    a = shapely.ops.nearest_points(q, rim)[1]
                    dx, dz = q.x - a.x, q.y - a.y
                    run = math.hypot(dx, dz)
                    for e in (-2.4, 2.4) if run > 0.3 else ():
                        x, z = a.x + dx / run * 0.6 - dz / run * e, a.y + dz / run * 0.6 + dx / run * e
                        if ok.contains(Point(x, z)):
                            put("bollard", x, z, 0, 0.2, test=False)
        # Round the lake: a rail with ways through it, seats that look at the water, low lamps, kiosks and shade.
        for poly in sh.polygons(self.water, 300.0):
            for ring in (poly.exterior, *poly.interiors):
                for k in range(int(ring.length / 1.52)):
                    a, b = ring.interpolate(k * 1.52), ring.interpolate(min(k * 1.52 + 1.5, ring.length - 0.001))
                    m = Point((a.x + b.x) / 2, (a.y + b.y) / 2)
                    if not near.contains(m):
                        continue
                    dx, dz = b.x - a.x, b.y - a.y
                    run = math.hypot(dx, dz) or 1.0
                    nx, nz = -dz / run, dx / run
                    if self.water.contains(Point(m.x + nx * 0.4, m.y + nz * 0.4)):
                        nx, nz = -nx, -nz
                    at = lambda e: (m.x + nx * e, m.y + nz * e)      # noqa: E731
                    if k % 14 < 9 and poly.area > 2000:
                        x, z = at(0.3)
                        if wide_ok.contains(Point(x, z)) or self.paved.contains(Point(x, z)):
                            if not shapely.dwithin(self.decks, Point(x, z), 1.0):
                                self.put("rail", x, WALK, z, face(nx, nz))
                    if k % 9 == 4:
                        x, z = at(1.7)
                        if put("lamp_low", x, z, face(nx, nz), 0.4):
                            self.lamps.append((x, WALK + 3.2, z))
                    elif k % 9 == 1:
                        put("bench_stone", *at(2.6), face(-nx, -nz), 1.4)
                    elif k % 27 == 7:
                        put("hedge_long", *at(6.5), face(nx, nz), 1.7)
                    elif k % 63 == 33:
                        put("kiosk", *at(7.5), face(-nx, -nz), 2.4)
                    elif k % 63 in (28, 38):
                        x, z = at(6.8)
                        if put("cafe_set", x, z, k * 40, 1.4):
                            self.put("parasol", x, WALK, z, face(nx, nz))
                    elif k % 63 == 15:
                        put("pergola", *at(6.6), face(-nx, -nz), 3.4)
        # The great roads' verges: palms in a line, low hedges in flower before them.
        shapely.prepare(self.verge)
        for line, w in self.great:
            for k in range(int(line.length / 9.0)):
                a, b = line.interpolate(k * 9.0), line.interpolate(k * 9.0 + 0.5)
                if self.play.distance(a) > 700.0 or not self.inside.contains(a):
                    continue
                run = math.hypot(b.x - a.x, b.y - a.y) or 1.0
                nx, nz = -(b.y - a.y) / run, (b.x - a.x) / run
                for side in (1, -1):
                    for reach, what in ((w["wide"] / 2 + 6.5, "palm"), (w["wide"] / 2 + 2.6, "hedge")):
                        x, z = a.x + nx * reach * side, a.y + nz * reach * side
                        q = Point(x, z)
                        if not self.verge.contains(q) or not free(x, z, 1.6 if what == "palm" else 1.9):
                            continue
                        if what == "palm" and k % 2 == 0:
                            taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 0.6))
                            trees[(k // 2) % 2].append((x, WALK + 0.03, z))
                        elif what == "hedge" and k % 4 < 3 and self.play.distance(a) < 450.0:
                            taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 1.8))
                            self.put("hedge_long", x, WALK + 0.03, z, face(nx, nz))
        # The wide paved grounds: palms in lines, stone seats and hedges to stand behind.
        x0, z0, x1, z1 = near.bounds
        for i in range(int((x1 - x0) / 11.0)):
            for j in range(int((z1 - z0) / 11.0)):
                x, z = x0 + (i + 0.5) * 11.0 + r.uniform(-1, 1), z0 + (j + 0.5) * 11.0 + r.uniform(-1, 1)
                q = Point(x, z)
                if not ok.contains(q) or shapely.dwithin(self.road, q, 4.0):
                    if self.green.contains(q) and not shapely.dwithin(lawn_edge, q, 1.5) and free(x, z, 2.5) and r.random() < 0.75:
                        taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 0.6))
                        plant(x, WALK + 0.03, z, r.randint(0, 1))
                    continue
                way = self.turn_at(q)
                k = r.random()
                if k < 0.22:
                    put(self.rand.choice(("planter", "planter_bloom")), x, z, way, 1.5)
                elif k < 0.36:
                    put("hedge_long", x, z, way, 1.8)
                elif k < 0.50:
                    put("bench_stone", x, z, way + 90 * r.randint(0, 1), 1.4)
                elif k < 0.56:
                    put("totem", x, z, way, 0.9)
                elif k < 0.70 and free(x, z, 1.5):
                    taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, 0.7))
                    plant(x, WALK, z, r.randint(0, 1))
                elif k < 0.75:
                    if put("lamp_low", x, z, way, 0.5):
                        self.lamps.append((x, WALK + 3.2, z))
        self.plots(free, taken)
        self.trees = trees
        self.say("in the streets: " + ", ".join("%d %s" % (len(v), k) for k, v in sorted(self.places.items(), key=lambda e: -len(e[1]))[:22]) + "; %d palms" % (len(trees[0]) + len(trees[1])))

    def plots(self, free, taken):
        """The open plots and the wide lawns: what is stored and tipped there, stones and scrub, so that who crosses them has something to stand behind."""
        r = random.Random("plots " + self.name)
        reach_of = dict(sand_heap=3.4, spoil_heap=4.6, boulders=2.2, jersey=1.5, pipes=2.1, block_pallet=0.9, container=3.3, site_cabin=3.4, shrub=1.0, bench_stone=1.3, hedge_long=1.6)
        # (Steel boxes in the colours lines paint them, faded by the sun.)
        colours = ((0.10, 0.24, 0.44), (0.52, 0.14, 0.08), (0.66, 0.65, 0.61), (0.12, 0.31, 0.21), (0.66, 0.34, 0.11), (0.90, 0.89, 0.85), (0.18, 0.42, 0.52))
        shut = union([h.shape for h in self.houses if h.of.get("faith") or h.of.get("kind") == "mosque"] + [Point(0, 1e5).buffer(1)]).buffer(18.0)
        ways = self.walks.buffer(1.0)
        wide = self.play.buffer(70.0)
        bare, lawn = self.sand.buffer(-1.0).intersection(wide), self.green.buffer(-0.8).intersection(wide)
        for g in (shut, ways, bare, lawn):
            shapely.prepare(g)
        count = {}

        def set_down(name, x, z, turn, on, y, size=1.0, paint=(1.0, 1.0, 1.0, 1.0)):
            reach = reach_of[name] * size
            q = Point(x, z)
            if not on.contains(q) or shapely.dwithin(self.road, q, reach + 1.5) or ways.contains(q) or shapely.dwithin(self.footprints, q, reach + 2.0) or shut.contains(q) or not free(x, z, reach):
                return False
            taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, min(reach, 3.4)))
            self.put(name, x, y, z, turn, (size, size, size), paint)
            count[name] = count.get(name, 0) + 1
            return True

        def group(x, z, kind, on, y):
            """One heap of things that belong together, round a middle; everything in it stands a little askew."""
            # (Set down by people along the plot's own lines; what was tipped or what lay there lies anyhow.)
            way = self.turn_at(Point(x, z)) + 90.0 * r.randint(0, 3) + r.uniform(-4, 4) if kind in ("store", "office", "pipes", "row") else r.uniform(0, 360)
            c, s = math.cos(math.radians(way)), math.sin(math.radians(way))
            to = lambda a, b: (x + a * c + b * s, z - a * s + b * c)      # noqa: E731
            skew = lambda k=4.0: way + r.uniform(-k, k)      # noqa: E731
            box_ = lambda a, b, t=0.0: set_down("container", *to(a, b), skew(2.5) + t, on, y, 1.0, r.choice(colours) + (1.0,))      # noqa: E731
            if kind == "store":
                box_(0, 0)
                if r.random() < 0.6:
                    box_(r.uniform(-0.8, 0.8), 7.2, 90 if r.random() < 0.5 else 0)
                for k in range(r.randint(1, 4)):
                    set_down("block_pallet", *to(5.0 + 1.9 * (k % 2), -1.4 + 1.9 * (k // 2)), skew(12), on, y)
            elif kind == "office":
                set_down("site_cabin", *to(0, 0), skew(2), on, y)
                box_(0.6, -7.4)
                set_down("block_pallet", *to(4.9, 1.0), skew(15), on, y)
            elif kind == "spoil":
                set_down("spoil_heap", *to(0, 0), skew(20), on, y, r.uniform(0.85, 1.2))
                set_down("sand_heap", *to(r.uniform(7.5, 9.5), r.uniform(-2, 2)), skew(60), on, y, r.uniform(0.8, 1.15))
            elif kind == "pipes":
                set_down("pipes", *to(0, 0), skew(3), on, y)
                if r.random() < 0.6:
                    set_down("pipes", *to(r.uniform(-0.3, 0.3), 4.6), skew(5), on, y)
                set_down("sand_heap", *to(6.6, 1.5), skew(60), on, y, r.uniform(0.7, 1.0))
            elif kind == "row":
                for k in range(r.randint(3, 6)):
                    if r.random() < 0.88:
                        set_down("jersey", *to((k - 2) * 3.12, r.uniform(-0.12, 0.12)), skew(3), on, y)
            else:
                set_down("boulders", *to(0, 0), skew(180), on, y, r.uniform(0.75, 1.35))

        x0, z0, x1, z1 = wide.bounds
        step = 19.0
        for i in range(int((x1 - x0) / step)):
            for j in range(int((z1 - z0) / step)):
                x, z = x0 + (i + r.uniform(0.2, 0.8)) * step, z0 + (j + r.uniform(0.2, 0.8)) * step
                q = Point(x, z)
                if bare.contains(q):
                    k = r.random()
                    group(x, z, "store" if k < 0.16 else "office" if k < 0.20 else "spoil" if k < 0.40 else "pipes" if k < 0.54 else "row" if k < 0.74 else "stones", bare, WALK - 0.02)
                elif lawn.contains(q):
                    k = r.random()
                    if k < 0.45:      # a bed of round shrubs with tall grass between them
                        for _ in range(r.randint(3, 6)):
                            set_down("shrub", x + r.uniform(-3.2, 3.2), z + r.uniform(-3.2, 3.2), r.uniform(0, 360), lawn, WALK + 0.03, r.uniform(0.75, 1.15))
                    elif k < 0.65:
                        way = self.turn_at(q)
                        for m in range(r.randint(1, 3)):
                            a = math.radians(way)
                            set_down("hedge_long", x + math.cos(a) * 3.2 * m, z - math.sin(a) * 3.2 * m, way, lawn, WALK + 0.03)
                    elif k < 0.80:
                        set_down("boulders", x, z, r.uniform(0, 360), lawn, WALK + 0.03, r.uniform(0.6, 1.0))
                    elif k < 0.90:
                        set_down("bench_stone", x, z, self.turn_at(q), lawn, WALK + 0.03)
        # What grows by itself on sand, and the tall grass of the lawns: nothing in it stops anybody.
        for on, name, y, every, low, high in ((bare, "scrub", WALK - 0.02, 7.5, 0.5, 1.5), (lawn, "tuft", WALK + 0.03, 7.0, 0.55, 1.05)):
            for i in range(int((x1 - x0) / every)):
                for j in range(int((z1 - z0) / every)):
                    x, z = x0 + (i + r.random()) * every, z0 + (j + r.random()) * every
                    # (In drifts: many here, none there.)
                    if math.sin(x / 23.0 + 1.3 * math.sin(z / 31.0)) + math.sin(z / 19.0 - x / 47.0) + r.uniform(-1.0, 1.0) < 0.1:
                        continue
                    for _ in range(r.randint(1, 3)):
                        a, b = x + r.uniform(-1.4, 1.4), z + r.uniform(-1.4, 1.4)
                        if on.contains(Point(a, b)) and not ways.contains(Point(a, b)):
                            k = r.uniform(low, high)
                            self.put(name, a, y, b, r.uniform(0, 360), (k, k * r.uniform(0.8, 1.2), k))
                            count[name] = count.get(name, 0) + 1
        self.say("on the open plots (%d m2 of sand, %d of lawn): " % (bare.area, lawn.area) + ", ".join("%d %s" % (v, k) for k, v in sorted(count.items(), key=lambda e: -e[1])))

    def traffic(self):
        """Cars: standing in the lanes, as they were left, and along the quieter streets' edges. (name, x, z, turn, paint)"""
        r = random.Random("cars " + self.name)
        white, dark = ((0.93, 0.93, 0.92), (0.88, 0.88, 0.86), (0.72, 0.73, 0.74)), ((0.02, 0.02, 0.024), (0.06, 0.065, 0.075), (0.12, 0.02, 0.02), (0.03, 0.06, 0.13), (0.30, 0.29, 0.27))
        kinds = [("sedan", 9), ("taxi_gulf", 3), ("minibus", 1), ("pickup", 4)]
        out, taken = [], []
        clear = union([c.buffer(4.5, cap_style="flat") for c in self.crossings if self.near.intersects(c)])
        shapely.prepare(clear)
        safe = self.road.buffer(-0.85)
        shapely.prepare(safe)

        def put(x, z, turn, reach=3.2):
            q = Point(x, z)
            c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            foot = LineString(((x - s * 1.9, z - c * 1.9), (x + s * 1.9, z + c * 1.9)))
            if not safe.contains(foot) or clear.intersects(foot) or any(math.hypot(x - a, z - b) < reach for a, b in taken):
                return
            taken.append((x, z))
            name = r.choices([k for k, _ in kinds], [w for _, w in kinds])[0]
            paint = (0.86, 0.80, 0.68) if name == "taxi_gulf" else (0.93, 0.92, 0.90) if name == "minibus" else r.choice(white * 3 + dark * 2)
            out.append([name, round(x, 2), round(z, 2), round(turn, 1), list(paint)])

        reach = self.play.buffer(130.0)
        for line, w in self.low:
            if not line.intersects(reach) or line.length < 12:
                continue
            quiet = w["kind"] in ("residential", "service", "unclassified", "living_street", "tertiary")
            lanes = max(1, round(w["wide"] / LANE))
            run = 4.0
            while run < line.length - 4.0:
                a, b = line.interpolate(run), line.interpolate(run + 0.5)
                dx, dz = b.x - a.x, b.y - a.y
                d = math.hypot(dx, dz) or 1.0
                dx, dz = dx / d, dz / d
                if reach.contains(a):
                    if quiet:
                        for side in (-1, 1):
                            if r.random() < 0.40 and w["wide"] > 5.5:
                                e = side * (w["wide"] / 2 - 1.15)
                                put(a.x - dz * e, a.y + dx * e, math.degrees(math.atan2(dx, dz)) + (0 if side > 0 or w.get("one_way") else 180) + r.uniform(-1.5, 1.5))
                    else:
                        for k in range(lanes):
                            if r.random() < 0.17:
                                e = -w["wide"] / 2 + w["wide"] * (k + 0.5) / lanes
                                back = 180 if not w.get("one_way") and e < 0 else 0
                                put(a.x - dz * e, a.y + dx * e, math.degrees(math.atan2(dx, dz)) + back + r.uniform(-4, 4), 5.4)
                run += 6.4
        # What drives by, past the match's ground.
        roads = []
        x0, z0, x1, z1 = self.play.bounds
        for line, w in self.low:
            if w["wide"] < 7 or w["kind"].split("_")[0] not in BIG or line.length < 60 or line.intersects(self.play.buffer(4.0)) or line.distance(self.play) > 260:
                continue
            roads.append((line.length, [[round(q[0], 2), round(q[1], 2)] for q in line.coords]))
        roads.sort(key=lambda k: -k[0])
        self.cars, self.drives = out, [line for _, line in roads[:12]]
        self.say("%d cars, %d roads they pass on" % (len(out), len(self.drives)))

    def jets(self):
        """The lake's fountain (its places in the plan's `jets`): rows and rings of water, each as tall as it can go."""
        r, out = random.Random(5), []
        clear = self.water.difference(self.decks.buffer(3.0)).buffer(-3.0)
        shapely.prepare(clear)
        for kind, high, thick, step, shape in self.plan.get("jets", []):
            line = Point(shape[:2]).buffer(shape[2], 48).exterior if kind == 1 else LineString(shape)
            if kind == 0 and len(shape) == 3:
                (x0, z0), (x1, z1), (x2, z2) = shape
                line = LineString([((1 - t) ** 2 * x0 + 2 * t * (1 - t) * x1 + t * t * x2, (1 - t) ** 2 * z0 + 2 * t * (1 - t) * z1 + t * t * z2) for t in [k / 60 for k in range(61)]])
            many = max(2, int(line.length / step))
            for k in range(many):
                q = line.interpolate((k + 0.5) / many, normalized=True)
                if clear.contains(q):
                    tall = high * (r.uniform(0.82, 1.12) if kind == 0 else r.uniform(0.95, 1.05))
                    out.append((q.x, -0.30, q.y, r.uniform(0, 360), (thick, tall, thick), (tall / 100.0, (k + 0.5) / many, kind / 4.0, 1.0)))
        if out:
            m = self.FACE0 + len(towers.FACES) + 2
            self.book.mesh("Prop_jet", {m: things.jet()})
            self.book.place("Prop_jet", out)
        self.say("%d jets in the lake" % len(out))

    def boats(self):
        """What lies at the piers and along the quays, where the plan says how thickly (`boats`, nought to one)."""
        thick, r = self.plan.get("boats", 0.0), random.Random(11)
        if not thick:
            return
        kinds = (("yacht_large", 24.0, 5.8), ("yacht", 15.0, 4.2), ("speedboat", 8.4, 2.5))
        ways = union([LineString(r_["line"]).buffer(r_["wide"] / 2 + 1.0) for r_ in self.plan["roads"] if r_.get("bridge")])
        deep = self.water.difference(self.decks.buffer(0.25)).difference(ways)
        shapely.prepare(deep)
        taken, count = shapely.STRtree([]), {}
        lying = []

        def lay(kind, long_, wide, x, z, dx, dz):
            """One with its bow along (dx, dz), if it fits."""
            u, v = long_ / 2 + 0.6, wide / 2 + 0.45
            hull = Polygon([(x + dx * i * u - dz * j * v, z + dz * i * u + dx * j * v) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            if not deep.contains(hull) or any(hull.intersects(q) for q in lying[-400:]):
                return False
            lying.append(hull)
            # (A thing's +x looks along (cos t, -sin t) of its turn.)
            self.put(kind, x, -0.30, z, math.degrees(math.atan2(-dz, dx)))
            count[kind] = count.get(kind, 0) + 1
            return True

        about = self.play.buffer(620.0)
        for f in self.plan["foot"]:
            if f.get("bridge") or f.get("inside"):
                continue
            line = LineString(f["line"]).intersection(self.water)
            for q in getattr(line, "geoms", [line]):
                if q.geom_type != "LineString" or q.length < 5.0 or not about.intersects(q):
                    continue
                for a, b in zip(q.coords, list(q.coords)[1:]):
                    run = math.dist(a, b)
                    if run < 3.0:
                        continue
                    dx, dz = (b[0] - a[0]) / run, (b[1] - a[1]) / run
                    first = 0 if run > 60 and r.random() < 0.5 else 1
                    for side in (1, -1):
                        at = 0.8
                        while at < run - 0.5:
                            done = False
                            if r.random() < thick:
                                for kind, long_, wide in kinds[first:]:
                                    # Stern to the pier, bow to the open water; or beside a short finger of it.
                                    if run > 14.0:
                                        o = 1.6 + long_ / 2
                                        m = at + wide / 2
                                        done = m + wide / 2 < run and lay(kind, long_, wide, a[0] + dx * m - dz * o * side, a[1] + dz * m + dx * o * side, -dz * side, dx * side)
                                    else:
                                        o = 1.5 + wide / 2
                                        m = run / 2
                                        done = long_ < run + 5.0 and lay(kind, long_, wide, a[0] + dx * m - dz * o * side, a[1] + dz * m + dx * o * side, dx, dz)
                                    if done:
                                        at += wide + 1.3 if run > 14.0 else run
                                        break
                            if not done:
                                at += 4.0
        for poly in sh.polygons(self.water, 9000.0):
            for ring in (poly.exterior, *poly.interiors):
                at = r.uniform(5, 30)
                while at < ring.length - 14:
                    p, q = ring.interpolate(at), ring.interpolate(at + 12.0)
                    run = p.distance(q) or 1.0
                    dx, dz = (q.x - p.x) / run, (q.y - p.y) / run
                    kind, long_, wide = kinds[r.choice((0, 1, 1, 2))]
                    if about.contains(p) and r.random() < thick * 0.55:
                        for side in (1, -1):
                            o = wide / 2 + 1.2
                            if lay(kind, long_, wide, (p.x + q.x) / 2 - dz * o * side, (p.y + q.y) / 2 + dx * o * side, dx, dz):
                                break
                    at += long_ + r.uniform(4, 16)
        self.say("afloat: " + ", ".join("%d %s" % (v, k) for k, v in sorted(count.items())))

    def turn_at(self, q):
        """The way the nearest house stands."""
        best = self.houses[int(self.tree.nearest(q))]
        rect = list(best.shape.minimum_rotated_rectangle.exterior.coords)
        return math.degrees(math.atan2(rect[1][0] - rect[0][0], rect[1][1] - rect[0][1]))

    # ---- All of it.

    FLOOR, THING, WATER, FACE0 = 1, 2, 3, 4

    def make(self):
        self.big = union([LineString(r["line"]).buffer(r["wide"] / 2) for r in self.plan["roads"] if r["kind"].split("_")[0] in BIG and not r.get("bridge") and not r.get("tunnel")])
        shapely.prepare(self.big)
        self.streets()
        b = towers.Builder(self.book, self.THING, self.FACE0, self.places, self.solid, self.boxes, self.play)
        tree = self.tree = shapely.STRtree([h.shape for h in self.houses])
        shapely.prepare(self.play)
        for i, h in enumerate(self.houses):
            others = [self.houses[int(k)] for k in tree.query(h.shape.buffer(0.6)) if int(k) != i]
            # (The match's own ground: every house a good half of which stands in it has an open foot.)
            b.house(h, self.play.contains(h.shape.centroid), others, i)
        self.say("%d houses, %d with open halls" % (len(self.houses), sum(h.hall for h in self.houses)))
        self.furnish()
        self.traffic()
        self.jets()
        self.boats()
        for (i, j), skins in sorted(self.ground.items()):
            origin = ((i + 0.5) * CELL, 0.0, (j + 0.5) * CELL)
            for m, s in sorted(skins.items()):
                self.book.mesh("Cell_%d_%d_%d" % (i, j, m), {m: s}, origin, 0.6 if self.play.distance(Point(origin[0], origin[2])) < 80 else 1.5)
        lit = self.places.pop("sign", [])
        if lit:
            self.book.mesh("Prop_sign", {self.FACE0 + len(towers.FACES) + 3: things.sign()})
            self.book.place("Prop_sign", lit)
            self.say("%d boards and screens" % len(lit))
        for name, places in sorted(self.places.items()):
            self.book.mesh("Prop_" + name, {self.THING: things.SHAPES[name]}, None, FIELDS.get(name, 0.0))
            self.book.place("Prop_" + name, places)
        self.trains = self.lines_of_trains()
        for name in sorted({o[k] for o in self.trains for k in ("end", "mid")}):
            self.book.mesh("Prop_" + name, {self.THING: things.SHAPES[name]}, None, 0.0)
        for k, at in self.trees.items():
            stub = sh.Skin()
            sh.box(stub, -0.1, 0.1, 0, 1, -0.1, 0.1, PAINT, (90, 70, 50))
            m = self.FACE0 + len(towers.FACES) + k
            self.book.mesh("Prop_palm%d" % k, {m: stub})
            self.book.place("Prop_palm%d" % k, [(x, y, z, self.rand.uniform(0, 360), (1, 1, 1), (1, 1, 1, 1)) for x, y, z in at])
        self.write(b)

    def walkers(self, b):
        """Where people walk: along the paths and pavements and through the halls."""
        out = []
        ok = self.paved.difference(self.footprints.buffer(0.8)).buffer(-0.7)
        ok = ok.intersection(self.play)
        shapely.prepare(ok)
        x0, z0, x1, z1 = self.play.bounds
        step = 8.5
        for i in range(int((x1 - x0) / step)):
            for j in range(int((z1 - z0) / step)):
                x, z = x0 + (i + 0.5) * step, z0 + (j + 0.5) * step
                if ok.contains(Point(x, z)):
                    out.append((x, WALK, z))
        roads = self.road.buffer(-1.0).intersection(self.play)
        shapely.prepare(roads)
        for i in range(int((x1 - x0) / 17)):
            for j in range(int((z1 - z0) / 17)):
                x, z = x0 + (i + 0.5) * 17, z0 + (j + 0.5) * 17
                if roads.contains(Point(x, z)):
                    out.append((x, 0.02, z))
        out += [(x, WALK, z) for x, z in b.stand if self.play.contains(Point(x, z))]
        return out

    def write(self, b):
        p, book = self.plan, self.book
        from array import array
        import numpy
        rows = array("f")
        wide = self.near.buffer(500)
        shapely.prepare(wide)
        for name, places in self.places.items():
            for cx, cy, cz, w, h, d in things.SOLID[name]:
                for x, y, z, turn, size, _ in places:
                    if y < 60 and wide.contains(Point(x, z)):
                        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
                        px, pz = cx * size[0], cz * size[2]
                        rows.extend(sh.basis(turn, (w * size[0], h * size[1], d * size[2])))
                        rows.extend((x + px * c + pz * s, y + cy * size[1], z - px * s + pz * c))
        for x, y, z, w, h, d, turn in self.boxes:
            rows.extend(sh.basis(turn, (w, h, d)))
            rows.extend((x, y, z))
        for at in self.trees.values():
            for x, y, z in at:
                rows.extend(sh.basis(0, (0.45, 7.0, 0.45)))
                rows.extend((x, y + 3.5, z))
        # (Far from the match one level does for all of it: a frame of four round the drawn ground.)
        x0, z0, x1, z1 = self.inside.bounds
        a0, b0, a1, b1 = self.play.buffer(280.0).bounds
        for u0, u1, v0, v1 in ((x0 - 400, x1 + 400, z0 - 400, b0), (x0 - 400, x1 + 400, b1, z1 + 400), (x0 - 400, a0, b0, b1), (a1, x1 + 400, b0, b1)):
            rows.extend(sh.basis(0, (u1 - u0, 1.0, v1 - v0)))
            rows.extend(((u0 + u1) / 2, WALK - 0.55, (v0 + v1) / 2))
        # (Under everything: nobody falls through the world.)
        rows.extend(sh.basis(0, (x1 - x0 + 800, 1.0, z1 - z0 + 800)))
        rows.extend(((x0 + x1) / 2, -1.32, (z0 + z1) / 2))
        faces = array("f", self.solid.faces().tobytes())
        colliders = dict(boxes_at=book.raw(rows), boxes=len(rows) // 12, tris_at=book.raw(faces), tris=len(faces) // 9)
        streets = self.walkers(b)
        loot = [q for q in b.loot if self.play.contains(Point(q[0], q[2]))]
        r = self.rand
        for name, high in (("kiosk", 0.0), ("pergola", 0.0), ("shelter", 0.0)):
            for x, y, z, turn, _, _ in self.places.get(name, []):
                s, c = math.sin(math.radians(turn)), math.cos(math.radians(turn))
                q = (x + s * 2.2, y, z + c * 2.2)
                if self.play.contains(Point(q[0], q[2])):
                    loot.append(q)
        loot = [[round(v, 2) for v in q] for q in loot]
        mats = materials(self)
        half = (x1 - x0) / 2
        city = dict(city=p["city"], city_ar=p["city_ar"], district=p["district"], district_ar=p["district_ar"], style="modern", modern=True, radius=round(half * 1.5), size=[2 * max(abs(x0), abs(x1)), 2 * max(abs(z0), abs(z1))],
                    play=dict(centre=p["centre"], half=p["half"]), landmark=dict(ar=p["landmark"]["ar"], en=p["landmark"]["en"], at=p["landmark"]["at"]), credits=p["credits"], texts=[], lights=[],
                    streets=[[round(v, 2) for v in q] for q in streets], loot=loot, spawns=[[], []], lamps=[[round(v, 2) for v in q] for q in self.lamps], cars=self.cars, drives=self.drives, trains=self.trains,
                    indoor_lamps=[[round(v, 2) for v in q] for q in b.lines if self.play.contains(Point(q[0], q[2]))], colliders=colliders, materials=mats, meshes=book.meshes, instances=book.instances)
        folder = os.path.join(REPO, "unreal", "Import", "Cities", self.name)
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "city.bin"), "wb") as f:
            f.write(book.bytes)
        with open(os.path.join(folder, "city.json"), "w", encoding="utf-8") as f:
            json.dump(city, f, ensure_ascii=False)
        # The plan as the tools that draw maps from above read it (Tools/city_map.py).
        kinds = dict(primary_link="primary", secondary_link="secondary", tertiary_link="tertiary")
        plan = dict(city=p["city"], city_ar=p["city_ar"], district=p["district"], district_ar=p["district_ar"], style="modern", size=city["size"], credits=p["credits"], focus=p["centre"], walls=[], gates=[],
                    buildings=[dict(poly=[[round(v, 2) for v in q] for q in list(h.shape.exterior.coords)[:-1]], levels=max(1, int(h.tall / 3.6)), height=round(h.high, 1), kind="mosque" if h.of.get("faith") == "muslim" or h.of.get("kind") == "mosque" else "worship" if h.of.get("faith") or h.of.get("shut") else "house", src="osm", name=h.of.get("en", ""), name_ar=h.of.get("ar", "")) for h in self.houses if h.low < 3],
                    streets=[dict(pts=[list(q) for q in line.coords], width=r["wide"], kind=kinds.get(r["kind"], r["kind"]), name=r.get("en", ""), name_ar=r.get("ar", "")) for line, r in self.low],
                    water=[dict(poly=[list(q) for q in list(w.exterior.coords)[:-1]]) for w in sh.polygons(self.water, 30.0)], grounds=[dict(poly=[list(q) for q in list(w.exterior.coords)[:-1]], kind="park") for w in sh.polygons(self.green, 60.0)])
        with open(os.path.join(folder, "map.json"), "w", encoding="utf-8") as f:
            json.dump(plan, f, ensure_ascii=False)
        faces_drawn = sum(s["indices"] for m in book.meshes for s in m["sections"]) // 3
        self.say("%d meshes, %.2f M triangles, %d things set out, %d boxes and %d faces to stop bodies, %d places to walk, %d for loot, %d MB" % (
            len(book.meshes), faces_drawn / 1e6, sum(i["count"] for i in book.instances), colliders["boxes"], colliders["tris"], len(streets), len(loot), len(book.bytes) >> 20))
        del numpy, r


def materials(city):
    """The district's materials, in the order the skins name them."""
    water = dict(bank=[0.36, 0.70, 0.68, 1.0], deep=[0.07, 0.50, 0.54, 1.0], ramp=6.0, ripple_scale=0.22, ripple_strength=0.23 if city.plan.get("sheltered") else 0.30, rise=0.0, shore_reach=24.0, shore_rect=[0.0, 0.0, 0.0, 0.0])
    out = [dict(kind="modern_plain", name="plain", params={}, textures={}), dict(kind="modern_floor", name="floor", params={}, textures={}), dict(kind="modern_thing", name="thing", params={}, textures={}),
           dict(kind="city_water", name="water", params=water, textures={})]
    out += [dict(kind="modern_wall", name=f["name"], params={k: v for k, v in f.items() if k != "name"}, textures={}) for f in towers.FACES]
    out += [dict(kind="modern_stub", name="palm_bark%d" % k, params={}, textures={}) for k in (0, 1)] + [dict(kind="modern_jet", name="jet", params={}, textures={}), dict(kind="modern_sign", name="sign", params={}, textures={})]
    return out


if __name__ == "__main__":
    City(sys.argv[1] if len(sys.argv) > 1 else "dubai_downtown").make()
