#!/usr/bin/env python3
"""Fills Amman's and Beirut's districts with the Microsoft footprints they were imported without
(OpenStreetMap maps only a part of their houses: Beirut's downtown had 328 buildings on a square
kilometre). Run on the map file as it stands, so the play_half and the hand fixes stay:

    python3 -I tools/maps/levant_footprints.py <city> <tile.csv.gz> [<tile.csv.gz> ...]

The same rules as import_city.py: a footprint of at least 12 m² whose middle is in no building
already there and through which no street or lane runs is added as a house (src "ms"), its height
from the tile's estimate or from the style's floors. ODbL 1.0, credited in CREDITS.md and the map.
"""
import gzip
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_city import CITIES, Frame, area, centre, crossed_by_street, levels_for, open_ring, point_in  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def main():
    city = sys.argv[1]
    meta = CITIES[city]
    path = ROOT / "data" / "maps" / f"{city}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    fr = Frame(meta["bbox"])
    if [round(v) for v in fr.size()] != [round(v) for v in data["size"]]:
        raise SystemExit(f"{city}: the map's size {data['size']} is not its bounds' {fr.size()}")
    buildings = data["buildings"]
    streets = data["streets"]
    have = [b["poly"] for b in buildings]
    boxes = []
    for p in have:
        xs = [q[0] for q in p]
        zs = [q[1] for q in p]
        boxes.append((min(xs), max(xs), min(zs), max(zs)))
    if any(b.get("src") == "ms" for b in buildings):
        raise SystemExit(f"{city}: already has footprints")
    kept = dropped = on_road = 0
    for tile in sys.argv[2:]:
        with gzip.open(tile, "rt", encoding="utf-8") as f:
            for line in f:
                feat = json.loads(line)
                ring = feat["geometry"]["coordinates"][0]
                lon, lat = ring[0]
                if not fr.inside(lat, lon):
                    continue
                poly = open_ring([fr.xz(p[1], p[0]) for p in ring])
                if len(poly) < 3 or area(poly) < 12.0:
                    continue
                c = centre(poly)
                if any(x0 <= c[0] <= x1 and z0 <= c[1] <= z1 and point_in(c, op) for op, (x0, x1, z0, z1) in zip(have, boxes)):
                    dropped += 1
                    continue
                if crossed_by_street(poly, streets):
                    on_road += 1
                    continue
                est = feat.get("properties", {}).get("height", -1)
                tags = {"height": est} if isinstance(est, (int, float)) and est > 0 else {}
                lv, h = levels_for(tags, "house", meta["levels"], area(poly))
                buildings.append({"poly": poly, "levels": lv, "height": round(h, 1), "kind": "house",
                                  "name": "", "name_ar": "", "src": "ms"})
                kept += 1
    credit = "Building footprints: Microsoft Global ML Building Footprints, ODbL 1.0"
    if credit not in data["credits"]:
        data["credits"].append(credit)
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{city}: {kept} footprints added ({dropped} under a building already there, {on_road} on a street); {len(buildings)} buildings")


if __name__ == "__main__":
    main()
