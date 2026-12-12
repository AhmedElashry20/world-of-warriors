"""The real ground round the Gulf districts, for tools/maps/gulf_grow.py: Microsoft's building
footprints past the imported district, the water (Dubai Creek, its mouth and the Gulf) worked out
from where nothing stands, and streets traced along the gaps between the footprints.

The footprints come from one tile of the Microsoft Global ML Building Footprints (ODbL 1.0,
UnitedArabEmirates quadkey 123023130). They are cut to each city's ground once and kept in
tools/maps/footprints/<city>.json (local metres of the district's frame), so the grow needs no
download:

    python3 -I tools/maps/gulf_grow.py dubai --tile tile.csv.gz

The tile gives no heights: levels are chosen from each footprint's size.
"""
import gzip
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree
from skimage.measure import find_contours
from skimage.morphology import skeletonize

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_city import CITIES as IMPORTS  # noqa: E402

FP_DIR = ROOT / "tools/maps/footprints"
MARGIN = 300.0          # ground kept past the grown city (water reaches it)
FP_MARGIN = 1000.0      # footprints kept past it (the ring of the city round it, seen from the air)
RING = 700.0            # how far past the grown city the footprints stand in for the skyline's blocks
BOAT = 200.0            # footprints smaller than this may be boats (left out when finding the water)
WATER_CORE = 55.0       # metres clear of anything for the middle of the water
WATER_BACK = 52.0       # and grown back that far towards the banks
BANK = 4.0              # kept dry next to a building or a street
DENSE = 0.10            # share of the ground built round a point (r 60 m) where the footprints hold
# Where the water is, in each city's frame (the creek, its mouth by Infinity Bridge, the Gulf).
SEEDS = {"dubai": [(-730, -646), (663, -219)], "deira": [(-665, -541), (651, 816), (870, -925)]}


# Al Shindagha, the strip between the creek's mouth and the Gulf: its old houses are mostly
# missing from the footprints, so its land is drawn by hand (Deira's frame, m; 45 m each side of
# these lines), down to Al Ghubaiba where the footprints hold again.
SHINDAGHA = [[(-740, 70), (-830, 95), (-920, 150), (-1000, 230), (-1070, 320), (-1120, 420), (-1150, 520),
              (-1120, 600), (-1080, 680), (-1070, 760), (-1070, 840)],
             [(-1150, 520), (-1230, 560), (-1330, 610)]]

# The creek where it narrows between Al Ras and Bur Dubai (~110 m): narrower than the open water's
# middle needs, so drawn as open water by hand (Deira's frame, 35 m each side), off the banks.
NECK = [(-1000, 700), (-800, 705), (-600, 712), (-400, 705), (-250, 690)]


def frame(city):
    s, w, n, e = IMPORTS[city]["bbox"]
    lat0, lon0 = (s + n) / 2, (w + e) / 2
    return lat0, lon0, 111320.0 * math.cos(math.radians(lat0)), 110540.0


def offset(city, other):
    """Where `other`'s origin lies in `city`'s frame."""
    lat0, lon0, kx, kz = frame(city)
    la, lo, _, _ = frame(other)
    return (lo - lon0) * kx, -(la - lat0) * kz


def extract(city, half, tile):
    """Cuts the tile to the city's ground (half + FP_MARGIN) into tools/maps/footprints/<city>.json."""
    lat0, lon0, kx, kz = frame(city)
    wx, wz = half[0] + FP_MARGIN, half[1] + FP_MARGIN
    polys = []
    with gzip.open(tile, "rt") as f:
        for line in f:
            d = json.loads(line)
            if d["geometry"]["type"] != "Polygon":
                continue
            ring = d["geometry"]["coordinates"][0]
            pts = [((lon - lon0) * kx, -(lat - lat0) * kz) for lon, lat in ring]
            cx = sum(p[0] for p in pts) / len(pts)
            cz = sum(p[1] for p in pts) / len(pts)
            if abs(cx) > wx or abs(cz) > wz:
                continue
            g = Polygon(pts).buffer(0).simplify(0.6)
            if g.is_empty or g.geom_type != "Polygon" or g.area < 12:
                continue
            polys.append([[round(x, 1), round(z, 1)] for x, z in list(g.exterior.coords)[:-1]])
    FP_DIR.mkdir(parents=True, exist_ok=True)
    out = {"source": "Microsoft Global ML Building Footprints (2026-02-03 release), ODbL 1.0, "
                     "UnitedArabEmirates quadkey 123023130", "frame": city, "polys": polys}
    path = FP_DIR / f"{city}.json"
    path.write_text(json.dumps(out, separators=(",", ":")))
    print(f"{city}: {len(polys)} footprints -> {path.relative_to(ROOT)} {path.stat().st_size // 1024} KB")


def footprints(city):
    path = FP_DIR / f"{city}.json"
    if not path.exists():
        raise SystemExit(f"no {path.relative_to(ROOT)}: run with --tile <Microsoft tile .csv.gz> once")
    return [Polygon(p) for p in json.loads(path.read_text())["polys"]]


class Raster:
    """The ground at `cell` m over the city plus MARGIN."""

    def __init__(self, half, cell):
        self.cell = cell
        self.wx, self.wz = half[0] + MARGIN, half[1] + MARGIN
        self.w, self.h = int(2 * self.wx / cell), int(2 * self.wz / cell)

    def px(self, p):
        return ((p[0] + self.wx) / self.cell, (p[1] + self.wz) / self.cell)

    def world(self, col, row):
        return (col * self.cell - self.wx, row * self.cell - self.wz)

    def canvas(self):
        img = Image.new("L", (self.w, self.h), 0)
        return img, ImageDraw.Draw(img)

    def draw_poly(self, d, pts):
        d.polygon([self.px(p) for p in pts], fill=255)

    def draw_line(self, d, pts, width):
        d.line([self.px(p) for p in pts], fill=255, width=max(1, int(round(width / self.cell))))


def other_of(city):
    return "deira" if city == "dubai" else "dubai"


def imported(city, other):
    """`other`'s imported buildings and streets in `city`'s frame."""
    ox, oz = offset(city, other)
    d = json.loads((ROOT / f"data/maps/{other}.json").read_text())
    bld = [dict(b, poly=[(p[0] + ox, p[1] + oz) for p in b["poly"]]) for b in d["buildings"] if len(b["poly"]) >= 3]
    st = [dict(s, pts=[(p[0] + ox, p[1] + oz) for p in s["pts"]]) for s in d["streets"]]
    return bld, st


def real_ground(city):
    """Both Gulf districts' imported buildings (rings) and streets in `city`'s frame (they overlap)."""
    bld, st = [], []
    for other in ("dubai", "deira"):
        b, s = imported(city, other)
        bld += [x["poly"] for x in b]
        st += s
    return bld, st


def neighbour(city, half, rb, wet, rng, looks):
    """The other district's imported buildings and streets that fall inside this city (Deira
    across the creek from Al Fahidi, and the other way round), as grown ones."""
    bld, st = imported(city, other_of(city))
    inner = box(rb[0] - 2, rb[1] - 2, rb[2] + 2, rb[3] + 2)
    keep = box(-half[0] + 12, -half[1] + 12, half[0] - 12, half[1] - 12)
    water_u = unary_union(wet).buffer(2)
    out = []
    for b in bld:
        g = Polygon(b["poly"]).buffer(0)
        if g.is_empty or not keep.contains(g) or g.intersects(inner) or g.intersects(water_u):
            continue
        lv = int(b.get("levels", 2) or 2)
        kind = "mosque" if b["kind"] in ("mosque", "worship") else "house"
        gulf = "mosque" if kind == "mosque" else ("coral" if lv <= 2 else ("tower" if lv >= 12 else "block"))
        nb = {"poly": [[round(x, 2), round(z, 2)] for x, z in b["poly"]], "levels": lv, "height": b.get("height", 3.3 * lv + 0.9),
              "kind": kind, "name": "", "name_ar": "", "src": "gen", "gulf": gulf, "fp": 2}
        if gulf in looks:
            nb["look"] = rng.choice(looks[gulf])
        out.append(nb)
    streets = []
    for s in st:
        if len(s["pts"]) < 2:
            continue
        g = LineString(s["pts"]).intersection(keep).difference(inner)
        for part in (list(g.geoms) if hasattr(g, "geoms") else [g]):
            if part.geom_type != "LineString" or part.length < 10:
                continue
            streets.append({"pts": [[round(x, 2), round(z, 2)] for x, z in part.coords], "width": s["width"], "kind": s["kind"],
                            "name": s.get("name", ""), "name_ar": s.get("name_ar", ""), "src": "gen"})
    return out, streets


def shindagha(city):
    ox, oz = offset(city, "deira")
    return unary_union([LineString([(x + ox, z + oz) for x, z in ln]).buffer(45.0) for ln in SHINDAGHA])


def water(city, half, fps):
    """Where nothing stands for WATER_CORE metres and the seeds lie, grown back to the banks."""
    # (Out to the far ring round the box, where the footprints' boxes stand: the creek went on
    # only 300 m past the box and ended in a straight line of sand from the plane.)
    r = Raster((half[0] + RING - MARGIN, half[1] + RING - MARGIN), 2.0)
    img, d = r.canvas()
    for g in shindagha(city).geoms if hasattr(shindagha(city), "geoms") else [shindagha(city)]:
        r.draw_poly(d, list(g.exterior.coords))
    for g in fps:
        if g.area >= BOAT:
            r.draw_poly(d, list(g.exterior.coords))
    bld, st = real_ground(city)
    for b in bld:
        r.draw_poly(d, b)
    for s in st:
        # (Footways too: a promenade along the bank is land, and water drawn over it showed
        # its path as a white line across the creek.)
        if "Bridge" in s["name"]:
            continue
        r.draw_line(d, s["pts"], s["width"] + 6.0)
    land = np.asarray(img) > 0
    dist = ndimage.distance_transform_edt(~land) * r.cell
    lab, _ = ndimage.label(dist > WATER_CORE)
    # (Each seed takes the open water nearest it, within 150 m.)
    gap, (ri, ci) = ndimage.distance_transform_edt(lab == 0, return_indices=True)
    keep = set()
    for sx, sz in SEEDS[city]:
        c, w = (int(v) for v in r.px((sx, sz)))
        if gap[w, c] * r.cell > 150:
            raise SystemExit(f"{city}: no open water near the seed {sx, sz}")
        keep.add(lab[ri[w, c], ci[w, c]])
    core = np.isin(lab, list(keep))
    ox, oz = offset(city, "deira")
    img2, d2 = r.canvas()
    r.draw_line(d2, [(x + ox, z + oz) for x, z in NECK], 70.0)
    core |= (np.asarray(img2) > 0) & (dist > BANK)
    wet = (ndimage.distance_transform_edt(~core) * r.cell < WATER_BACK) & (dist > BANK)
    wet = ndimage.binary_fill_holes(wet)
    wet = ndimage.binary_opening(wet, iterations=2)
    polys = []
    for c in find_contours(np.pad(wet, 1).astype(float), 0.5):
        pts = [r.world(col - 1, row - 1) for row, col in c]
        if len(pts) < 4:
            continue
        g = Polygon(pts).buffer(0)
        if g.area > 20000:
            polys.append(g)
    # (Contours of the holes come back too: a piece inside another is a hole, cut from it.)
    polys.sort(key=lambda g: -g.area)
    out = []
    for g in polys:
        holes = [h for h in out if h.contains(g.representative_point())]
        if holes:
            idx = out.index(holes[0])
            out[idx] = out[idx].difference(g)
        else:
            out.append(g)
    win = box(-r.wx, -r.wz, r.wx, r.wz)
    res = []
    for g in out:
        g = g.intersection(win).simplify(3.0)
        for p in (list(g.geoms) if hasattr(g, "geoms") else [g]):
            if p.geom_type == "Polygon" and p.area > 20000 and p.intersects(box(-half[0], -half[1], half[0], half[1])):
                res.append(Polygon(p.exterior))
    return res


def levels_for(a, edge, towers, rng):
    """Floors from the footprint's size: sheds and old houses, the 1970s-90s blocks, the towers."""
    if a < 90:
        return rng.choice([1, 1, 2])
    if a < 300:
        return rng.choice([2, 3, 3, 4])
    if a < 900:
        return rng.choice([3, 4, 5, 5, 6, 7])
    if a > 2500:
        return rng.choice([3, 4, 4, 5, 6])   # malls, stores and courtyard blocks, not towers
    if edge < towers and a > 700 and rng.random() < 0.45:
        return rng.choice([12, 14, 16, 20, 24, 28])
    return rng.choice([5, 6, 7, 8, 9, 10])


def buildings(city, half, fps, data, rb, wet, rng, towers, height_of, looks, near):
    """The footprints past the imported district: off the water, the imported buildings (this
    district's and `near`, the other's) and the district's box, and inside the grown city."""
    real = STRtree([Polygon(b["poly"]).buffer(0) for b in data["buildings"] + near if len(b["poly"]) >= 3])
    water_u = unary_union(wet)
    inner = box(rb[0] - 2, rb[1] - 2, rb[2] + 2, rb[3] + 2)
    out = []
    for g in fps:
        if g.area < 20:
            continue
        xs = [p[0] for p in g.exterior.coords]
        zs = [p[1] for p in g.exterior.coords]
        if min(xs) < -half[0] + 12 or max(xs) > half[0] - 12 or min(zs) < -half[1] + 12 or max(zs) > half[1] - 12:
            continue
        if g.intersects(inner) or g.intersects(water_u.buffer(3)):
            continue
        if any(g.intersects(real.geometries[i]) for i in real.query(g)):
            continue
        c = g.centroid
        edge = min(half[0] - abs(c.x), half[1] - abs(c.y))
        lv = levels_for(g.area, edge, towers, rng)
        kind = "tower" if lv >= 12 else "block"
        poly = [[round(x, 2), round(z, 2)] for x, z in list(g.exterior.coords)[:-1]]
        if Polygon(poly).exterior.is_ccw:
            poly = poly[::-1]
        out.append({"poly": poly, "levels": lv, "height": height_of(kind, lv), "kind": "house", "name": "",
                    "name_ar": "", "src": "gen", "gulf": kind, "fp": 1, "look": rng.choice(looks[kind])})
    return out


def density(half, polys, cell=4.0, radius=60.0):
    """The share of the ground built round each point (a 2*radius square), at `cell` m."""
    r = Raster(half, cell)
    img, d = r.canvas()
    for p in polys:
        r.draw_poly(d, p)
    a = (np.asarray(img) > 0).astype(float)
    return r, ndimage.uniform_filter(a, size=int(2 * radius / cell))


def dense_at(dens, p):
    r, a = dens
    c, w = r.px(p)
    c, w = int(c), int(w)
    if 0 <= w < a.shape[0] and 0 <= c < a.shape[1]:
        return a[w, c] >= DENSE
    return False


def gap_streets(half, built, wet, rb, real_streets, dens, near_streets=()):
    """Streets along the middle of the gaps between the footprints (where they hold), each as wide
    as its gap lets it be."""
    r = Raster(half, 1.0)
    img, d = r.canvas()
    for b in built:
        r.draw_poly(d, b["poly"])
    for g in wet:
        r.draw_poly(d, list(g.exterior.coords))
    taken = np.asarray(img) > 0
    dist = ndimage.distance_transform_edt(~taken)
    img2, d2 = r.canvas()
    for st in near_streets:
        r.draw_line(d2, st["pts"], float(st["width"]) + 24.0)
    have = np.asarray(img2) > 0
    rows, cols = np.mgrid[0:r.h, 0:r.w]
    wx = cols * r.cell - r.wx
    wz = rows * r.cell - r.wz
    dr, da = dens
    dense = da[np.clip(((wz + dr.wz) / dr.cell).astype(int), 0, da.shape[0] - 1),
               np.clip(((wx + dr.wx) / dr.cell).astype(int), 0, da.shape[1] - 1)] >= DENSE
    ok = (~taken) & (~have) & (dist >= 3.5) & (dist <= 22) & dense
    ok &= (np.abs(wx) < half[0] - 10) & (np.abs(wz) < half[1] - 10)
    ok &= ~((wx > rb[0] - 6) & (wx < rb[2] + 6) & (wz > rb[1] - 6) & (wz < rb[3] + 6))
    sk = skeletonize(ok)
    lines = trace(sk)
    out = []
    for ln in lines:
        pts = [(c * r.cell - r.wx, w * r.cell - r.wz) for w, c in ln]
        g = LineString(pts)
        if g.length < 18:
            continue
        ds = [dist[w, c] for w, c in ln]
        width = float(np.clip(2 * np.percentile(ds, 20) - 3.0, 5.0, 16.0))
        g = g.simplify(1.5)
        out.append({"pts": [[round(x, 2), round(z, 2)] for x, z in g.coords], "width": round(width, 1),
                    "kind": "secondary" if width >= 12 else "residential", "name": "", "name_ar": "", "src": "gen"})
    tie_to_real(out, real_streets, rb)
    return out


NB = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def trace(sk):
    """The skeleton as runs of pixels between its ends and crossings, short spurs dropped."""
    pix = set(zip(*np.nonzero(sk)))

    def nbrs(p):
        return [(p[0] + a, p[1] + b) for a, b in NB if (p[0] + a, p[1] + b) in pix]

    for _ in range(3):
        deg = {p: len(nbrs(p)) for p in pix}
        ends = [p for p, k in deg.items() if k == 1]
        for e in ends:
            run = [e]
            cur, prev = e, None
            while True:
                nx = [q for q in nbrs(cur) if q != prev and q not in run]
                if len(nx) != 1 or deg.get(nx[0], 0) > 2:
                    break
                prev, cur = cur, nx[0]
                run.append(cur)
                if len(run) > 20:
                    break
            if len(run) <= 20:
                for q in run:
                    pix.discard(q)
    deg = {p: len(nbrs(p)) for p in pix}
    nodes = {p for p, k in deg.items() if k != 2}
    seen = set()
    runs = []
    for n in nodes:
        for q in nbrs(n):
            if (n, q) in seen:
                continue
            run = [n, q]
            seen.add((n, q))
            prev, cur = n, q
            while cur not in nodes:
                nx = [s for s in nbrs(cur) if s != prev and s not in run[-3:]]
                if not nx:
                    break
                prev, cur = cur, nx[0]
                run.append(cur)
            seen.add((run[-1], run[-2]))
            runs.append(run)
    # Loops with no crossing on them.
    rest = pix - set(p for r in runs for p in r)
    while rest:
        s = rest.pop()
        run = [s]
        cur = s
        while True:
            nx = [q for q in nbrs(cur) if q in rest]
            if not nx:
                break
            cur = nx[0]
            rest.discard(cur)
            run.append(cur)
        if len(run) > 10:
            runs.append(run)
    return runs


def tie_to_real(streets, real_streets, rb):
    """A gap street ending near the district's box runs on to the nearest imported street."""
    rl = [LineString(s["pts"]) for s in real_streets if len(s["pts"]) >= 2 and s["kind"] not in ("footway", "path", "steps")]
    if not rl:
        return
    tree = STRtree(rl)
    near = box(rb[0] - 20, rb[1] - 20, rb[2] + 20, rb[3] + 20)
    for s in streets:
        for i in (0, -1):
            p = Point(s["pts"][i])
            if not near.contains(p):
                continue
            j = tree.nearest(p)
            q = rl[j].interpolate(rl[j].project(p))
            if p.distance(q) < 28:
                pt = [round(q.x, 2), round(q.y, 2)]
                if i == 0:
                    s["pts"].insert(0, pt)
                else:
                    s["pts"].append(pt)


def far_ring(half, fps, wet, sky):
    """The city round the grown one, out to RING metres past its edge, for the skyline: each
    footprint as its turned box [x, z, width, depth, angle (rad), height], off the water. Heights
    from the size and the importer's skyline grid (its 50 m squares' heights)."""
    out = []
    water_u = unary_union(wet)
    inner = box(-half[0] + 4, -half[1] + 4, half[0] - 4, half[1] - 4)
    outer = box(-half[0] - RING, -half[1] - RING, half[0] + RING, half[1] + RING)
    cell, o, cols, rows = sky["cell"], sky["origin"], sky["cols"], sky["rows"]
    for g in fps:
        if g.area < BOAT * 0.6:
            continue
        c = g.centroid
        if not outer.contains(c) or inner.intersects(g) or water_u.contains(c):
            continue
        rect = g.minimum_rotated_rectangle
        pts = list(rect.exterior.coords)[:4]
        e0 = (pts[1][0] - pts[0][0], pts[1][1] - pts[0][1])
        e1 = (pts[2][0] - pts[1][0], pts[2][1] - pts[1][1])
        w, dpt = math.hypot(*e0), math.hypot(*e1)
        ang = math.atan2(e0[1], e0[0])
        # (Shrunk to the footprint's own area: a box round an L is bigger than the L.)
        k = math.sqrt(min(1.0, g.area / max(rect.area, 1.0)))
        col_i, row = int((c.x - o[0]) // cell), int((c.y - o[1]) // cell)
        hs = 0.0
        if 0 <= col_i < cols and 0 <= row < rows:
            hs = float(sky["height"][row * cols + col_i])
        h = max(3.6, 3.3 * (2 if g.area < 300 else 4 if g.area < 900 else 6)) if hs <= 0 else hs
        h *= 0.85 + 0.3 * ((int(c.x * 7 + c.y * 13) % 100) / 100.0)
        out.append([round(c.x, 1), round(c.y, 1), round(w * k, 1), round(dpt * k, 1), round(ang, 3), round(min(h, 60.0), 1)])
    return out
