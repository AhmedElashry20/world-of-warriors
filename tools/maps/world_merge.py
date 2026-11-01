#!/usr/bin/env python3
"""Joins tools/maps/world_extract.py's files (one per Geofabrik extract) into the Arab world's map:

    python3 -I tools/maps/world_merge.py <extract.json>... data/world/arab_world.json

- countries: each Arab League member with its border as rings of (lat, lon), joined from its
  border ways out of every file (a border shared by two files is in both); a ring whose ways are
  not all there (out at sea, past every file's edge) is closed across the gap to the next piece;
- places: the cities and towns inside those borders, each with its country (the files reach a
  little past their country, and one holds Israel's towns too);
- roads: the main roads with a point inside them.
Thinned to TOLERANCE metres for the borders. Data: OpenStreetMap, ODbL 1.0.
"""
import importlib.util
import json
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location("we", Path(__file__).with_name("world_extract.py"))
we = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(we)

TOLERANCE = 1000.0
ROAD_TOLERANCE = 500.0
## A gap in a border (ways out of every file) bridged up to this far, in metres.
GAP = 400000.0


def chains(ways):
    """Joins ways (lists of points) end to end where they share an end; returns the chains."""
    ways = [list(w) for w in ways if len(w) >= 2]
    by_end = {}
    for i, w in enumerate(ways):
        by_end.setdefault(tuple(w[0]), []).append(i)
        by_end.setdefault(tuple(w[-1]), []).append(i)
    used = [False] * len(ways)
    out = []
    for i, w in enumerate(ways):
        if used[i]:
            continue
        used[i] = True
        c = list(w)
        for _ in range(2):
            while True:
                nxt = None
                for j in by_end.get(tuple(c[-1]), []):
                    if not used[j]:
                        nxt = j
                        break
                if nxt is None:
                    break
                used[nxt] = True
                o = ways[nxt]
                c.extend(o[1:] if tuple(o[0]) == tuple(c[-1]) else list(reversed(o))[1:])
            c.reverse()
        out.append(c)
    return out


def rings(ways):
    """Closed rings from border ways: chains joined, open ones bridged to the nearest open end."""
    cs = chains(ways)
    closed = [c for c in cs if tuple(c[0]) == tuple(c[-1]) and len(c) >= 4]
    open_ = [c for c in cs if not (tuple(c[0]) == tuple(c[-1]) and len(c) >= 4)]
    while open_:
        c = open_.pop(0)
        while True:
            best, at, flip = GAP, -1, False
            for k, o in enumerate(open_):
                for f, end in ((False, o[0]), (True, o[-1])):
                    d = we._metres(c[-1], end)
                    if d < best:
                        best, at, flip = d, k, f
            # Closing on itself when that is nearer than any other piece.
            if we._metres(c[-1], c[0]) <= best or at < 0:
                c.append(c[0])
                break
            o = open_.pop(at)
            c.extend(list(reversed(o)) if flip else o)
        if len(c) >= 4:
            closed.append(c)
    return closed


def inside(p, ring):
    lat, lon = p
    hit = False
    j = len(ring) - 1
    for i in range(len(ring)):
        a, b = ring[i], ring[j]
        if (a[0] > lat) != (b[0] > lat):
            x = (b[1] - a[1]) * (lat - a[0]) / (b[0] - a[0]) + a[1]
            if lon < x:
                hit = not hit
        j = i
    return hit


def bbox(ring):
    lats = [p[0] for p in ring]
    lons = [p[1] for p in ring]
    return min(lats), min(lons), max(lats), max(lons)


def main():
    files, out = sys.argv[1:-1], Path(sys.argv[-1])
    countries, places, maritime = {}, [], set()
    # Each way's points by their index in it, from every file that has some of them.
    ways, coast, roads, road_tags = {}, {}, {}, {}

    def take(into, key, pts):
        have = into.setdefault(key, {})
        for i, lat, lon in pts:
            have[i] = (lat, lon)
    for f in files:
        d = json.loads(Path(f).read_text(encoding="utf-8"))
        for c in d["countries"]:
            have = countries.setdefault(c["iso"], {"iso": c["iso"], "name": c["name"], "name_ar": c["name_ar"], "ways": set()})
            have["ways"].update(c["ways"])
        for wid, pts in d["border_ways"].items():
            take(ways, wid, pts)
        maritime.update(d.get("maritime", []))
        for c in d.get("coast", []):
            take(coast, c["id"], c["pts"])
        places.extend(d["places"])
        for r in d["roads"]:
            take(roads, r["id"], r.pop("pts"))
            road_tags[r["id"]] = r
    in_order = lambda have: [list(have[i]) for i in sorted(have)]
    ways = {wid: in_order(h) for wid, h in ways.items()}
    coast = {wid: in_order(h) for wid, h in coast.items()}
    roads = {rid: dict(road_tags[rid], pts=in_order(h)) for rid, h in roads.items()}
    shapes = {}
    for iso, c in countries.items():
        rs = rings([ways[str(w)] for w in c["ways"] if str(w) in ways])
        rs = [we.thin(r, TOLERANCE) for r in rs]
        rs = [r for r in rs if len(r) >= 4]
        shapes[iso] = [(r, bbox(r)) for r in rs]
        c["rings"] = rs
        c["missing_ways"] = sum(1 for w in c["ways"] if str(w) not in ways)
        del c["ways"]

    def country_of(p):
        for iso, rs in shapes.items():
            n = 0
            for r, (s, w, nn, e) in rs:
                if s <= p[0] <= nn and w <= p[1] <= e and inside(p, r):
                    n += 1
            # (Odd: inside an outer ring and not in a hole; rings here are outers only, so any.)
            if n % 2 == 1:
                return iso
        return ""

    kept, seen = [], set()
    for p in sorted(places, key=lambda p: -p["population"]):
        key = (p["name"], round(p["at"][0], 1), round(p["at"][1], 1))
        if key in seen:
            continue
        seen.add(key)
        iso = country_of(p["at"])
        if iso:
            p["country"] = iso
            kept.append(p)
    # The roads: the ways of one road (same kind, number and name) joined end to end, thinned to
    # ROAD_TOLERANCE keeping every point two roads share (the junctions), so the graph still joins.
    shared = {}
    for r in roads.values():
        for q in {tuple(q) for q in r["pts"]}:
            shared[q] = shared.get(q, 0) + 1
    groups = {}
    for r in roads.values():
        groups.setdefault((r["kind"], r["ref"], r["name"], r["name_ar"]), []).append(r["pts"])
    kept_roads = []
    for (kind, ref, name, name_ar), ways_of in groups.items():
        for c in chains(ways_of):
            if not (country_of(c[len(c) // 2]) or country_of(c[0])):
                continue
            pts = we.thin(c, ROAD_TOLERANCE, [i for i, q in enumerate(c) if shared.get(tuple(q), 0) > 1])
            road = {"kind": kind, "pts": [[round(q[0], 4), round(q[1], 4)] for q in pts]}
            if ref:
                road["ref"] = ref
            if name:
                road["name"] = name
            if name_ar:
                road["name_ar"] = name_ar
            kept_roads.append(road)
    # The land's edge: the coastline joined into chains, and the borders on land (those not out at
    # sea): what the map draws as borders, and what holds the sea back in world_raster.py.
    coast_chains = [we.thin(c, 300.0) for c in chains(list(coast.values()))]
    land_borders = [we.thin(pts, 300.0) for wid, pts in ways.items() if wid not in maritime]
    world = {"countries": sorted(countries.values(), key=lambda c: c["iso"]), "places": kept, "roads": kept_roads,
             "coast": coast_chains, "land_borders": land_borders,
             "credits": "(c) OpenStreetMap contributors, ODbL 1.0 (Geofabrik extracts of 2026-10-24)"}
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(world, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    for c in world["countries"]:
        caps = [p["name"] for p in kept if p["country"] == c["iso"] and p["capital"]]
        print("%s %-22s rings %d (%d points), ways missing %d, places %d, capital %s" % (c["iso"], c["name"], len(c["rings"]), sum(len(r) for r in c["rings"]), c["missing_ways"], sum(1 for p in kept if p["country"] == c["iso"]), caps))
    print("coast: %d chains (%d closed), %d points; land borders: %d ways of %d" % (len(coast_chains), sum(1 for c in coast_chains if tuple(c[0]) == tuple(c[-1])), sum(len(c) for c in coast_chains), len(land_borders), len(ways)))
    print("%d countries, %d places, %d roads (%d points); %.1f MB" % (len(world["countries"]), len(kept), len(kept_roads), sum(len(r["pts"]) for r in kept_roads), out.stat().st_size / 1e6))


if __name__ == "__main__":
    main()
