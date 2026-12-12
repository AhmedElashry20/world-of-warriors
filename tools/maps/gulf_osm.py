"""OpenStreetMap's own Bur Dubai and Deira round the Gulf districts, for tools/maps/gulf_grow.py:
the real streets with their names, the real buildings (their floors where the map gives them, the
mosques as mosques), and where the shops are.

The data is the owner's BBBike extract of Dubai (2026-12-12, bbox 55.25,25.23 / 55.34,25.29: Bur
Dubai, Deira and the creek; ODbL 1.0, (c) OpenStreetMap contributors), turned to JSON by
tools/maps/osm_xml_to_json.py and cut to each city's ground once into tools/maps/osm_gulf/<city>.json
(local metres of the district's frame), so the grow needs no download:

    python3 -I tools/maps/osm_xml_to_json.py Dubai.osm out/
    python3 -I tools/maps/gulf_grow.py dubai --osm out/osm.json

Names: every street keeps its own (they are the city's: "شارع الفهيدي"); a building keeps its name
only when it is a mosque, a museum, a market or a historic place (never a business's: no brand in
the game; the importer's public_name first).
"""
import json
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import gulf_real  # noqa: E402
from import_city import STREET_WIDTH, kind_of, levels_for, number, public_name, underground  # noqa: E402

OSM_DIR = ROOT / "tools/maps/osm_gulf"
CUT_MARGIN = 60.0
# Streets kept from the map: the roads and lanes, and a footway or a walk only when it is named
# (a souq's lane); not the parking aisles, driveways and paths round every block.
ROADS = {"motorway", "trunk", "primary", "primary_link", "secondary", "secondary_link", "tertiary",
         "tertiary_link", "residential", "unclassified", "living_street", "pedestrian"}
NAMED_ONLY = {"footway", "service"}
SOURCE = "OpenStreetMap (c) OpenStreetMap contributors, ODbL 1.0: the owner's BBBike extract of Dubai, 2026-12-12"


def arabic(s):
    return any("؀" <= ch <= "ۿ" for ch in s)


def names(tags):
    nm = tags.get("name", "")
    en = tags.get("name:en", "") or ("" if arabic(nm) else nm)
    ar = tags.get("name:ar", "") or (nm if arabic(nm) else "")
    return en.strip(), ar.strip()


def place_kept(tags, kind):
    """A building's name kept: a mosque, a museum, a market, a historic place, and public_name's."""
    if not public_name(tags):
        return False
    words = " ".join(tags.get(k, "") for k in ("name", "name:en", "name:ar")).lower()
    return (kind in ("mosque", "worship") or "historic" in tags or tags.get("tourism") == "museum"
            or tags.get("amenity") == "marketplace" or any(w in words for w in ("souq", "souk", "market", "سوق", "museum", "متحف")))


def cut(city, half, osm_path):
    """The extract cut to the city's ground (half + CUT_MARGIN): streets, buildings, shop points."""
    lat0, lon0, kx, kz = gulf_real.frame(city)
    wx, wz = half[0] + CUT_MARGIN, half[1] + CUT_MARGIN
    xz = lambda g: (round((g["lon"] - lon0) * kx, 2), round(-(g["lat"] - lat0) * kz, 2))
    inside = lambda p: abs(p[0]) < wx and abs(p[1]) < wz
    streets, buildings, shops, worship = [], [], [], []
    for el in json.load(open(osm_path, encoding="utf-8")).get("elements", []):
        tags = el.get("tags", {})
        if el["type"] == "node":
            p = xz(el)
            if not inside(p):
                continue
            if "shop" in tags or tags.get("amenity") in ("marketplace",):
                shops.append(list(p))
            if tags.get("amenity") == "place_of_worship":
                en, ar = names(tags)
                worship.append({"at": list(p), "muslim": tags.get("religion", "muslim") == "muslim",
                                "name": en if public_name(tags) else "", "name_ar": ar if public_name(tags) else ""})
            continue
        geom = el.get("geometry")
        if el["type"] != "way" or not geom:
            continue
        pts = [xz(g) for g in geom]
        if not any(inside(p) for p in pts):
            continue
        hw = tags.get("highway", "")
        if "building" in tags and len(pts) >= 4 and pts[0] == pts[-1]:
            kind = kind_of(tags)
            if kind == "roof":
                continue
            en, ar = names(tags) if place_kept(tags, kind) else ("", "")
            lv = number(tags.get("building:levels", "")) if "building:levels" in tags else None
            h = number(tags.get("height", "")) if "height" in tags else None
            buildings.append({"poly": [list(p) for p in pts[:-1]], "kind": kind, "levels": lv, "height": h,
                              "name": en, "name_ar": ar})
        elif hw in STREET_WIDTH and not underground(tags) and (hw in ROADS or (hw in NAMED_ONLY and tags.get("name"))):
            en, ar = names(tags)
            w = number(tags.get("width", "")) or STREET_WIDTH[hw]
            streets.append({"pts": [list(p) for p in pts], "width": w, "kind": hw, "name": en, "name_ar": ar,
                            "bridge": tags.get("bridge", "no") != "no"})
    OSM_DIR.mkdir(parents=True, exist_ok=True)
    out = {"source": SOURCE, "frame": city, "streets": streets, "buildings": buildings, "shops": shops, "worship": worship}
    path = OSM_DIR / f"{city}.json"
    path.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")))
    print(f"{city}: {len(streets)} streets, {len(buildings)} buildings, {len(shops)} shops, {len(worship)} places of "
          f"worship -> {path.relative_to(ROOT)} {path.stat().st_size // 1024} KB")


def load(city):
    path = OSM_DIR / f"{city}.json"
    if not path.exists():
        raise SystemExit(f"no {path.relative_to(ROOT)}: run with --osm <osm.json> once (see gulf_osm.py)")
    return json.loads(path.read_text())


def floors(b, area, edge, towers, rng):
    """The building's floors and height: the map's when it gives them, else from its size."""
    if b["height"]:
        h = max(b["height"], 3.4)
        return max(1, round(h / 3.4)), round(h, 1)
    if b["levels"]:
        lv = int(b["levels"])
        return lv, None
    if b["kind"] == "mosque":
        return 1, 9.0
    return gulf_real.levels_for(area, edge, towers, rng), None


def parts(g):
    return list(g.geoms) if hasattr(g, "geoms") else [g]


def streets(osm, half, rb, wet, real_streets):
    """The map's streets past the district's box, off the water, and not where a real street
    (the district's own run on past its box) already lies: where one crosses, cut at its edge."""
    keep = box(-half[0] + 10, -half[1] + 10, half[0] - 10, half[1] - 10)
    inner = box(rb[0] - 2, rb[1] - 2, rb[2] + 2, rb[3] + 2)
    water_u = unary_union(wet).buffer(1.0)
    real = [LineString(s["pts"]).buffer(float(s["width"]) * 0.5 + 0.5, cap_style=2) for s in real_streets if len(s["pts"]) >= 2]
    real_u = unary_union(real) if real else Polygon()
    near_u = unary_union([LineString(s["pts"]).buffer(float(s["width"]) * 0.5 + 6.0) for s in real_streets if len(s["pts"]) >= 2]) if real else Polygon()
    out = []
    for s in osm["streets"]:
        if len(s["pts"]) < 2:
            continue
        g = LineString(s["pts"]).intersection(keep).difference(inner).difference(water_u).difference(real_u)
        for part in parts(g):
            if part.geom_type != "LineString" or part.length < 12:
                continue
            # (The same road the district's data has, drawn a little apart: left out.)
            if part.intersection(near_u).length > 0.6 * part.length:
                continue
            out.append({"pts": [[round(x, 2), round(z, 2)] for x, z in part.simplify(0.5).coords], "width": s["width"],
                        "kind": s["kind"], "name": s["name"], "name_ar": s["name_ar"], "src": "gen", "osm": 1})
    return out


def buildings(osm, half, data, rb, wet, near, rng, towers, height_of, looks, roads):
    """The map's buildings past the district's box: off the water, the district's own and `near`
    (the other district's), not cut through by a road, a smaller one inside a bigger one left out.
    The mosques as mosques (a place of worship's point inside makes one), the shops marked."""
    real = STRtree([Polygon(b["poly"]).buffer(0) for b in data["buildings"] + near if len(b["poly"]) >= 3])
    water_u = unary_union(wet).buffer(3.0)
    inner = box(rb[0] - 2, rb[1] - 2, rb[2] + 2, rb[3] + 2)
    road_lines = [LineString(s["pts"]) for s in roads if len(s["pts"]) >= 2
                  and s["kind"] not in ("footway", "path", "steps", "service", "pedestrian", "living_street")]
    road_tree = STRtree(road_lines)
    worship = [(Point(w["at"]), w) for w in osm["worship"]]
    shop_tree = STRtree([Point(p) for p in osm["shops"]]) if osm["shops"] else None
    cands = []
    for b in osm["buildings"]:
        g = Polygon(b["poly"]).buffer(0)
        if g.is_empty or g.geom_type != "Polygon" or g.area < 20:
            continue
        x0, z0, x1, z1 = g.bounds
        if x0 < -half[0] + 12 or x1 > half[0] - 12 or z0 < -half[1] + 12 or z1 > half[1] - 12:
            continue
        if g.intersects(inner) or g.intersects(water_u):
            continue
        if any(g.intersects(real.geometries[i]) for i in real.query(g)):
            continue
        core = g.buffer(-1.0)
        if not core.is_empty and any(core.intersection(road_lines[i]).length > 4.0 for i in road_tree.query(core)):
            continue
        cands.append((g, b))
    # (Biggest first: a block drawn round smaller ones keeps the ground, the ones in it go.)
    cands.sort(key=lambda t: -t[0].area)
    grid = {}
    cell = lambda x, z: (int(x // 50.0), int(z // 50.0))
    out = []
    for g, b in cands:
        x0, z0, x1, z1 = g.bounds
        keys = [(i, j) for i in range(cell(x0, 0)[0], cell(x1, 0)[0] + 1) for j in range(cell(0, z0)[1], cell(0, z1)[1] + 1)]
        if any(g.intersection(t).area > 2.0 for k in keys for t in grid.get(k, [])):
            continue
        for k in keys:
            grid.setdefault(k, []).append(g)
        kind = b["kind"]
        en, ar = b["name"], b["name_ar"]
        for pt, w in worship:
            if w["muslim"] and kind == "house" and g.contains(pt):
                kind = "mosque"
                en, ar = en or w["name"], ar or w["name_ar"]
        c = g.centroid
        edge = min(half[0] - abs(c.x), half[1] - abs(c.y))
        lv, h = floors(b, g.area, edge, towers, rng)
        if kind in ("mosque", "worship"):
            gulf = "mosque"
            lv = 1
            h = h or 9.0
        else:
            gulf = "coral" if lv <= 1 else ("tower" if lv >= 12 else "block")
            kind = "house"
        poly = [[round(x, 2), round(z, 2)] for x, z in list(g.exterior.coords)[:-1]]
        if Polygon(poly).exterior.is_ccw:
            poly = poly[::-1]
        nb = {"poly": poly, "levels": int(lv), "height": round(h if h else height_of("tower" if lv >= 12 else "block", lv), 1),
              "kind": kind, "name": en, "name_ar": ar, "src": "gen", "gulf": gulf, "fp": 3}
        if gulf in looks:
            nb["look"] = rng.choice(looks[gulf])
        if shop_tree is not None and kind == "house" and any(g.contains(shop_tree.geometries[i]) for i in shop_tree.query(g)):
            nb["shops"] = 1
        out.append(nb)
    return out


def with_shops(osm, buildings):
    """The buildings (indices) with a shop inside on the map."""
    if not osm["shops"]:
        return []
    tree = STRtree([Point(p) for p in osm["shops"]])
    out = []
    for i, b in enumerate(buildings):
        if len(b["poly"]) < 3 or b["kind"] not in ("house", "commercial"):
            continue
        g = Polygon(b["poly"]).buffer(0)
        if any(g.contains(tree.geometries[j]) for j in tree.query(g)):
            out.append(i)
    return out


def uncrossed(built, roads):
    """The buildings no road runs through (Microsoft's footprints lie a little off the map's roads
    in places): more than 4 m of a road inside one, it goes."""
    lines = [LineString(s["pts"]) for s in roads if len(s["pts"]) >= 2
             and s["kind"] not in ("footway", "path", "steps", "service", "pedestrian", "living_street")]
    tree = STRtree(lines)
    out = []
    for b in built:
        core = Polygon(b["poly"]).buffer(0).buffer(-1.0)
        if not core.is_empty and any(core.intersection(lines[i]).length > 4.0 for i in tree.query(core)):
            continue
        out.append(b)
    return out
