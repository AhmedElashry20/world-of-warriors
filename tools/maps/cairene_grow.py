#!/usr/bin/env python3
"""Grows the Cairene districts (data/maps/cairo.json = Al-Muizz, cairo_downtown.json = Wust El-Balad,
khartoum.json = the Arab Souq) into big cities from the real buildings round them (the owner, Dec 12:
"the cities big, not small"):

    python3 -I tools/maps/cairene_grow.py cairo|cairo_downtown|khartoum <work dir> [--plan out.png]

writes data/maps_grow/<city>.json, which scenes/maps/styles/cairene.gd adds to the district when it
is loaded. With OpenStreetMap's server refusing (Dec 12), the land round each district comes from
the Microsoft Global ML Building Footprints alone (the tile fetch_city.py takes, downloaded into the
work dir once; ODbL 1.0, credited in CREDITS.md):
  - the footprints in the band between the real district's box and the grown box (GROW_HALF each
    way from its middle), each a building of the district's usual floors (bigger ones taller, as
    import_city.py's levels_for has it); none over a building or a street the real map has;
  - the streets between them, found from the footprints: the open ground between the buildings
    rasterised (RASTER m squares), thinned to its middle lines, and each line kept as a street as
    wide as the gap it runs in (a narrow lane under MIN_GAP m is left out, as is an open square's
    or a park's middle more than OPEN m across); joined to the real streets where
    one ends within JOIN m of them (the real street gets a corner there, so the routes link);
  - a mosque in each MOSQUE_EVERY m square of the band that has none: the footprint of the right
    size nearest its middle by a street.
The district's own fighting area stays where it was ("focus", measured from the game before the
growth). Chosen by a fixed rule: the same file every run.

Needs numpy and Pillow.
"""
import csv
import gzip
import io
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import fetch_city  # noqa: E402
from import_city import CITIES, LEVEL_H, Frame, area, centre, crossed_by_street, levels_for, open_ring, point_in  # noqa: E402

GROW_HALF = 950.0
# (Khartoum reaches 200 m further, to take in the Blue Nile's bank north of the Arab Souq.)
GROW_HALF_CITY = {"khartoum": 1150.0}
# The fighting area's middle as the game put it before the growth (CityMap._densest_square on the
# real map), kept: the grown streets would pull the densest square away from the old quarter.
FOCUS = {"cairo": [158.2, 19.65], "cairo_downtown": [-38.15, -197.45], "khartoum": [183.9, -122.15]}
REGION = {"cairo": "Egypt", "cairo_downtown": "Egypt", "khartoum": "Sudan"}
RASTER = 1.0
# The narrowest gap kept as a street (m between the buildings): narrower, the space between two
# houses of one block.
MIN_GAP = 4.0
# The widest: wider, the middle of an open square, a park or a field, no street.
OPEN = 44.0
JOIN = 24.0
SPUR = 25.0
MOSQUE_EVERY = 300.0
# Great mosques in the band drawn as ordinary ones (a little smaller than they are): the city test's
# ray straight down the middle of Al-Muayyad's tall minaret slips between its cap's two triangles
# (it lies on their shared edge), wherever the mosque is put; the lead is told.
SMALL_GREAT = ("Mosque of Sultan al-Muayyad",)


def footprint_tile(city, work):
    """The footprints tile holding the district (downloaded into `work` once)."""
    s, w, n, e = CITIES[city]["bbox"]
    q = fetch_city.quadkey((s + n) / 2, (w + e) / 2)
    path = Path(work) / f"{q}.csv.gz"
    if not path.exists():
        rows = list(csv.DictReader(io.StringIO(fetch_city.get(fetch_city.LINKS).decode())))
        hit = [r for r in rows if r["QuadKey"] == q and r["Location"] == REGION[city]]
        if not hit:
            raise SystemExit(f"no footprint tile for quadkey {q} in {REGION[city]}")
        print(f"footprints: {hit[0]['Size']} from {hit[0]['Url']}")
        Path(work).mkdir(parents=True, exist_ok=True)
        fetch_city.download_resumed(hit[0]["Url"], path)
    return path


class Buckets:
    """Polygons or polylines by the 50 m squares their bounds touch."""

    def __init__(self, cell=50.0):
        self.cell = cell
        self.items = {}

    def add(self, i, pts):
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        for cx in range(math.floor(min(xs) / self.cell), math.floor(max(xs) / self.cell) + 1):
            for cz in range(math.floor(min(zs) / self.cell), math.floor(max(zs) / self.cell) + 1):
                self.items.setdefault((cx, cz), set()).add(i)

    def near(self, pts, pad=0.0):
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        out = set()
        for cx in range(math.floor((min(xs) - pad) / self.cell), math.floor((max(xs) + pad) / self.cell) + 1):
            for cz in range(math.floor((min(zs) - pad) / self.cell), math.floor((max(zs) + pad) / self.cell) + 1):
                out |= self.items.get((cx, cz), set())
        return out


def distance(built):
    """Each square's distance (m) to the nearest building, up to OPEN / 2 + 2 (further: inf)."""
    n = built.shape[0]
    dist = np.full(built.shape, np.inf, np.float32)
    dist[built] = 0.0
    k = int((OPEN / 2 + 2) / RASTER)
    offs = sorted({(a, b) for a in range(-k, k + 1) for b in range(-k, k + 1) if 0 < math.hypot(a, b) <= k},
                  key=lambda o: math.hypot(*o))
    pad = np.pad(built, k)
    todo = np.isinf(dist)
    for a, b in offs:
        hit = pad[k + a:k + a + n, k + b:k + b + n] & todo
        dist[hit] = math.hypot(a, b) * RASTER
        todo &= ~hit
    return dist


def thin(mask):
    """Zhang-Suen thinning: the middle lines of `mask`, one square wide."""
    img = mask.astype(np.uint8)
    while True:
        changed = False
        for step in (0, 1):
            p = np.pad(img, 1)
            p2, p3, p4, p5 = p[:-2, 1:-1], p[:-2, 2:], p[1:-1, 2:], p[2:, 2:]
            p6, p7, p8, p9 = p[2:, 1:-1], p[2:, :-2], p[1:-1, :-2], p[:-2, :-2]
            b = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9
            seq = [p2, p3, p4, p5, p6, p7, p8, p9, p2]
            a = sum(((seq[i] == 0) & (seq[i + 1] == 1)).astype(np.uint8) for i in range(8))
            c1, c2 = (p2 * p4 * p6, p4 * p6 * p8) if step == 0 else (p2 * p4 * p8, p2 * p6 * p8)
            kill = (img == 1) & (b >= 2) & (b <= 6) & (a == 1) & (c1 == 0) & (c2 == 0)
            if kill.any():
                img[kill] = 0
                changed = True
        if not changed:
            return img.astype(bool)


def rdp(pts, tol):
    if len(pts) < 3:
        return pts
    a, b = np.array(pts[0]), np.array(pts[-1])
    ab = b - a
    n = np.hypot(*ab)
    best, idx = -1.0, 0
    for i in range(1, len(pts) - 1):
        p = np.array(pts[i])
        d = abs(ab[0] * (a[1] - p[1]) - ab[1] * (a[0] - p[0])) / n if n > 1e-9 else np.hypot(*(p - a))
        if d > best:
            best, idx = d, i
    if best <= tol:
        return [pts[0], pts[-1]]
    return rdp(pts[:idx + 1], tol)[:-1] + rdp(pts[idx:], tol)


def project(p, a, b):
    ax, az = a
    dx, dz = b[0] - ax, b[1] - az
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / l2))
    q = (ax + dx * t, az + dz * t)
    return q, math.hypot(p[0] - q[0], p[1] - q[1]), t


def great_rect(poly):
    """CityMap._great_rect: the rectangle along the longest wall holding an outline of 6000 m² or more
    that fills 80% of it (the game draws such a mosque as a great courtyard mosque in it), else None."""
    a = area(poly)
    if a < 6000.0:
        return None
    n = len(poly)
    li = max(range(n), key=lambda i: math.dist(poly[i], poly[(i + 1) % n]))
    p, q = poly[li], poly[(li + 1) % n]
    ln = math.dist(p, q)
    ax = ((q[0] - p[0]) / ln, (q[1] - p[1]) / ln)
    ay = (-ax[1], ax[0])
    xs = [v[0] * ax[0] + v[1] * ax[1] for v in poly]
    ys = [v[0] * ay[0] + v[1] * ay[1] for v in poly]
    if a < 0.8 * (max(xs) - min(xs)) * (max(ys) - min(ys)):
        return None
    return ax, ay, [min(xs), min(ys), max(xs), max(ys)]


def fit_great(b, streets):
    """A band mosque the game squares into a great courtyard mosque, squared here and its sides moved
    in off the streets running along it (Al-Hakim's along Al-Muizz Street: squared, it stood on the
    street and the cars parked there). A side moved in below 6000 m² leaves an ordinary mosque."""
    g = great_rect(b["poly"])
    if g is None:
        return
    ax, ay, box = g
    lo = list(box[:2])
    hi = list(box[2:])
    for st in streets:
        if st["kind"] in ("footway", "path", "steps", "pedestrian", "corridor"):
            continue
        pts = st["pts"]
        for a, c in zip(pts, pts[1:]):
            k = max(1, int(math.dist(a, c) / 1.0))
            for j in range(k + 1):
                q = (a[0] + (c[0] - a[0]) * j / k, a[1] + (c[1] - a[1]) * j / k)
                u = q[0] * ax[0] + q[1] * ax[1]
                v = q[0] * ay[0] + q[1] * ay[1]
                m = float(st.get("width", 6.0)) / 2 + 1.0
                if not (lo[0] - m < u < hi[0] + m and lo[1] - m < v < hi[1] + m):
                    continue
                # The nearest side moves in past it.
                d = [u - lo[0], hi[0] - u, v - lo[1], hi[1] - v]
                side = d.index(min(d))
                if side == 0:
                    lo[0] = max(lo[0], u + m)
                elif side == 1:
                    hi[0] = min(hi[0], u - m)
                elif side == 2:
                    lo[1] = max(lo[1], v + m)
                else:
                    hi[1] = min(hi[1], v - m)
    if hi[0] - lo[0] < 10.0 or hi[1] - lo[1] < 10.0:
        return
    # (Its corners on whole decimetres: a ray straight down a minaret's middle, on the diagonal of its
    # cap's two triangles, slipped between them at Al-Muayyad's corners as they were measured.)
    b["poly"] = [[round(ax[0] * x + ay[0] * y, 1), round(ax[1] * x + ay[1] * y, 1)]
                 for x, y in ((lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1]))]


def band_buildings(city, work, fr, big, G):
    """(outline, building or None) for each building near the grown square: OpenStreetMap's import
    (`big`) where there is one, else the footprints (None: made from the outline)."""
    if big is not None:
        for b in big["buildings"]:
            yield b["poly"], b
        return
    with gzip.open(footprint_tile(city, work), "rt", encoding="utf-8") as f:
        for line in f:
            feat = json.loads(line)
            ring = feat["geometry"]["coordinates"][0]
            x0, z0 = fr.xz(ring[0][1], ring[0][0])
            if abs(x0) > G + 200 or abs(z0) > G + 200:
                continue
            yield open_ring([fr.xz(p[1], p[0]) for p in ring]), None


def osm_runs(osm_streets, covered):
    """The pieces of OpenStreetMap's streets not `covered` (the real district's own streets and box,
    past the grown square): each a street of its own with the same width, kind and names, its
    corners the same points (so streets meeting there still meet), cut where it goes in or out."""
    runs = []
    for st in osm_streets:
        pts = st["pts"]
        cur = []

        def flush():
            if len(cur) >= 2 and sum(math.hypot(cur[i + 1][0] - cur[i][0], cur[i + 1][1] - cur[i][1]) for i in range(len(cur) - 1)) >= 8.0:
                runs.append(dict(st, pts=[list(v) for v in cur]))

        cov = covered(pts[0])
        if not cov:
            cur = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            steps = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 2.0))
            for k in range(1, steps + 1):
                q = (a[0] + (b[0] - a[0]) * k / steps, a[1] + (b[1] - a[1]) * k / steps)
                c = covered(q)
                if c != cov:
                    t = (k - 0.5) / steps
                    m = [round(a[0] + (b[0] - a[0]) * t, 2), round(a[1] + (b[1] - a[1]) * t, 2)]
                    if c:
                        cur.append(m)
                        flush()
                        cur = []
                    else:
                        cur = [m]
                    cov = c
            if not cov:
                cur.append(b)
        if not cov:
            flush()
    return runs



RIVER_WATER = ("river", "canal", "oxbow", "riverbank")


def clip_box(poly, half):
    """A polygon cut to the square |x|, |z| <= half (Sutherland-Hodgman), or [] if nothing is left."""
    def cut(pts, inside, meet):
        res = []
        for i, q in enumerate(pts):
            p0 = pts[i - 1]
            if inside(q):
                if not inside(p0):
                    res.append(meet(p0, q))
                res.append(q)
            elif inside(p0):
                res.append(meet(p0, q))
        return res

    def at_x(x):
        return lambda a, b: [x, a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0])]

    def at_z(z):
        return lambda a, b: [a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]), z]

    pts = [list(q) for q in poly]
    for inside, meet in ((lambda q: q[0] <= half, at_x(half)), (lambda q: q[0] >= -half, at_x(-half)),
                         (lambda q: q[1] <= half, at_z(half)), (lambda q: q[1] >= -half, at_z(-half))):
        if not pts:
            return []
        pts = cut(pts, inside, meet)
    return [[round(q[0], 2), round(q[1], 2)] for q in pts] if len(pts) >= 3 else []


def join_rings(chains):
    """Member ways of a multipolygon joined end to end into rings; a chain the extract left open is
    closed with a straight line (its ends lie far off, where the extract stops)."""
    chains = [list(c) for c in chains if len(c) >= 2]
    rings = []
    while chains:
        ring = chains.pop(0)
        grew = True
        while grew and math.dist(ring[0], ring[-1]) > 1.0:
            grew = False
            for i, c in enumerate(chains):
                if math.dist(ring[-1], c[0]) <= 1.0:
                    ring += c[1:]
                elif math.dist(ring[-1], c[-1]) <= 1.0:
                    ring += c[::-1][1:]
                elif math.dist(ring[0], c[-1]) <= 1.0:
                    ring = c[:-1] + ring
                elif math.dist(ring[0], c[0]) <= 1.0:
                    ring = c[::-1][:-1] + ring
                else:
                    continue
                chains.pop(i)
                grew = True
                break
        if math.dist(ring[0], ring[-1]) > 1.0:
            print(f"  river ring left open by the extract, closed across {math.dist(ring[0], ring[-1]):.0f} m")
        rings.append(ring)
    return rings


def trace_regions(mask, G, min_area=200):
    """The outlines (pixel edges, 1 m) of each region of a water mask over the square, holes ignored
    (reported): a river cut to the square, islands taken out where they reach its edge."""
    img = Image.fromarray(mask).copy()
    h, w = mask.shape
    out, label = [], 2
    while True:
        hits = np.argwhere(np.asarray(img) == 255)
        if len(hits) == 0 or label > 250:
            break
        r0, c0 = hits[0]
        ImageDraw.floodfill(img, (int(c0), int(r0)), label)
        reg = np.asarray(img) == label
        label += 1
        if reg.sum() < min_area:
            continue
        def on(c, r):
            return 0 <= r < h and 0 <= c < w and reg[r, c]
        # Walk the pixel edges with the water on the left (y down: left of (dx, dy) is (dy, -dx)).
        x, y, dx, dy = c0 + 1, r0, -1, 0
        start = (x, y, dx, dy)
        pts = []
        while True:
            lx, ly = dy, -dx
            rx, ry = -dy, dx
            al = on(int(math.floor(x + 0.5 * (dx + lx))), int(math.floor(y + 0.5 * (dy + ly))))
            ar = on(int(math.floor(x + 0.5 * (dx + rx))), int(math.floor(y + 0.5 * (dy + ry))))
            if not al:
                dx, dy = lx, ly
                pts.append((x, y))
            elif ar:
                dx, dy = rx, ry
                pts.append((x, y))
            x, y = x + dx, y + dy
            if (x, y, dx, dy) == start or len(pts) > 200000:
                break
        ring = [[float(px) - G, float(py) - G] for px, py in pts]
        ring = rdp(ring + [ring[0]], 1.0)[:-1]
        if len(ring) >= 3:
            # (Started at its shortest side: the game's CityMap._water_ring drops an outline whose
            # closing side is long, the cut of a river at the box, unless both ends sit on its edge.)
            i = min(range(len(ring)), key=lambda k: math.dist(ring[k - 1], ring[k]))
            ring = ring[i:] + ring[:i]
            out.append([[round(q[0], 2), round(q[1], 2)] for q in ring])
    holes = np.asarray(img) == 0
    if holes.any():
        bg = Image.fromarray(np.where(holes, 255, 0).astype(np.uint8)).copy()
        for c, r in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
            if np.asarray(bg)[r, c] == 255:
                ImageDraw.floodfill(bg, (c, r), 1)
        n = int((np.asarray(bg) == 255).sum())
        if n:
            print(f"  {n} m² of land enclosed by the river (an island inside the square) drawn as water")
    return out


def river_water(rel_path, fr, G):
    """The rivers of an OpenStreetMap extract (natural=water multipolygons of a river or canal) cut to the
    grown square: drawn on a 1 m mask (islands taken out) and traced back to outlines. The import
    drops a river whose outline the extract leaves open."""
    rels = json.load(open(rel_path, encoding="utf-8"))["elements"]
    n = int(2 * G)
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    P = lambda q: (q[0] + G, q[1] + G)
    found = 0
    for role in ("outer", "inner"):
        for r in rels:
            t = r.get("tags", {})
            if not (t.get("water") in RIVER_WATER or t.get("waterway") == "riverbank"):
                continue
            chains = [[fr.xz(g["lat"], g["lon"]) for g in m.get("geometry", [])]
                      for m in r["members"] if m.get("type") == "way" and m.get("role", "outer") in ((role,) if role == "inner" else ("outer", ""))]
            for ring in join_rings(chains):
                if len(ring) >= 3:
                    d.polygon([P(q) for q in ring], fill=255 if role == "outer" else 0)
                    found += role == "outer"
    if not found:
        return [], None
    mask = np.asarray(img).copy()
    return trace_regions(mask, G), mask


def main():
    city, work = sys.argv[1], sys.argv[2]
    plan = sys.argv[sys.argv.index("--plan") + 1] if "--plan" in sys.argv else None
    meta = CITIES[city]
    fr = Frame(meta["bbox"])
    src = json.load(open(ROOT / f"data/maps/{city}.json", encoding="utf-8"))
    hw, hh = src["size"][0] / 2, src["size"][1] / 2
    G = GROW_HALF_CITY.get(city, GROW_HALF)
    own = src["buildings"]
    streets = src["streets"]
    own_b = Buckets()
    for i, b in enumerate(own):
        own_b.add(i, b["poly"])
    st_b = Buckets()
    for i, st in enumerate(streets):
        st_b.add(i, st["pts"])
    # The whole grown square imported from OpenStreetMap as the district was (big_import: same
    # middle, so the same metres), where there is an extract: its band is taken as it is.
    big = json.load(open(sys.argv[sys.argv.index("--osm") + 1], encoding="utf-8")) if "--osm" in sys.argv else None

    # The footprints (or OpenStreetMap's buildings and footprints) in the band round the real district.
    new = []
    skipped = 0
    for poly, b in band_buildings(city, work, fr, big, G):
        if len(poly) < 3 or area(poly) < 12.0:
            continue
        if any(abs(p[0]) > G - 2.0 or abs(p[1]) > G - 2.0 for p in poly):
            continue
        c = centre(poly)
        if abs(c[0]) < hw and abs(c[1]) < hh:
            continue
        near = own_b.near(poly, 2.0)
        if any(point_in(c, own[i]["poly"]) or any(point_in(p, own[i]["poly"]) for p in poly)
               or any(point_in(q, poly) for q in own[i]["poly"]) for i in near):
            skipped += 1
            continue
        if crossed_by_street(poly, [streets[i] for i in st_b.near(poly, 20.0)]):
            skipped += 1
            continue
        if b is None:
            lv, h = levels_for({}, "house", meta["levels"], area(poly))
            b = {"poly": poly, "levels": lv, "height": round(h, 1), "kind": "house", "name": "", "name_ar": "", "src": "ms"}
        new.append(b)

    # The open ground between all the buildings, in RASTER m squares (rows: z, columns: x).
    n = int(round(2 * G / RASTER))
    to_px = lambda p: ((p[0] + G) / RASTER, (p[1] + G) / RASTER)
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    for b in own + new:
        d.polygon([to_px(p) for p in b["poly"]], fill=255)
    built = np.array(im) > 0
    # The real streets' own ground (and a little round it): no second street along them.
    im2 = Image.new("L", (n, n), 0)
    d2 = ImageDraw.Draw(im2)
    for st in streets:
        w = max(float(st.get("width", 6.0)), 4.0) + 4.0
        d2.line([to_px(p) for p in st["pts"]], fill=255, width=max(1, int(round(w / RASTER))))
    on_real = np.array(im2) > 0
    xs = -G + (np.arange(n) + 0.5) * RASTER
    inside = (np.abs(xs)[None, :] < hw - 1.0) & (np.abs(xs)[:, None] < hh - 1.0)
    dist = distance(built)
    free = ~built
    edge = (np.abs(xs)[None, :] > G - 10.0) | (np.abs(xs)[:, None] > G - 10.0)
    if big is None:
        skel = thin(free) & ~inside & ~on_real & ~edge & (dist >= MIN_GAP / 2) & (dist <= OPEN / 2)
    else:
        skel = np.zeros_like(free)

    # The middle lines as a graph: nodes where they end or meet (touching ones as one), edges
    # along them.
    pts = set(zip(*np.nonzero(skel)))
    nb = lambda q: [(q[0] + a, q[1] + b) for a in (-1, 0, 1) for b in (-1, 0, 1) if (a or b) and (q[0] + a, q[1] + b) in pts]
    deg = {q: len(nb(q)) for q in pts}
    nodes = {q for q in pts if deg[q] != 2}
    label = {}
    for q in nodes:
        if q in label:
            continue
        stack = [q]
        label[q] = q
        while stack:
            r = stack.pop()
            for s in nb(r):
                if s in nodes and s not in label:
                    label[s] = q
                    stack.append(s)
    seen = set()
    edges = []
    for q in nodes:
        for s in nb(q):
            if s in nodes or (q, s) in seen:
                continue
            path = [q, s]
            seen.add((q, s))
            prev, cur = q, s
            while cur not in nodes:
                nxt = [t for t in nb(cur) if t != prev and t not in path[-3:]]
                if not nxt:
                    break
                prev, cur = cur, nxt[0]
                seen.add((prev, cur))
                path.append(cur)
            seen.add((path[-1], path[-2]))
            if path[-1] in nodes and label[path[-1]] == label[q] and len(path) < 4:
                continue
            edges.append(path)
    # Loops with no node (a ring round a block): start anywhere.
    on_edge = {q for e in edges for q in e}
    for q in pts:
        if q in on_edge or q in nodes:
            continue
        path = [q]
        on_edge.add(q)
        prev, cur = None, q
        while True:
            nxt = [t for t in nb(cur) if t != prev and t not in on_edge]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            on_edge.add(cur)
            path.append(cur)
        if len(path) > 3:
            path.append(q)
            edges.append(path)

    world = lambda q: (round(-G + (q[1] + 0.5) * RASTER, 2), round(-G + (q[0] + 0.5) * RASTER, 2))
    key = lambda q: label.get(q, q)

    # Each node (squares touching as one) at its middle, so the streets meeting there share a point.
    groups = {}
    for q in nodes:
        groups.setdefault(label[q], []).append(q)
    node_at = {k: world((sum(q[0] for q in m) / len(m), sum(q[1] for q in m) / len(m))) for k, m in groups.items()}

    # The edges in metres, with the gap they run in.
    lines = []
    for e in edges:
        w = float(np.median([dist[q] for q in e])) * 2.0
        p = [world(q) for q in e]
        if key(e[0]) in node_at:
            p[0] = node_at[key(e[0])]
        if key(e[-1]) in node_at:
            p[-1] = node_at[key(e[-1])]
        length = sum(math.hypot(p[i + 1][0] - p[i][0], p[i + 1][1] - p[i][1]) for i in range(len(p) - 1))
        lines.append({"a": key(e[0]), "b": key(e[-1]), "pts": p, "gap": w, "len": length})

    def border(pt):
        return abs(pt[0]) > G - 14.0 or abs(pt[1]) > G - 14.0

    def nearest_street(pt):
        best = None
        for i in st_b.near([pt], JOIN):
            sp = streets[i]["pts"]
            for j in range(len(sp) - 1):
                q, dd, _ = project(pt, sp[j], sp[j + 1])
                if dd < JOIN and (best is None or dd < best[1]):
                    best = (q, dd, i)
        return best

    def clear_line(a, b):
        steps_ = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / RASTER) + 1)
        for k in range(steps_ + 1):
            x = a[0] + (b[0] - a[0]) * k / steps_
            z = a[1] + (b[1] - a[1]) * k / steps_
            i, j = int((x + G) / RASTER), int((z + G) / RASTER)
            if 0 <= i < n and 0 <= j < n and built[j, i]:
                return False
        return True

    # Spurs (a short dead end into a yard or a gap between two houses) off, three times over; an end
    # near a real street or the grown box's edge is no spur.
    for _ in range(3):
        count = {}
        for ln in lines:
            count[ln["a"]] = count.get(ln["a"], 0) + 1
            count[ln["b"]] = count.get(ln["b"], 0) + 1
        keep = []
        for ln in lines:
            ends = [(ln["a"], ln["pts"][0]), (ln["b"], ln["pts"][-1])]
            dead = [p for k, p in ends if count.get(k, 0) == 1 and not border(p) and nearest_street(p) is None]
            if dead and ln["len"] < SPUR:
                continue
            keep.append(ln)
        lines = keep

    # Chains through two-way nodes joined into one street each.
    by_node = {}
    for i, ln in enumerate(lines):
        by_node.setdefault(ln["a"], []).append(i)
        by_node.setdefault(ln["b"], []).append(i)
    used = set()
    chains = []
    for i, ln in enumerate(lines):
        if i in used:
            continue
        used.add(i)
        pts_ = list(ln["pts"])
        gaps = [ln["gap"]] * len(ln["pts"])
        for end in ("b", "a"):
            k = ln[end]
            while len(by_node.get(k, [])) == 2:
                j = [t for t in by_node[k] if t not in used]
                if not j:
                    break
                j = j[0]
                used.add(j)
                o = lines[j]
                seg = o["pts"] if o["a"] == k else list(reversed(o["pts"]))
                k = o["b"] if o["a"] == k else o["a"]
                if end == "b":
                    pts_ += seg[1:]
                    gaps += [o["gap"]] * (len(seg) - 1)
                else:
                    pts_ = list(reversed(seg))[:-1] + pts_
                    gaps = [o["gap"]] * (len(seg) - 1) + gaps
        chains.append((pts_, float(np.median(gaps))))

    # As streets: simplified, as wide as their gap (a margin off each side), joined to the real ones.
    corners = {}
    new_streets = []
    items = [{"pts": p, "gap": gap} for p, gap in chains]
    if big is not None:
        def covered(q):
            i, j = int((q[0] + G) / RASTER), int((q[1] + G) / RASTER)
            return (abs(q[0]) > G - 3.0 or abs(q[1]) > G - 3.0 or (abs(q[0]) < hw - 1.0 and abs(q[1]) < hh - 1.0)
                    or not (0 <= i < n and 0 <= j < n) or bool(on_real[j, i]))
        items += osm_runs(big["streets"], covered)
    for it in items:
        p, gap = it["pts"], it.get("gap", 0.0)
        if "width" not in it:
            p = rdp(p, 3.0)
        length = sum(math.hypot(p[i + 1][0] - p[i][0], p[i + 1][1] - p[i][1]) for i in range(len(p) - 1))
        if length < 8.0:
            continue
        for end in (0, -1):
            hit = nearest_street(p[end])
            if hit and hit[1] > 0.5 and clear_line(p[end], hit[0]):
                q, _, i = hit
                cur = corners.get(i, [list(v) for v in streets[i]["pts"]])
                best = None
                for j in range(len(cur) - 1):
                    qq, dd, t = project(q, cur[j], cur[j + 1])
                    if best is None or dd < best[1]:
                        best = (qq, dd, j, t)
                qq, _, j, t = best
                if math.hypot(qq[0] - cur[j][0], qq[1] - cur[j][1]) < 1.0:
                    qq = tuple(cur[j])
                elif math.hypot(qq[0] - cur[j + 1][0], qq[1] - cur[j + 1][1]) < 1.0:
                    qq = tuple(cur[j + 1])
                else:
                    cur.insert(j + 1, [round(qq[0], 2), round(qq[1], 2)])
                corners[i] = cur
                qq = (round(qq[0], 2), round(qq[1], 2))
                p = [qq] + p if end == 0 else p + [qq]
        if "width" in it:
            new_streets.append({"pts": [list(v) for v in p], "width": it["width"], "kind": it["kind"],
                                "name": it.get("name", ""), "name_ar": it.get("name_ar", "")})
            continue
        width = round(max(3.0, min(10.0, gap - 1.5)), 1)
        kind = "tertiary" if width >= 10.0 else ("residential" if width >= 6.0 else "living_street")
        new_streets.append({"pts": [list(v) for v in p], "width": width, "kind": kind, "name": "", "name_ar": ""})

    # Only the streets that reach the real ones, or a network of their own of some length: a lane
    # cut off in a yard goes.
    parent = {}

    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    snap = lambda v: (round(v[0]), round(v[1]))
    for i, st in enumerate(new_streets):
        for v in st["pts"]:
            parent[find(("s", i))] = find(snap(v))
    reach = {}
    for i, st in enumerate(new_streets):
        r = find(("s", i))
        length = sum(math.hypot(st["pts"][k + 1][0] - st["pts"][k][0], st["pts"][k + 1][1] - st["pts"][k][1]) for k in range(len(st["pts"]) - 1))
        reach.setdefault(r, [0.0, False])
        reach[r][0] += length
    real_pts = {snap(v) for c in corners.values() for v in c}
    for i, st in enumerate(new_streets):
        if any(snap(v) in real_pts for v in st["pts"]):
            reach[find(("s", i))][1] = True
    new_streets = [st for i, st in enumerate(new_streets)
                   if reach[find(("s", i))][1] or reach[find(("s", i))][0] > 250.0]

    # The new buildings a new street runs through go (a footprint over a lane).
    nst_b = Buckets()
    for i, st in enumerate(new_streets):
        nst_b.add(i, st["pts"])
    before = len(new)
    new = [b for b in new if not crossed_by_street(b["poly"], [new_streets[i] for i in nst_b.near(b["poly"], 10.0)])]
    # And those standing on a new road's own width (the cars parked along it stood in them).
    rim = Image.new("L", (n, n), 0)
    rd = ImageDraw.Draw(rim)
    for st in new_streets:
        if st["kind"] in ("motorway", "trunk", "primary", "secondary"):
            rd.line([to_px(p) for p in st["pts"]], fill=255, width=max(1, int(round((float(st["width"]) + 0.5) / RASTER))))
    road = np.array(rim) > 0

    def on_road(poly):
        for a, c in zip(poly, poly[1:] + poly[:1]):
            for t in (0.0, 0.25, 0.5, 0.75):
                i = int((a[0] + (c[0] - a[0]) * t + G) / RASTER)
                j = int((a[1] + (c[1] - a[1]) * t + G) / RASTER)
                if 0 <= i < n and 0 <= j < n and road[j, i]:
                    return True
        return False

    new = [b for b in new if b["kind"] in ("mosque", "worship") or not on_road(b["poly"])]
    crossed = before - len(new)

    # A mosque in each MOSQUE_EVERY m square of the band that has none.
    have = set()
    for b in own + [b for b in new if b["kind"] in ("mosque", "worship")]:
        if b["kind"] in ("mosque", "worship"):
            c = centre(b["poly"])
            have.add((math.floor(c[0] / MOSQUE_EVERY), math.floor(c[1] / MOSQUE_EVERY)))
    best = {}
    for i, b in enumerate(new):
        a = area(b["poly"])
        if not 180.0 <= a <= 900.0:
            continue
        c = centre(b["poly"])
        cell = (math.floor(c[0] / MOSQUE_EVERY), math.floor(c[1] / MOSQUE_EVERY))
        if cell in have or b["kind"] != "house":
            continue
        if not nst_b.near(b["poly"], 12.0) and not st_b.near(b["poly"], 12.0):
            continue
        mid = ((cell[0] + 0.5) * MOSQUE_EVERY, (cell[1] + 0.5) * MOSQUE_EVERY)
        dd = math.hypot(c[0] - mid[0], c[1] - mid[1])
        if cell not in best or dd < best[cell][0]:
            best[cell] = (dd, i)
    for _, i in best.values():
        new[i]["kind"] = "mosque"
        new[i]["levels"] = 1
        new[i]["height"] = 9.0
    # The great courtyard mosques (Al-Hakim, Al-Muayyad) off the streets, and the walks and
    # buildings left in them out.
    for b in new:
        if b["kind"] == "mosque" and great_rect(b["poly"]):
            fit_great(b, streets + new_streets)
            if b["name"] in SMALL_GREAT and great_rect(b["poly"]):
                # Drawn as an ordinary mosque, just under the great one's 6000 m²: see SMALL_GREAT.
                c = centre(b["poly"])
                k = math.sqrt(5950.0 / area(b["poly"]))
                b["poly"] = [[round(c[0] + (x - c[0]) * k, 1), round(c[1] + (z - c[1]) * k, 1)] for x, z in b["poly"]]
            r = b["poly"]
            new_streets = [st for st in new_streets if not crossed_by_street(r, [st])]
            new = [o for o in new if o is b or not (point_in(centre(o["poly"]), r) or any(point_in(v, r) for v in o["poly"]))]

    out = {"seed": "osm" if big else "footprints", "size": [2 * G, 2 * G], "focus": FOCUS[city],
           "streets": new_streets, "buildings": new,
           "street_corners": {str(k): v for k, v in sorted(corners.items())}}
    if big is not None:
        # The river's water and the parks, gardens and squares' ground in the band (none the
        # district already has).
        # (Only those wholly in the grown square: the import keeps whatever touches its extract, out
        # to Al-Azhar Park 3 km off, and grass grown over all of it ran a phone out of memory.)
        # (Each cut to the grown square, and only where its centre lies outside the district: a
        # river crossing the square's edge was dropped whole before, the Nile at Downtown and Khartoum.)
        def mine(items):
            kept = []
            for it in items:
                poly = clip_box(it["poly"], G)
                if poly and area(poly) >= 20.0 and not (abs(centre(poly)[0]) < hw and abs(centre(poly)[1]) < hh):
                    kept.append(dict(it, poly=poly))
            return kept

        water = mine(big.get("water", []))
        if "--water-rel" in sys.argv:
            rivers, rmask = river_water(sys.argv[sys.argv.index("--water-rel") + 1], fr, G)
            if rivers:
                inside = lambda q: rmask[min(int(2 * G) - 1, max(0, int(q[1] + G))), min(int(2 * G) - 1, max(0, int(q[0] + G)))] > 0
                water = [w for w in water if not inside(centre(w["poly"]))] + [{"poly": r} for r in rivers]
                print(f"{city}: river {sum(area(r) for r in rivers) / 1e4:.1f} ha in {len(rivers)} pieces")
        out["water"] = water
        out["grounds"] = mine(big.get("grounds", []))
        print(f"{city}: {len(out['water'])} water, {len(out['grounds'])} grounds from OpenStreetMap")
    path = ROOT / f"data/maps_grow/{city}.json"
    path.parent.mkdir(exist_ok=True)
    json.dump(out, open(path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print(f"{city}: {len(new)} footprints added ({skipped} over the real map's buildings or streets, {crossed} under a new street), "
          f"{len(new_streets)} streets, {len(corners)} real streets joined, {len(best)} mosques, size {out['size']} m -> {path}")

    if plan:
        s = 0.5
        pim = Image.new("RGB", (int(2 * G * s), int(2 * G * s)), (238, 232, 216))
        pd = ImageDraw.Draw(pim)
        P = lambda q: ((q[0] + G) * s, (q[1] + G) * s)
        for b in own:
            pd.polygon([P(q) for q in b["poly"]], fill=(120, 100, 90))
        for b in new:
            pd.polygon([P(q) for q in b["poly"]], fill=(40, 120, 40) if b["kind"] == "mosque" else (150, 135, 110))
        for st in streets:
            pd.line([P(q) for q in (corners.get(streets.index(st)) or st["pts"])], fill=(190, 50, 50), width=1)
        for st in new_streets:
            pd.line([P(q) for q in st["pts"]], fill=(40, 70, 200), width=max(1, int(st["width"] * s)))
        pd.rectangle([P((-hw, -hh)), P((hw, hh))], outline=(0, 0, 0))
        pim.save(plan)


if __name__ == "__main__":
    main()
