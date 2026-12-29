"""How thick the two left forearms are that a bandage goes round (the player's own arms, and the soldier
others see): measured on the models once and kept in Tools/kit/forearms.txt, which kit.cpp reads.
    python3 unreal/Tools/kit/forearms.py        (after sh unreal/Tools/export_soldier.sh)
A line for each arm: its name, its length, then the bone it goes on as (origin, x, y, z) in the arm's own
frame: elbow at nothing, wrist along +Y, the back of the hand toward +X, the little finger's side +Z; then
17 places from elbow to wrist of 24 radii round it, from +X through +Z. Metres."""

import json
import math
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FROM = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(HERE)), "Import", "Soldier")
ARMS = (("arms", "arms.glb", "elbow_L_02", "hand_L_04", "forearm_L_03", "pink1_L_06", "point1_L_015", ("elbow_L_02", "forearm_L_03", "hand_L_04", "palm_L_05")),
        ("body", "body.glb", "CC_Base_L_Forearm", "CC_Base_L_Hand", "CC_Base_L_ForearmTwist01", "CC_Base_L_Pinky1", "CC_Base_L_Index1",
         ("CC_Base_L_Forearm", "CC_Base_L_ForearmTwist01", "CC_Base_L_ForearmTwist02", "CC_Base_L_ElbowShareBone", "CC_Base_L_Hand")))
PLACES, ROUND = 17, 24


def add(a, b, k=1.0):
    return [a[i] + b[i] * k for i in range(3)]


def dot(a, b):
    return sum(a[i] * b[i] for i in range(3))


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def unit(a):
    n = math.sqrt(dot(a, a))
    return [x / n for x in a]


class Glb:
    def __init__(self, path):
        d = open(path, "rb").read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j = json.loads(d[20:20 + n])
        self.b = d[28 + n:]

    def read(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        f = {5126: "f", 5123: "H", 5121: "B", 5125: "I"}[a["componentType"]]
        step = v.get("byteStride", struct.calcsize(f) * c)
        out = [struct.unpack_from("<%d%s" % (c, f), self.b, at + k * step) for k in range(a["count"])]
        if a.get("normalized"):
            out = [tuple(x / (65535.0 if f == "H" else 255.0) for x in q) for q in out]
        return out


def rest(m):
    """Where a bone is at rest (origin, x, y, z), from its inverse bind matrix."""
    r = [[m[c * 4 + k] for c in range(3)] for k in range(3)]
    x, y, z = r[0], r[1], r[2]
    k = 1.0 / dot(x, x)      # (its scale, the same every way)
    t = [m[12], m[13], m[14]]
    o = [-k * (x[i] * t[0] + y[i] * t[1] + z[i] * t[2]) for i in range(3)]
    return o, unit(x), unit(y), unit(z)


lines = []
for name, file, elbow, wrist, bone, little, point, own in ARMS:
    g = Glb(os.path.join(FROM, file))
    skin = g.j["skins"][0]
    joints = [g.j["nodes"][k]["name"] for k in skin["joints"]]
    binds = g.read(skin["inverseBindMatrices"])
    at = {n: rest(binds[i]) for i, n in enumerate(joints)}
    o = at[elbow][0]
    along = add(at[wrist][0], o, -1.0)
    length = math.sqrt(dot(along, along))
    y = unit(along)
    thumb = add(at[point][0], at[little][0], -1.0)
    x = unit(cross(thumb, y))                # (the back of a left hand)
    z = cross(x, y)
    mine = {i for i, n in enumerate(joints) if n in own}
    tris = []
    for mesh in g.j["meshes"]:
        for p in mesh["primitives"]:
            a = p["attributes"]
            if "JOINTS_0" not in a:
                continue
            pos, js, ws = g.read(a["POSITION"]), g.read(a["JOINTS_0"]), g.read(a["WEIGHTS_0"])
            good = [sum(w for q, w in zip(js[i], ws[i]) if q in mine) > 0.6 for i in range(len(pos))]
            loc = [(dot(add(q, o, -1.0), x), dot(add(q, o, -1.0), y), dot(add(q, o, -1.0), z)) for q in pos]
            ix = [k[0] for k in g.read(p["indices"])]
            for k in range(0, len(ix), 3):
                if good[ix[k]] and good[ix[k + 1]] and good[ix[k + 2]]:
                    tris.append((loc[ix[k]], loc[ix[k + 1]], loc[ix[k + 2]]))
    grid = []
    for i in range(PLACES):
        h = length * i / (PLACES - 1)
        near = [t for t in tris if min(v[1] for v in t) <= h <= max(v[1] for v in t)]
        row = []
        for k in range(ROUND):
            d = (math.cos(2 * math.pi * k / ROUND), math.sin(2 * math.pi * k / ROUND))
            best = 0.0
            for t in near:
                # Where the ring at this height crosses the triangle, then where the ray crosses that.
                cut = []
                for a_, b_ in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                    if (a_[1] - h) * (b_[1] - h) < 0.0:
                        s = (h - a_[1]) / (b_[1] - a_[1])
                        cut.append((a_[0] + (b_[0] - a_[0]) * s, a_[2] + (b_[2] - a_[2]) * s))
                if len(cut) != 2:
                    continue
                (ax, az), (bx, bz) = cut
                ex, ez = bx - ax, bz - az
                den = d[0] * ez - d[1] * ex
                if abs(den) < 1e-12:
                    continue
                r = (ax * ez - az * ex) / den
                s = (ax * d[1] - az * d[0]) / den
                if 0.0 <= s <= 1.0 and r > best:
                    best = r
            row.append(best)
        grid.append(row)
    # (Nothing found there: as its neighbours along the arm.)
    for i in range(PLACES):
        for k in range(ROUND):
            if grid[i][k] <= 0.0:
                near = [grid[q][k] for q in sorted(range(PLACES), key=lambda q: abs(q - i)) if grid[q][k] > 0.0]
                grid[i][k] = near[0] if near else 0.05
    b = at[bone]
    frame = [dot(add(b[0], o, -1.0), v) for v in (x, y, z)] + [dot(b[q], v) for q in (1, 2, 3) for v in (x, y, z)]
    lines.append("%s %.6f %s" % (name, length, " ".join("%.6f" % v for v in frame)))
    for row in grid:
        lines.append(" ".join("%.5f" % v for v in row))
    print(name, "%.3f m long, %.1f to %.1f mm thick" % (length, min(map(min, grid)) * 1000, max(map(max, grid)) * 1000))
with open(os.path.join(HERE, "forearms.txt"), "w") as f:
    f.write("\n".join(lines) + "\n")
