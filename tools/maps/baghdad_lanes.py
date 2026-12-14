#!/usr/bin/env python3
"""Baghdad's lanes kept open (2026-12-14), run after import_city.py and baghdad_rasheed.py on
data/maps/baghdad.json:

    python tools/maps/baghdad_lanes.py data/maps/baghdad.json

Most of Baghdad's houses are Microsoft's machine-learned footprints ("src": "ms"). Drawn from the air,
they run a metre or two over the old city's lanes, which OpenStreetMap maps as lines 3-7 m wide: the
lanes' lines ran 5.1 km inside houses, and a player walking down a service lane stood in a house's
wall (the import drops a footprint only when a street runs more than 0.8-1.5 m deep inside it).

Here each corner of such a footprint nearer a street's line than that street's half width (at least
MIN_CLEAR, at most MAX_CLEAR; steps left out) is moved back to it, on the footprint's own side, as
import_city.clear_lanes does for Tripoli's medina with one width for all. A footprint whose middle is
itself on the lane, or whose shape the moves would spoil (sides crossing, or under 60% of it left),
is left as drawn; one a street still runs through afterwards (more than 2 m of its line inside, at any
depth, import_city.crossed_by_street with depth 0: mostly sheds of 20-60 m2 standing on the lane) goes. OpenStreetMap's buildings ("osm": they have tags and names) and the generated
frontage ("gen") are not moved. Once per import: the map is marked "lanes_cleared" and a second run
changes nothing (each move can bring a corner nearer another lane, so runs would go on moving).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_city import area, centre, crossed_by_street, point_in, simple  # noqa: E402

MIN_CLEAR = 1.2
MAX_CLEAR = 3.0
SHRUNK = 0.6


def clear_for(st):
    return max(MIN_CLEAR, min(MAX_CLEAR, float(st.get("width", 4.0)) * 0.5))


def inside_metres(buildings, streets):
    """Metres of street line (steps aside) inside a building, sampled every metre."""
    G = 20.0
    grid = {}
    for i, b in enumerate(buildings):
        xs = [q[0] for q in b["poly"]]
        zs = [q[1] for q in b["poly"]]
        for gx in range(math.floor(min(xs) / G), math.floor(max(xs) / G) + 1):
            for gz in range(math.floor(min(zs) / G), math.floor(max(zs) / G) + 1):
                grid.setdefault((gx, gz), []).append(i)
    total = 0
    for st in streets:
        if st["kind"] == "steps":
            continue
        pts = st["pts"]
        for k in range(len(pts) - 1):
            a, b = pts[k], pts[k + 1]
            n = max(1, int(math.dist(a[:2], b[:2])))
            for t in range(n):
                q = [a[0] + (b[0] - a[0]) * (t + 0.5) / n, a[1] + (b[1] - a[1]) * (t + 0.5) / n]
                if any(point_in(q, buildings[i]["poly"]) for i in grid.get((math.floor(q[0] / G), math.floor(q[1] / G)), [])):
                    total += 1
    return total


def push_back(b, streets):
    poly = b["poly"]
    before = [list(q) for q in poly]
    mid = centre(poly)
    xs = [q[0] for q in poly]
    zs = [q[1] for q in poly]
    moved = 0
    for st in streets:
        if st["kind"] == "steps":
            continue
        clear = clear_for(st)
        x0, x1, z0, z1 = min(xs) - clear, max(xs) + clear, min(zs) - clear, max(zs) + clear
        pts = st["pts"]
        for i in range(len(pts) - 1):
            a, c = pts[i], pts[i + 1]
            if max(a[0], c[0]) < x0 or min(a[0], c[0]) > x1 or max(a[1], c[1]) < z0 or min(a[1], c[1]) > z1:
                continue
            dx, dz = c[0] - a[0], c[1] - a[1]
            length = math.hypot(dx, dz)
            if length < 0.5:
                continue
            ux, uz = dx / length, dz / length
            side = (mid[0] - a[0]) * -uz + (mid[1] - a[1]) * ux
            if abs(side) <= clear:
                continue
            sign = 1.0 if side > 0 else -1.0
            for k, q in enumerate(poly):
                t = (q[0] - a[0]) * ux + (q[1] - a[1]) * uz
                if t < -clear or t > length + clear:
                    continue
                off = ((q[0] - a[0]) * -uz + (q[1] - a[1]) * ux) * sign
                if off < clear:
                    push = clear - off
                    poly[k] = [round(q[0] + -uz * sign * push, 2), round(q[1] + ux * sign * push, 2)]
                    moved += 1
    if moved and (not simple(poly) or area(poly) < SHRUNK * area(before)):
        b["poly"] = before
        return 0
    return moved


def main():
    path = sys.argv[1]
    d = json.load(open(path, encoding="utf-8"))
    if d.get("lanes_cleared"):
        print("baghdad lanes: already cleared")
        return
    streets = d["streets"]
    before = inside_metres(d["buildings"], streets)
    corners = houses = 0
    for b in d["buildings"]:
        if b.get("src") != "ms":
            continue
        m = push_back(b, streets)
        if m:
            corners += m
            houses += 1
    n0 = len(d["buildings"])
    d["buildings"] = [b for b in d["buildings"] if b.get("src") != "ms" or not crossed_by_street(b["poly"], streets, 0.0)]
    gone = n0 - len(d["buildings"])
    after = inside_metres(d["buildings"], streets)
    d["lanes_cleared"] = True
    with open(path, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
    print(f"baghdad lanes: {corners} corners of {houses} footprints moved back, {gone} footprints over a lane taken out; street line inside buildings {before} m -> {after} m")


if __name__ == "__main__":
    main()
