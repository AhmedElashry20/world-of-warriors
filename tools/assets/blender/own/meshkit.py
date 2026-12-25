"""Small mesh workshop for World of Warriors' own models: patches of quads gathered into one mesh, with
smooth or creased normals, baked shade (rays against the model itself) and a plain glTF writer.
Game axes throughout: x right, y up, nose towards -z; metres; triangles counter-clockwise."""
import json
import math
import struct
import numpy as np


class Mesh:
    """Triangles with a UV per corner. `part` names the surface each patch goes to."""

    def __init__(self):
        self.tris = []      # (3x3 positions)
        self.uvs = []       # (3x2)
        self.parts = []
        self.smooth = []    # the crease angle (cos) of the patch
        self.group = []     # normals are only shared inside a group
        self._g = 0

    def new_group(self):
        self._g += 1
        return self._g

    def tri(self, a, b, c, ua, ub, uc, part="Body", crease=0.7, group=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if np.linalg.norm(np.cross(b - a, c - a)) < 1e-9:
            return
        self.tris.append((a, b, c))
        self.uvs.append((ua, ub, uc))
        self.parts.append(part)
        self.smooth.append(crease)
        self.group.append(self._g if group is None else group)

    def quad(self, a, b, c, d, ua, ub, uc, ud, **k):
        # (Split along the shorter diagonal: rounder shapes.)
        a, b, c, d = (np.asarray(p, float) for p in (a, b, c, d))
        if np.linalg.norm(a - c) <= np.linalg.norm(b - d):
            self.tri(a, b, c, ua, ub, uc, **k)
            self.tri(a, c, d, ua, uc, ud, **k)
        else:
            self.tri(a, b, d, ua, ub, ud, **k)
            self.tri(b, c, d, ub, uc, ud, **k)

    def grid(self, pts, uvs, out, mirror=True, mask=None, **k):
        """pts[i][j] with uvs[i][j]; `out`: a point the faces look away from, or a direction as
        ('dir', v). Mirrored across x=0 when `mirror`."""
        pts = np.asarray(pts, float)
        n, m = pts.shape[:2]
        score = 0.0
        for i in range(n - 1):
            for j in range(m - 1):
                a, b, c, d = pts[i, j], pts[i + 1, j], pts[i + 1, j + 1], pts[i, j + 1]
                nn = np.cross(c - a, d - b)
                if out[0] == 'dir':
                    score += float(nn @ np.asarray(out[1], float))
                else:
                    score += float(nn @ ((a + b + c + d) / 4 - np.asarray(out, float)))
        flip = score < 0
        for i in range(n - 1):
            for j in range(m - 1):
                if mask is not None and not mask(i, j):
                    continue
                q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                if flip:
                    q.reverse()
                p = [pts[x] for x in q]
                u = [tuple(uvs[x[0]][x[1]]) for x in q]
                self.quad(*p, *u, **k)
                if mirror:
                    p2 = [v * np.array([-1, 1, 1]) for v in reversed(p)]
                    self.quad(*p2, *reversed(u), **k)

    def box(self, lo, hi, uv, mirror=False, taper=(1, 1), skip=(), **k):
        """A box; `uv` a point (a flat colour) or a rect (u0, v0, u1, v1) used on every side. `taper`
        scales the top in x and z."""
        lo, hi = np.asarray(lo, float), np.asarray(hi, float)
        c = (lo + hi) / 2
        def P(x, y, z):
            s = (taper[0], taper[1]) if y else (1, 1)
            return np.array([c[0] + (hi[0] - lo[0]) / 2 * (1 if x else -1) * s[0], hi[1] if y else lo[1],
                             c[2] + (hi[2] - lo[2]) / 2 * (1 if z else -1) * s[1]])
        r = (uv[0], uv[1], uv[0], uv[1]) if len(uv) == 2 else uv
        U = [(r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1])]
        faces = {"+x": [(1, 0, 1), (1, 0, 0), (1, 1, 0), (1, 1, 1)], "-x": [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)],
                 "+z": [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)], "-z": [(1, 0, 0), (0, 0, 0), (0, 1, 0), (1, 1, 0)],
                 "+y": [(0, 1, 1), (1, 1, 1), (1, 1, 0), (0, 1, 0)], "-y": [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]}
        for name, f in faces.items():
            if name in skip:
                continue
            p = [P(*q) for q in f]
            self.quad(*p, *U, **k)
            if mirror:
                self.quad(*[v * np.array([-1, 1, 1]) for v in reversed(p)], *reversed(U), **k)

    def add(self, other, xf=None, flip=False, part=None):
        """Another mesh's triangles, moved by `xf` (points -> points)."""
        base = self._g + 1
        for t, u, p, s, g in zip(other.tris, other.uvs, other.parts, other.smooth, other.group):
            q = [np.asarray(xf(v), float) for v in t] if xf else list(t)
            u = list(u)
            if flip:
                q.reverse()
                u.reverse()
            self.tris.append(tuple(q))
            self.uvs.append(tuple(u))
            self.parts.append(part or p)
            self.smooth.append(s)
            self.group.append(base + g)
        self._g = base + max(other.group, default=0) + 1

    # --- finishing ---------------------------------------------------------------------------------

    def normals(self):
        T = np.array(self.tris)
        fn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
        ln = np.linalg.norm(fn, axis=1, keepdims=True)
        un = fn / np.maximum(ln, 1e-12)
        at = {}
        keys = np.round(T * 2000).astype(int)
        for i in range(len(T)):
            for k in range(3):
                at.setdefault((self.group[i], *keys[i, k]), []).append((i, k))
        N = np.zeros_like(T)
        # (Weighted by the corner's angle, so a quad's cut does not tilt it.)
        ang = np.zeros((len(T), 3))
        for k in range(3):
            e1 = T[:, (k + 1) % 3] - T[:, k]
            e2 = T[:, (k + 2) % 3] - T[:, k]
            ang[:, k] = np.arccos(np.clip((e1 * e2).sum(1) / np.maximum(np.linalg.norm(e1, axis=1) * np.linalg.norm(e2, axis=1), 1e-12), -1, 1))
        for lst in at.values():
            idx = [i for i, _ in lst]
            w = np.array([ang[i, k] * math.sqrt(ln[i, 0]) for i, k in lst])
            nn = un[idx]
            dots = nn @ nn.T
            for a, (i, k) in enumerate(lst):
                sel = dots[a] >= self.smooth[i]
                v = (nn[sel] * w[sel, None]).sum(0)
                l = np.linalg.norm(v)
                N[i, k] = v / l if l > 1e-9 else un[i]
        return N

    def shade(self, N, rays=48, reach=1.2, extra=None, ground=True):
        """How open each corner is to the sky round it (0..1), by rays against the model itself."""
        import bpy  # noqa: F401  (brings mathutils)
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        T = np.array(self.tris)
        solid = [i for i, p in enumerate(self.parts) if p != "Glass"]
        v = [Vector(p) for i in solid for p in T[i]]
        if ground:
            v += [Vector(p) for p in [(-9, 0, -9), (-9, 0, 9), (9, 0, 9), (9, 0, -9)]]
        f = [(3 * k, 3 * k + 1, 3 * k + 2) for k in range(len(solid))]
        if ground:
            b = 3 * len(solid)
            f += [(b, b + 1, b + 2), (b, b + 2, b + 3)]
        tree = BVHTree.FromPolygons(v, f)
        dirs = []
        ga = math.pi * (3 - math.sqrt(5))
        for i in range(rays):
            z = 1 - (i + 0.5) / rays
            r = math.sqrt(1 - z * z)
            dirs.append((r * math.cos(ga * i), r * math.sin(ga * i), z))
        A = np.ones((len(T), 3))
        seen = {}
        for i in range(len(T)):
            mid = T[i].mean(0)
            for k in range(3):
                key = (*np.round(T[i, k] * 500).astype(int), *np.round(N[i, k] * 8).astype(int))
                if key in seen:
                    A[i, k] = seen[key]
                    continue
                n = N[i, k]
                t = np.cross(n, [0, 1, 0] if abs(n[1]) < 0.9 else [1, 0, 0])
                t /= np.linalg.norm(t)
                b = np.cross(n, t)
                p = T[i, k] * 0.94 + mid * 0.06 + n * 0.006
                open_, tot = 0.0, 0.0
                for d in dirs:
                    w = d[2]
                    dd = t * d[0] + b * d[1] + n * d[2]
                    hit = tree.ray_cast(Vector(p), Vector(dd), reach)
                    tot += w
                    open_ += w if hit[0] is None else w * min(1.0, hit[3] / reach) ** 1.0 * 0.6
                A[i, k] = seen[key] = open_ / tot
        return A

    def surfaces(self, N, A):
        """{part: (pos, normal, uv, uv2, index)} with equal corners joined."""
        out = {}
        for part in dict.fromkeys(self.parts):
            look, pos, nor, uv, uv2, idx = {}, [], [], [], [], []
            for i, p in enumerate(self.parts):
                if p != part:
                    continue
                for k in range(3):
                    key = (*np.round(self.tris[i][k] * 5000).astype(int), *np.round(N[i, k] * 200).astype(int),
                           round(self.uvs[i][k][0], 5), round(self.uvs[i][k][1], 5), round(float(A[i, k]), 2))
                    if key not in look:
                        look[key] = len(pos)
                        pos.append(self.tris[i][k])
                        nor.append(N[i, k])
                        uv.append(self.uvs[i][k])
                        uv2.append((A[i, k], 0.0))
                    idx.append(look[key])
            out[part] = tuple(np.array(x, np.float32) for x in (pos, nor, uv, uv2)) + (np.array(idx, np.uint32),)
        return out


def write_glb(path, meshes):
    """meshes: {node name: surfaces()}; one node each, a material name per part."""
    buf, views, accs, nodes, gm, mats = bytearray(), [], [], [], [], []
    def acc(a, kind, comp, target):
        nonlocal buf
        while len(buf) % 4:
            buf += b"\0"
        d = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(buf), "byteLength": len(d), "target": target})
        buf += d
        e = {"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind}
        if kind == "VEC3":
            e["min"] = [float(x) for x in a.min(0)]
            e["max"] = [float(x) for x in a.max(0)]
        accs.append(e)
        return len(accs) - 1
    for name, surf in meshes.items():
        prims = []
        for part, (pos, nor, uv, uv2, idx) in surf.items():
            if part not in mats:
                mats.append(part)
            prims.append({"attributes": {"POSITION": acc(pos, "VEC3", 5126, 34962), "NORMAL": acc(nor, "VEC3", 5126, 34962),
                                         "TEXCOORD_0": acc(uv, "VEC2", 5126, 34962), "TEXCOORD_1": acc(uv2, "VEC2", 5126, 34962)},
                          "indices": acc(idx, "SCALAR", 5125, 34963), "material": mats.index(part)})
        gm.append({"name": name, "primitives": prims})
        nodes.append({"name": name, "mesh": len(gm) - 1})
    while len(buf) % 4:
        buf += b"\0"
    j = {"asset": {"version": "2.0", "generator": "World of Warriors own models"}, "scene": 0,
         "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": gm,
         "materials": [{"name": m, "pbrMetallicRoughness": {"baseColorFactor": [0.8, 0.8, 0.8, 1]}} for m in mats],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(buf)}]}
    js = json.dumps(j).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(buf), 0x004E4942) + bytes(buf))
