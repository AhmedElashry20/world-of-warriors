#!/usr/bin/env python3
"""Cuts one district out of a local OpenStreetMap .osm.pbf extract (as the owner's Geofabrik files),
with no download and no library: the PBF format read here directly (zlib blocks of protobuf).

    python3 -I tools/maps/pbf_extract.py <file.osm.pbf> <south> <west> <north> <east> <out_dir>

writes into <out_dir>, in the shape tools/maps/fetch_city.py gets from Overpass ("out tags geom"),
so tools/maps/import_city.py reads it the same:
  osm.json        the ways with a node in the box (with their geometry out to MARGIN) and tagged nodes in it
  relations.json  the relations with a member way among those, members with their geometry
One pass: a PBF holds its nodes, then its ways, then its relations. Nodes are kept within MARGIN
degrees of the box, so ways leaving it keep their shape. Data: OpenStreetMap, ODbL 1.0.
"""
import json
import struct
import sys
import zlib
from pathlib import Path

MARGIN = 0.004


def varint(b, i):
    shift = 0
    out = 0
    while True:
        c = b[i]
        i += 1
        out |= (c & 0x7F) << shift
        if c < 0x80:
            return out, i
        shift += 7


def fields(b):
    """(field number, wire type, value) for each field of a protobuf message."""
    i = 0
    n = len(b)
    while i < n:
        key, i = varint(b, i)
        f, wt = key >> 3, key & 7
        if wt == 0:
            v, i = varint(b, i)
        elif wt == 2:
            ln, i = varint(b, i)
            v = b[i:i + ln]
            i += ln
        elif wt == 1:
            v = b[i:i + 8]
            i += 8
        elif wt == 5:
            v = b[i:i + 4]
            i += 4
        else:
            raise ValueError("wire type %d" % wt)
        yield f, wt, v


def packed(b):
    out = []
    i = 0
    n = len(b)
    while i < n:
        v, i = varint(b, i)
        out.append(v)
    return out


def zz(v):
    return (v >> 1) ^ -(v & 1)


def deltas(vals):
    out = []
    acc = 0
    for v in vals:
        acc += zz(v)
        out.append(acc)
    return out


def blobs(path):
    with open(path, "rb") as fh:
        while True:
            head = fh.read(4)
            if len(head) < 4:
                return
            hlen = struct.unpack(">I", head)[0]
            kind, size = "", 0
            for f, _, v in fields(fh.read(hlen)):
                if f == 1:
                    kind = v.decode()
                elif f == 3:
                    size = v
            raw = b""
            for f, _, v in fields(fh.read(size)):
                if f == 1:
                    raw = v
                elif f == 3:
                    raw = zlib.decompress(v)
            yield kind, raw


def main():
    path, s, w, n, e, out_dir = sys.argv[1], *map(float, sys.argv[2:6]), sys.argv[6]
    ks, kw, kn, ke = s - MARGIN, w - MARGIN, n + MARGIN, e + MARGIN
    nodes = {}
    # (Ways are kept only with a node in the box itself, as Overpass's bbox query does: with the
    # margin too, Jeddah's Qishla 500 m off came in, out past the ground's edge.)
    in_box = set()
    tagged = []
    ways = {}
    rels = []
    blocks = 0
    for kind, raw in blobs(path):
        if kind != "OSMData":
            continue
        blocks += 1
        if blocks % 500 == 0:
            print("  %d blocks, %d nodes kept, %d ways, %d relations" % (blocks, len(nodes), len(ways), len(rels)), flush=True)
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
                    ids = lats = lons = kv = None
                    for ff, _, vv in fields(v):
                        if ff == 1:
                            ids = deltas(packed(vv))
                        elif ff == 8:
                            lats = deltas(packed(vv))
                        elif ff == 10:
                            kv = packed(vv)
                        elif ff == 9:
                            lons = deltas(packed(vv))
                    k = 0
                    for idx, nid in enumerate(ids):
                        lat = 1e-9 * (lat_off + gran * lats[idx])
                        lon = 1e-9 * (lon_off + gran * lons[idx])
                        inside = ks <= lat <= kn and kw <= lon <= ke
                        if inside:
                            nodes[nid] = (lat, lon)
                            if s <= lat <= n and w <= lon <= e:
                                in_box.add(nid)
                        if kv is not None:
                            tags = {}
                            while k < len(kv) and kv[k] != 0:
                                tags[strings[kv[k]]] = strings[kv[k + 1]]
                                k += 2
                            k += 1
                            if tags and inside and s <= lat <= n and w <= lon <= e:
                                tagged.append({"type": "node", "id": nid, "lat": lat, "lon": lon, "tags": tags})
                elif f == 3:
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
                    if not any(r in in_box for r in refs):
                        continue
                    geom = [{"lat": nodes[r][0], "lon": nodes[r][1]} for r in refs if r in nodes]
                    if len(geom) < 2:
                        continue
                    tags = {strings[a]: strings[b] for a, b in zip(keys, vals)}
                    ways[wid] = {"type": "way", "id": wid, "tags": tags, "geometry": geom}
                elif f == 4:
                    rid, keys, vals, roles, mems, types = 0, [], [], [], [], []
                    for ff, _, vv in fields(v):
                        if ff == 1:
                            rid = vv
                        elif ff == 2:
                            keys = packed(vv)
                        elif ff == 3:
                            vals = packed(vv)
                        elif ff == 8:
                            roles = packed(vv)
                        elif ff == 9:
                            mems = deltas(packed(vv))
                        elif ff == 10:
                            types = packed(vv)
                    members = []
                    for m, t, r in zip(mems, types, roles):
                        if t == 1 and m in ways:
                            members.append({"type": "way", "ref": m, "role": strings[r], "geometry": ways[m]["geometry"]})
                    if members:
                        tags = {strings[a]: strings[b] for a, b in zip(keys, vals)}
                        rels.append({"type": "relation", "id": rid, "tags": tags, "members": members})
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    (out / "osm.json").write_text(json.dumps({"elements": tagged + list(ways.values())}, ensure_ascii=False), encoding="utf-8")
    (out / "relations.json").write_text(json.dumps({"elements": rels}, ensure_ascii=False), encoding="utf-8")
    print("done: %d blocks, %d nodes in the box, %d tagged nodes, %d ways, %d relations" % (blocks, len(nodes), len(tagged), len(ways), len(rels)))


if __name__ == "__main__":
    main()
