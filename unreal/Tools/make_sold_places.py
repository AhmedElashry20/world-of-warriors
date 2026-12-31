"""Where the first version set out what the shops sell, read back out of a district's export: unreal/Import/Cities/<name>/sold.json
(not in git), for Tools/import_sold.py to put the kit's own things there (Tools/streets/sold.py).

    python3 Tools/make_sold_places.py beirut [algiers ...]        (needs numpy and scipy)

The flat crates, sacks, robes, pots, basins, rolls, loaves and cartons (assets/models/own/wares) were merged into the
blocks' own meshes, so no list of them is left. Each is known by the places its corners have on their picture, which no two
kinds share, and its corners come in one order wherever it stands: from them its place and its turn follow."""

import collections
import json
import math
import os
import struct
import sys

import numpy as np
from scipy.spatial import cKDTree

import make_ambience_places as places

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
WARES = os.path.join(REPO, "assets", "models", "own", "wares", "wares.glb")
SHEET = 2048


def pieces():
    """The kinds as they were modelled: {name: (corners, places on the picture)}."""
    with open(WARES, "rb") as f:
        b = f.read()
    n = struct.unpack("<I", b[12:16])[0]
    j, body, out = json.loads(b[20:20 + n]), b[28 + n:], {}

    def rows(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(body, "<f4", a["count"] * wide, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, wide).astype(float)
    for m in j["meshes"]:
        at = m["primitives"][0]["attributes"]
        out[m["name"]] = (rows(at["POSITION"]), rows(at["TEXCOORD_0"]))
    return out


def turned(a, b):
    """The turn, the size and the move that lay the points `a` on `b` best (rows: the ways of a's own axes)."""
    ca, cb = a.mean(0), b.mean(0)
    u, s, v = np.linalg.svd((a - ca).T @ (b - cb))
    d = np.array([1.0, 1.0, np.sign(np.linalg.det(u @ v))])
    m = u @ np.diag(d) @ v
    k = (s * d).sum() / ((a - ca) ** 2).sum()
    return m, k, cb - ca @ m * k


def order_of(own, seen):
    """Which of its own corners each of those seen is (the export has them in another order): the nearest, tried from all round."""
    best = None
    for deg in range(0, 360, 3):
        c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        q = own @ np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
        q = q - (q.min(0) + q.max(0)) / 2 + (seen.min(0) + seen.max(0)) / 2
        e, i = cKDTree(q).query(seen)
        if best is None or e.mean() < best[0]:
            best = (e.mean(), q, i)
    q, i = best[1:]
    for _ in range(30):
        m, k, o = turned(q[i], seen)
        q = q @ m * k + o
        i = cKDTree(q).query(seen)[1]
    return i


def find(name, kinds, orders):
    """Every piece of the district: (kind, foot, own axes, size, how far off the worst corner lies)."""
    city = places.City(name)
    print_of = lambda u: np.sort(np.round(u[:, 0] * SHEET) + 4096 * np.round(u[:, 1] * SHEET))  # noqa: E731
    known = [(n, len(v), u.sum(0), print_of(u)) for n, (v, u) in kinds.items()]
    out, stray = [], 0
    for mesh in city.d["meshes"]:
        mesh = dict(mesh)
        mesh.setdefault("origin", [0, 0, 0])
        for part in mesh["sections"]:
            if city.look(part)[0] != "own_wares":
                continue
            g = city.section(mesh, part)
            u, v = g["uv"].astype(float), g["v"].astype(float)
            run, k = np.vstack([[0, 0], np.cumsum(u, 0)]), 0
            while k < len(u):
                for n, long_, whole, marks in known:
                    if k + long_ <= len(u) and np.abs(run[k + long_] - run[k] - whole).max() < long_ * 2e-4 and np.abs(print_of(u[k:k + long_]) - marks).max() <= 4100:
                        break
                else:
                    k, stray = k + 1, stray + 1
                    continue
                seen = v[k:k + long_]
                k += long_
                lo, hi = seen.min(0), seen.max(0)
                if n.startswith(("pot", "basins")):
                    # (One plain colour all over: round, so its middle is enough, and its measures tell it from anything else of that colour.)
                    size, own = hi - lo, np.ptp(kinds[n][0], 0)
                    by = size[1] / own[1]
                    if not (0.7 < by < 1.5 and abs(size[0] / by - own[0]) < 0.06 and abs(size[2] / by - own[2]) < 0.06):
                        stray += long_
                        k -= long_ - 1
                        continue
                    out.append((n, np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]), np.eye(3), by, 0.0, lo, hi, seen[seen[:, 1].argmin()]))
                    continue
                if n not in orders:
                    orders[n] = order_of(kinds[n][0], seen)
                own = kinds[n][0][orders[n]]
                m, by, o = turned(own, seen)
                out.append((n, o, m, by, float(np.abs(own @ m * by + o - seen).max()), lo, hi, seen[seen[:, 1].argmin()]))
    return out, stray


def main(names):
    kinds, orders = pieces(), {}
    for name in names:
        found, stray = find(name, kinds, orders)
        kept = [f for f in found if f[4] <= 0.05]
        far = len(found) - len(kept)
        rows = []
        for n, foot, m, by, _, lo, hi, low_ in kept:
            own = kinds[n][0]
            # What it fills, in its own axes: only what lies in there is taken away.
            low, high = (own.min(0) * by, own.max(0) * by) if not n.startswith(("pot", "basins")) else (lo - foot, hi - foot)
            mid = foot + ((low + high) / 2) @ m
            rows.append({"kind": n, "at": np.round(foot, 4).tolist(), "axes": np.round(m, 5).tolist(), "size": round(float(by), 4), "mid": np.round(mid, 4).tolist(), "wide": np.round(high - low, 4).tolist(), "low": np.round(low_, 4).tolist()})
        path = os.path.join(HERE, "..", "Import", "Cities", name, "sold.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(rows, f)
        print("%s: %d pieces (%s), %d put aside as not lying as their kind does, %d corners of other things" % (
            name, len(rows), ", ".join("%d %s" % (v, k) for k, v in collections.Counter(r["kind"].split("_")[0] for r in rows).most_common()), far, stray))


if __name__ == "__main__":
    main(sys.argv[1:])
