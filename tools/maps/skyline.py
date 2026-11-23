#!/usr/bin/env python3
"""The rest of the real city round each district, from the owner's OpenStreetMap extracts (no
download): every district stood alone in a flat desert to the horizon (the owner's phone, Riyadh,
Nov 17: a lane ending in sand), where the real city goes on for kilometres.

    python3 -I tools/maps/skyline.py <file.osm.pbf> <district key> [<district key> ...]

writes data/maps/<key>_skyline.json for each district (the same local metres as its map file, made by
import_city.py's Frame round its CITIES bounds):
  "cell": the side of the grid's squares (m), "origin": [x, z] of square (0, 0)'s corner, "cols", "rows"
  "built": per square (row by row) the share of its ground under buildings (0..1, two decimals), the
           district's own squares and those further than REACH past its edge left at 0
  "height": per square the buildings' mean height there (m, by their footprints; their own height or
            building:levels where mapped, SURROUND_LEVELS floors where not)
  "filled": how many squares had no buildings mapped but stand in a residential, commercial, retail or
            industrial landuse area, so take that land's usual share (FILL) and SURROUND_LEVELS floors
            (round the old quarters of Riyadh and Jeddah OSM has the streets and the land but few buildings)
  "tall": buildings of TALL metres or more within FAR metres of the district's middle and outside it:
          {"poly": [[x, z], ...], "min": m, "height": m, "name", "name_ar"} (OSM's 3D parts, building:part,
          stand in for the outline they are in, as OSM's Simple 3D Buildings has it)
Two passes over the file: the nodes near the districts and the buildings round them first, then the
nodes of the tall buildings further out. Data: OpenStreetMap contributors, ODbL 1.0.
"""
import importlib.util
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from pbf_extract import blobs, deltas, fields, packed  # noqa: E402

spec = importlib.util.spec_from_file_location("import_city", HERE / "import_city.py")
ic = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ic)

CELL = 50.0
# How far past the district's edge the grid goes (m): beyond it the haze hides everything (the
# cities' fog, 0.0016 to 0.002 a metre, leaves 4% at 2 km).
REACH = 1500.0
FAR = 12000.0
TALL = 30.0
LEVEL_H = 3.4
# The share of a square under buildings in a landuse area with none mapped: (share, height or None
# for SURROUND_LEVELS floors). Lower than a mapped quarter's own, the streets between them unmapped.
FILL = {"residential": (0.34, None), "commercial": (0.42, None), "retail": (0.42, None), "industrial": (0.3, 8.0)}
# Below this share of mapped buildings a landuse square counts as unmapped.
UNMAPPED = 0.05
# Floors of the buildings round each district where OSM gives none: the modern city round it, not
# the old quarter's own (its "levels" in CITIES).
SURROUND_LEVELS = {"riyadh": 3, "cairo": 5, "damascus": 4, "dubai": 4, "abudhabi": 10, "jeddah": 4,
                   "riyadh_olaya": 4, "jeddah_hamra": 4, "cairo_downtown": 7, "amman": 4, "deira": 4,
                   "baghdad": 3, "tripoli": 4, "algiers": 5, "beirut": 6, "khartoum": 2}


def num(v):
    try:
        return float(str(v).split(";")[0].replace("m", "").replace(",", ".").strip())
    except ValueError:
        return None


def heights(tags, levels):
    """(min, top) of a building or part in metres from its tags; top None when none is mapped."""
    top = num(tags.get("height", ""))
    if top is None and num(tags.get("building:levels", "")) is not None:
        top = num(tags["building:levels"]) * LEVEL_H + (1.0 if tags.get("roof:shape") not in (None, "flat") else 0.0)
    low = num(tags.get("min_height", ""))
    if low is None and num(tags.get("building:min_level", "")) is not None:
        low = num(tags["building:min_level"]) * LEVEL_H
    return (low or 0.0), top


def area(poly):
    return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                   for i in range(len(poly)))) / 2.0


def centroid(poly):
    return [sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)]


def inside(p, poly):
    out = False
    j = len(poly) - 1
    for i in range(len(poly)):
        a, b = poly[i], poly[j]
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            out = not out
        j = i
    return out


def simplify(poly, most=16):
    """At most `most` corners: every k-th, the footprint's outline kept (a far tower needs no more)."""
    if len(poly) <= most:
        return poly
    step = len(poly) / most
    return [poly[int(i * step)] for i in range(most)]


class District:
    def __init__(self, key):
        meta = ic.CITIES[key]
        self.key = key
        self.frame = ic.Frame(meta["bbox"])
        s, w, n, e = meta["bbox"]
        self.half = [(e - w) * self.frame.kx / 2.0, (n - s) * self.frame.kz / 2.0]
        dlat = (self.half[1] + REACH) / self.frame.kz
        dlon = (self.half[0] + REACH) / self.frame.kx
        self.near = (self.frame.lat0 - dlat, self.frame.lon0 - dlon, self.frame.lat0 + dlat, self.frame.lon0 + dlon)
        flat, flon = FAR / self.frame.kz, FAR / self.frame.kx
        self.far = (self.frame.lat0 - flat, self.frame.lon0 - flon, self.frame.lat0 + flat, self.frame.lon0 + flon)
        self.cols = int(math.ceil((self.half[0] + REACH) * 2.0 / CELL))
        self.rows = int(math.ceil((self.half[1] + REACH) * 2.0 / CELL))
        self.origin = [-self.cols * CELL / 2.0, -self.rows * CELL / 2.0]
        self.built = [0.0] * (self.cols * self.rows)
        self.hsum = [0.0] * (self.cols * self.rows)
        self.levels = SURROUND_LEVELS.get(key, 3)
        self.fill = [None] * (self.cols * self.rows)   # (share, height) from landuse
        self.tall = {}      # way id -> {"poly", "min", "height", "name", "name_ar", "part"}
        self.pending = {}   # way id -> (refs, tags) of tall ones whose nodes are further out

    def in_near(self, lat, lon):
        s, w, n, e = self.near
        return s <= lat <= n and w <= lon <= e

    def in_far(self, lat, lon):
        s, w, n, e = self.far
        return s <= lat <= n and w <= lon <= e

    def own(self, x, z):
        return abs(x) <= self.half[0] and abs(z) <= self.half[1]

    def add_building(self, poly, tags):
        """One building round the district: its footprint spread over the grid's squares it is in
        (by its middle; a building is smaller than a square or near it)."""
        c = centroid(poly)
        if self.own(c[0], c[1]):
            return
        col = int((c[0] - self.origin[0]) // CELL)
        row = int((c[1] - self.origin[1]) // CELL)
        if not (0 <= col < self.cols and 0 <= row < self.rows):
            return
        a = area(poly)
        if a < 8.0 or a > 40000.0:
            return
        _, top = heights(tags, self.levels)
        k = row * self.cols + col
        self.built[k] += a
        self.hsum[k] += a * (top if top is not None else self.levels * LEVEL_H)

    def add_land(self, poly, use):
        """A landuse area: every square whose middle is in it (and outside the district) takes its fill."""
        share, top = FILL[use]
        top = top if top is not None else self.levels * LEVEL_H
        xs = [p[0] for p in poly]
        zs = [p[1] for p in poly]
        c0 = max(0, int((min(xs) - self.origin[0]) // CELL))
        c1 = min(self.cols - 1, int((max(xs) - self.origin[0]) // CELL))
        r0 = max(0, int((min(zs) - self.origin[1]) // CELL))
        r1 = min(self.rows - 1, int((max(zs) - self.origin[1]) // CELL))
        for row in range(r0, r1 + 1):
            z = self.origin[1] + (row + 0.5) * CELL
            for col in range(c0, c1 + 1):
                x = self.origin[0] + (col + 0.5) * CELL
                if self.own(x, z) or not inside([x, z], poly):
                    continue
                k = row * self.cols + col
                if self.fill[k] is None or self.fill[k][0] < share:
                    self.fill[k] = (share, top)

    def add_tall(self, wid, poly, tags):
        low, top = heights(tags, self.levels)
        if top is None or top < TALL:
            return
        c = centroid(poly)
        if self.own(c[0], c[1]) or math.hypot(c[0], c[1]) > FAR:
            return
        self.tall[wid] = {"poly": [[round(p[0], 1), round(p[1], 1)] for p in simplify(poly)], "min": round(low, 1),
                          "height": round(top, 1), "name": tags.get("name:en", tags.get("name", "")),
                          "name_ar": tags.get("name:ar", ""), "part": "building:part" in tags}

    def write(self, out_dir):
        cell_area = CELL * CELL
        built = []
        height = []
        filled = 0
        for k in range(len(self.built)):
            share = min(self.built[k] / cell_area, 1.0)
            if share < UNMAPPED and self.fill[k] is not None:
                filled += 1
                built.append(self.fill[k][0])
                height.append(round(self.fill[k][1], 1))
                continue
            built.append(round(share, 2))
            height.append(round(self.hsum[k] / self.built[k], 1) if self.built[k] > 0 else 0.0)
        # OSM's 3D parts stand in for the outline they are in.
        parts = [t for t in self.tall.values() if t["part"]]
        tall = []
        for t in self.tall.values():
            if not t["part"] and any(inside(centroid(p["poly"]), t["poly"]) for p in parts):
                continue
            tall.append({k: v for k, v in t.items() if k != "part"})
        tall.sort(key=lambda t: -t["height"])
        data = {"cell": CELL, "origin": [round(self.origin[0], 1), round(self.origin[1], 1)], "cols": self.cols,
                "rows": self.rows, "built": built, "height": height, "filled": filled, "tall": tall,
                "credits": ["Map data © OpenStreetMap contributors (ODbL 1.0)"]}
        path = out_dir / f"{self.key}_skyline.json"
        path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        covered = sum(1 for b in built if b > 0.05)
        print(f"{self.key}: {self.cols} x {self.rows} squares of {CELL:.0f} m, {covered} built on ({filled} from landuse); "
              f"{len(tall)} tall buildings within {FAR / 1000:.0f} km"
              + (f" (tallest {tall[0]['height']:.0f} m {tall[0]['name'] or tall[0]['name_ar']})" if tall else ""), flush=True)


def is_building(tags):
    return ("building" in tags and tags["building"] != "no") or "building:part" in tags


def read(path, pass_no, districts, nodes, wanted, lands):
    """Pass 1: the nodes near any district (into `nodes`) and the ways; pass 2: the nodes in `wanted`."""
    blocks = 0
    # (One box round every district's near box, to pass over the rest of the country quickly.)
    box = (min(d.near[0] for d in districts), min(d.near[1] for d in districts),
           max(d.near[2] for d in districts), max(d.near[3] for d in districts))
    for kind, raw in blobs(path):
        if kind != "OSMData":
            continue
        blocks += 1
        if blocks % 1000 == 0:
            print(f"  pass {pass_no}: {blocks} blocks, {len(nodes)} nodes", flush=True)
        strings = []
        groups = []
        gran, lat_off, lon_off = 100, 0, 0
        for f, _, v in fields(raw):
            if f == 1:
                strings = [x.decode("utf-8", "replace") for ff, _, x in fields(v) if ff == 1]
            elif f == 2:
                groups.append(v)
            elif f == 17:
                gran = v
            elif f == 19:
                lat_off = v
            elif f == 20:
                lon_off = v
        for g in groups:
            for f, _, v in fields(g):
                if f == 2:
                    ids = lats = lons = None
                    for ff, _, vv in fields(v):
                        if ff == 1:
                            ids = deltas(packed(vv))
                        elif ff == 8:
                            lats = deltas(packed(vv))
                        elif ff == 9:
                            lons = deltas(packed(vv))
                    for idx, nid in enumerate(ids):
                        lat = 1e-9 * (lat_off + gran * lats[idx])
                        lon = 1e-9 * (lon_off + gran * lons[idx])
                        if pass_no == 1:
                            if box[0] <= lat <= box[2] and box[1] <= lon <= box[3] and any(d.in_near(lat, lon) for d in districts):
                                nodes[nid] = (lat, lon)
                        elif nid in wanted:
                            nodes[nid] = (lat, lon)
                elif f == 3 and pass_no == 1:
                    wid, keys, vals, refs = 0, [], [], []
                    for ff, _, vv in fields(v):
                        if ff == 1:
                            wid = vv
                        elif ff == 2:
                            keys = packed(vv)
                        elif ff == 3:
                            vals = packed(vv)
                        elif ff == 8:
                            refs = deltas(packed(vv))
                    if len(refs) < 4:
                        continue
                    tags = {strings[a]: strings[b] for a, b in zip(keys, vals)}
                    if tags.get("landuse") in FILL and refs[0] == refs[-1]:
                        if any(r in nodes for r in refs):
                            lands.append((refs, tags["landuse"]))
                            wanted.update(r for r in refs if r not in nodes)
                        continue
                    if not is_building(tags):
                        continue
                    _, top = heights(tags, 0)
                    tall = top is not None and top >= TALL
                    if all(r in nodes for r in refs):
                        for d in districts:
                            poly = [d.frame.xz(*nodes[r]) for r in refs[:-1]]
                            if "building" in tags:
                                d.add_building(poly, tags)
                            if tall:
                                d.add_tall(wid, poly, tags)
                    elif tall:
                        for d in districts:
                            d.pending[wid] = (refs, tags)
                            wanted.update(refs)
    return blocks


def main():
    pbf = sys.argv[1]
    districts = [District(k) for k in sys.argv[2:]]
    nodes = {}
    wanted = set()
    lands = []
    read(pbf, 1, districts, nodes, wanted, lands)
    print(f"pass 1 done: {len(nodes)} nodes near, {len(lands)} landuse areas, {len(wanted)} nodes further out "
          "(of tall buildings and of those areas)", flush=True)
    far_nodes = {}
    if wanted:
        read(pbf, 2, districts, far_nodes, wanted, [])
        for d in districts:
            for wid, (refs, tags) in d.pending.items():
                if all(r in far_nodes for r in refs):
                    lat, lon = far_nodes[refs[0]]
                    if d.in_far(lat, lon):
                        d.add_tall(wid, [d.frame.xz(*far_nodes[r]) for r in refs[:-1]], tags)
    for refs, use in lands:
        if not all(r in nodes or r in far_nodes for r in refs):
            continue
        for d in districts:
            ll = [nodes.get(r) or far_nodes[r] for r in refs[:-1]]
            if any(d.in_near(lat, lon) for lat, lon in ll):
                d.add_land([d.frame.xz(lat, lon) for lat, lon in ll], use)
    out = HERE.parent.parent / "data" / "maps"
    for d in districts:
        d.write(out)


if __name__ == "__main__":
    main()
