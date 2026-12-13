#!/usr/bin/env python3
"""The real map round Al-Dirah from OpenStreetMap (© OpenStreetMap contributors, ODbL 1.0) for
riyadh_real.py: its streets with their names, its mosques and its public buildings with theirs, its squares, parks and car parks,
in the district's frame (import_city.py's), out to REACH:

    python3 -I tools/maps/osm_xml_to_json.py Riyadh.osm <dir>
    python3 -I tools/maps/riyadh_osm.py <dir>/osm.json

writes tools/maps/data/riyadh_osm.json.gz. No shop, brand, hotel or business names (import_city's
public_name); a street keeps its name.
"""
import gzip
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import import_city as IC  # noqa: E402

REACH = (960.0, 910.0)
OUT = Path(__file__).resolve().parent / "data" / "riyadh_osm.json.gz"
# Streets the game draws round the district (the lanes between the houses come from the gaps; the
# parking aisles and paths are left out; so are the bridges, the game's ground being flat).
LINK_WIDTH = 8.0
KINDS = {"motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link",
         "residential", "unclassified", "living_street", "pedestrian"}


def near(p):
    return abs(p[0]) <= REACH[0] and abs(p[1]) <= REACH[1]


def main():
    fr = IC.Frame(IC.CITIES["riyadh"]["bbox"])
    osm = json.load(open(sys.argv[1], encoding="utf-8"))
    streets, places, points, opens = [], [], [], []
    for el in osm.get("elements", []):
        tags = el.get("tags", {})
        name, name_ar = tags.get("name:en", ""), tags.get("name:ar", tags.get("name", ""))
        if el["type"] == "node":
            p = fr.xz(el["lat"], el["lon"])
            if near(p) and IC.kind_of(tags) == "mosque":
                pub = IC.public_name(tags)
                points.append({"at": p, "kind": "mosque", "name": name if pub else "", "name_ar": name_ar if pub else ""})
            continue
        geom = el.get("geometry")
        if el["type"] != "way" or not geom:
            continue
        pts = [fr.xz(g["lat"], g["lon"]) for g in geom]
        if not any(near(p) for p in pts):
            continue
        hw = tags.get("highway", "")
        closed = len(pts) >= 4 and pts[0] == pts[-1] and "building" not in tags
        square = tags.get("place") == "square" or (hw == "pedestrian" and tags.get("area") == "yes") \
            or tags.get("leisure") in ("park", "garden", "playground") or tags.get("landuse") == "cemetery"
        if closed and (square or tags.get("amenity") == "parking"):
            opens.append({"poly": IC.open_ring(pts), "kind": "square" if square else "parking"})
        if hw in KINDS and not IC.underground(tags) and tags.get("area") != "yes" and tags.get("bridge", "no") == "no":
            w = IC.number(tags.get("width", "")) or IC.STREET_WIDTH.get(hw, LINK_WIDTH)
            streets.append({"pts": pts, "width": w, "kind": hw, "name": name, "name_ar": name_ar,
                            "oneway": tags.get("oneway", "") == "yes"})
        elif "building" in tags and len(pts) >= 4 and pts[0] == pts[-1]:
            kind = IC.kind_of(tags)
            pub = IC.public_name(tags)
            if kind == "mosque" or pub:
                lv, h = IC.levels_for(tags, kind, 2, IC.area(IC.open_ring(pts)))
                places.append({"poly": IC.open_ring(pts), "kind": kind, "levels": lv, "height": round(h, 1),
                               "name": name if pub else "", "name_ar": name_ar if pub else ""})
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(OUT, "wt", encoding="utf-8") as f:
        json.dump({"credit": "© OpenStreetMap contributors, ODbL 1.0", "streets": streets, "places": places,
                   "points": points, "open": opens}, f, ensure_ascii=False, separators=(",", ":"))
    named = sum(1 for s in streets if s["name_ar"] or s["name"])
    print(f"riyadh osm: {len(streets)} streets ({named} named), {len(places)} buildings "
          f"({sum(1 for p in places if p['kind'] == 'mosque')} mosques), {len(points)} mosque points, {len(opens)} squares and car parks; "
          f"{OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
