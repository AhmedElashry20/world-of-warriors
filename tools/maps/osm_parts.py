"""Adds a district's tall building parts (OpenStreetMap's building:part) as buildings of their own.

The importer (import_city.py) reads each building's own outline and levels only, so a hotel mapped as
a low base with its tower as a part stood three floors high: Downtown Cairo's Nile Ritz-Carlton a
long flat wall over Tahrir Square (the tester, Dec 19), the Semiramis's 30 floors and the Kempinski's
25 not there. Each part standing on the ground (no min_height) that is at least TALLER metres taller
than the building it stands in is added beside it as a building of the same kind and name, its outline
pulled INSET metres in (so its walls do not lie in the base's own and flicker), "src": "osm_part".
Parts of mosques and churches are left as they are (closed to the players: their own shapes), and
parts under a dome or a pitched roof (roof:height given).
Run again, it replaces what it added before.

Usage: python3 -I tools/maps/osm_parts.py <extract.osm.gz> <data/maps/city.json> <bbox s,w,n,e>
Data: (c) OpenStreetMap contributors, ODbL 1.0.
"""
import gzip
import json
import math
import sys
import xml.etree.ElementTree as ET

TALLER = 6.0
INSET = 0.2
FLOOR = 3.4
BASE = 0.8
LANDMARK = 100.0


def inside(p, poly):
    x, z = p
    hit = False
    for i in range(len(poly)):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % len(poly)]
        if (z1 > z) != (z2 > z) and x < x1 + (z - z1) * (x2 - x1) / (z2 - z1):
            hit = not hit
    return hit


def centroid(poly):
    return (sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly))


def metres(tags):
    try:
        if "height" in tags:
            return float(tags["height"].split()[0])
        if "building:levels" in tags:
            return float(tags["building:levels"]) * FLOOR + BASE
    except ValueError:
        return None
    return None


def main():
    path, city_json, bbox = sys.argv[1:4]
    s, w, n, e = [float(v) for v in bbox.split(",")]
    lat0, lon0 = (s + n) / 2.0, (w + e) / 2.0
    kx, kz = 111320.0 * math.cos(math.radians(lat0)), 110540.0
    city = json.load(open(city_json))
    city["buildings"] = [b for b in city["buildings"] if b.get("src") != "osm_part"]
    nodes, parts = {}, []
    for _, el in ET.iterparse(gzip.open(path)):
        if el.tag == "node":
            nodes[el.get("id")] = (float(el.get("lat")), float(el.get("lon")))
            el.clear()
        elif el.tag == "way":
            tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
            # (A dome's or a pitched roof's part, roof:height given, is left out: a box that tall over
            # the Egyptian Museum's middle hall stood where its dome is.)
            if tags.get("building:part", "no") not in ("no", "roof", "balcony") and metres({"height": tags.get("min_height", "0")}) in (None, 0.0) \
                    and "roof:height" not in tags:
                refs = [nd.get("ref") for nd in el.findall("nd")]
                pts = [nodes[r] for r in refs if r in nodes]
                if len(pts) >= 4 and refs[0] == refs[-1] and all(s <= la <= n and w <= lo <= e for la, lo in pts):
                    h = metres(tags)
                    if h:
                        parts.append((h, [((lo - lon0) * kx, -(la - lat0) * kz) for la, lo in pts[:-1]]))
            el.clear()
        elif el.tag == "relation":
            el.clear()
    added = []
    for h, poly in parts:
        c = centroid(poly)
        # (Measured against the tallest building it stands in: Kingdom Centre's mall and its tower
        # share the ground there, and the arch's two legs were added as 302 m boxes beside the
        # tower GulfStyle draws its own way.)
        base = None
        for b in city["buildings"]:
            if b.get("src") == "osm_part":
                continue
            if inside(c, b["poly"]) and (base is None or float(b["height"]) > float(base["height"])):
                base = b
        # (Nor over a base of LANDMARK metres or more: a landmark tower the game draws its own way,
        # to its real height.)
        if base is None or base["kind"] in ("mosque", "worship") or h < float(base["height"]) + TALLER \
                or float(base["height"]) >= LANDMARK:
            continue
        pulled = []
        for x, z in poly:
            dx, dz = c[0] - x, c[1] - z
            d = math.hypot(dx, dz) or 1.0
            pulled.append([round(x + dx / d * INSET, 2), round(z + dz / d * INSET, 2)])
        levels = max(1, round((h - BASE) / FLOOR))
        b = {"poly": pulled, "levels": levels, "height": round(h, 1), "kind": base["kind"],
             "name": base.get("name", ""), "name_ar": base.get("name_ar", ""), "src": "osm_part"}
        added.append(b)
    city["buildings"].extend(added)
    json.dump(city, open(city_json, "w"), ensure_ascii=False, separators=(",", ":"))
    for b in added:
        print(b["levels"], b["height"], b["kind"], b["name"], centroid(b["poly"]))


if __name__ == "__main__":
    main()
