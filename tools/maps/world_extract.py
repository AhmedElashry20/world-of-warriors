#!/usr/bin/env python3
"""The Arab world's map layer out of one local OpenStreetMap .osm.pbf extract (the owner's Geofabrik
files), with no download and no library: the countries' borders (admin_level 2), the cities and
towns, and the main roads between them (motorway, trunk, primary).

    python3 -I tools/maps/world_extract.py <file.osm.pbf> <out.json>

Three passes over the file (a PBF holds its nodes, then its ways, then its relations): the
relations (which ways are a country's border), the ways (the main roads and those borders: which
nodes they need), the nodes (those nodes' places, and the cities and towns). The roads and borders
are thinned (Douglas-Peucker, TOLERANCE metres); tools/maps/world_merge.py joins the files into
data/world/arab_world.json. Data: OpenStreetMap, ODbL 1.0.
"""
import importlib.util
import json
import math
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location("pbf", Path(__file__).with_name("pbf_extract.py"))
pbf = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(pbf)

## The Arab League's members, by ISO 3166-1 code.
ARAB = {"DZ", "BH", "KM", "DJ", "EG", "IQ", "JO", "KW", "LB", "LY", "MR", "MA", "OM", "PS", "QA",
        "SA", "SO", "SD", "SY", "TN", "AE", "YE"}
## The main roads, and their ramps (motorway_link ...): without them a motorway's pieces at an
## interchange do not meet (Highway 40 at Taif: 43 m apart, Riyadh to Jeddah went round by Medina).
ROADS = {"motorway", "trunk", "primary", "motorway_link", "trunk_link", "primary_link"}
PLACES = {"city", "town"}
## Every city and town is kept (the owner: "all its cities"; many towns have no population tag).
TOWN_POP = 0
TOLERANCE = 250.0


def _block(raw):
    strings, groups, gran, lat_off, lon_off = [], [], 100, 0, 0
    for f, _, v in pbf.fields(raw):
        if f == 1:
            strings = [x.decode("utf-8", "replace") for ff, _, x in pbf.fields(v) if ff == 1]
        elif f == 2:
            groups.append(v)
        elif f == 17:
            gran = v
        elif f == 19:
            lat_off = v
        elif f == 20:
            lon_off = v
    return strings, groups, gran, lat_off, lon_off


def _primitives(path, want):
    """(strings, gran, lat_off, lon_off, field, message) for each primitive of kind `want` (2 dense
    nodes, 3 ways, 4 relations); the others are skipped without being decoded."""
    for kind, raw in pbf.blobs(path):
        if kind != "OSMData":
            continue
        strings, groups, gran, lat_off, lon_off = _block(raw)
        for g in groups:
            for f, _, v in pbf.fields(g):
                if f == want:
                    yield strings, gran, lat_off, lon_off, v


def _tags(strings, keys, vals):
    return {strings[a]: strings[b] for a, b in zip(keys, vals)}


def _metres(a, b):
    """Rough distance between two (lat, lon) in metres (equirectangular, fine at these spans)."""
    k = math.cos(math.radians((a[0] + b[0]) * 0.5))
    return math.hypot((a[0] - b[0]) * 111320.0, (a[1] - b[1]) * 111320.0 * k)


def thin(pts, tol=TOLERANCE, fixed=()):
    """Douglas-Peucker on (lat, lon) points, tolerance in metres; indices in `fixed` always kept."""
    return [pts[i] for i in thin_idx(pts, tol, fixed)]


def thin_idx(pts, tol=TOLERANCE, fixed=()):
    """The indices thin() keeps."""
    if len(pts) < 3:
        return list(range(len(pts)))
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    for i in fixed:
        keep[i] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        a, b = pts[i], pts[j]
        ab = _metres(a, b)
        best, at = 0.0, -1
        for k in range(i + 1, j):
            p = pts[k]
            if ab < 1e-6:
                d = _metres(a, p)
            else:
                # Distance from p to the chord, by the triangle's area.
                pa, pb = _metres(p, a), _metres(p, b)
                s = (ab + pa + pb) * 0.5
                d = 2.0 * math.sqrt(max(s * (s - ab) * (s - pa) * (s - pb), 0.0)) / ab
            if d > best:
                best, at = d, k
        # A junction between them: split there first.
        pinned = [k for k in range(i + 1, j) if keep[k]]
        if pinned:
            at = pinned[0]
        if at > i and (best > tol or pinned):
            keep[at] = True
            stack.append((i, at))
            stack.append((at, j))
    return [i for i, k in enumerate(keep) if k]


def indexed(refs, at, tol, fixed_nodes=None):
    """A way's points as [index in the way, lat, lon], those of its nodes this file has, thinned.
    (A way crossing the file's edge is cut short in it, and whole in the next file: world_merge.py
    puts the copies together by these indices.)"""
    present = [(i, n) for i, n in enumerate(refs) if n in at]
    if len(present) < 2:
        return []
    pts = [at[n] for _, n in present]
    fixed = [k for k, (_, n) in enumerate(present) if fixed_nodes and fixed_nodes.get(n, 0) > 1]
    return [[present[k][0], pts[k][0], pts[k][1]] for k in thin_idx(pts, tol, fixed)]


def extract(path):
    # Pass 1: the countries' border relations, and which ways make them.
    countries = {}
    border_ways = set()
    for strings, _, _, _, v in _primitives(path, 4):
        rid, keys, vals, mems, types, roles = 0, [], [], [], [], []
        for ff, _, vv in pbf.fields(v):
            if ff == 1:
                rid = vv
            elif ff == 2:
                keys = pbf.packed(vv)
            elif ff == 3:
                vals = pbf.packed(vv)
            elif ff == 8:
                roles = pbf.packed(vv)
            elif ff == 9:
                mems = pbf.deltas(pbf.packed(vv))
            elif ff == 10:
                types = pbf.packed(vv)
        tags = _tags(strings, keys, vals)
        iso = tags.get("ISO3166-1", tags.get("ISO3166-1:alpha2", ""))
        # (Palestine's relation is tagged boundary=disputed, with no admin_level.)
        national = tags.get("boundary") == "administrative" and tags.get("admin_level") == "2"
        # (Western Sahara too, so the map has no hole between Morocco and Mauritania.)
        if iso not in ARAB | {"EH"} or not (national or (iso in ("PS", "EH") and tags.get("boundary") in ("disputed", "administrative"))):
            continue
        outer = [m for m, t, r in zip(mems, types, roles) if t == 1 and strings[r] in ("outer", "")]
        countries[iso] = {"iso": iso, "relation": rid, "name": tags.get("name:en", tags.get("name", iso)),
                          "name_ar": tags.get("name:ar", tags.get("name", "")), "ways": outer}
        border_ways.update(outer)
    print("  %s: %d Arab countries' borders (%d ways)" % (path.name, len(countries), len(border_ways)), flush=True)
    # Pass 2: the main roads and the border ways, and the nodes they need.
    roads = []
    borders = {}
    need = set()
    maritime = set()
    # The coastline's ways (land on their left), for the land's true shape.
    coast = {}
    # How many road ways use each node: a junction (two or more) is kept through the thinning, so
    # the roads still meet there.
    uses = {}
    for strings, _, _, _, v in _primitives(path, 3):
        wid, keys, vals, refs = 0, [], [], []
        for ff, _, vv in pbf.fields(v):
            if ff == 1:
                wid = vv
            elif ff == 2:
                keys = pbf.packed(vv)
            elif ff == 3:
                vals = pbf.packed(vv)
            elif ff == 8:
                refs = vv
        if wid in border_ways:
            r = pbf.deltas(pbf.packed(refs))
            borders[wid] = r
            need.update(r)
            # (A border out at sea is tagged so; the coast is drawn there instead.)
            if any(strings[a] == "maritime" and strings[b] == "yes" for a, b in zip(keys, vals)):
                maritime.add(wid)
            continue
        # (The tags first, cheaply: most ways are not main roads.)
        hw = ""
        for a, b in zip(keys, vals):
            if strings[a] == "highway":
                hw = strings[b]
                break
            if strings[a] == "natural" and strings[b] == "coastline":
                r = pbf.deltas(pbf.packed(refs))
                coast[wid] = r
                need.update(r)
                break
        if hw not in ROADS:
            continue
        r = pbf.deltas(pbf.packed(refs))
        tags = _tags(strings, keys, vals)
        roads.append({"id": wid, "kind": hw, "ref": tags.get("ref", ""), "name": tags.get("name:en", tags.get("name", "")),
                      "name_ar": tags.get("name:ar", ""), "nodes": r})
        need.update(r)
        for n in r:
            uses[n] = uses.get(n, 0) + 1
    print("  %s: %d main road ways, %d nodes needed" % (path.name, len(roads), len(need)), flush=True)
    # Pass 3: those nodes' places; the cities and towns.
    at = {}
    places = []
    for strings, gran, lat_off, lon_off, v in _primitives(path, 2):
        ids = lats = lons = kv = None
        for ff, _, vv in pbf.fields(v):
            if ff == 1:
                ids = pbf.deltas(pbf.packed(vv))
            elif ff == 8:
                lats = pbf.deltas(pbf.packed(vv))
            elif ff == 9:
                lons = pbf.deltas(pbf.packed(vv))
            elif ff == 10:
                kv = pbf.packed(vv)
        k = 0
        for idx, nid in enumerate(ids):
            has_tags = kv is not None and k < len(kv) and kv[k] != 0
            if nid in need or has_tags:
                lat = 1e-9 * (lat_off + gran * lats[idx])
                lon = 1e-9 * (lon_off + gran * lons[idx])
                if nid in need:
                    at[nid] = (round(lat, 5), round(lon, 5))
            if kv is None:
                continue
            if not has_tags:
                k += 1
                continue
            tags = {}
            while k < len(kv) and kv[k] != 0:
                tags[strings[kv[k]]] = strings[kv[k + 1]]
                k += 2
            k += 1
            place = tags.get("place", "")
            if place not in PLACES or "name" not in tags:
                continue
            try:
                pop = int(tags.get("population", "0").replace(",", "").replace(" ", "").split(".")[0] or 0)
            except ValueError:
                pop = 0
            capital = tags.get("capital", "") in ("yes", "2")
            if place == "town" and pop < TOWN_POP and not capital:
                continue
            places.append({"name": tags.get("name:en", tags["name"]), "name_ar": tags.get("name:ar", tags["name"]),
                           "kind": place, "population": pop, "capital": capital, "at": [round(lat, 5), round(lon, 5)]})
    print("  %s: %d cities and towns, %d of %d nodes placed" % (path.name, len(places), len(at), len(need)), flush=True)
    out_roads = []
    for r in roads:
        pts = indexed(r.pop("nodes"), at, TOLERANCE, uses)
        if pts:
            r["pts"] = pts
            out_roads.append(r)
    out_borders = {}
    for wid, refs in borders.items():
        pts = indexed(refs, at, 50.0)
        if pts:
            out_borders[str(wid)] = pts
    out_coast = []
    for wid, refs in coast.items():
        # (Each way thinned keeps its ends, so the ways still join end to end.)
        pts = indexed(refs, at, 100.0)
        if pts:
            out_coast.append({"id": wid, "pts": pts})
    return {"source": path.name, "countries": list(countries.values()), "border_ways": out_borders,
            "maritime": [str(w) for w in maritime], "coast": out_coast,
            "places": places, "roads": out_roads}


def main():
    path, out = Path(sys.argv[1]), Path(sys.argv[2])
    data = extract(path)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    print("done %s: %d countries, %d places, %d roads, %d border ways" % (path.name, len(data["countries"]), len(data["places"]), len(data["roads"]), len(data["border_ways"])))


if __name__ == "__main__":
    main()
