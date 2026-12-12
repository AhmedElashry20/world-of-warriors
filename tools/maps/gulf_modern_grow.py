#!/usr/bin/env python3
"""Grows the modern Gulf districts (data/maps/abudhabi.json = Qasr Al Hosn, riyadh_olaya.json =
Al-Olaya, jeddah_hamra.json = Al-Hamra) into big real cities, as tools/maps/gulf_grow.py grows
Bur Dubai and Deira:

    python3 -I tools/maps/gulf_modern_grow.py <city> [--osm <osm.json> <relations.json>]
                                                   [--tile <Microsoft tile .csv.gz>] [--plan out.png]

writes data/maps_grow/<city>.json, which scenes/maps/styles/gulf.gd adds to the district when it is
loaded (style "gulf_modern" as "gulf"):
  - OpenStreetMap's own city round the district (the owner's BBBike extracts of Abu Dhabi, Riyadh
    and Jeddah, 2026-12-12; ODbL 1.0, (c) OpenStreetMap contributors): every road with its name
    (Arabic first where the map has it), every building the map draws, its floors or height when
    tagged, the mosques (a place of worship's point inside a building makes one), the churches as
    places of worship, and which buildings have shops. Cut once with `--osm` into
    tools/maps/osm_gulf/<city>.json (gulf_osm.cut, plus the sea from the coastline and the ponds).
  - Microsoft's building footprints where the map draws no building (they cover nearly every
    roof in these cities): cut once with `--tile` into tools/maps/footprints/<city>.json.
  - Heights: the map's tags first; then the importer's skyline (data/maps/<city>_skyline.json:
    its real towers' outlines and heights, Burj Mohammed Bin Rashid's 381 m and the like, and its
    50 m squares' heights); then the footprint's size, by the city (Riyadh's villas two floors,
    Abu Dhabi's blocks eight to fourteen).
  - The sea: OpenStreetMap's coastline closed round the grown city's box (land on its left).
No generated fill: the city is the real one, empty lots and all. Fixed seed: the same file every run.
No business keeps its name (gulf_osm.place_kept): mosques, markets, museums and historic places only.

Needs numpy, Pillow, shapely, scipy and scikit-image (as gulf_grow.py).
"""
import json
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import linemerge, polygonize, unary_union
from shapely.strtree import STRtree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gulf_osm  # noqa: E402
import gulf_real  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SEED = 1447

# Per city: the grown size (half, m), the fighting area's middle (CityMap._densest_square of the
# real district, measured: kept where it was), the floors of a building the map and the skyline
# say nothing of (by footprint area: small, middle, big, very big), the extract and tile named in
# the credits.
CITIES = {
    "abudhabi": {"half": (1100.0, 1100.0), "focus": (-106.55, -86.9),
                 "floors": ([2, 3, 4], [6, 8, 9, 10, 12], [8, 10, 12, 14, 16], [4, 5, 6, 8]),
                 "extract": "Abu Dhabi", "tile": "UnitedArabEmirates quadkey 123023301"},
    "riyadh_olaya": {"half": (1100.0, 1100.0), "focus": (-256.2, -117.45),
                     "floors": ([1, 2, 2], [2, 2, 3, 3, 4], [3, 4, 5, 6], [2, 3, 4]),
                     "extract": "Riyadh", "tile": "KingdomofSaudiArabia quadkey 123022032"},
    "jeddah_hamra": {"half": (1100.0, 1100.0), "focus": (-297.75, -232.7),
                     "floors": ([1, 2, 2, 3], [3, 4, 4, 5, 6], [4, 5, 6, 8, 10], [2, 3, 4, 5]),
                     "extract": "Jeddah", "tile": "KingdomofSaudiArabia quadkey 122310111"},
}
EDGE = 12.0
# (White and cream render, Riyadh's sandstone cladding, glass on the towers.)
LOOKS = {"block": ["cream", "white", "white", "cream", "stone"], "tower": ["glass", "glass", "white", "stone"]}
FLOOR = 3.4
POND_MIN = 300.0
SEA_MARGIN = 1100.0
# Landmarks seen from the plane past the district, by their OpenStreetMap place (node), drawn by
# styles/gulf.gd: Jeddah's sea fountain off the corniche (King Fahd's Fountain, its jet up to 312 m).
LANDMARKS = {"jeddah_hamra": [{"kind": "jet", "lat": 21.5156595, "lon": 39.1450461, "height": 260.0}]}


def level_height(kind, levels):
    return round(0.9 + {"tower": 3.5}.get(kind, 3.3) * levels, 1)


def real_box(data):
    xs = [p[0] for b in data["buildings"] for p in b["poly"]] + [p[0] for s in data["streets"] for p in s["pts"]]
    zs = [p[1] for b in data["buildings"] for p in b["poly"]] + [p[1] for s in data["streets"] for p in s["pts"]]
    h = data["size"][0] / 2, data["size"][1] / 2
    return (max(min(xs), -h[0]), max(min(zs), -h[1]), min(max(xs), h[0]), min(max(zs), h[1]))


# ---------------------------------------------------------------- the sea and the ponds (cut once)

def cut_water(city, half, osm_path, rel_path):
    """The coastline's lines and the ponds' outlines in the city's frame, added to its osm_gulf file."""
    lat0, lon0, kx, kz = gulf_real.frame(city)
    xz = lambda g: (round((g["lon"] - lon0) * kx, 2), round(-(g["lat"] - lat0) * kz, 2))
    reach = box(-half[0] - SEA_MARGIN - 400, -half[1] - SEA_MARGIN - 400, half[0] + SEA_MARGIN + 400, half[1] + SEA_MARGIN + 400)
    coast, ponds = [], []
    for el in json.load(open(osm_path, encoding="utf-8")).get("elements", []):
        if el["type"] != "way" or not el.get("geometry"):
            continue
        tags = el.get("tags", {})
        pts = [xz(g) for g in el["geometry"]]
        if len(pts) < 2 or not LineString(pts).intersects(reach):
            continue
        if tags.get("natural") == "coastline":
            coast.append([list(p) for p in pts])
        elif (tags.get("natural") == "water" or tags.get("landuse") in ("basin", "reservoir")) and len(pts) >= 4 and pts[0] == pts[-1]:
            g = Polygon(pts).buffer(0)
            if g.area >= POND_MIN and tags.get("water") not in ("wastewater",):
                ponds.append([list(p) for p in pts[:-1]])
    try:
        rels = json.load(open(rel_path, encoding="utf-8")).get("elements", [])
    except (OSError, ValueError):
        rels = []
    for el in rels:
        tags = el.get("tags", {})
        if tags.get("natural") != "water":
            continue
        outer = [LineString([xz(g) for g in m["geometry"]]) for m in el.get("members", [])
                 if m.get("role") == "outer" and m.get("geometry") and len(m["geometry"]) >= 2]
        for g in polygonize(linemerge(outer)) if outer else []:
            if g.area >= POND_MIN and g.intersects(reach):
                ponds.append([[round(x, 2), round(z, 2)] for x, z in list(g.exterior.coords)[:-1]])
    path = gulf_osm.OSM_DIR / f"{city}.json"
    osm = json.loads(path.read_text())
    osm["coast"], osm["ponds"] = coast, ponds
    osm["source"] = (f"OpenStreetMap (c) OpenStreetMap contributors, ODbL 1.0: the owner's BBBike extract of "
                     f"{CITIES[city]['extract']}, 2026-12-12")
    path.write_text(json.dumps(osm, ensure_ascii=False, separators=(",", ":")))
    print(f"{city}: {len(coast)} coastline ways, {len(ponds)} ponds")


def sea(city, half, osm, data):
    """The water: the sea (the coastline closed round the box, the side on the coastline's right),
    the map's ponds and the district's own water. Shapely polygons, clipped to the box + margin."""
    frame = box(-half[0] - SEA_MARGIN, -half[1] - SEA_MARGIN, half[0] + SEA_MARGIN, half[1] + SEA_MARGIN)
    out = []
    lines = [LineString(c) for c in osm.get("coast", []) if len(c) >= 2]
    if lines:
        merged = linemerge(unary_union(lines))
        cut = merged.intersection(frame)
        faces = list(polygonize(unary_union([frame.exterior, cut])))
        segs = []
        for ln in gulf_osm.parts(merged):
            c = list(ln.coords)
            for a, b in zip(c, c[1:]):
                segs.append((a, b))
        for f in faces:
            # (Water on the coastline's right: a point a metre to the right of its nearest segment.)
            votes = 0
            for a, b in segs:
                mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                if f.exterior.distance(Point(mid)) > 1.0 or not frame.contains(Point(mid)):
                    continue
                dx, dz = b[0] - a[0], b[1] - a[1]
                n = math.hypot(dx, dz) or 1.0
                # (x east, z south: the right of a heading (dx, dz) is (-dz, dx) here.)
                right = Point(mid[0] - dz / n * 1.5, mid[1] + dx / n * 1.5)
                votes += 1 if f.contains(right) else -1
            if votes > 0:
                out.append(f)
    for p in osm.get("ponds", []) + [w["poly"] for w in data.get("water", [])]:
        g = Polygon(p).buffer(0)
        if not g.is_empty and g.intersects(frame):
            out.append(g.intersection(frame))
    u = unary_union(out) if out else Polygon()
    return [g.simplify(1.0) for g in gulf_osm.parts(u) if g.geom_type == "Polygon" and g.area >= POND_MIN]


# ---------------------------------------------------------------- heights

class Sky:
    """The importer's skyline for the city: its towers (outline, height) and its squares' heights."""

    def __init__(self, city):
        s = json.loads((ROOT / f"data/maps/{city}_skyline.json").read_text())
        self.raw = s
        self.cell, self.o, self.cols, self.rows = s["cell"], s["origin"], s["cols"], s["rows"]
        self.h = s["height"]
        self.tall = [(Polygon(t["poly"]).buffer(0), float(t["height"]), t) for t in s.get("tall", []) if len(t["poly"]) >= 3]
        self.tree = STRtree([t[0] for t in self.tall]) if self.tall else None

    def tower(self, g):
        """A real tower's height where this footprint is mostly inside its outline."""
        if self.tree is None:
            return None
        best = None
        for i in self.tree.query(g):
            t, h, _ = self.tall[i]
            inter = g.intersection(t).area
            if inter > 0.5 * min(g.area, t.area) and (best is None or h > best):
                best = h
        return best

    def square(self, c):
        col, row = int((c.x - self.o[0]) // self.cell), int((c.y - self.o[1]) // self.cell)
        if 0 <= col < self.cols and 0 <= row < self.rows:
            return float(self.h[row * self.cols + col])
        return 0.0


def floors_for(city, g, b, sky, rng):
    """Floors and height: the map's tags, the skyline's tower, the skyline's square, the size."""
    a = g.area
    if b is not None and b.get("height"):
        h = max(float(b["height"]), FLOOR)
        return max(1, round(h / FLOOR)), round(h, 1)
    if b is not None and b.get("levels"):
        lv = max(1, int(b["levels"]))
        return lv, None
    t = sky.tower(g)
    if t:
        return max(1, round(t / FLOOR)), round(t, 1)
    small, mid, big, huge = CITIES[city]["floors"]
    if a < 140:
        base = rng.choice(small)
    elif a < 700:
        base = rng.choice(mid)
    elif a < 3000:
        base = rng.choice(big)
    else:
        base = rng.choice(huge)
    sq = sky.square(g.centroid)
    # (The square's height is its tallest: a building in it is that or lower, never above the
    # size's cap, so a villa beside a tower stays a villa.)
    if sq > 0:
        cap = {True: 3, False: 99}[a < 140]
        lv = min(cap, max(base, round(sq * rng.uniform(0.55, 0.95) / FLOOR)))
        if a < 700:
            lv = min(lv, max(base, 8))
        return max(1, lv), None
    return max(1, base), None


# ---------------------------------------------------------------- buildings

def buildings(city, half, osm, data, rb, wet, fps, sky, rng, roads):
    """OpenStreetMap's buildings, then Microsoft's footprints where the map has none: past the
    district's box, off the water, inside the grown city, no road through them, a smaller one in a
    bigger one left out. Mosques where a place of worship's point is inside, churches as worship."""
    keep = box(-half[0] + EDGE, -half[1] + EDGE, half[0] - EDGE, half[1] - EDGE)
    inner = box(rb[0] - 2, rb[1] - 2, rb[2] + 2, rb[3] + 2)
    water_u = unary_union(wet).buffer(3.0) if wet else Polygon()
    real = STRtree([Polygon(b["poly"]).buffer(0) for b in data["buildings"] if len(b["poly"]) >= 3])
    lines = [LineString(s["pts"]) for s in roads if len(s["pts"]) >= 2
             and s["kind"] not in ("footway", "path", "steps", "service", "pedestrian", "living_street")]
    road_tree = STRtree(lines)
    worship = [(Point(w["at"]), w) for w in osm["worship"]]
    shop_tree = STRtree([Point(p) for p in osm["shops"]]) if osm["shops"] else None

    def ok(g):
        if g.is_empty or g.geom_type != "Polygon" or g.area < 20 or not keep.contains(g):
            return False
        if g.intersects(inner) or g.intersects(water_u):
            return False
        if any(g.intersects(real.geometries[i]) for i in real.query(g)):
            return False
        core = g.buffer(-1.0)
        return core.is_empty or not any(core.intersection(lines[i]).length > 4.0 for i in road_tree.query(core))

    cands = []
    for b in osm["buildings"]:
        g = Polygon(b["poly"]).buffer(0)
        if b["kind"] != "roof" and ok(g):
            cands.append((g, b, 3))
    # (Biggest first: a block drawn round smaller ones keeps the ground, the ones in it go.)
    cands.sort(key=lambda t: -t[0].area)
    grid = {}
    cell = 50.0
    out = []

    def keys(g):
        x0, z0, x1, z1 = g.bounds
        return [(i, j) for i in range(int(x0 // cell), int(x1 // cell) + 1) for j in range(int(z0 // cell), int(z1 // cell) + 1)]

    def overlap(g):
        seen = set()
        best = 0.0
        for k in keys(g):
            for t in grid.get(k, []):
                if id(t) in seen or not t.intersects(g):
                    continue
                seen.add(id(t))
                best = max(best, g.intersection(t).area)
        return best

    def take(g):
        for k in keys(g):
            grid.setdefault(k, []).append(g)

    def add(g, b, fp):
        kind = b["kind"] if b is not None else "house"
        en, ar = (b["name"], b["name_ar"]) if b is not None else ("", "")
        for pt, w in worship:
            if kind in ("house", "commercial", "public") and g.contains(pt):
                kind = "mosque" if w["muslim"] else "worship"
                en, ar = en or w["name"], ar or w["name_ar"]
        lv, h = floors_for(city, g, b, sky, rng)
        if kind in ("mosque", "worship"):
            gulf, lv, h = "mosque", 1, (h if h and h < 30 else 9.0)
        else:
            gulf = "tower" if lv >= 12 else "block"
            kind = "house"
        poly = [[round(x, 2), round(z, 2)] for x, z in list(g.exterior.coords)[:-1]]
        if Polygon(poly).exterior.is_ccw:
            poly = poly[::-1]
        nb = {"poly": poly, "levels": int(lv), "height": round(h if h else level_height(gulf, lv), 1), "kind": kind,
              "name": en, "name_ar": ar, "src": "gen", "gulf": gulf, "fp": fp}
        if b is not None and (b.get("height") or b.get("levels")) or sky.tower(g):
            nb["tagged"] = 1
        if gulf in LOOKS:
            nb["look"] = rng.choice(LOOKS[gulf])
        if shop_tree is not None and kind == "house" and any(g.contains(shop_tree.geometries[i]) for i in shop_tree.query(g)):
            nb["shops"] = 1
        out.append(nb)

    for g, b, fp in cands:
        if overlap(g) > 2.0:
            continue
        take(g)
        add(g, b, fp)
    osm_n = len(out)
    for g in fps:
        if not ok(g) or overlap(g) > 0.3 * g.area:
            continue
        take(g)
        add(g, None, 1)
    return out, osm_n


MAIN_ROADS = {"trunk", "primary", "secondary", "tertiary", "primary_link", "secondary_link", "tertiary_link"}
SHOP_REACH = 16.0


def main_road_shops(built, streets):
    """Shops below the blocks along the main roads (Olaya Street's, Hamdan Street's, Palestine
    Street's ground floors), three floors or more, their wall within SHOP_REACH m of the road's
    edge. Returns how many were marked."""
    lines = [(LineString(s["pts"]), float(s["width"]) / 2) for s in streets if s["kind"] in MAIN_ROADS and len(s["pts"]) >= 2]
    if not lines:
        return 0
    tree = STRtree([ln.buffer(w + SHOP_REACH) for ln, w in lines])
    n = 0
    for b in built:
        if b["kind"] != "house" or b["levels"] < 3 or b.get("shops"):
            continue
        g = Polygon(b["poly"]).buffer(0)
        if len(tree.query(g, predicate="intersects")):
            b["shops"] = 1
            n += 1
    return n


TOWER_ROADS = {"motorway", "trunk", "primary"}
# Per city: the share of the big blocks (over 800 m2, their wall within 45 m of a motorway, trunk
# or primary road's edge) the map gives no height that are towers (King Fahd Road's and Olaya
# Street's, Palestine Street's), and their floors.
ROAD_TOWERS = {"riyadh_olaya": (0.45, [12, 14, 16, 18, 20, 24, 28]), "jeddah_hamra": (0.3, [10, 12, 14, 16, 20]),
               "abudhabi": (0.0, [])}


def road_towers(city, built, streets, rng):
    share, floors = ROAD_TOWERS[city]
    lines = [(LineString(s["pts"]), float(s["width"]) / 2) for s in streets if s["kind"] in TOWER_ROADS and len(s["pts"]) >= 2]
    if not lines or share <= 0:
        return 0
    tree = STRtree([ln.buffer(w + 45.0) for ln, w in lines])
    n = 0
    for b in built:
        if b["kind"] != "house" or b.get("tagged") or b["levels"] >= 10:
            continue
        g = Polygon(b["poly"]).buffer(0)
        if g.area < 800 or g.area > 6000 or not len(tree.query(g, predicate="intersects")) or rng.random() > share:
            continue
        lv = rng.choice(floors)
        b.update({"levels": lv, "height": level_height("tower", lv), "gulf": "tower", "look": rng.choice(LOOKS["tower"])})
        n += 1
    return n


MOSQUE_CELL = 400.0


def neighbourhood_mosques(data, built):
    """A mosque in each MOSQUE_CELL square of houses the map left without one (the map has few of
    Riyadh's and Jeddah's neighbourhood mosques; every few blocks have one there): its plainest
    near-rectangular footprint of 250-1200 m2, one or two floors. Returns how many."""
    have = set()
    for b in data["buildings"] + built:
        if b["kind"] in ("mosque", "worship"):
            c = Polygon(b["poly"]).centroid
            have.add((math.floor(c.x / MOSQUE_CELL), math.floor(c.y / MOSQUE_CELL)))
    by_cell, homes = {}, {}
    for b in built:
        if b["kind"] != "house" or b["levels"] > 3 or b.get("shops") or b.get("tagged"):
            continue
        g = Polygon(b["poly"]).buffer(0)
        key = (math.floor(g.centroid.x / MOSQUE_CELL), math.floor(g.centroid.y / MOSQUE_CELL))
        homes[key] = homes.get(key, 0) + 1
        if 250 < g.area < 1200 and g.area >= 0.9 * g.minimum_rotated_rectangle.area:
            if key not in by_cell or abs(g.area - 600) < abs(Polygon(by_cell[key]["poly"]).area - 600):
                by_cell[key] = b
    n = 0
    for key, b in sorted(by_cell.items()):
        if key in have or homes.get(key, 0) < 25:
            continue
        b.update({"kind": "mosque", "gulf": "mosque", "levels": 1, "height": 9.0})
        b.pop("look", None)
        n += 1
    return n


# ---------------------------------------------------------------- main

def landmarks(city):
    lat0, lon0, kx, kz = gulf_real.frame(city)
    return [{"kind": l["kind"], "at": [round((l["lon"] - lon0) * kx, 1), round(-(l["lat"] - lat0) * kz, 1)], "height": l["height"]}
            for l in LANDMARKS.get(city, [])]


def main():
    city = sys.argv[1]
    cfg = CITIES[city]
    half = cfg["half"]
    if "--osm" in sys.argv:
        i = sys.argv.index("--osm")
        gulf_osm.cut(city, half, sys.argv[i + 1])
        cut_water(city, half, sys.argv[i + 1], sys.argv[i + 2])
    if "--tile" in sys.argv:
        gulf_real.extract(city, half, sys.argv[sys.argv.index("--tile") + 1])
        p = gulf_real.FP_DIR / f"{city}.json"
        fp = json.loads(p.read_text())
        fp["source"] = f"Microsoft Global ML Building Footprints (2026-02-03 release), ODbL 1.0, {cfg['tile']}"
        p.write_text(json.dumps(fp, separators=(",", ":")))
    osm = gulf_osm.load(city)
    rng = random.Random(SEED + sum(map(ord, city)))
    data = json.loads((ROOT / f"data/maps/{city}.json").read_text())
    rb = real_box(data)
    fps = gulf_real.footprints(city)
    wet = sea(city, half, osm, data)
    sky = Sky(city)
    real_streets = data["streets"]
    streets = gulf_osm.streets(osm, half, rb, wet, real_streets)
    built, osm_n = buildings(city, half, osm, data, rb, wet, fps, sky, rng, real_streets + streets)
    towers = road_towers(city, built, real_streets + streets, rng)
    on_main = main_road_shops(built, real_streets + streets)
    gen_mosques = neighbourhood_mosques(data, built) if city != "abudhabi" else 0
    for b in built:
        b.pop("tagged", None)
    out = {"size": [half[0] * 2, half[1] * 2], "focus": list(cfg["focus"]), "seed": SEED,
           # (Each edge cut to 40 m at most: CityMap._water_ring drops a ring whose closing line is long.)
           "water": [{"poly": [[round(x, 1), round(z, 1)] for x, z in list(g.segmentize(40.0).exterior.coords)[:-1]], "creek": True}
                     for g in wet],
           "street_corners": {}, "streets": streets, "buildings": built,
           "real_shops": gulf_osm.with_shops(osm, data["buildings"]),
           "far": gulf_real.far_ring(half, fps, wet, sky.raw),
           "landmarks": landmarks(city)}
    path = ROOT / f"data/maps_grow/{city}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    named = sum(1 for s in streets if s["name"] or s["name_ar"])
    names = {s["name_ar"] or s["name"] for s in streets if s["name"] or s["name_ar"]}
    lv = sorted(b["levels"] for b in built if b["kind"] == "house")
    print(f"{city}: {len(streets)} streets ({named} named, {len(names)} names), {len(built)} buildings "
          f"({osm_n} OpenStreetMap, {len(built) - osm_n} footprints; {sum(1 for b in built if b['kind'] == 'mosque')} mosques, "
          f"{sum(1 for b in built if b['kind'] == 'worship')} other worship, {sum(1 for b in built if b.get('shops'))} with shops, "
          f"{sum(1 for b in built if b['gulf'] == 'tower')} towers, floors median {lv[len(lv) // 2] if lv else 0} max {lv[-1] if lv else 0}), "
          f"{towers} towers on the main roads, {gen_mosques} neighbourhood mosques, {on_main} shop rows on main roads, {len(wet)} waters, {len(out['real_shops'])} of the district's own with shops, {len(out['far'])} far boxes; "
          f"{path.relative_to(ROOT)} {path.stat().st_size // 1024} KB")
    if "--plan" in sys.argv:
        plan(cfg, data, streets, built, wet, sys.argv[sys.argv.index("--plan") + 1])


def plan(cfg, data, streets, built, wet, path):
    half = cfg["half"]
    S = 1400 / (2 * max(half))
    img = Image.new("RGB", (int(2 * half[0] * S), int(2 * half[1] * S)), (235, 225, 205))
    g = ImageDraw.Draw(img)
    P = lambda p: ((p[0] + half[0]) * S, (p[1] + half[1]) * S)
    for w in wet:
        g.polygon([P(p) for p in w.exterior.coords], fill=(90, 150, 200))
    for s in data["streets"]:
        g.line([P(p) for p in s["pts"]], fill=(60, 60, 60), width=max(1, int(s["width"] * S)))
    for s in streets:
        g.line([P(p) for p in s["pts"]], fill=(120, 120, 140), width=max(1, int(s["width"] * S)))
    for b in data["buildings"]:
        g.polygon([P(p) for p in b["poly"]], fill=(120, 70, 40))
    for b in built:
        lv = b["levels"]
        col = (40, 160, 90) if b["kind"] in ("mosque", "worship") else \
            (150, 60, 160) if lv >= 12 else (205, 140, 70) if b["fp"] == 3 else (225, 180, 110)
        g.polygon([P(p) for p in b["poly"]], fill=col)
    fx, fz = cfg["focus"]
    g.rectangle([P((fx - 180, fz - 180)), P((fx + 180, fz + 180))], outline=(220, 0, 0), width=2)
    img.save(path)


if __name__ == "__main__":
    main()
