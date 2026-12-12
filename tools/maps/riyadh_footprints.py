#!/usr/bin/env python3
"""Cuts the buildings round Al-Dirah out of a Microsoft Global ML Building Footprints tile:

    python3 -I tools/maps/riyadh_footprints.py <tile.csv.gz>

The tile is the one fetch_city.py downloads for Riyadh (quadkey 123022032, region
KingdomofSaudiArabia, listed in the dataset's dataset-links.csv). Writes
tools/maps/data/riyadh_footprints.json.gz: every outline whose middle lies in the grown district
(riyadh_grow.HALF, a little more), in the map's own metres (the frame import_city.py gives the real
district: x east, z south, round the real bounds' centre), simplified to 0.3 m. riyadh_real.py
builds the grown city from it. ODbL 1.0, Microsoft: credited in CREDITS.md.
"""
import gzip
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/maps/data/riyadh_footprints.json.gz"
# The real district's bounds (import_city.CITIES["riyadh"]["bbox"]): the frame's middle.
BBOX = (24.6270, 46.7080, 24.6345, 46.7170)
REACH = (960.0, 910.0)
SIMPLIFY = 0.3


def simplify(pts, tol):
    """Douglas-Peucker on an open run of points."""
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    dx, dz = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dz) or 1e-9
    worst, at = -1.0, 0
    for i in range(1, len(pts) - 1):
        d = abs((pts[i][0] - a[0]) * dz - (pts[i][1] - a[1]) * dx) / n
        if d > worst:
            worst, at = d, i
    if worst <= tol:
        return [a, b]
    return simplify(pts[:at + 1], tol)[:-1] + simplify(pts[at:], tol)


def main():
    lat0 = (BBOX[0] + BBOX[2]) / 2
    lon0 = (BBOX[1] + BBOX[3]) / 2
    kx = 111320.0 * math.cos(math.radians(lat0))
    kz = 110540.0
    out = []
    with gzip.open(sys.argv[1], "rt") as f:
        for line in f:
            g = json.loads(line)
            geom = g["geometry"]
            if geom["type"] != "Polygon":
                continue
            ring = geom["coordinates"][0][:-1]
            p = [((lon - lon0) * kx, -(lat - lat0) * kz) for lon, lat in ring]
            cx = sum(x for x, _ in p) / len(p)
            cz = sum(z for _, z in p) / len(p)
            if abs(cx) > REACH[0] or abs(cz) > REACH[1]:
                continue
            # (A closed ring: split at the corner furthest from the first, each half simplified.)
            far = max(range(len(p)), key=lambda i: math.hypot(p[i][0] - p[0][0], p[i][1] - p[0][1]))
            q = simplify(p[:far + 1], SIMPLIFY)[:-1] + simplify(p[far:] + [p[0]], SIMPLIFY)[:-1]
            if len(q) >= 3:
                out.append([[round(x, 2), round(z, 2)] for x, z in q])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(OUT, "wt") as f:
        json.dump(out, f, separators=(",", ":"))
    print(f"{len(out)} outlines -> {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
