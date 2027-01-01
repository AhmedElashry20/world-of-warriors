"""What is seen past a modern district: the sea, from the map's own coast lines, and the city's tall towers.

    python3 Tools/modern/coast.py <name> <coast.json> <south,west,north,east> [tall.json]

<coast.json>: Overpass's answer for the coast's lines over that wide square, <tall.json>: for its tall buildings, both
with `out geom`. Writes Tools/modern/places/<name>_far.json in the rules' metres (x east, z south), which
Tools/make_horizon.py reads. Needs shapely, as build.py does."""

import json
import math
import os
import re
import sys

import shapely
from shapely.geometry import LineString, Point, Polygon, box

HERE = os.path.dirname(os.path.abspath(__file__))
FAR = 40000.0


def sea(lines, frame):
    """What the coast's lines cut from `frame` on their right hand: the map's own rule, land to the left."""
    lines = [LineString(q) for q in lines if len(q) > 1]
    lines = [q for q in lines if q.intersects(frame)]
    if not lines:
        return Polygon()
    cut = [q.intersection(frame) for q in lines]
    pieces = [q for q in shapely.get_parts(shapely.polygonize([shapely.union_all(cut + [frame.exterior])]))]
    tree = shapely.STRtree(pieces)
    votes = [0.0] * len(pieces)
    for line in lines:
        for a, b in zip(line.coords, line.coords[1:]):
            run = math.hypot(b[0] - a[0], b[1] - a[1])
            if run < 0.5:
                continue
            # (z is to the south, so the right hand of (dx, dz) is (-dz, dx).)
            m, n = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2), (-(b[1] - a[1]) / run * 0.2, (b[0] - a[0]) / run * 0.2)
            for side in (1, -1):
                p = Point(m[0] + n[0] * side, m[1] + n[1] * side)
                for k in tree.query(p, predicate="within"):
                    votes[int(k)] += run * side
    return shapely.union_all([q for q, v in zip(pieces, votes) if v > 0])


def outward(shape, frame):
    """The same sea carried on past the frame to the horizon."""
    x0, z0, x1, z1 = frame.bounds
    more = [shape]
    for side, at in (((x0, z0, x0 + 1, z1), "w"), ((x1 - 1, z0, x1, z1), "e"), ((x0, z0, x1, z0 + 1), "n"), ((x0, z1 - 1, x1, z1), "s")):
        for q in shapely.get_parts(shape.intersection(box(*side))):
            if q.is_empty:
                continue
            a, b, c, d = q.bounds
            more.append(box(*{"w": (-FAR, b, a + 1, d), "e": (c - 1, b, FAR, d), "n": (a, -FAR, c, b + 1), "s": (a, d - 1, c, FAR)}[at]))
    for x, z in ((x0, z0), (x1, z0), (x0, z1), (x1, z1)):
        if shapely.dwithin(shape, Point(x, z), 1.0):
            more.append(box(min(x, math.copysign(FAR, x)), min(z, math.copysign(FAR, z)), max(x, math.copysign(FAR, x)), max(z, math.copysign(FAR, z))).buffer(1.0))
    return shapely.union_all(more)


def keyed(p):
    """One ring for a polygon and its holes, each joined by a slit gone over twice (whoever counts crossings sees none)."""
    ring = [tuple(q) for q in p.exterior.coords]
    for hole in p.interiors:
        ring += [tuple(q) for q in hole.coords] + [ring[0]]
    return [[round(x), round(z)] for x, z in ring]


def number(text):
    m = re.match(r"\s*([\d.]+)", str(text or ""))
    return float(m.group(1)) if m and m.group(1) != "." else 0.0


def towers(source, at, own):
    """The tall ones past the district's own square: each whole, or by its high parts where the map has them."""
    with open(source, encoding="utf-8") as file:
        given = json.load(file)["elements"]
    out, parts = [], []
    for whole in (False, True):
        for e in given:
            t = e.get("tags", {})
            ring = [at(p["lat"], p["lon"]) for p in e.get("geometry", []) if p]
            if ("building:part" in t) == whole or len(ring) < 4 or t.get("building") == "construction" and not t.get("height"):
                continue
            p = Polygon(ring).buffer(0)
            high = number(t.get("height")) or number(t.get("building:levels")) * 3.5
            if p.geom_type != "Polygon" or p.area < 80 or high > 900 or own.contains(p.centroid) or whole and any(p.contains(q) for q in parts):
                continue
            if not whole:
                parts.append(p.centroid)
            p = p.simplify(2.0)
            out.append(dict(poly=[[round(x, 1), round(z, 1)] for x, z in list(p.exterior.coords)[:-1]], min=0.0, height=round(high, 1)))
    return out


def main(name, source, square, tall=None):
    with open(os.path.join(HERE, "places", name + ".json"), encoding="utf-8") as f:
        plan = json.load(f)
    (lat, lon), (cx, cz), half = plan["at"], plan["centre"], plan.get("drawn", 1080.0)
    f = math.radians(lat)
    east, south = 111412.84 * math.cos(f) - 93.5 * math.cos(3 * f), 111132.92 - 559.82 * math.cos(2 * f) + 1.175 * math.cos(4 * f)
    at = lambda a, b: ((b - lon) * east, (lat - a) * south)      # noqa: E731
    s, w, n, e = map(float, square.split(","))
    (x0, z1), (x1, z0) = at(s, w), at(n, e)
    frame = box(x0 + 50, z0 + 50, x1 - 50, z1 - 50)
    with open(source, encoding="utf-8") as file:
        lines = [[at(p["lat"], p["lon"]) for p in q.get("geometry", []) if p] for q in json.load(file)["elements"]]
    whole = sea(lines, frame)
    # (Small harbours closed, small islands left out, corners few: it is seen from a kilometre and more.)
    whole = whole.buffer(-25.0).buffer(25.0).simplify(30.0)
    out = []
    for p in shapely.get_parts(outward(whole, frame).simplify(5.0)):
        if p.area > 60000.0:
            out.append(keyed(Polygon(p.exterior, [h for h in p.interiors if Polygon(h).area > 60000.0])))
    high = towers(tall, at, box(cx - half, cz - half, cx + half, cz + half)) if tall else []
    path = os.path.join(HERE, "places", name + "_far.json")
    with open(path, "w", encoding="utf-8") as file:
        json.dump(dict(credits=["Map data (c) OpenStreetMap contributors, ODbL 1.0 - openstreetmap.org/copyright"], water=out, tall=high), file, separators=(",", ":"))
    print("%s: %d lines, %.1f km2 of sea in the square, %d outlines of %d corners, %d towers, %d KB" % (name, len(lines), whole.area / 1e6, len(out), sum(map(len, out)), len(high), os.path.getsize(path) // 1024))


if __name__ == "__main__":
    main(*sys.argv[1:5])
