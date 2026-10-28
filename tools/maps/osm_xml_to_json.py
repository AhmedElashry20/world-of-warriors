#!/usr/bin/env python3
"""An OpenStreetMap XML export (.osm, as the owner downloaded from openstreetmap.org) as the
Overpass-style JSON import_city.py reads:

    python3 -I tools/maps/osm_xml_to_json.py <area.osm> <out dir>

writes <out dir>/osm.json (nodes with tags and their lat/lon; ways with tags and their geometry)
and <out dir>/relations.json (multipolygon relations with their members' geometry). Ways whose
nodes are not all in the file (cut by the export's box) keep the nodes there are.
"""
import json
import os
import sys
import xml.etree.ElementTree as ET


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    root = ET.parse(src).getroot()
    nodes = {}
    elements, ways, rels = [], {}, []
    for el in root:
        tags = {t.get("k"): t.get("v") for t in el.findall("tag")}
        if el.tag == "node":
            lat, lon = float(el.get("lat")), float(el.get("lon"))
            nodes[el.get("id")] = (lat, lon)
            if tags:
                elements.append({"type": "node", "id": int(el.get("id")), "lat": lat, "lon": lon, "tags": tags})
        elif el.tag == "way":
            geom = [{"lat": nodes[n.get("ref")][0], "lon": nodes[n.get("ref")][1]} for n in el.findall("nd") if n.get("ref") in nodes]
            if len(geom) >= 2:
                ways[el.get("id")] = {"type": "way", "id": int(el.get("id")), "tags": tags, "geometry": geom}
        elif el.tag == "relation":
            members = []
            for m in el.findall("member"):
                if m.get("type") == "way" and m.get("ref") in ways:
                    members.append({"type": "way", "role": m.get("role"), "geometry": ways[m.get("ref")]["geometry"]})
            if members:
                rels.append({"type": "relation", "id": int(el.get("id")), "tags": tags, "members": members})
    elements += [w for w in ways.values() if w["tags"]]
    json.dump({"elements": elements}, open(os.path.join(out, "osm.json"), "w", encoding="utf-8"), ensure_ascii=False)
    json.dump({"elements": rels}, open(os.path.join(out, "relations.json"), "w", encoding="utf-8"), ensure_ascii=False)
    print("%d tagged nodes, %d ways, %d relations" % (sum(1 for e in elements if e["type"] == "node"), len(ways), len(rels)))


if __name__ == "__main__":
    main()
