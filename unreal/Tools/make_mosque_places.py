"""Where the first version drew a mosque's windows, portals and cresting, read back out of a district's export:
unreal/Import/Cities/<name>/mosques.json (not in git), for Tools/import_mosques.py to put the kit's own there
(Tools/streets/mosque.py).

    python3 Tools/make_mosque_places.py beirut [algiers ...]        (needs numpy and scipy)

They were drawn flat on the walls, in one shape for every town, and merged into the blocks' meshes. Each is known by its
measures: a panel 1.64 m wide with a glass a metre wide a centimetre before it is a window, one of 2.74 m from the ground
up a portal, a band 22 cm high with a row of merlons over it the top of a wall."""

import json
import os
import sys

import numpy as np
from scipy.spatial import cKDTree

import make_ambience_places as places

HERE = os.path.dirname(os.path.abspath(__file__))


def quads(city):
    """Every upright four-sided face of the openings: its lower corners, its foot and its top."""
    out = []
    for mesh in city.d["meshes"]:
        mesh = dict(mesh)
        mesh.setdefault("origin", [0, 0, 0])
        for part in mesh["sections"]:
            if city.look(part)[0] != "openings":
                continue
            v = np.asarray(city.section(mesh, part)["v"], float)
            if len(v) < 4:
                continue
            a, b, c, d = v[:-3], v[1:-2], v[2:-1], v[3:]
            flat = lambda p, q: np.abs(p[:, [0, 2]] - q[:, [0, 2]]).max(1) < 0.004  # noqa: E731
            # (A face's corners go round it, whichever comes first: along the foot, or up a side.)
            for p, q, r, s in ((a, b, c, d), (b, c, d, a), (c, d, a, b), (d, a, b, c)):
                k = (np.abs(p[:, 1] - q[:, 1]) < 0.003) & (np.abs(r[:, 1] - s[:, 1]) < 0.003) & flat(q, r) & flat(p, s) & (r[:, 1] > p[:, 1] + 0.05)
                out.append(np.column_stack([p[k][:, [0, 2]], q[k][:, [0, 2]], p[k][:, 1], r[k][:, 1]]))
    q = np.vstack(out) if out else np.zeros((0, 6))
    return q, np.hypot(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1])


def main(names):
    for name in names:
        q, wide = quads(places.City(name))
        mid, tall = (q[:, :2] + q[:, 2:4]) / 2, q[:, 5] - q[:, 4]
        out = {"windows": [], "portals": [], "walls": []}
        for kind, panel, glass, foot in (("windows", 1.64, 1.0, 0.9), ("portals", 2.74, 2.1, 0.0)):
            i, j = np.where((np.abs(wide - panel) < 0.004) & (np.abs(q[:, 4] - foot) < 0.02) & (tall > 1.0))[0], np.where(np.abs(wide - glass) < 0.004)[0]
            if not len(i) or not len(j):
                continue
            tree, seen = cKDTree(mid[j]), set()
            for k in i:
                near = [j[n] for n in tree.query_ball_point(mid[k], 0.02) if abs(q[j[n], 5] - q[k, 5]) < 0.004]
                near = [n for n in near if 0.005 < np.hypot(*(mid[n] - mid[k])) < 0.016]
                if not near:
                    continue
                way = mid[near[0]] - mid[k]
                way = way / np.hypot(*way)
                # (To the wall's own face, 4 cm behind the panel; square to the panel's foot, which is long enough to be exact.)
                along = (q[k, 2:4] - q[k, :2]) / wide[k]
                square = np.array([along[1], -along[0]])
                way = square * np.sign(square @ way)
                at = mid[k] - way * 0.04
                key = tuple(np.round(at, 2))
                if key in seen:
                    continue
                seen.add(key)
                out[kind].append({"at": np.round(at, 4).tolist(), "out": np.round(way, 5).tolist(), "spring": round(float(q[k, 5]), 3), "low": np.round([q[k, 0], q[k, 4], q[k, 1]], 4).tolist()})
        i = np.where((np.abs(tall - 0.22) < 0.004) & (wide > 2.9))[0]
        j = np.where((np.abs(tall - 0.45) < 0.004) & (np.abs(wide - 0.5) < 0.004))[0]
        if len(j):
            tree, seen = cKDTree(mid[j]), set()
            for k in i:
                along = (q[k, 2:4] - q[k, :2]) / wide[k]
                square = np.array([along[1], -along[0]])
                h = q[k, 5] + 0.34
                near = np.array([j[n] for n in tree.query_ball_point(mid[k], wide[k] / 2 + 0.3) if abs(q[j[n], 4] - h) < 0.01], int)
                if not len(near):
                    continue
                off, run = (mid[near] - mid[k]) @ square, (mid[near] - mid[k]) @ along
                best = None
                for s in (1.0, -1.0):
                    # (Their faces stand in the wall's own, 14 cm behind the band's.)
                    n = int(((np.abs(off * s + 0.14) < 0.01) & (np.abs(run) < wide[k] / 2)).sum())
                    best = (n, s) if best is None or n > best[0] else best
                teeth = int(wide[k] / 0.95)
                if best[0] < max(1, teeth - 1):
                    continue
                way = square * best[1]
                a, b = q[k, :2] - way * 0.14, q[k, 2:4] - way * 0.14
                key = tuple(np.round((a + b) / 2, 2))
                if key in seen:
                    continue
                seen.add(key)
                out["walls"].append({"a": np.round(a, 4).tolist(), "b": np.round(b, 4).tolist(), "out": np.round(way, 5).tolist(), "h": round(float(h), 3), "teeth": teeth, "low": np.round([q[k, 0], q[k, 4], q[k, 1]], 4).tolist()})
        path = os.path.join(HERE, "..", "Import", "Cities", name, "mosques.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(out, f)
        print("%s: %d windows, %d portals, %d walls' tops with %d merlons; springs %s, walls %.1f to %.1f m" % (
            name, len(out["windows"]), len(out["portals"]), len(out["walls"]), sum(w["teeth"] for w in out["walls"]),
            sorted({w["spring"] for w in out["windows"] + out["portals"]}), min([w["h"] for w in out["walls"]] or [0]), max([w["h"] for w in out["walls"]] or [0])))


if __name__ == "__main__":
    main(sys.argv[1:])
