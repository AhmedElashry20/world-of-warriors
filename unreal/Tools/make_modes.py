"""Makes the shapes of the places the modes are fought for: a mast and its flag, the gabions of a desert post
(wire, cloth and earth), a canvas shade on poles, a field table, a wireless set, whitewashed stones; the
supply drop's crate and its parachute, in the air and down; the storm's noise, its box and its sound.
    python3 unreal/Tools/make_modes.py          (plain Python, a minute; `storm`, `drop`: only what those are made of)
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
import wave
import zlib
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


def noise(n=64):
    """Noise that fills space and repeats: heaps in heaps (red the coarse, green finer, blue finest), its `n`
    slices side by side on one sheet, for the storm (Shaders/WowModes.ush). Worked out in plain Python: half a minute."""
    def heaps(cells, seed):
        r = random.Random(seed)
        spot = [[(i + r.random(), j + r.random(), k + r.random()) for k in range(cells)] for i in range(cells) for j in range(cells)]
        out = array("f", bytes(4 * n * n * n))
        step = cells / n
        for i in range(n):
            x = (i + 0.5) * step
            for j in range(n):
                y = (j + 0.5) * step
                ci, cj = int(x), int(y)
                # The columns of points about this one, as far as they are across it.
                near = []
                for di in (-1, 0, 1):
                    for dj in (-1, 0, 1):
                        ii, jj = ci + di, cj + dj
                        ox, oy = ii // cells * cells, jj // cells * cells
                        for px, py, pz in spot[(ii % cells) * cells + jj % cells]:
                            q = (px + ox - x) ** 2 + (py + oy - y) ** 2
                            if q < 1.2:
                                near += [(q, pz - cells), (q, pz), (q, pz + cells)]
                for k in range(n):
                    z = (k + 0.5) * step
                    d = 1.2
                    for q, pz in near:
                        e = q + (pz - z) * (pz - z)
                        if e < d:
                            d = e
                    out[(k * n + j) * n + i] = max(0.0, 1.0 - math.sqrt(d) / 1.05)
        return out

    a, b, c, d = heaps(4, 701), heaps(8, 702), heaps(16, 703), heaps(28, 704)
    wide = 8
    high = (n + wide - 1) // wide
    rows = []
    for y in range(high * n):
        row = bytearray([0])
        for x in range(wide * n):
            at = ((y // n * wide + x // n) * n + y % n) * n + x % n
            for v in (0.58 * a[at] + 0.28 * b[at] + 0.14 * c[at], 0.68 * b[at] + 0.32 * c[at], 0.62 * c[at] + 0.38 * d[at]):
                row.append(min(255, int(v * 255 + 0.5)))
        rows.append(bytes(row))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    with open(os.path.join(OUT, "StormNoise.png"), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", wide * n, high * n, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))
    print("StormNoise: %d slices of %d" % (n, n))


def room():
    """What the storm is painted on: a box a metre wide, seen from within."""
    s = Shape()
    for a, b, c in (((1, 0, 0), (0, 1, 0), (0, 0, 1)), ((0, 1, 0), (0, 0, 1), (1, 0, 0)), ((0, 0, 1), (1, 0, 0), (0, 1, 0))):
        for side in (-0.5, 0.5):
            p = [tuple(a[k] * side + b[k] * u + c[k] * v for k in range(3)) for u, v in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5))]
            s.surface("storm", p if side < 0 else p[::-1], [(0, 0), (1, 0), (1, 1), (0, 1)], [(0, 1, 2), (0, 2, 3)])
    s.write("Room")


GORES = 24
CANOPY = (4.6, 8.6, 11.9)      # metres: its half breadth, its hem and its top above the crate's lid


def canopy():
    """A cargo parachute of twenty-four gores, full: each belly between its seams, a vent at the top, its lines
    down to the crate."""
    s = Shape()
    wide, hem, top = CANOPY
    n, m = GORES * 6, 16
    rows, uv = [], []
    for j in range(m + 1):
        v = j / m
        row, t = [], []
        for i in range(n + 1):
            a = math.tau * i / n
            lobe = abs(math.sin(a * GORES / 2))
            # (Round at the shoulder, drawn in a little at the hem by its lines.)
            r = 0.34 + (wide - 0.34) * math.sin(math.pi / 2 * min(1.0, 1.16 * v) ** 0.88) * (1.0 - 0.07 * max(0.0, v - 0.8) / 0.2)
            r *= 1.0 + 0.055 * lobe * v ** 0.7
            y = hem + (top - hem) * max(0.0, 1.0 - v ** 2.1) + 0.10 * lobe * v - (0.16 * (1.0 - lobe) if j == m else 0.0)
            r *= 1.0 + 0.012 * fbm(math.cos(a) * 2 + 7, math.sin(a) * 2 + v * 3, 3)
            row.append((r * math.cos(a), y, r * math.sin(a)))
            t.append((a * wide * 0.7, v * 6.0))
        rows.append(row)
        uv.append(t)
    s.grid("canopy", rows, uv)
    # Its seams, as tapes over the cloth, and the lines from them.
    for g in range(GORES):
        i = g * 6
        s.tube("line", [add(rows[j][i], (0, 0.012, 0)) for j in range(0, m + 1, 2)], 0.013, 4, False)
        foot_ = (0.55 * math.cos(math.tau * g / GORES), 0.75, 0.42 * math.sin(math.tau * g / GORES))
        low = rows[m][i]
        s.tube("line", [add(low, sub(foot_, low), k / 4) for k in range(5)], 0.009, 4, False)
    # The four straps from the ring to the lid's corners.
    for sx in (-1, 1):
        for sz in (-1, 1):
            s.tube("line", [(0.5 * sx, 0.78, 0.38 * sz), (0.62 * sx, 0.0, 0.46 * sz)], 0.018, 6, False)
    s.write("Canopy")


def canopy_down():
    """The same cloth when its wind has gone out of it: heaped and trailing, downwind of the crate (along x)."""
    s = Shape()
    n, m = 64, 44
    rows, uv = [], []
    for j in range(m + 1):
        v = -1 + 2 * j / m
        row, t = [], []
        for i in range(n + 1):
            u = -1 + 2 * i / n
            a, r = math.atan2(v, u), max(abs(u), abs(v))
            edge = 1.0 + 0.22 * fbm(math.cos(a) * 1.6 + 3, math.sin(a) * 1.6 + 9, 3) + 0.07 * abs(math.sin(a * 9))
            x, z = r * math.cos(a) * 3.3 * edge, r * math.sin(a) * 2.2 * edge
            # Folds that run out from its middle and across, air still caught under a few of them.
            f = abs(fbm(a * 2.3 + 4, r * 1.3, 3)) * 0.42 + abs(math.sin(a * 11 + 3 * r + 2 * fbm(u * 2, v * 2, 2))) * 0.13 * r
            y = (0.05 + (0.34 + f) * (1.0 - r ** 2.6) ** 0.8 * (0.75 + 0.5 * fbm(x * 0.8 + 11, z * 0.8, 3)) + 0.05 * abs(fbm(x * 3, z * 3, 2))) if r < 1 else 0.012
            row.append((x + 4.4, max(y, 0.012), z))
            t.append((x, z))
        rows.append(row)
        uv.append(t)
    rows.reverse()
    uv.reverse()
    s.grid("canopy", rows, uv)
    rand = random.Random(5)
    for k in range(9):
        z1, bend = rand.uniform(-1.6, 1.6), rand.uniform(-0.5, 0.5)
        s.tube("line", [(0.7 + 1.6 * q / 6, 0.03 + 0.05 * (q == 0), z1 * q / 6 + bend * math.sin(math.pi * q / 6)) for q in range(7)], 0.009, 4, False)
    s.write("CanopyDown")


def crate():
    """What comes down under it: a boarded case on a skid, webbing round it, two cans of water and a smoke canister lashed on."""
    s = Shape()
    x, y, z = 1.24, 0.86, 0.92
    for k in (-1, 0, 1):
        s.box("wood", (0, 0.05, k * 0.36), (1.4, 0.1, 0.1), 0.008)
    for k in range(7):
        s.box("wood", (-0.6 + 0.2 * k, 0.115, 0), (0.17, 0.028, 1.0), 0.005)
    low = 0.13
    s.box("case", (0, low + y / 2, 0), (x - 0.04, y - 0.02, z - 0.04), 0.004)
    boards = 5
    for k in range(boards):
        h = y / boards
        for side in (-1, 1):
            s.box("case", (0, low + h * (k + 0.5), side * z / 2), (x, h - 0.012, 0.022), 0.004)
            s.box("case", (side * x / 2, low + h * (k + 0.5), 0), (0.022, h - 0.012, z), 0.004)
    for side in (-1, 1):
        for u in (-0.52, 0.52):
            s.box("case", (u, low + y / 2, side * (z / 2 + 0.02)), (0.1, y + 0.01, 0.024), 0.004)
        for u in (-0.36, 0.36):
            s.box("case", (side * (x / 2 + 0.02), low + y / 2, u), (0.024, y + 0.01, 0.1), 0.004)
    for k in range(5):
        s.box("case", (0, low + y + 0.013, -0.372 + 0.186 * k), (x + 0.05, 0.026, 0.176), 0.004)
    # Webbing: twice over it and once round.
    for u in (-0.31, 0.31):
        for side in (-1, 1):
            s.box("strap", (u, low + y / 2, side * (z / 2 + 0.036)), (0.05, y + 0.06, 0.005), 0.001)
        s.box("strap", (u, low + y + 0.03, 0), (0.05, 0.005, z + 0.07), 0.001)
        s.box("steel", (u, low + y * 0.72, z / 2 + 0.043), (0.075, 0.055, 0.012), 0.003)
    for side in (-1, 1):
        s.box("strap", (0, low + 0.36, side * (z / 2 + 0.041)), (x + 0.09, 0.05, 0.005), 0.001)
        s.box("strap", (side * (x / 2 + 0.041), low + 0.36, 0), (0.005, 0.05, z + 0.09), 0.001)
        s.tube("rope", [(side * (x / 2 + 0.035), low + 0.56, -0.13), (side * (x / 2 + 0.075), low + 0.52, -0.09), (side * (x / 2 + 0.08), low + 0.51, 0.09), (side * (x / 2 + 0.035), low + 0.56, 0.13)], 0.012, 6)
    # The canister its smoke comes from, strapped to a corner of the lid.
    s.tube("olive", [(-0.5, low + y + 0.03, 0.3), (-0.5, low + y + 0.2, 0.3)], [0.034, 0.034], 12)
    s.tube("steel", [(-0.5, low + y + 0.2, 0.3), (-0.5, low + y + 0.235, 0.3)], [0.016, 0.01], 8)
    s.write("SupplyCrate")


def roar():
    """The storm's voice, going round: a deep roar that swells, its body, sand hissing on the walls."""
    rate, long_, over = 32000, 13, 2
    n, extra = rate * long_, rate * over
    r = random.Random(77)
    out = array("f", bytes(4 * (n + extra)))
    a = b = c = d = e = f = h = 0.0
    k1, k2, k3, k4 = (1 - math.exp(-math.tau * q / rate) for q in (95.0, 210.0, 620.0, 4200.0))
    tau = math.tau / rate
    for i in range(n + extra):
        w = r.random() * 2 - 1
        t = i * tau
        gust = 0.62 + 0.23 * math.sin(t * 0.31 + 0.7) + 0.15 * math.sin(t * 0.83 + 2.1)
        a += (w - a) * k1
        b += (a - b) * k1
        c += (w - c) * k2
        d += (w - d) * k3
        e += (d - e) * k3
        f += (w - f) * k4
        h += ((w - f) - h) * 0.5
        whistle = 0.5 + 0.5 * math.sin(t * 1.7 + 3 * math.sin(t * 0.4))
        out[i] = 9.0 * b * gust + 1.7 * (c - a) * gust * gust + 1.1 * (d - e) * (0.35 + 0.65 * whistle) * gust + 0.05 * h * (0.4 + 0.6 * gust * whistle)
    # Its end runs into its start.
    for i in range(extra):
        q = i / extra
        out[i] = out[i] * math.sqrt(q) + out[n + i] * math.sqrt(1 - q)
    top = max(abs(v) for v in out[:n])
    with wave.open(os.path.join(OUT, "StormRoar.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(array("h", (int(max(-1.0, min(1.0, v / top * 1.15)) * 32000) for v in out[:n])).tobytes())
    print("StormRoar: %d s" % long_)


def storm():
    noise()
    room()
    roar()


def drop():
    canopy()
    canopy_down()
    crate()


def main():
    if "storm" in sys.argv or "drop" in sys.argv:
        for what in (storm, drop):
            if what.__name__ in sys.argv:
                what()
        return
    storm()
    drop()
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
