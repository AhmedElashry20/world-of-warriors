"""The paved squares and the car parks of a maghrebi city, from its OpenStreetMap extract.

The importer (import_city.py) keeps only grass, rock and gravel grounds, so Tripoli's Martyrs'
Square and the asphalt car park beside it, and Algiers' Place des Martyrs, were drawn as the bare
ground of the district. This reads the extract's closed areas and writes the ones in and round the
fighting area to data/maps/<city>_plazas.json, in the city JSON's own frame (x east, z south, metres
from the bbox centre), for MaghrebiStyle:

  square   a square, a pedestrian area or a market place: its stone setts kept, no grass on them
  parking  a car park with a hard surface: asphalt, bays and cars

Usage: python3 -I tools/maps/maghrebi_plazas.py <extract.osm.gz> <data/maps/city.json> <bbox s,w,n,e> <out.json>
Data: (c) OpenStreetMap contributors, ODbL 1.0.
"""
import gzip
import json
import math
import sys
import xml.etree.ElementTree as ET

MIN_AREA = 150.0   # m²: smaller pieces are a doorstep or a bus stop's island
MARGIN = 60.0      # m past the fighting area (the seafront is drawn that far too)
SOFT = {"unpaved", "dirt", "ground", "gravel", "grass", "sand", "earth", "compacted", "fine_gravel"}


def area(pts):
    s = 0.0
    for i in range(len(pts)):
        x1, z1 = pts[i]
        x2, z2 = pts[(i + 1) % len(pts)]
        s += x1 * z2 - x2 * z1
    return abs(s) * 0.5


def kind_of(tags):
    if tags.get("place") == "square" or tags.get("amenity") == "marketplace":
        return "square"
    # (A closed pedestrian way without area=yes is a walk round something, not a paved area.)
    if (tags.get("highway") == "pedestrian" and tags.get("area") == "yes") or tags.get("area:highway") == "pedestrian":
        return "square"
    if tags.get("amenity") == "parking" and tags.get("parking", "surface") == "surface":
        return None if tags.get("surface", "asphalt") in SOFT else "parking"
    return None


def main():
    path, city_json, bbox, out = sys.argv[1:5]
    s, w, n, e = [float(v) for v in bbox.split(",")]
    lat0, lon0 = (s + n) / 2.0, (w + e) / 2.0
    kx, kz = 111320.0 * math.cos(math.radians(lat0)), 110540.0
    city = json.load(open(city_json))
    fx, fz = city["focus"]
    half = float(city["play_half"]) + MARGIN
    nodes, ways, found = {}, {}, []
    for _, el in ET.iterparse(gzip.open(path)):
        if el.tag == "node":
            nodes[el.get("id")] = ((float(el.get("lon")) - lon0) * kx, -(float(el.get("lat")) - lat0) * kz)
        elif el.tag == "way":
            refs = [nd.get("ref") for nd in el.findall("nd")]
            ways[el.get("id")] = refs
            tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
            if len(refs) > 3 and refs[0] == refs[-1]:
                found.append((tags, [nodes[r] for r in refs[:-1] if r in nodes]))
            el.clear()
        elif el.tag == "relation":
            tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
            if tags.get("type") == "multipolygon":
                for m in el.findall("member"):
                    if m.get("type") == "way" and m.get("role") == "outer" and m.get("ref") in ways:
                        refs = ways[m.get("ref")]
                        found.append((tags, [nodes[r] for r in refs[:-1] if r in nodes]))
            el.clear()
    areas = []
    for tags, pts in found:
        kind = kind_of(tags)
        if kind is None or len(pts) < 3 or area(pts) < MIN_AREA:
            continue
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        if max(xs) < fx - half or min(xs) > fx + half or max(zs) < fz - half or min(zs) > fz + half:
            continue
        areas.append({"kind": kind, "name": tags.get("name", ""),
                      "poly": [[round(x, 2), round(z, 2)] for x, z in pts]})
    areas.sort(key=lambda a: (a["kind"], -area(a["poly"])))
    json.dump({"credits": ["Map data (c) OpenStreetMap contributors, ODbL 1.0 - openstreetmap.org/copyright"],
               "areas": areas}, open(out, "w"), ensure_ascii=False, indent=1)
    for a in areas:
        print(a["kind"], round(area(a["poly"])), a["name"])


if __name__ == "__main__":
    main()
