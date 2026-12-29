"""What each wall and street of a district is made of, by place, for the bullets' marks and dust
(Source/WorldOfWarriors/Fx/WowFxSurfaces.h). Reads the district's own export (Import/Cities/<name>,
written by Tools/export_city.sh) and writes Import/Fx/surfaces_<name>.bin, which Tools/import_fx.py
brings in. Needs numpy.
    python3 Tools/make_surfaces.py riyadh"""

import json
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CELL = 0.5          # metres (UWowFxSurfaces::Cell)
STEP = 0.2          # between two points taken on a face
PLACES = {"riyadh": (0.0, -50.0)}   # (as Tools/import_city.py's)
SAND, CONCRETE, METAL, PLASTER, LIMESTONE, MUD, ASPHALT, WOOD, GLASS, WATER, CLOTH, TILE = 1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13


def kind(look):
    """The rules' surface (Wow::Fx::Surface) of one of the export's materials; None: not to be struck."""
    what, picture = look["kind"], str(look["textures"].get("albedo_tex", ""))
    p = look["params"]
    if what == "ground":
        if p.get("desert", 0) > 0.5:
            return SAND
        return ASPHALT if "asphalt" in picture else TILE if "Paving" in picture else SAND
    if what == "building":
        return LIMESTONE if "sandstone" in picture else MUD if "mud" in picture else PLASTER
    if what in ("own_car",):
        return METAL
    if what in ("own_car_glass", "lit_windows"):
        return GLASS
    if what in ("openings", "own_fronts", "own_wares"):
        return WOOD
    if what in ("shop_signs", "street_names"):
        return METAL
    if what == "furniture":
        return CLOTH if "weave" in look["textures"] else METAL
    if what == "haven":
        return PLASTER
    if what in ("grass", "skyline", "skyline_tall", "skyline_far"):
        return None
    for word, is_ in (("frond", None), ("bark", WOOD), ("wood", WOOD), ("door_planks", WOOD), ("crate", WOOD), ("cardboard", WOOD), ("tyre", CLOTH), ("trashbag", CLOTH), ("hessian", CLOTH),
                      ("shutter", METAL), ("utility", METAL), ("barrel", METAL), ("Barrel", METAL), ("jerrycan", METAL), ("trash_can", METAL), ("military", METAL), ("concrete", CONCRETE),
                      ("sandstone", LIMESTONE), ("mud", MUD), ("pot_clay", TILE), ("vase", TILE), ("sand", SAND), ("dirt", SAND), ("rocks", LIMESTONE), ("plaster", PLASTER), ("plastic", WOOD)):
        if word in picture:
            return is_
    return METAL if p.get("metallic", 0) > 0.4 else PLASTER


def light(look):
    c = look["params"].get("albedo")
    c = c if isinstance(c, list) and len(c) > 2 else [0.8, 0.8, 0.8]
    return int(np.clip(np.dot(np.asarray(c[:3], float), (0.3, 0.59, 0.11)) * 15, 0, 15))


def points(a, b, c):
    """Points spread over triangles, STEP apart: many triangles at once, by how many each needs."""
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5
    n = np.cross(b - a, c - a)
    n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
    many = np.clip(np.ceil(area / (STEP * STEP) * 1.3), 1, 200000).astype(np.int64)
    which = np.repeat(np.arange(len(a)), many)
    k = np.arange(len(which)) - np.repeat(np.cumsum(many) - many, many)
    # (A low-discrepancy pair: even cover without a grid's rows.)
    u, v = (k * 0.7548776662 + 0.5) % 1.0, (k * 0.5698402910 + 0.5) % 1.0
    over = u + v > 1
    u, v = np.where(over, 1 - u, u), np.where(over, 1 - v, v)
    return a[which] + (b - a)[which] * u[:, None] + (c - a)[which] * v[:, None], n[which]


def main():
    name = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    folder = os.path.join(ROOT, "Import", "Cities", name)
    with open(os.path.join(folder, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    raw = np.memmap(os.path.join(folder, "city.bin"), np.uint8, "r")
    looks = [(kind(m), light(m)) for m in city["materials"]]
    keys, kinds = [], []
    # (No bullet that matters flies farther than this from the middle of what is played on.)
    middle, reach = np.asarray(PLACES.get(name, city["play"]["centre"]), float), 200.0

    def take(tri, look):
        what, pale = looks[look]
        if what is None:
            return
        tri = tri[np.linalg.norm(tri.mean(1)[:, [0, 2]] - middle, axis=1) < reach + 60]
        for i in range(0, len(tri), 60000):
            t = tri[i:i + 60000]
            p, n = points(t[:, 0], t[:, 1], t[:, 2])
            # The rules' metres (x, y up, z) as Unreal's (-z, x, y).
            q = np.floor(np.column_stack([-p[:, 2], p[:, 0], p[:, 1]]) / CELL).astype(np.int64)
            m = np.abs(np.column_stack([-n[:, 2], n[:, 0], n[:, 1]]))
            side = np.where((m[:, 2] >= m[:, 0]) & (m[:, 2] >= m[:, 1]), 0, np.where(m[:, 0] >= m[:, 1], 1, 2))
            ok = (np.linalg.norm(p[:, [0, 2]] - middle, axis=1) < reach) & (np.abs(q[:, 0]) < 8000) & (np.abs(q[:, 1]) < 8000) & (q[:, 2] > -500) & (q[:, 2] < 60)
            k = ((q[:, 0] + 8192) << 34) | ((q[:, 1] + 8192) << 20) | ((q[:, 2] + 512) << 4) | side
            k, count = np.unique(k[ok], return_counts=True)
            # How much of the square it fills rides along: the most of it wins.
            keys.append(k)
            kinds.append((np.minimum(count, 65535).astype(np.int64) << 8) | (pale << 4) | what)

    places = {i["mesh"]: np.frombuffer(raw[i["at"]:i["at"] + i["count"] * 80], np.float32).reshape(-1, 20) for i in city["instances"]}
    for m in city["meshes"]:
        for s in m["sections"]:
            if looks[s["material"]][0] is None:
                continue
            tri = read(raw, s)
            if "origin" in m:
                take(tri + np.asarray(m["origin"], np.float32), s["material"])
            elif m["name"] in places:
                at = places[m["name"]]
                if len(tri) > 6000:
                    tri = tri[:: len(tri) // 6000 + 1]
                for i in range(0, len(at), 200):
                    part = at[i:i + 200]
                    basis = part[:, :9].reshape(-1, 3, 3)       # (rows: its three columns)
                    world = np.einsum("tvk,nkj->ntvj", tri, basis) + part[:, None, None, 9:12]
                    take(world.reshape(-1, 3, 3), s["material"])
    k, w = np.concatenate(keys), np.concatenate(kinds)
    order = np.lexsort((w, k))
    k, w = k[order], w[order]
    last = np.append(k[1:] != k[:-1], True)
    k, w = k[last], (w[last] & 255).astype(np.uint8)
    out = os.path.join(ROOT, "Import", "Fx", "surfaces_%s.bin" % name)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "wb") as f:
        f.write(np.int32(len(k)).tobytes() + k.astype(np.int64).tobytes() + w.tobytes())
    print("%s: %d squares" % (out, len(k)), {int(q): int((w & 15 == q).sum()) for q in np.unique(w & 15)})


def read(raw, s):
    at, v, i = s["at"], s["vertices"], s["indices"]
    p = np.frombuffer(raw[at:at + v * 12], np.float32).reshape(-1, 3)
    return p[np.frombuffer(raw[index_at(s):index_at(s) + i * 4], np.uint32)].reshape(-1, 3, 3)


def index_at(s):
    """After the vertices' places, normals, the two coordinates and the colours (WowCityLibrary.cpp ReadSection)."""
    return s["at"] + s["vertices"] * (12 + 12 + 8 + 8 + 4)


if __name__ == "__main__":
    main()
