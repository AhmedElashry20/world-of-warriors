"""Makes the shapes of the places the modes are fought for: a mast and its flag, the gabions of a desert post
(wire, cloth and earth), a canvas shade on poles, a field table, a wireless set, whitewashed stones.
    python3 unreal/Tools/make_modes.py          (plain Python, a few seconds)
Writes glTF to unreal/Import/Modes; Tools/import_modes.py brings them in. All of it is our own work, but for
the scans that are joined here into one piece each: Poly Haven's, CC0 (docs/ASSETS.md), already in assets/models.

The frame here: x forward, y up, z right (metres), faces anticlockwise from outside; Unreal reads it as
its own (x forward, y right, z up)."""

import json
import math
import os
import random
import struct
import sys
from array import array

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, "unreal", "Import", "Modes")
sys.path.insert(0, HERE)
from make_desert import fbm  # noqa: E402

FLAG_LONG, FLAG_HIGH = 1.8, 1.2      # metres
MAST_HIGH = 6.4                      # AWowStrongpoint::MastHeight


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    s = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) or 1.0
    return (a[0] / s, a[1] / s, a[2] / s)


class Shape:
    """Faces by the material they are of; each part of a surface smooth in itself."""

    def __init__(self):
        self.parts = {}

    def surface(self, look, v, uv, faces):
        n = [[0.0, 0.0, 0.0] for _ in v]
        for a, b, c in faces:
            m = cross(sub(v[b], v[a]), sub(v[c], v[a]))
            for k in (a, b, c):
                for i in range(3):
                    n[k][i] += m[i]
        pos, nor, tex, index = self.parts.setdefault(look, ([], [], [], []))
        first = len(pos)
        pos.extend(v)
        nor.extend(unit(k) for k in n)
        tex.extend(uv)
        index.extend((a + first, b + first, c + first) for a, b, c in faces)

    def grid(self, look, rows, uv, closed=False):
        """A sheet through rows of points: its outside is where a row runs to the right and the next row lies above."""
        cols = len(rows[0])
        v = [p for r in rows for p in r]
        t = [p for r in uv for p in r]
        faces = []
        for i in range(len(rows) - 1):
            for j in range(cols if closed else cols - 1):
                a, b = i * cols + j, i * cols + (j + 1) % cols
                c, d = a + cols, b + cols
                faces += [(a, b, d), (a, d, c)]
        self.surface(look, v, t, faces)

    def box(self, look, at, size, soft=0.008, turn=0.0, tilt=0.0):
        """Its middle, its size (x, y, z), its edges taken off by `soft`; turned about y, then tilted about z."""
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        s = min(soft, hx * 0.8, hy * 0.8, hz * 0.8)
        ct, st, cl, sl = math.cos(turn), math.sin(turn), math.cos(tilt), math.sin(tilt)

        def put(p):
            x, y, z = p[0] * cl - p[1] * sl, p[0] * sl + p[1] * cl, p[2]
            return (at[0] + x * ct + z * st, at[1] + y, at[2] - x * st + z * ct)

        def quad(a, b, c, d, w, h):
            self.surface(look, [put(p) for p in (a, b, c, d)], [(0, h), (w, h), (w, 0), (0, 0)], [(0, 1, 2), (0, 2, 3)])

        x, y, z = hx - s, hy - s, hz - s
        quad((-x, -y, hz), (x, -y, hz), (x, y, hz), (-x, y, hz), 2 * x, 2 * y)
        quad((x, -y, -hz), (-x, -y, -hz), (-x, y, -hz), (x, y, -hz), 2 * x, 2 * y)
        quad((hx, -y, z), (hx, -y, -z), (hx, y, -z), (hx, y, z), 2 * z, 2 * y)
        quad((-hx, -y, -z), (-hx, -y, z), (-hx, y, z), (-hx, y, -z), 2 * z, 2 * y)
        quad((-x, hy, z), (x, hy, z), (x, hy, -z), (-x, hy, -z), 2 * x, 2 * z)
        quad((-x, -hy, -z), (x, -hy, -z), (x, -hy, z), (-x, -hy, z), 2 * x, 2 * z)
        # The edges and the corners.
        for sx in (-1, 1):
            for sz in (-1, 1):
                self._edge(look, put, [(sx * hx, -y, sz * z), (sx * x, -y, sz * hz), (sx * x, y, sz * hz), (sx * hx, y, sz * z)], sx * sz < 0)
            for sy in (-1, 1):
                self._edge(look, put, [(sx * hx, sy * y, -z), (sx * x, sy * hy, -z), (sx * x, sy * hy, z), (sx * hx, sy * y, z)], sx * sy > 0)
        for sy in (-1, 1):
            for sz in (-1, 1):
                self._edge(look, put, [(-x, sy * hy, sz * z), (-x, sy * y, sz * hz), (x, sy * y, sz * hz), (x, sy * hy, sz * z)], sy * sz > 0)
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    c = [(sx * hx, sy * y, sz * z), (sx * x, sy * hy, sz * z), (sx * x, sy * y, sz * hz)]
                    if sx * sy * sz < 0:
                        c.reverse()
                    self.surface(look, [put(p) for p in c], [(0, 0)] * 3, [(0, 1, 2)])

    def _edge(self, look, put, e, keep):
        if not keep:
            e = [e[3], e[2], e[1], e[0]]
        self.surface(look, [put(p) for p in e], [(0, 0), (0.01, 0), (0.01, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)])

    def tube(self, look, path, radius, sides=10, caps=True):
        """Round, along `path`; `radius`: one or one for each point."""
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(path)
        rows, uv, far = [], [], 0.0
        up = None
        for i, p in enumerate(path):
            way = unit(sub(path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]))
            if up is None:
                up = (0, 0, 1) if abs(way[1]) > 0.9 else (0, 1, 0)
            side = unit(cross(way, up))
            up = unit(cross(side, way))
            far += math.dist(p, path[i - 1]) if i else 0.0
            # (Clockwise seen along the way, so that its outside is out.)
            rows.append([add(add(p, side, radii[i] * math.cos(t)), up, -radii[i] * math.sin(t)) for t in (math.tau * k / sides for k in range(sides + 1))])
            uv.append([(k / sides * math.tau * radii[i], far) for k in range(sides + 1)])
        self.grid(look, rows, uv)
        if caps:
            for row, flip in ((rows[0], True), (rows[-1], False)):
                n = len(row) - 1
                ring = row[:n]
                mid = tuple(sum(p[k] for p in ring) / n for k in range(3))
                faces = [(n, k, (k + 1) % n) if not flip else (n, (k + 1) % n, k) for k in range(n)]
                self.surface(look, ring + [mid], [(0, 0)] * (n + 1), faces)

    def write(self, name):
        os.makedirs(OUT, exist_ok=True)
        data, views, access, prims, looks = b"", [], [], [], []
        triangles = 0
        lo_, hi_ = [1e9] * 3, [-1e9] * 3
        for look, (pos, nor, tex, index) in self.parts.items():
            lo = [min(p[k] for p in pos) for k in range(3)]
            hi = [max(p[k] for p in pos) for k in range(3)]
            lo_, hi_ = [min(a, b) for a, b in zip(lo_, lo)], [max(a, b) for a, b in zip(hi_, hi)]
            triangles += len(index)
            first = len(access)
            for a, kind, count, comp, target in ((array("f", [k for p in pos for k in p]), "VEC3", len(pos), 5126, 34962), (array("f", [k for p in nor for k in p]), "VEC3", len(pos), 5126, 34962),
                                                 (array("f", [k for p in tex for k in p]), "VEC2", len(pos), 5126, 34962), (array("I", [k for f in index for k in f]), "SCALAR", 3 * len(index), 5125, 34963)):
                raw = a.tobytes()
                views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw), "target": target})
                access.append({"bufferView": len(views) - 1, "componentType": comp, "count": count, "type": kind})
                data += raw
            access[first]["min"], access[first]["max"] = [[struct.unpack("f", struct.pack("f", x))[0] for x in e] for e in (lo, hi)]
            prims.append({"attributes": {"POSITION": first, "NORMAL": first + 1, "TEXCOORD_0": first + 2}, "indices": first + 3, "material": len(looks)})
            looks.append({"name": look, "doubleSided": look in ("cloth", "canvas")})
        with open(os.path.join(OUT, name + ".bin"), "wb") as f:
            f.write(data)
        with open(os.path.join(OUT, name + ".gltf"), "w", encoding="utf-8") as f:
            json.dump({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}], "materials": looks,
                       "meshes": [{"name": name, "primitives": prims}], "buffers": [{"uri": name + ".bin", "byteLength": len(data)}], "bufferViews": views, "accessors": access}, f)
        print("%s: %d triangles, %s, %s" % (name, triangles, " x ".join("%.2f" % (h - l) for l, h in zip(lo_, hi_)), ", ".join(self.parts)))


def mast():
    s = Shape()
    n = 9
    s.tube("pole", [(0, MAST_HIGH * k / n, 0) for k in range(n + 1)], [0.048 - 0.02 * k / n for k in range(n + 1)], 14)
    s.tube("pole", [(0, MAST_HIGH + 0.055 * math.sin(math.pi * k / 8 - math.pi / 2) + 0.05, 0) for k in range(9)], [max(0.004, 0.055 * math.cos(math.pi * k / 8 - math.pi / 2)) for k in range(9)], 12)
    # Its line, twice down to a cleat at the breast, and what is left of it wound there.
    for off in (0.0, 0.03):
        s.tube("rope", [(0.075, 1.12 + (MAST_HIGH - 1.2) * k / 6, off - 0.015 + 0.012 * math.sin(k * 1.3 + off * 40)) for k in range(7)], 0.0045, 5, False)
    s.box("pole", (0.066, 1.12, 0), (0.03, 0.16, 0.022), 0.004)
    s.tube("rope", [(0.078 + 0.018 * math.cos(k * 1.05), 1.06 + 0.12 * (k % 12) / 11, 0.03 * math.sin(k * 1.05)) for k in range(44)], 0.0045, 5, False)
    s.tube("pole", [(0, 0.0, 0), (0, 0.03, 0)], 0.13, 16)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        s.tube("pole", [(0.1 * math.cos(a), 0.03, 0.1 * math.sin(a)), (0.1 * math.cos(a), 0.055, 0.1 * math.sin(a))], 0.012, 6)
    s.write("Mast")


def foot():
    """What the mast stands in: concrete cast in a square form, limewashed, with a step."""
    s = Shape()
    s.box("white", (0, 0.11, 0), (0.86, 0.22, 0.86), 0.02)
    s.box("white", (0, 0.30, 0), (0.56, 0.18, 0.56), 0.025)
    s.write("MastFoot")


def flag():
    s = Shape()
    nx, ny = 30, 18
    # (The wind's side and the other are one sheet: the material draws both.)
    rows = [[(FLAG_LONG * i / nx, -FLAG_HIGH * j / ny, 0.0) for i in range(nx + 1)] for j in range(ny + 1)]
    s.grid("cloth", rows, [[(i / nx, j / ny) for i in range(nx + 1)] for j in range(ny + 1)])
    s.write("Flag")


def gabion():
    """One cell of a post's wall: a wire basket 1.07 m long and deep, 1.37 high, lined with cloth and filled with earth."""
    rand = random.Random(7)
    s = Shape()
    w, high = 0.535, 1.37
    for side in range(4):
        a = side * math.pi / 2
        out, along = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        n, m = 12, 15
        rows, uv = [], []
        for j in range(m + 1):
            y = high * j / m
            row, t = [], []
            for i in range(n + 1):
                u = 2.0 * i / n - 1.0
                # Its belly: the earth presses the cloth out between the wires, most of all low down.
                belly = (1 - u * u) ** 0.7 * math.sin(math.pi * min(1.0, 0.12 + 0.8 * j / m)) * (0.075 - 0.03 * j / m)
                cell = 0.008 * abs(math.sin(math.pi * (u * w + w) / 0.076)) * abs(math.sin(math.pi * y / 0.076))
                lump = 0.03 * fbm(u * 1.7 + side * 9.1, y * 1.9 + 3.3, 3)
                d = w + (belly + cell + lump * (1 - u * u) if 0 < j else 0.0)
                row.append((out[0] * d + along[0] * u * w, y, out[1] * d + along[1] * u * w))
                t.append((u * w + w, high - y))
            rows.append(row)
            uv.append(t)
        rows.reverse()
        uv.reverse()
        s.grid("gabion", rows, uv)
    # The earth in it, heaped a little and settled.
    n = 12
    rows, uv = [], []
    for j in range(n + 1):
        z = -w + 2 * w * j / n
        row = []
        for i in range(n + 1):
            x = -w + 2 * w * i / n
            edge = min(1.0, 4 * min(w - abs(x), w - abs(z)) / w)
            row.append((x, high - 0.05 + edge * (0.05 + 0.05 * fbm(x * 3 + 5, z * 3, 4)), z))
        rows.append(row)
        uv.append([(p[0], p[2]) for p in row])
    rows.reverse()
    uv.reverse()
    s.grid("earth", rows, uv)
    # The corners' coils and the rim.
    for sx in (-1, 1):
        for sz in (-1, 1):
            turns = 26
            s.tube("wire", [(sx * w + 0.016 * math.cos(k * 1.57), high * k / (turns * 4) + 0.01, sz * w + 0.016 * math.sin(k * 1.57)) for k in range(turns * 4 + 1)], 0.0028, 4, False)
        s.tube("wire", [(sx * w, high + rand.uniform(-0.006, 0.006), -w + 2 * w * k / 6) for k in range(7)], 0.0035, 5, False)
        s.tube("wire", [(-w + 2 * w * k / 6, high + rand.uniform(-0.006, 0.006), sx * w) for k in range(7)], 0.0035, 5, False)
    s.write("Gabion")


def shade():
    """A canvas on four poles, sagging, its sides hanging a hand's breadth, its ropes to pegs."""
    s = Shape()
    hx, hz, high = 1.55, 1.25, 2.12
    n, m = 22, 18

    def top(u, v):
        """u, v: -1 to 1."""
        ridge = 0.16 * (1 - abs(v)) ** 1.2
        sag = 0.17 * (1 - u * u) * (0.35 + 0.65 * v * v) + 0.05 * (1 - v * v) * abs(u)
        fold = 0.012 * math.sin(9 * u + 3 * v) * (abs(v) ** 2) + 0.02 * fbm(u * 2.2 + 4, v * 2.2, 3)
        return high + ridge - sag + fold

    rows, uv = [], []
    for j in range(m + 1):
        v = -1 + 2 * j / m
        rows.append([(hx * (-1 + 2 * i / n), top(-1 + 2 * i / n, v), hz * v) for i in range(n + 1)])
        uv.append([(hx * 2 * i / n, hz * 2 * j / m) for i in range(n + 1)])
    rows.reverse()
    uv.reverse()
    s.grid("canvas", rows, uv)
    for sv in (-1, 1):
        line = [(hx * (-1 + 2 * i / n), top(-1 + 2 * i / n, sv), hz * sv) for i in range(n + 1)]
        low = [(p[0], p[1] - 0.2 - 0.04 * abs(math.sin(i * 1.1)), p[2] + sv * 0.02 * math.sin(i * 1.7)) for i, p in enumerate(line)]
        pair = [line, low] if sv < 0 else [low, line]
        s.grid("canvas", pair, [[(hx * 2 * i / n, 0 if row is line else 0.2) for i in range(n + 1)] for row in pair])
    for sx in (-1, 1):
        for sv in (-1, 0, 1):
            x, z = sx * hx * 0.985, sv * hz * 0.985
            y = top(sx, sv)
            s.tube("wood", [(x + 0.012 * math.sin(k * 1.9 + sx + sv), y * k / 5 + 0.02 * (k == 5), z + 0.012 * math.cos(k * 1.4 + sx)) for k in range(6)], [0.03, 0.03, 0.028, 0.027, 0.026, 0.024], 8)
            if sv:
                foot_ = (x + sx * 0.8, 0.02, z + sv * 0.75)
                s.tube("rope", [(x + (foot_[0] - x) * k / 6, y + (foot_[1] - y) * k / 6 - 0.05 * math.sin(math.pi * k / 6), z + (foot_[2] - z) * k / 6) for k in range(7)], 0.005, 5, False)
                s.tube("wood", [(foot_[0] + sx * 0.03, 0.14, foot_[2] + sv * 0.03), (foot_[0] - sx * 0.02, -0.06, foot_[2] - sv * 0.02)], 0.014, 6)
    s.write("Shade")


def table():
    """A folding field table, a map spread on it under two stones and a compass."""
    s = Shape()
    s.box("olive", (0, 0.735, 0), (0.62, 0.028, 1.22), 0.006)
    for z in (-0.52, 0.52):
        for sx in (-1, 1):
            s.tube("steel", [(sx * 0.27, 0.0, z), (-sx * 0.27, 0.72, z)], 0.013, 8)
    for x in (-0.27, 0.27):
        s.tube("steel", [(x, 0.03, -0.52), (x, 0.03, 0.52)], 0.011, 8)
    n = 10
    rows = [[(-0.23 + 0.46 * i / n, 0.7515 + 0.0035 * abs(math.sin(math.pi * 2 * i / n)) + 0.003 * abs(math.sin(math.pi * 1.5 * j / n)) + (0.02 * ((i / n - 0.85) / 0.15) ** 2 if i / n > 0.85 and j < 3 else 0.0), 0.02 - 0.5 * j / n) for i in range(n + 1)] for j in range(n + 1)]
    s.grid("paper", rows, [[(i / n, j / n) for i in range(n + 1)] for j in range(n + 1)])
    s.tube("steel", [(0.12, 0.755, -0.08), (0.12, 0.77, -0.08)], 0.032, 14)
    s.write("FieldTable")


def wireless():
    """A set in its case: dials, sockets, a handset on its cord, a whip aerial."""
    s = Shape()
    s.box("olive", (0, 0.135, 0), (0.29, 0.27, 0.36), 0.014)
    s.box("rubber", (0.147, 0.15, 0), (0.012, 0.2, 0.32), 0.004)
    s.box("glass", (0.156, 0.2, -0.05), (0.006, 0.05, 0.13), 0.002)
    for z, y, r in ((0.08, 0.2, 0.024), (0.08, 0.13, 0.018), (0.02, 0.1, 0.015), (-0.04, 0.1, 0.015), (-0.1, 0.1, 0.015)):
        s.tube("steel", [(0.15, y, z), (0.178, y, z)], [r, r * 0.86], 12)
    for k in range(9):
        s.box("steel", (0.155, 0.085 + 0.011 * (k % 3), 0.115 + 0.016 * (k // 3)), (0.006, 0.006, 0.011), 0.001)
    for z in (-0.187, 0.187):
        s.box("steel", (0, 0.2, z), (0.12, 0.018, 0.012), 0.003)
    s.tube("rubber", [(0.06, 0.278, -0.09), (0.06, 0.31, -0.07), (0.06, 0.318, 0), (0.06, 0.31, 0.07), (0.06, 0.278, 0.09)], 0.009, 8)
    # The handset lies by it.
    s.tube("rubber", [(0.29, 0.03, -0.11), (0.3, 0.045, -0.06), (0.3, 0.05, 0.0), (0.3, 0.045, 0.06), (0.29, 0.03, 0.11)], [0.026, 0.017, 0.015, 0.017, 0.026], 10)
    s.tube("rubber", [(0.155 + 0.14 * k / 60 + 0.013 * math.cos(k * 1.3), 0.03 + 0.01 * math.sin(k * 1.3), -0.1 - 0.035 * math.sin(math.pi * k / 60)) for k in range(61)], 0.0035, 5, False)
    # The aerial, bending a little at its top.
    s.tube("steel", [(-0.1, 0.26, 0.13), (-0.1, 0.33, 0.13)], [0.017, 0.012], 10)
    s.tube("steel", [(-0.1 - 0.11 * (k / 12) ** 2.4, 0.33 + 2.1 * k / 12, 0.13 + 0.03 * (k / 12) ** 2) for k in range(13)], [0.006 - 0.0035 * k / 12 for k in range(13)], 6)
    s.write("Wireless")


def stones():
    """Field stones, limewashed: what a post marks its edge with."""
    for which, (sx, sy, sz) in enumerate(((0.17, 0.11, 0.13), (0.14, 0.12, 0.16), (0.2, 0.1, 0.12))):
        s = Shape()
        n, m = 18, 11
        rows, uv = [], []
        for j in range(m + 1):
            f = math.pi * j / m
            row = []
            for i in range(n + 1):
                t = math.tau * (i % n) / n
                d = (math.sin(f) * math.cos(t), math.cos(f), math.sin(f) * math.sin(t))
                r = 1.0 + 0.34 * fbm(d[0] * 1.3 + which * 7.7, d[1] * 1.3 + d[2] * 1.9 + 2.1, 3)
                row.append((d[0] * sx * r, max(-0.03, d[1] * sy * r + sy * 0.62), d[2] * sz * r))
            rows.append(row)
            uv.append([(i / n * 0.8, j / m * 0.4) for i in range(n + 1)])
        s.grid("white", rows, uv)
        s.write("Stone_%d" % which)


SCANS = ("sandbag_wall_01", "concrete_road_barrier_02", "wooden_crate_01", "wooden_crate_02", "ammo_box", "metal_jerrycan", "old_tyre", "folding_wooden_stool")


def scan(name):
    """A scan as one piece: a crate and its lid and latch, each where it belongs, without its pictures."""
    folder = os.path.join(REPO, "assets", "models", name)
    with open(os.path.join(folder, name + ".gltf"), encoding="utf-8") as f:
        g = json.load(f)
    with open(os.path.join(folder, g["buffers"][0]["uri"]), "rb") as f:
        data = f.read()

    def read(k):
        a = g["accessors"][k]
        view = g["bufferViews"][a["bufferView"]]
        code, size = {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2)}[a["componentType"]]
        n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        at, step = view.get("byteOffset", 0) + a.get("byteOffset", 0), view.get("byteStride", n * size)
        return [struct.unpack_from("<%d%s" % (n, code), data, at + i * step) for i in range(a["count"])]

    def turn(q, v):
        t = cross(q[:3], v)
        t = (2 * t[0], 2 * t[1], 2 * t[2])
        u = cross(q[:3], t)
        return (v[0] + q[3] * t[0] + u[0], v[1] + q[3] * t[1] + u[1], v[2] + q[3] * t[2] + u[2])

    s = Shape()
    pos, nor, tex, index = s.parts.setdefault(name, ([], [], [], []))
    for node in g["nodes"]:
        if "mesh" not in node:
            continue
        move, q, size = node.get("translation", (0, 0, 0)), node.get("rotation", (0, 0, 0, 1)), node.get("scale", (1, 1, 1))
        for part in g["meshes"][node["mesh"]]["primitives"]:
            first = len(pos)
            pos.extend(add(turn(q, (v[0] * size[0], v[1] * size[1], v[2] * size[2])), move) for v in read(part["attributes"]["POSITION"]))
            nor.extend(turn(q, v) for v in read(part["attributes"]["NORMAL"]))
            tex.extend(read(part["attributes"]["TEXCOORD_0"]))
            k = [i[0] + first for i in read(part["indices"])]
            index.extend(zip(k[0::3], k[1::3], k[2::3]))
    s.write(name)


def main():
    for name in SCANS:
        scan(name)
    mast()
    foot()
    flag()
    gabion()
    shade()
    table()
    wireless()
    stones()


if __name__ == "__main__":
    main()
