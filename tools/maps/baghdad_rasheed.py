#!/usr/bin/env python3
"""Al-Rasheed Street's frontage (2026-12-13), run after import_city.py on data/maps/baghdad.json:

    python tools/maps/baghdad_rasheed.py data/maps/baghdad.json

Al-Rasheed is Baghdad's first modern street (opened in 1916), a continuous row of two- to four-floor
buildings of yellow brick, their upper floors carried over the pavement on columns: an arcade with
the shops under it. The footprints (OpenStreetMap and Microsoft's) leave most of its frontage empty or
set back behind lots, so a player landing on it stood in a wide road between scattered houses.

Here both sides of the street get that row where nothing stands: lots 5-12 m wide and 5-16 m deep,
their fronts FRONT m from the street's middle (the road, its pavement and an arcade 2.6 m deep in
front of them, CityMap / BaghdadiStyle.rasheed), none over another building, a cross street, the
river or another lot. Each new building is marked "rasheed": its street front (two points) for the
arcade and the shops. The same every run (a hash of where each lot stands); the street's earlier
lots are taken out first.
"""
import hashlib
import json
import math
import sys

from shapely.geometry import LineString, Polygon
from shapely.strtree import STRtree

STREETS = ("Al Rasheed Street",)
FRONT = 11.0
LEVEL_H = 3.4


def _r(*vals):
    h = hashlib.md5(",".join(f"{v:.1f}" for v in vals).encode()).hexdigest()
    return int(h[:8], 16) / 0xFFFFFFFF


def main():
    path = sys.argv[1]
    d = json.load(open(path, encoding="utf-8"))
    d["buildings"] = [b for b in d["buildings"] if "rasheed" not in b]
    half_x, half_z = d["size"][0] / 2.0, d["size"][1] / 2.0
    blocks = [Polygon(b["poly"]).buffer(0.4) for b in d["buildings"] if len(b["poly"]) >= 3]
    for w in d["water"]:
        if len(w["poly"]) >= 3:
            blocks.append(Polygon(w["poly"]).buffer(2.0))
    for s in d["streets"]:
        if s["name"] in STREETS or len(s["pts"]) < 2:
            continue
        reach = (1.2 if s["kind"] in ("footway", "path", "steps") else s["width"] * 0.5 + 2.5)
        blocks.append(LineString(s["pts"]).buffer(reach, cap_style=2))
    blocks = [g for g in blocks if g.is_valid and not g.is_empty]
    tree = STRtree(blocks)
    added = []
    new_polys = []
    for s in d["streets"]:
        if s["name"] not in STREETS:
            continue
        pts = s["pts"]
        own = LineString(pts).buffer(FRONT - 0.3, cap_style=2)
        for side in (-1.0, 1.0):
            for i in range(len(pts) - 1):
                a, b = pts[i], pts[i + 1]
                seg = math.dist(a, b)
                if seg < 8.0:
                    continue
                dx, dz = (b[0] - a[0]) / seg, (b[1] - a[1]) / seg
                ox, oz = dz * side, -dx * side
                t = 1.0
                while t < seg - 5.0:
                    w0 = 7.0 + 5.0 * _r(a[0], a[1], t, side)
                    deep0 = 9.0 + 7.0 * _r(t, side, b[0], b[1])
                    placed = None
                    # The widest and deepest lot that fits; narrower and shallower ones where a
                    # house set back from the street or a lane leaves less (a shop row 5 m deep
                    # is still a shop row).
                    for w in (w0, w0 * 0.7, 5.0):
                        w = min(w, seg - 1.0 - t)
                        if w < 4.5 or placed:
                            continue
                        deep = deep0
                        while deep >= 5.0 and not placed:
                            p0 = (a[0] + dx * t + ox * FRONT, a[1] + dz * t + oz * FRONT)
                            p1 = (p0[0] + dx * w, p0[1] + dz * w)
                            p2 = (p1[0] + ox * deep, p1[1] + oz * deep)
                            p3 = (p0[0] + ox * deep, p0[1] + oz * deep)
                            quad = [p0, p1, p2, p3]
                            if any(abs(q[0]) > half_x - 2 or abs(q[1]) > half_z - 2 for q in quad):
                                break
                            poly = Polygon(quad)
                            hit = any(blocks[k].intersects(poly) for k in tree.query(poly)) \
                                or own.intersects(poly) or any(p.intersects(poly) for p in new_polys)
                            if not hit:
                                placed = (quad, w)
                            else:
                                deep -= 1.5
                    if placed:
                        quad, w = placed
                        new_polys.append(Polygon(quad).buffer(0.2))
                        r = _r(quad[0][0], quad[0][1], w)
                        lv = 2 if r < 0.35 else (3 if r < 0.85 else 4)
                        r2 = r * 7.0 % 1.0
                        look = "old" if r2 < 0.55 else ("brick" if r2 < 0.85 else "plaster")
                        ring = [[round(q[0], 2), round(q[1], 2)] for q in quad]
                        added.append({"poly": ring, "kind": "commercial", "levels": lv,
                                      "height": round(lv * LEVEL_H + 0.8, 1), "name": "", "name_ar": "",
                                      "src": "gen", "look": look, "rasheed": [ring[0], ring[1]]})
                        t += w
                    else:
                        t += 1.5
    d["buildings"].extend(added)
    json.dump(d, open(path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print(f"Al-Rasheed: {len(added)} buildings added along its frontage, {len(d['buildings'])} in all")


if __name__ == "__main__":
    main()
