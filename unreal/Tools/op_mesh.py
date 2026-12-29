"""A small mesh builder for the shapes a combat operation is made of (make_plane.py, make_chute.py,
make_gear.py): lofts, tubes, boxes and lathed bodies with smooth or hard normals, places on the
surface in metres (the materials draw panels, rivets and weave by them), a colour a corner (what is
dirty, what is painted) and named material slots, written as glTF. Plain Python: no packages.

The frame is the rules' (metres; x right, y up, z back); written so Unreal has x ahead, y right, z up."""

import json
import math
import os
import struct
from array import array


def noise(x, y, z=0.0):
    """Smooth noise, -1 to 1, the same every run."""
    def h(a, b, c):
        k = (a * 374761393 + b * 668265263 + c * 2147483647) & 0xFFFFFFFF
        k = ((k ^ (k >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((k ^ (k >> 16)) & 0xFFFF) / 32767.5 - 1.0
    xi, yi, zi = math.floor(x), math.floor(y), math.floor(z)
    f = [t * t * (3 - 2 * t) for t in (x - xi, y - yi, z - zi)]
    total = 0.0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[0] if a else 1 - f[0]) * (f[1] if b else 1 - f[1]) * (f[2] if c else 1 - f[2])
                total += w * h(xi + a, yi + b, zi + c)
    return total


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a))) if a != b else float(x >= a)
    return t * t * (3 - 2 * t)


def along(table, x):
    """A row between the table's rows (each: x, then numbers), eased by a Catmull-Rom curve."""
    if x <= table[0][0]:
        return list(table[0][1:])
    if x >= table[-1][0]:
        return list(table[-1][1:])
    for i in range(len(table) - 1):
        if table[i][0] <= x <= table[i + 1][0]:
            a, b = table[i], table[i + 1]
            z, c = table[max(i - 1, 0)], table[min(i + 2, len(table) - 1)]
            w = b[0] - a[0]
            t = (x - a[0]) / w
            out = []
            for k in range(1, len(a)):
                ma = (b[k] - z[k]) / (b[0] - z[0]) * w if b[0] != z[0] else 0
                mb = (c[k] - a[k]) / (c[0] - a[0]) * w if c[0] != a[0] else 0
                # (No overshoot where a table holds a value.)
                if (b[k] - a[k]) * (a[k] - z[k]) <= 0:
                    ma = 0
                if (c[k] - b[k]) * (b[k] - a[k]) <= 0:
                    mb = 0
                t2, t3 = t * t, t * t * t
                out.append((2 * t3 - 3 * t2 + 1) * a[k] + (t3 - 2 * t2 + t) * ma + (3 * t2 - 2 * t3) * b[k] + (t3 - t2) * mb)
            return out
    return list(table[-1][1:])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    n = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
    return (a[0] / n, a[1] / n, a[2] / n) if n > 1e-12 else (0.0, 1.0, 0.0)


class Mesh:
    def __init__(self):
        self.v, self.n, self.uv, self.c, self.parts = [], [], [], [], {}

    # ---- surfaces
    def patch(self, rows, slot, uv=None, colour=None, loop=False, flip=False, both=False):
        """A sheet through `rows` of points (smooth). `loop`: each row closes on itself. `uv(i, j, p)`:
        the place on the surface in metres; none: measured along it. `colour(p, n)`: r, g, b, a."""
        nr, nc = len(rows), len(rows[0])
        first = len(self.v)
        run_v = [0.0] * nc
        for i in range(nr):
            run_u = 0.0
            for j in range(nc + (1 if loop else 0)):
                jj = j % nc
                p = rows[i][jj]
                a = rows[min(i + 1, nr - 1)][jj]
                b = rows[max(i - 1, 0)][jj]
                if loop:
                    e, w = rows[i][(jj + 1) % nc], rows[i][(jj - 1) % nc]
                else:
                    e, w = rows[i][min(jj + 1, nc - 1)], rows[i][max(jj - 1, 0)]
                n = cross(sub(e, w), sub(a, b))
                if n[0] * n[0] + n[1] * n[1] + n[2] * n[2] < 1e-18:
                    # (A row gathered to one point: the next row's own way across.)
                    k = min(i + 1, nr - 1) if i == 0 else max(i - 1, 0)
                    e, w = rows[k][(jj + 1) % nc if loop else min(jj + 1, nc - 1)], rows[k][(jj - 1) % nc if loop else max(jj - 1, 0)]
                    n = cross(sub(e, w), sub(a, b))
                n = unit(n)
                if flip:
                    n = (-n[0], -n[1], -n[2])
                if j:
                    run_u += math.dist(rows[i][jj], rows[i][(j - 1) % nc])
                self.v.append(p)
                self.n.append(n)
                if uv:
                    self.uv.append(uv(i, j, p))
                else:
                    self.uv.append((run_u, run_v[jj]))
                self.c.append(colour(p, n) if colour else (0.0, 0.0, 0.0, 1.0))
            if i + 1 < nr:
                for j in range(nc):
                    run_v[j] += math.dist(rows[i][j], rows[i + 1][j])
        wide = nc + (1 if loop else 0)
        f = self.parts.setdefault(slot, [])
        for i in range(nr - 1):
            for j in range(wide - 1):
                a, b = first + i * wide + j, first + i * wide + j + 1
                c, d = a + wide, b + wide
                for t in ((a, b, d), (a, d, c)):
                    p, q, r = (self.v[k] for k in t)
                    m = cross(sub(q, p), sub(r, p))
                    if m[0] * m[0] + m[1] * m[1] + m[2] * m[2] < 1e-20:
                        continue
                    f.append((t[0], t[2], t[1]) if flip else t)
        if both:
            self.patch(rows, slot, uv, colour, loop, not flip)
        return self

    def face(self, pts, slot, colour=(0.0, 0.0, 0.0, 1.0), uv=None):
        """A flat face (its corners anticlockwise seen from outside)."""
        n = unit(cross(sub(pts[1], pts[0]), sub(pts[-1], pts[0])))
        e = unit(sub(pts[1], pts[0]))
        g = cross(n, e)
        first = len(self.v)
        for k, p in enumerate(pts):
            self.v.append(p)
            self.n.append(n)
            d = sub(p, pts[0])
            self.uv.append(uv[k] if uv else (d[0] * e[0] + d[1] * e[1] + d[2] * e[2], d[0] * g[0] + d[1] * g[1] + d[2] * g[2]))
            self.c.append(colour)
        f = self.parts.setdefault(slot, [])
        for k in range(1, len(pts) - 1):
            f.append((first, first + k, first + k + 1))
        return self

    def box(self, at, size, slot, turn=None, colour=(0.0, 0.0, 0.0, 1.0), bevel=0.0):
        """A box about `at`; `turn`: a function taking a corner's offset to its turned one."""
        h = [s / 2 for s in size]
        t = turn or (lambda p: p)

        def P(x, y, z):
            q = t((x, y, z))
            return (at[0] + q[0], at[1] + q[1], at[2] + q[2])
        if bevel > 0:
            # (Chamfered edges: a light catches them, as on any made thing.)
            b = min(bevel, min(h) * 0.9)
            for ax in range(3):
                u, w = (ax + 1) % 3, (ax + 2) % 3
                for s in (-1, 1):
                    c = []
                    for su, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                        q = [0, 0, 0]
                        q[ax] = s * h[ax]
                        q[u] = su * (h[u] - b)
                        q[w] = sw * (h[w] - b)
                        c.append(P(*q))
                    self.face(c if s > 0 else c[::-1], slot, colour)
                for su in (-1, 1):
                    for sw in (-1, 1):
                        c = []
                        for sa, k in ((-1, 0), (1, 0), (1, 1), (-1, 1)):
                            q = [0, 0, 0]
                            q[ax] = sa * (h[ax] - b)
                            q[u] = su * (h[u] - (b if k else 0))
                            q[w] = sw * (h[w] - (0 if k else b))
                            c.append(P(*q))
                        self.face(c if su * sw > 0 else c[::-1], slot, colour)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        c = [P(sx * h[0], sy * (h[1] - b), sz * (h[2] - b)), P(sx * (h[0] - b), sy * h[1], sz * (h[2] - b)), P(sx * (h[0] - b), sy * (h[1] - b), sz * h[2])]
                        self.face(c if sx * sy * sz > 0 else c[::-1], slot, colour)
            return self
        x, y, z = h
        for c in (((-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)), ((x, -y, -z), (-x, -y, -z), (-x, y, -z), (x, y, -z)),
                  ((x, -y, z), (x, -y, -z), (x, y, -z), (x, y, z)), ((-x, -y, -z), (-x, -y, z), (-x, y, z), (-x, y, -z)),
                  ((-x, y, z), (x, y, z), (x, y, -z), (-x, y, -z)), ((-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z))):
            self.face([P(*p) for p in c], slot, colour)
        return self

    def tube(self, path, r, slot, sides=8, colour=None, caps=True):
        """A round bar along `path` (`r`: one radius, or one a point)."""
        rs = r if isinstance(r, (list, tuple)) else [r] * len(path)
        rows, up = [], None
        for i, p in enumerate(path):
            d = unit(sub(path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]))
            if up is None:
                up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
            e = unit(cross(d, up))
            up = cross(e, d)
            rows.append([add(add(p, e, math.cos(2 * math.pi * k / sides) * rs[i]), up, math.sin(2 * math.pi * k / sides) * rs[i]) for k in range(sides)])
        col = (lambda p, n: colour) if isinstance(colour, tuple) else colour
        self.patch(rows, slot, None, col, True, True)
        if caps:
            self.face(rows[0], slot, colour if isinstance(colour, tuple) else (0, 0, 0, 1))
            self.face(rows[-1][::-1], slot, colour if isinstance(colour, tuple) else (0, 0, 0, 1))
        return self

    def lathe(self, profile, at, axis, slot, sides=24, colour=None, flip=False):
        """(distance along, radius) turned about `axis` ('x', 'y' or 'z', ahead of it positive)."""
        rows = []
        for d, r in profile:
            row = []
            for k in range(sides):
                a = 2 * math.pi * k / sides
                c, s = math.cos(a) * r, math.sin(a) * r
                p = {"x": (d, c, s), "y": (s, d, c), "z": (c, s, d)}[axis]
                row.append(add(at, p))
            rows.append(row)
        return self.patch(rows, slot, None, colour, True, not flip)

    def add_mesh(self, other, place=lambda p: p, turn=None):
        first = len(self.v)
        self.v += [place(p) for p in other.v]
        self.n += [turn(n) if turn else n for n in other.n]
        self.uv += other.uv
        self.c += other.c
        for slot, faces in other.parts.items():
            self.parts.setdefault(slot, []).extend((a + first, b + first, c + first) for a, b, c in faces)
        return self

    # ---- glTF
    def write(self, folder, name):
        count = len(self.v)
        pos, nor, uv, col = array("f"), array("f"), array("f"), array("f")
        lo, hi = [1e9] * 3, [-1e9] * 3
        for p in self.v:
            g = (-p[2], p[1], p[0])
            pos.extend(g)
            for k in range(3):
                lo[k], hi[k] = min(lo[k], g[k]), max(hi[k], g[k])
        for q in self.n:
            nor.extend((-q[2], q[1], q[0]))
        for q in self.uv:
            uv.extend(q)
        for q in self.c:
            col.extend(q)
        parts = [(pos, "VEC3", count, 5126, 34962), (nor, "VEC3", count, 5126, 34962), (uv, "VEC2", count, 5126, 34962), (col, "VEC4", count, 5126, 34962)]
        where = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2, "COLOR_0": 3}
        prims, looks, total = [], [], 0
        for slot, faces in self.parts.items():
            if not faces:
                continue
            total += len(faces)
            parts.append((array("I", [k for f in faces for k in f]), "SCALAR", len(faces) * 3, 5125, 34963))
            prims.append({"attributes": where, "indices": len(parts) - 1, "material": len(looks)})
            looks.append({"name": slot})
        data, views, access = b"", [], []
        for k, (a, kind, n, comp, target) in enumerate(parts):
            raw = a.tobytes()
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw), "target": target})
            access.append({"bufferView": k, "componentType": comp, "count": n, "type": kind})
            data += raw
        as32 = lambda x: struct.unpack("f", struct.pack("f", x))[0]
        access[0]["min"], access[0]["max"] = [as32(x) for x in lo], [as32(x) for x in hi]
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, name + ".bin"), "wb") as f:
            f.write(data)
        with open(os.path.join(folder, name + ".gltf"), "w") as f:
            json.dump({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
                       "meshes": [{"name": name, "primitives": prims}], "materials": looks,
                       "buffers": [{"uri": name + ".bin", "byteLength": len(data)}], "bufferViews": views, "accessors": access}, f)
        print("%-10s %7d triangles  %s  slots %s" % (name, total, " x ".join("%.2f" % (hi[k] - lo[k]) for k in (0, 2, 1)), " ".join(self.parts)))


def turned(yaw=0.0, pitch=0.0, roll=0.0):
    """A turn as a function: `roll` about z, then `pitch` about x, then `yaw` about y (radians)."""
    cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)

    def t(p):
        x, y, z = p
        x, y = x * cr - y * sr, x * sr + y * cr
        y, z = y * cp - z * sp, y * sp + z * cp
        return (x * cy + z * sy, y, -x * sy + z * cy)
    return t
