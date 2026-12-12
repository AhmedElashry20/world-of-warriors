#!/usr/bin/env python3
"""Jeddah's Al-Balad as it is built: the real building outlines OpenStreetMap does not have.

OpenStreetMap draws 254 of Al-Balad's buildings; the rest of the old town (several hundred more
houses, shop rows and blocks) is only in Microsoft's Global ML Building Footprints (ODbL 1.0).
This takes that data's outlines inside the district's box and writes them to
data/maps_grow/jeddah_footprints.json, which scenes/maps/styles/hijazi.gd adds to the map before
it fills what is still empty with houses of its own. The district's map file (data/maps/jeddah.json)
is left as it is.

    python3 -I tools/maps/hijazi_footprints.py <tile.csv.gz>

<tile.csv.gz> is the footprint tile for quadkey 122310111 (RegionName=KingdomofSaudiArabia), named
in the dataset's index: https://minedbuildings.z5.web.core.windows.net/global-buildings/dataset-links.csv

An outline is dropped when it is smaller than 12 m², when its middle lies inside an OpenStreetMap
building (that one is kept: it has a name and a kind), or when a street of the map runs through it
(the machine-learned outlines sometimes join two houses across a lane). Every point is in the
district's own metres (the importer's frame), so the outlines sit where the map's streets are.
"""
import gzip
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from import_city import Frame, area, centre, crossed_by_street, open_ring, point_in  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
MAP = os.path.join(ROOT, "data", "maps", "jeddah.json")
OUT = os.path.join(ROOT, "data", "maps_grow", "jeddah_footprints.json")
# The importer's box for Jeddah (tools/maps/import_city.py's CITIES): south, west, north, east.
BBOX = (21.4815, 39.1825, 21.4895, 39.1915)
MIN_AREA = 12.0


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    fr = Frame(BBOX)
    data = json.load(open(MAP, encoding="utf-8"))
    osm = [b["poly"] for b in data["buildings"]]
    streets = data["streets"]
    kept, small, dup, on_road = [], 0, 0, 0
    with gzip.open(sys.argv[1], "rt", encoding="utf-8") as f:
        for line in f:
            feat = json.loads(line)
            geom = feat.get("geometry") or {}
            if geom.get("type") != "Polygon":
                continue
            ring = geom["coordinates"][0]
            lon, lat = ring[0]
            if not fr.inside(lat, lon):
                continue
            poly = open_ring([fr.xz(p[1], p[0]) for p in ring])
            if len(poly) < 3 or area(poly) < MIN_AREA:
                small += 1
                continue
            if any(point_in(centre(poly), op) for op in osm):
                dup += 1
                continue
            if crossed_by_street(poly, streets):
                on_road += 1
                continue
            kept.append(poly)
    # Sorted so the file (and the town built from it) is the same every run.
    kept.sort(key=lambda p: (round(centre(p)[0], 1), round(centre(p)[1], 1)))
    out = {"city": "jeddah", "buildings": kept,
           "credits": ["Building footprints: Microsoft Global ML Building Footprints, ODbL 1.0"]}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump(out, open(OUT, "w", encoding="utf-8"), separators=(",", ":"))
    print(f"jeddah: {len(kept)} footprints kept ({small} small, {dup} under an OSM building, {on_road} over a street)")


if __name__ == "__main__":
    main()
