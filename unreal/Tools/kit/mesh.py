"""The kit's modelling tools, in plain Python: a Mesh, and what a mason, a joiner and a smith make.

Axes of a piece: x along the wall (to the right as one stands in the street looking at it), y up, z out
of the wall towards the street; metres. z = 0 is the wall's own face.

Every face is made of one SURFACE (WOOD, PAINT, IRON ...: what Shaders/WowKit.ush draws) or of the
house's own WALL. What a corner carries for the shader:
    uv0  metres along the piece: v runs with the grain (a plank's length), u across it
    uv1  the size of the flat face it is on (metres), so that the shader wears its edges; 0, 0: no edges
    red  how much of an edge it is (a baluster's bead, a moulding's lip)     green  how open to the sky (AO)
    blue the part's own number (no two planks alike)                         alpha  the surface
"""

import array
import math
import random

# What a face is made of. (The number goes into the vertex colour's alpha; WowKit.ush has the same list.)
WOOD, PAINT, IRON, STONE, PLASTER, CONCRETE, BRICK, CLOTH, METAL, BRASS, CABLE, STONE2, TILE, STEEL, TIMBER, LEAF = range(16)
GLASS, SHOP, DIM = 0, 1, 2          # (in the "glass" slot: a room behind it; a shop's; a lattice's, without glass)
WALL = "wall"                       # the house's own plaster, brick or stone, as the wall round it
NAMES = "WOOD PAINT IRON STONE PLASTER CONCRETE BRICK CLOTH METAL BRASS CABLE STONE2 TILE STEEL TIMBER LEAF".split()

TAU = 2 * math.pi


def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def unit(a):
    s = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) or 1.0
    return (a[0] / s, a[1] / s, a[2] / s)


def lerp(a, b, t):
    return a + (b - a) * t


class Part:
    """One slot's corners and triangles, as city.bin keeps them."""

    def __init__(self):
        self.v, self.n, self.uv, self.uv2 = (array.array("f") for _ in range(4))
        self.c, self.i = array.array("B"), array.array("i")

    def count(self):
        return len(self.v) // 3


class Mesh:
    """A piece being made. `with m.at(x, y, z, yaw=, pitch=, roll=, scale=)` moves what is made inside it."""

    def __init__(self, seed=1):
        self.parts = {}
        self.pick = random.Random(seed)
        self.T = None              # (nine of the turn, three of the place), or None
        self.stack = []
        self.ao = 1.0              # multiplied into what is made from here on
        self.tone = None           # the part's own number (None: another for each part)

    # ---- where

    def at(self, x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0, roll=0.0, scale=1.0):
        """Degrees: yaw about y, pitch about x, roll about z. `scale`: a number or (x, y, z)."""
        cy, sy = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        cp, sp = math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
        cr, sr = math.cos(math.radians(roll)), math.sin(math.radians(roll))
        s = scale if isinstance(scale, tuple) else (scale, scale, scale)
        # yaw * pitch * roll
        r = (cy * cr + sy * sp * sr, -cy * sr + sy * sp * cr, sy * cp,
             cp * sr, cp * cr, -sp,
             -sy * cr + cy * sp * sr, sy * sr + cy * sp * cr, cy * cp)
        t = tuple(r[k] * s[k % 3] for k in range(9)) + (x, y, z)
        return _Within(self, t if self.T is None else _join(self.T, t))

    def shade(self, ao):
        """Darkens what is made inside it (a deep place the sky hardly sees)."""
        return _Shade(self, ao)

    def point(self, part, p, n, u, v, e=0.0, s=(0.0, 0.0), rgba=None):
        T = self.T
        if T is not None:
            p = (T[0] * p[0] + T[1] * p[1] + T[2] * p[2] + T[9], T[3] * p[0] + T[4] * p[1] + T[5] * p[2] + T[10], T[6] * p[0] + T[7] * p[1] + T[8] * p[2] + T[11])
            n = unit((T[0] * n[0] + T[1] * n[1] + T[2] * n[2], T[3] * n[0] + T[4] * n[1] + T[5] * n[2], T[6] * n[0] + T[7] * n[1] + T[8] * n[2]))
        part.v.extend(p)
        part.n.extend(n)
        part.uv.extend((u, v))
        part.uv2.extend(s)
        part.c.extend((int(255 * e), rgba[0], rgba[1], rgba[2]))
        return len(part.v) // 3 - 1

    def on(self, s, tone=None):
        """The part a surface goes in, and what its corners carry of it."""
        slot = "wall" if s == WALL else "glass" if isinstance(s, tuple) else "solid"
        if slot not in self.parts:
            self.parts[slot] = Part()
        t = tone if tone is not None else self.tone if self.tone is not None else self.pick.random()
        kind = 255 if s == WALL else s[0] * 16 if isinstance(s, tuple) else s * 16
        return self.parts[slot], (max(0, min(255, int(255 * self.ao))), int(255 * t), kind)

    # ---- faces

    def face(self, pts, s, n=None, uv=None, tone=None, size=(0.0, 0.0), edge=0.0):
        """A flat face through `pts`, seen from the side they run round counter-clockwise (or that `n` says)."""
        part, own = self.on(s, tone)
        a, b, c = pts[0], pts[1], pts[2]
        m = unit(cross(add(b, a, -1), add(c, a, -1)))
        if n is not None and dot(m, n) < 0:
            pts = pts[::-1]
            uv = uv[::-1] if uv else None
            m = (-m[0], -m[1], -m[2])
        if uv is None:
            uv = flat_uv(pts, m)
        k = [self.point(part, p, m, q[0], q[1], edge, size, own) for p, q in zip(pts, uv)]
        for i in range(1, len(k) - 1):
            part.i.extend((k[0], k[i], k[i + 1]))

    def quad(self, x0, y0, x1, y1, z, s, uv=None, tone=None, size=None):
        """An upright rectangle looking out of the wall."""
        self.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], s, uv=uv or [(0, 0), (x1 - x0, 0), (x1 - x0, y1 - y0), (0, y1 - y0)], tone=tone,
                  size=size or (0.0, 0.0))

    def pane(self, x0, y0, x1, y1, z, shop=False, of=None, dim=False):
        """Glass with a room behind it. `of`: the whole window it is a pane of (x0, y0, x1, y1), one room for all.
        `dim`: no glass, the unlit room behind a lattice (a lamp in it at night)."""
        X0, Y0, X1, Y1 = of or (x0, y0, x1, y1)
        self.quad(x0, y0, x1, y1, z, (DIM if dim else SHOP if shop else GLASS,), uv=[(x0 - X0, y0 - Y0), (x1 - X0, y0 - Y0), (x1 - X0, y1 - Y0), (x0 - X0, y1 - Y0)],
                  tone=0.5, size=(X1 - X0, Y1 - Y0))

    # ---- the joiner's and the mason's

    def box(self, x0, y0, z0, x1, y1, z1, s, bevel=0.004, grain="y", skip="", tone=None):
        """A block with its edges taken off (`bevel`, rounded in the light). `skip`: faces left out, of "xXyYzZ"
        (small: the lower side). `grain`: the way its wood runs."""
        part, own = self.on(s, tone)
        b = min(bevel, (x1 - x0) * 0.45, (y1 - y0) * 0.45, (z1 - z0) * 0.45)
        shift = self.pick.random() * 7.0
        lo, hi = (x0, y0, z0), (x1, y1, z1)
        g = "xyz".index(grain)
        ids = {}
        # Each face its own four corners, set in by the bevel; the bevels join them.
        for axis in range(3):
            u, w = [(1, 2), (2, 0), (0, 1)][axis]
            for side in (0, 1):
                n = [0.0, 0.0, 0.0]
                n[axis] = 1.0 if side else -1.0
                # Along the grain is v.
                va = g if g != axis else u
                ua = 3 - axis - va
                size = (hi[ua] - lo[ua], hi[va] - lo[va])
                if min(size) < 0.03:
                    size = (0.0, 0.0)
                for i in (0, 1):
                    for j in (0, 1):
                        p = [0.0, 0.0, 0.0]
                        p[axis] = hi[axis] if side else lo[axis]
                        p[u] = hi[u] - b if i else lo[u] + b
                        p[w] = hi[w] - b if j else lo[w] + b
                        uv = (p[ua] - lo[ua] + (0.0 if size[0] else shift), p[va] - lo[va] + (0.0 if size[1] else shift))
                        key = (axis, side) + tuple((side if a == axis else i if a == u else j) for a in range(3))
                        ids[key] = self.point(part, p, n, uv[0], uv[1], 0.25 if size[0] == 0.0 else 0.0, size, own)
        f = part.i

        def tri(a, c, d, look):
            V = part.v
            P, Q, R = (tuple(V[3 * k:3 * k + 3]) for k in (a, c, d))
            if self.T is not None:
                T = self.T
                look = (T[0] * look[0] + T[1] * look[1] + T[2] * look[2], T[3] * look[0] + T[4] * look[1] + T[5] * look[2], T[6] * look[0] + T[7] * look[1] + T[8] * look[2])
            f.extend((a, c, d) if dot(cross(add(Q, P, -1), add(R, P, -1)), look) >= 0 else (a, d, c))

        out = {(0, 0): "x", (0, 1): "X", (1, 0): "y", (1, 1): "Y", (2, 0): "z", (2, 1): "Z"}
        for axis in range(3):
            u, w = [(1, 2), (2, 0), (0, 1)][axis]
            for side in (0, 1):
                if out[(axis, side)] in skip:
                    continue
                q = []
                for i, j in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    k = [0, 0, 0]
                    k[axis], k[u], k[w] = side, i, j
                    q.append(ids[(axis, side) + tuple(k)])
                n = [0.0, 0.0, 0.0]
                n[axis] = 1.0 if side else -1.0
                tri(q[0], q[1], q[2], n)
                tri(q[0], q[2], q[3], n)
        if b < 0.0006:
            return
        for axis in range(3):          # (the twelve edges, by the way they run)
            u, w = [(1, 2), (2, 0), (0, 1)][axis]
            for i in (0, 1):
                for j in (0, 1):
                    if out[(u, i)] in skip or out[(w, j)] in skip:
                        continue
                    k0, k1 = [0, 0, 0], [0, 0, 0]
                    k0[u] = k1[u] = i
                    k0[w] = k1[w] = j
                    k1[axis] = 1
                    a, c = ids[(u, i) + tuple(k0)], ids[(u, i) + tuple(k1)]
                    d, e = ids[(w, j) + tuple(k1)], ids[(w, j) + tuple(k0)]
                    n = [0.0, 0.0, 0.0]
                    n[u] = 1.0 if i else -1.0
                    n[w] = 1.0 if j else -1.0
                    tri(a, c, d, n)
                    tri(a, d, e, n)
        for i in (0, 1):
            for j in (0, 1):
                for k in (0, 1):
                    if out[(0, i)] in skip or out[(1, j)] in skip or out[(2, k)] in skip:
                        continue
                    tri(ids[(0, i, i, j, k)], ids[(1, j, i, j, k)], ids[(2, k, i, j, k)], (1 if i else -1, 1 if j else -1, 1 if k else -1))

    def plate(self, outline, z0, z1, s, bevel=0.003, tone=None, back=True, smooth=30.0):
        """A shape cut out of a board or a block: `outline` [(x, y)...] counter-clockwise, from z0 to z1."""
        part, own = self.on(s, tone)
        n = len(outline)
        if area(outline) < 0:
            outline = outline[::-1]
        b = min(bevel, (z1 - z0) * 0.45)
        inner = inset(outline, b)
        tris = triangles(inner)
        for z, side in ((z1, 1), (z0, -1)):
            if side < 0 and not back:
                continue
            k = [self.point(part, (p[0], p[1], z), (0, 0, side), p[0], p[1], 0.12, (0.0, 0.0), own) for p in inner]
            for a, c, d in tris:
                part.i.extend((k[a], k[c], k[d]) if side > 0 else (k[a], k[d], k[c]))
        # Round its edge: the bevel's two lines and the side between them.
        limit = math.cos(math.radians(smooth))
        nor = []
        for i in range(n):
            a, c = outline[i], outline[(i + 1) % n]
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append(((c[1] - a[1]) / l, (a[0] - c[0]) / l))
        run = 0.0
        for i in range(n):
            j = (i + 1) % n
            a, c, ia, ic = outline[i], outline[j], inner[i], inner[j]
            before, after = nor[i - 1], nor[j]
            na = _mean(before, nor[i]) if before[0] * nor[i][0] + before[1] * nor[i][1] > limit else nor[i]
            nc = _mean(after, nor[i]) if after[0] * nor[i][0] + after[1] * nor[i][1] > limit else nor[i]
            l = math.hypot(c[0] - a[0], c[1] - a[1])
            rows = [(z1, ia, ic, (0, 0, 1), 1.0), (z1 - b, a, c, None, 1.0), (z0 + b, a, c, None, 1.0)]
            if back:
                rows.append((z0, ia, ic, (0, 0, -1), 1.0))
            ks = []
            for z, p, q, nn, e in rows:
                ks.append((self.point(part, (p[0], p[1], z), nn or (na[0], na[1], 0), z1 - z, run, e, (0.0, 0.0), own),
                           self.point(part, (q[0], q[1], z), nn or (nc[0], nc[1], 0), z1 - z, run + l, e, (0.0, 0.0), own)))
            for (p, q), (r, t) in zip(ks, ks[1:]):
                part.i.extend((p, r, t, p, t, q))
            run += l

    def sweep(self, path, profile, s, axis=(0, 0, 1), closed=False, smooth=40.0, caps=True, tone=None, wrap=False, edge=None, turns=(None, None)):
        """A moulding run along `path` [(x, y, z)...], mitred at its corners. `profile`: [(out, up)...] with `up`
        along `axis` and `out` to the right of the way the path goes (seen with `axis` towards the eye). For a level
        moulding use `run`, for one round an opening `surround`, for a sloping one `rake`. Its points run from its outer foot up and over to its
        inner one (the open air on their right). `wrap`: the profile is a closed ring (a bar). `turns`: the way it
        would go on before its beginning and after its end, to cut those ends to a mitre."""
        part, own = self.on(s, tone)
        axis = unit(axis)
        n = len(path)
        frames, run = [], [0.0]
        for i in range(n):
            before = unit(add(path[i], path[i - 1], -1)) if (i > 0 or closed) else turns[0]
            after = unit(add(path[(i + 1) % n], path[i], -1)) if (i < n - 1 or closed) else turns[1]
            a, c = before or after, after or before
            ra, rc = cross(a, axis), cross(c, axis)
            m = unit(add(ra, rc))
            k = 1.0 / max(0.25, dot(m, unit(ra)))
            frames.append((m, k))
            if i < n - 1 or closed:
                q = path[(i + 1) % n]
                run.append(run[-1] + math.dist(q, path[i]))
        prof = list(profile)
        m = len(prof)
        along = [0.0]
        for a, c in zip(prof, prof[1:] + prof[:1]):
            along.append(along[-1] + math.hypot(c[0] - a[0], c[1] - a[1]))
        # The profile's corners: soft ones share a normal, sharp ones have two.
        limit = math.cos(math.radians(smooth))
        segs = []
        count = m if wrap else m - 1
        nor = []
        for j in range(count):
            a, c = prof[j], prof[(j + 1) % m]
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append(((c[1] - a[1]) / l, (a[0] - c[0]) / l))
        for j in range(count):
            p, q = nor[j - 1] if (j > 0 or wrap) else None, nor[(j + 1) % count] if (j < count - 1 or wrap) else None
            na = _mean(p, nor[j]) if p and p[0] * nor[j][0] + p[1] * nor[j][1] > limit else nor[j]
            nc = _mean(q, nor[j]) if q and q[0] * nor[j][0] + q[1] * nor[j][1] > limit else nor[j]
            sharp_a = p is not None and p[0] * nor[j][0] + p[1] * nor[j][1] < 0.8
            sharp_c = q is not None and q[0] * nor[j][0] + q[1] * nor[j][1] < 0.8
            segs.append((prof[j], prof[(j + 1) % m], na, nc, along[j], along[j + 1], 1.0 if sharp_a else 0.0, 1.0 if sharp_c else 0.0))
        for i in range(n if closed else n - 1):
            p, q = path[i], path[(i + 1) % n]
            (mp, kp), (mq, kq) = frames[i], frames[(i + 1) % n]
            for a, c, na, nc, ua, uc, ea, ec in segs:
                if math.hypot(c[0] - a[0], c[1] - a[1]) < 1e-6:
                    continue
                way = unit(cross(unit(add(q, p, -1)), axis))
                ks = []
                for (o, mo, ko, r) in ((p, mp, kp, run[i]), (q, mq, kq, run[i + 1])):
                    for (g, ng, u, e) in ((a, na, ua, ea), (c, nc, uc, ec)):
                        at = add(add(o, mo, g[0] * ko), axis, g[1])
                        ks.append(self.point(part, at, unit(add((way[0] * ng[0], way[1] * ng[0], way[2] * ng[0]), axis, ng[1])), u, r, edge if edge is not None else e, (0.0, 0.0), own))
                part.i.extend((ks[0], ks[3], ks[1], ks[0], ks[2], ks[3]))
        if caps and not closed:
            flat = [(a[0], a[1]) for a in prof]
            t = triangles(flat if area(flat) > 0 else flat[::-1])
            pts = flat if area(flat) > 0 else flat[::-1]
            for o, (mo, ko), look in ((path[0], frames[0], add(path[0], path[1], -1)), (path[-1], frames[-1], add(path[-1], path[-2], -1))):
                look = unit(look)
                k = [self.point(part, add(add(o, mo, g[0] * ko), axis, g[1]), look, g[0], g[1], 0.0, (0.0, 0.0), own) for g in pts]
                for a, c, d in t:
                    A, B, C = (tuple(part.v[3 * k[x]:3 * k[x] + 3]) for x in (a, c, d))
                    N = tuple(part.n[3 * k[a]:3 * k[a] + 3])
                    part.i.extend((k[a], k[c], k[d]) if dot(cross(add(B, A, -1), add(C, A, -1)), N) >= 0 else (k[a], k[d], k[c]))

    def run(self, x0, x1, y, profile, s, z=0.0, **more):
        """A level moulding along the wall from x0 to x1, its `profile` [(out, up)...] measured from (y, z)."""
        self.sweep([(x0, y, z), (x1, y, z)], profile, s, axis=(0, 1, 0), **more)

    def rake(self, path, profile, s, **more):
        """A moulding in the wall's plane along `path` (left to right), its `profile` [(out, up)...] square to the way
        it goes: a pediment's sloping sides, an arch's label."""
        self.sweep(path, [(-p[1], p[0]) for p in profile], s, **more)

    def lathe(self, profile, s, sides=8, tone=None, smooth=50.0, turn=0.0):
        """Turned about y: `profile` [(radius, y)...] from the foot up."""
        part, own = self.on(s, tone)
        limit = math.cos(math.radians(smooth))
        nor = []
        for a, c in zip(profile, profile[1:]):
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append(((c[1] - a[1]) / l, (a[0] - c[0]) / l))
        ring = [(math.cos(TAU * (k + turn) / sides), math.sin(TAU * (k + turn) / sides)) for k in range(sides + 1)]
        biggest = max(p[0] for p in profile)
        for j, (a, c) in enumerate(zip(profile, profile[1:])):
            p, q = nor[j - 1] if j else None, nor[j + 1] if j + 1 < len(nor) else None
            na = _mean(p, nor[j]) if p and p[0] * nor[j][0] + p[1] * nor[j][1] > limit else nor[j]
            nc = _mean(q, nor[j]) if q and q[0] * nor[j][0] + q[1] * nor[j][1] > limit else nor[j]
            ks = []
            for (g, ng) in ((a, na), (c, nc)):
                e = max(0.0, g[0] / biggest * 1.6 - 0.9) if biggest > 0 else 0.0
                ks.append([self.point(part, (g[0] * x, g[1], g[0] * z), (ng[0] * x, ng[1], ng[0] * z), biggest * TAU * k / sides, g[1], min(1.0, e), (0.0, 0.0), own) for k, (x, z) in enumerate(ring)])
            for k in range(sides):
                part.i.extend((ks[0][k], ks[1][k], ks[1][k + 1], ks[0][k], ks[1][k + 1], ks[0][k + 1]))

    def tube(self, path, r, s, sides=6, closed=False, tone=None, flat=None):
        """A round bar, rod or cable along `path`. `flat`: (half wide, half thick) for a flat bar instead, its
        broad side turned to `z`."""
        part, own = self.on(s, tone)
        n = len(path)
        rings, run = [], 0.0
        for i in range(n):
            a = path[i - 1] if i or closed else path[i]
            c = path[(i + 1) % n] if i < n - 1 or closed else path[i]
            t = unit(add(c, a, -1))
            if flat:
                side = unit(cross(t, (0, 0, 1)) if abs(t[2]) < 0.95 else (1, 0, 0))
                up = cross(side, t)
                corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
                pts = []
                for j in range(4):
                    for g, o in ((corners[j], j), (corners[(j + 1) % 4], j)):
                        nn = [(0, 1), (-1, 0), (0, -1), (1, 0)][j]
                        pts.append((add(add(path[i], side, g[0] * flat[0]), up, g[1] * flat[1]), unit(add(tuple(side[q] * nn[0] for q in range(3)), up, nn[1]))))
                rings.append([self.point(part, p, m, 0.02 * j, run, 0.4, (0.0, 0.0), own) for j, (p, m) in enumerate(pts)])
            else:
                side = unit(cross(t, (0.21, 0.93, 0.3) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.13)))
                up = cross(side, t)
                ring = []
                for k in range(sides + 1):
                    c0, s0 = math.cos(TAU * k / sides), math.sin(TAU * k / sides)
                    o = (side[0] * c0 + up[0] * s0, side[1] * c0 + up[1] * s0, side[2] * c0 + up[2] * s0)
                    ring.append(self.point(part, add(path[i], o, r), o, r * TAU * k / sides, run, 0.3, (0.0, 0.0), own))
                rings.append(ring)
            if i < n - 1 or closed:
                run += math.dist(path[(i + 1) % n], path[i])
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
        for a, c in pairs:
            step = 2 if flat else 1
            for k in range(0, len(a) - 1, step):
                self._facing(part, (a[k], c[k], c[k + 1]))
                self._facing(part, (a[k], c[k + 1], a[k + 1]))

    @staticmethod
    def _facing(part, t):
        V, N = part.v, part.n
        A, B, C = (tuple(V[3 * k:3 * k + 3]) for k in t)
        n = tuple(N[3 * t[0] + q] + N[3 * t[1] + q] + N[3 * t[2] + q] for q in range(3))
        part.i.extend(t if dot(cross(add(B, A, -1), add(C, A, -1)), n) >= 0 else (t[0], t[2], t[1]))

    def sheet(self, across, down, at, s, thick=0.0, tone=None):
        """A cloth or a bent sheet: `at(u, v)` -> a point, u and v from 0 to 1; both its sides."""
        part, own = self.on(s, tone)
        P = [[at(i / across, j / down) for i in range(across + 1)] for j in range(down + 1)]
        for side in (1, -1):
            ks = []
            for j in range(down + 1):
                row = []
                for i in range(across + 1):
                    dx = add(P[j][min(i + 1, across)], P[j][max(i - 1, 0)], -1)
                    dy = add(P[min(j + 1, down)][i], P[max(j - 1, 0)][i], -1)
                    n = unit(cross(dx, dy))
                    n = (n[0] * side, n[1] * side, n[2] * side)
                    w = math.dist(P[j][0], P[j][across])
                    h = math.dist(P[0][i], P[down][i])
                    row.append(self.point(part, add(P[j][i], n, thick * 0.5), n, w * i / across, h * j / down, 0.0, (w, h), own))
                ks.append(row)
            for j in range(down):
                for i in range(across):
                    a, c, d, e = ks[j][i], ks[j][i + 1], ks[j + 1][i + 1], ks[j + 1][i]
                    part.i.extend((a, c, d, a, d, e) if side > 0 else (a, d, c, a, e, d))

    # ---- what is made of these

    def lattice(self, w, h, pitch, s, thick=0.022, plain=False, sides=5, back=0.0):
        """Turned lattice (kharrat), its middle at 0, 0, 0: beads where the spindles cross, slim between them.
        `thick`: a bead's size across. `plain`: straight square rods instead (a modern grille)."""
        nx, ny = max(2, round(w / pitch)), max(2, round(h / pitch))
        px, py = w / nx, h / ny
        r = thick * 0.5
        # (One node to the next: bead, neck, a small swelling in the middle, neck.)
        node = [(1.0, 0.0), (0.86, 0.14), (0.38, 0.22), (0.30, 0.34), (0.52, 0.5), (0.30, 0.66), (0.38, 0.78), (0.86, 0.86)]
        for count, step, other, long_, turn in ((nx - 1, px, py, h, False), (ny - 1, py, px, w, True)):
            cells = ny if not turn else nx
            for k in range(1, count + 1):
                off = -((w if not turn else h) * 0.5) + step * k
                prof = []
                for j in range(cells):
                    if plain:
                        prof += [(r * 0.6, -long_ * 0.5 + other * j)]
                    else:
                        prof += [(r * a, -long_ * 0.5 + other * (j + t)) for a, t in node]
                prof.append((r if not plain else r * 0.6, long_ * 0.5))
                with self.at(off if not turn else 0.0, 0.0 if not turn else off, back, roll=90.0 if turn else 0.0):
                    self.lathe(prof, s, sides, smooth=80.0, turn=0.5)

    def louvres(self, x0, y0, x1, y1, z, s, pitch=0.045, lean=38.0, thick=0.008, deep=0.042, rng=None, broken=0.0):
        """Slats across a leaf, each leaning out and down to shed the rain; now and then one hangs or is gone."""
        rng = rng or self.pick
        n = max(1, int((y1 - y0) / pitch))
        for k in range(n):
            if rng.random() < broken * 0.4:
                continue
            y = y0 + (k + 0.5) * (y1 - y0) / n
            tilt = rng.uniform(-1.5, 1.5) + (rng.uniform(-16, 10) if rng.random() < broken else 0.0)
            with self.at((x0 + x1) * 0.5, y, z, pitch=lean + tilt, roll=rng.uniform(-0.25, 0.25) + (rng.uniform(-5, 5) if rng.random() < broken * 0.5 else 0.0)):
                self.box(-(x1 - x0) * 0.5, -thick * 0.5, -deep * 0.5, (x1 - x0) * 0.5, thick * 0.5, deep * 0.5, s, bevel=0.0018, grain="x", skip="xX")

    def surround(self, w, h, profile, s, y=0.0, sides="lrt", foot=0.0):
        """A moulding round an opening `w` wide and `h` high whose foot is at `y`: up one side, over, down the
        other ("lrt"), or all round it ("lrtb"). `profile`: [(away from the opening, out of the wall)...] from its
        outer foot over to the opening's edge: [(0.12, 0), (0.12, 0.03), (0, 0.04), (0, 0)]."""
        a = w * 0.5
        if "b" in sides:
            self.sweep([(a, y, 0), (a, y + h, 0), (-a, y + h, 0), (-a, y, 0)], profile, s, closed=True)
            return
        self.sweep([(a, y - foot, 0), (a, y + h, 0), (-a, y + h, 0), (-a, y - foot, 0)], profile, s)

    def reveal(self, outline, z0, z1, s, tone=None):
        """The inside of an opening: `outline` [(x, y)...] counter-clockwise, its faces looking inwards, from z0 back to z1."""
        part, own = self.on(s, tone)
        if area(outline) < 0:
            outline = outline[::-1]
        n = len(outline)
        nor = []
        for i in range(n):
            a, c = outline[i], outline[(i + 1) % n]
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append((-(c[1] - a[1]) / l, (c[0] - a[0]) / l))
        ao = own
        deep = (max(0, int(own[0] * 0.6)), own[1], own[2])
        run = 0.0
        for i in range(n):
            j = (i + 1) % n
            a, c = outline[i], outline[j]
            na = _mean(nor[i - 1], nor[i]) if nor[i - 1][0] * nor[i][0] + nor[i - 1][1] * nor[i][1] > 0.8 else nor[i]
            nc = _mean(nor[j], nor[i]) if nor[j][0] * nor[i][0] + nor[j][1] * nor[i][1] > 0.8 else nor[i]
            l = math.hypot(c[0] - a[0], c[1] - a[1])
            k = [self.point(part, (a[0], a[1], z0), (na[0], na[1], 0), 0.0, run, 0.0, (0.0, 0.0), ao), self.point(part, (c[0], c[1], z0), (nc[0], nc[1], 0), 0.0, run + l, 0.0, (0.0, 0.0), ao),
                 self.point(part, (c[0], c[1], z1), (nc[0], nc[1], 0), z0 - z1, run + l, 0.0, (0.0, 0.0), deep), self.point(part, (a[0], a[1], z1), (na[0], na[1], 0), z0 - z1, run, 0.0, (0.0, 0.0), deep)]
            self._facing(part, (k[0], k[1], k[2]))
            self._facing(part, (k[0], k[2], k[3]))
            run += l

    def recess(self, outline, deep, s=WALL, lip=0.05, soft=0.012, back=None, seed=0):
        """A hole in the wall made good: its worn arris, a lip lying on the wall round it that hides the cut,
        and the reveal `deep` metres in. The wall is cut along `outline` (Piece.cut); `soft`: how round the
        arris is. `back`: the surface that closes it at the far end (None: something else will)."""
        if area(outline) < 0:
            outline = outline[::-1]
        part, own = self.on(s, 0.5)
        n = len(outline)
        wide = inset(outline, -soft)
        out = inset(outline, -soft - lip)
        nor = []
        for i in range(n):
            a, c = outline[i], outline[(i + 1) % n]
            l = math.hypot(c[0] - a[0], c[1] - a[1]) or 1.0
            nor.append(((c[1] - a[1]) / l, (a[0] - c[0]) / l))
        # Rings from the wall's face round into the hole: where, how far out, which way it looks.
        rings = [(out, -0.004, 0.0), (wide, 0.0025, 0.0)]
        for t in (0.35, 0.7):
            a = t * math.pi / 2
            rings.append((inset(outline, -soft * (1 - math.sin(a))), 0.0025 - soft * (1 - math.cos(a)), t))
        rings.append((outline, 0.0025 - soft, 1.0))
        ks = []
        for ring, z, t in rings:
            row = []
            for i in range(n):
                m = _mean(nor[i - 1], nor[i])
                a = t * math.pi / 2
                row.append(self.point(part, (ring[i][0], ring[i][1], z), (-m[0] * math.sin(a), -m[1] * math.sin(a), math.cos(a)), 0.0, 0.0, 0.5 if 0.1 < t < 0.9 else 0.0, (0.0, 0.0), own))
            ks.append(row)
        for a, c in zip(ks, ks[1:]):
            for i in range(n):
                j = (i + 1) % n
                self._facing(part, (a[i], a[j], c[j]))
                self._facing(part, (a[i], c[j], c[i]))
        self.reveal(outline, 0.0025 - soft, -deep, s, 0.5)
        if back is not None:
            with self.shade(0.45):
                self.plate_flat(outline, -deep, back)

    def surround_line(self, outline, profile, s):
        """`surround` round an opening of any outline (an arched one), its foot left open. The outline as `opening` gives it."""
        if area(outline) < 0:
            outline = outline[::-1]
        # (From the right foot up and over to the left one: the two feet are the first two points.)
        self.sweep([(p[0], p[1], 0.0) for p in outline[1:] + outline[:1]], profile, s, smooth=40)

    def plate_ring(self, outline, wide, z0, z1, s, bevel=0.003):
        """A frame of any outline, `wide` drawn in from it."""
        if area(outline) < 0:
            outline = outline[::-1]
        self.sweep([(p[0], p[1], z0) for p in outline], [(0.0, 0.0), (0.0, z1 - z0), (-wide + bevel, z1 - z0), (-wide, z1 - z0 - bevel), (-wide, 0.0)], s, closed=True)

    def plate_flat(self, outline, z, s, tone=None):
        """A flat face of any outline, looking out of the wall."""
        part, own = self.on(s, tone)
        pts = outline if area(outline) > 0 else outline[::-1]
        k = [self.point(part, (p[0], p[1], z), (0, 0, 1), p[0], p[1], 0.0, (0.0, 0.0), own) for p in pts]
        for a, c, d in triangles(pts):
            part.i.extend((k[a], k[c], k[d]))

    def ring_of_stones(self, w, spring, rise, wide, z0, z1, surfaces, count=11, kind="round", joggle=0.0, key=0.0, y=0.0):
        """An arch's voussoirs over an opening `w` wide springing at `spring`, of `surfaces` in turn (ablaq).
        `joggle`: how far each stone's joint is notched into the next; `key`: how much taller the keystone is."""
        inner = arch(w, spring, rise, kind, count * 2 * 4)
        outer = arch(w + 2 * wide, spring, rise + wide, kind, count * 2 * 4)
        n = len(inner) - 1
        for k in range(count):
            i0, i1 = n * k // count, n * (k + 1) // count
            lo = [inner[i] for i in range(i0, i1 + 1)]
            hi = [outer[i] for i in range(i0, i1 + 1)]
            if key and k == count // 2:
                hi = [(p[0] * 1.12, p[1] + key) for p in hi]
            if joggle:
                # (Its two joints drawn as a step: a tongue half way up, out on one side and in on the other.)
                def step(a, b, sign):
                    d = (b[0] - a[0], b[1] - a[1])
                    l = math.hypot(*d) or 1.0
                    t = (-d[1] / l * joggle * sign, d[0] / l * joggle * sign)
                    return [(a[0] + d[0] * 0.38, a[1] + d[1] * 0.38), (a[0] + d[0] * 0.38 + t[0], a[1] + d[1] * 0.38 + t[1]), (a[0] + d[0] * 0.66 + t[0], a[1] + d[1] * 0.66 + t[1]), (a[0] + d[0] * 0.66, a[1] + d[1] * 0.66)]
                j0 = step(lo[0], hi[0], 1.0) if k > 0 else []
                j1 = step(lo[-1], hi[-1], 1.0) if k < count - 1 else []
                pts = lo + j1 + hi[::-1] + j0[::-1]
            else:
                pts = lo + hi[::-1]
            off = self.pick.uniform(-0.003, 0.003)
            with self.at(0, y, off):
                self.plate(clean(pts), z0, z1, surfaces[k % len(surfaces)], bevel=0.004, back=False)

    def bracket(self, deep, high, wide, s, scroll=True):
        """A carved bracket under a slab, its top at y = 0, out along z."""
        pts = [(0.0, 0.0)]
        if scroll:
            pts += [(deep, 0.0), (deep, -high * 0.16)]
            pts += [(deep * (0.93 + 0.07 * math.cos(a)) - deep * 0.02, -high * 0.24 - high * 0.09 * math.sin(a)) for a in (0.0, 0.7, 1.4)]
            pts += [(deep * lerp(0.80, 0.22, t), -high * (0.30 + 0.12 * math.sin(math.pi * t) + 0.36 * t * t)) for t in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)]
            pts += [(deep * 0.24, -high * 0.80), (deep * 0.17, -high * 0.95), (0.0, -high)]
        else:
            pts += [(deep, 0.0), (deep, -high * 0.35), (deep * 0.25, -high), (0.0, -high)]
        # (Drawn in z and y: turned so that its face looks along x.)
        with self.at(yaw=-90.0):
            self.plate(clean(pts[::-1]), -wide * 0.5, wide * 0.5, s, bevel=min(0.012, wide * 0.12))

    # ---- finishing

    def settle(self, amount=0.003, wave=0.7, seed=3):
        """Nothing is perfectly straight: a slow bend through the whole piece, not at the wall's face."""
        r = random.Random(seed)
        k = [(r.uniform(3, 9) / wave * 0.5, r.uniform(0, TAU)) for _ in range(9)]
        for part in self.parts.values():
            v = part.v
            for i in range(0, len(v), 3):
                x, y, z = v[i], v[i + 1], v[i + 2]
                hold = min(1.0, abs(z) * 12.0)
                v[i] = x + amount * hold * (math.sin(y * k[0][0] + k[0][1]) * 0.7 + math.sin(z * k[1][0] + k[1][1]) * 0.3)
                v[i + 1] = y + amount * hold * (math.sin(x * k[2][0] + k[2][1]) * 0.7 + math.sin(z * k[3][0] + k[3][1]) * 0.3)
                v[i + 2] = z + amount * hold * 0.8 * (math.sin(x * k[4][0] + k[4][1]) * 0.5 + math.sin(y * k[5][0] + k[5][1]) * 0.5)

    def wind(self):
        """Every face round the way its corners look (a mirrored part comes out inside out)."""
        for part in self.parts.values():
            V, N, I = part.v, part.n, part.i
            for k in range(0, len(I), 3):
                a, b, c = 3 * I[k], 3 * I[k + 1], 3 * I[k + 2]
                ax, ay, az = V[a], V[a + 1], V[a + 2]
                ux, uy, uz = V[b] - ax, V[b + 1] - ay, V[b + 2] - az
                wx, wy, wz = V[c] - ax, V[c + 1] - ay, V[c + 2] - az
                if ((uy * wz - uz * wy) * (N[a] + N[b] + N[c]) + (uz * wx - ux * wz) * (N[a + 1] + N[b + 1] + N[c + 1]) + (ux * wy - uy * wx) * (N[a + 2] + N[b + 2] + N[c + 2])) < 0:
                    I[k + 1], I[k + 2] = I[k + 2], I[k + 1]

    def box_of(self):
        lo, hi = [1e9] * 3, [-1e9] * 3
        for part in self.parts.values():
            for q in range(3):
                run = part.v[q::3]
                if run:
                    lo[q], hi[q] = min(lo[q], min(run)), max(hi[q], max(run))
        return tuple(lo + hi)

    def triangles(self):
        return sum(len(p.i) for p in self.parts.values()) // 3


class _Within:
    def __init__(self, m, t):
        self.m, self.t = m, t

    def __enter__(self):
        self.m.stack.append(self.m.T)
        self.m.T = self.t
        return self.m

    def __exit__(self, *_):
        self.m.T = self.m.stack.pop()


class _Shade:
    def __init__(self, m, ao):
        self.m, self.ao = m, ao

    def __enter__(self):
        self.old = self.m.ao
        self.m.ao = self.old * self.ao
        return self.m

    def __exit__(self, *_):
        self.m.ao = self.old


def _join(a, b):
    r = [a[3 * i] * b[j] + a[3 * i + 1] * b[3 + j] + a[3 * i + 2] * b[6 + j] for i in range(3) for j in range(3)]
    return tuple(r) + tuple(a[3 * i] * b[9] + a[3 * i + 1] * b[10] + a[3 * i + 2] * b[11] + a[9 + i] for i in range(3))


def _mean(a, b):
    x, y = a[0] + b[0], a[1] + b[1]
    l = math.hypot(x, y) or 1.0
    return (x / l, y / l)


# ---- shapes on paper: lists of (x, y)

def area(p):
    return 0.5 * sum(p[i - 1][0] * p[i][1] - p[i][0] * p[i - 1][1] for i in range(len(p)))


def clean(p, least=1e-4):
    """Without points on top of each other."""
    out = []
    for q in p:
        if not out or math.dist(q, out[-1]) > least:
            out.append(q)
    if len(out) > 1 and math.dist(out[0], out[-1]) <= least:
        out.pop()
    return out


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def inset(p, d):
    """The outline (counter-clockwise) drawn in by `d` (out: negative)."""
    n = len(p)
    out = []
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        d0, d1 = (b[0] - a[0], b[1] - a[1]), (c[0] - b[0], c[1] - b[1])
        l0, l1 = math.hypot(*d0) or 1.0, math.hypot(*d1) or 1.0
        n0, n1 = (-d0[1] / l0, d0[0] / l0), (-d1[1] / l1, d1[0] / l1)
        m = _mean(n0, n1)
        k = d / max(0.3, m[0] * n0[0] + m[1] * n0[1])
        out.append((b[0] + m[0] * k, b[1] + m[1] * k))
    return out


def triangles(p):
    """Ear clipping: the outline (counter-clockwise) as triangles of its points' numbers."""
    idx, out = list(range(len(p))), []

    def side(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])

    guard = 0
    while len(idx) > 3 and guard < 20000:
        n = len(idx)
        for k in range(n):
            guard += 1
            i, j, l = idx[k - 1], idx[k], idx[(k + 1) % n]
            a, b, c = p[i], p[j], p[l]
            if side(a, b, c) <= 1e-12:
                continue
            if any(side(a, b, p[q]) >= -1e-12 and side(b, c, p[q]) >= -1e-12 and side(c, a, p[q]) >= -1e-12 for q in idx if q not in (i, j, l)):
                continue
            out.append((i, j, l))
            idx.pop(k)
            break
        else:
            break        # (points in a line: what is left is flat)
    if len(idx) == 3:
        out.append(tuple(idx))
    return out


def arch(w, spring, rise, kind="round", n=24):
    """An arch's edge from the right springing over to the left one. Kinds: "round" (a half circle or, by its
    rise, an ellipse), "flat" (a segment of a circle), "pointed", "horseshoe", "trefoil"."""
    a = w * 0.5
    out = []
    if kind == "pointed":
        # Two centres on the springing line; `rise` over it.
        e = (rise * rise - a * a) / (2 * a)
        big = a + e
        top = math.acos(max(-1.0, min(1.0, e / big)))
        half = [(big * math.cos(top * k / (n // 2)) - e, spring + big * math.sin(top * k / (n // 2))) for k in range(n // 2 + 1)]
        return half + [(-x, y) for x, y in half[-2::-1]]
    if kind == "flat":
        big = (a * a + rise * rise) / (2 * rise)
        half = math.asin(min(1.0, a / big))
        return [(big * math.sin(half - 2 * half * k / n), spring + rise - big + big * math.cos(half - 2 * half * k / n)) for k in range(n + 1)]
    if kind == "horseshoe":
        start = -0.35
        return [(a * math.cos(t) / math.cos(start), spring + rise * (math.sin(t) - math.sin(start)) / (1 - math.sin(start))) for t in (start + (math.pi - 2 * start) * k / n for k in range(n + 1))]
    if kind == "trefoil":
        side, top = a * 0.44, a * 0.62
        third = n // 3
        y1 = spring + rise * 0.30
        right = [(a - side + side * math.cos(t), y1 * 0 + spring + rise * 0.42 * math.sin(t)) for t in (math.pi * 0.62 * k / third for k in range(third + 1))]
        mid = [(top * math.cos(t), y1 + (rise * 0.70) * math.sin(t)) for t in (0.18 + (math.pi - 0.36) * k / third for k in range(third + 1))]
        return right + mid + [(-x, y) for x, y in right[::-1]]
    return [(a * math.cos(math.pi * k / n), spring + rise * math.sin(math.pi * k / n)) for k in range(n + 1)]


def opening(w, spring, rise=0.0, kind="round", y=0.0, n=20):
    """The outline of a door or window: straight sides from `y` to `spring`, an arch over them (none: rise 0)."""
    a = w * 0.5
    head = arch(w, spring, rise, kind, n) if rise else [(a, spring), (-a, spring)]
    return clean([(-a, y), (a, y)] + head)


def scroll(x, y, r, turns=1.4, start=0.0, hand=1, n=26, tight=0.12):
    """A smith's scroll: a flat spiral about (x, y) that begins `r` out at the angle `start` (degrees)."""
    out = []
    for k in range(n + 1):
        t = k / n
        a = math.radians(start) + hand * TAU * turns * t
        q = r * lerp(1.0, tight, t ** 0.8)
        out.append((x + q * math.cos(a), y + q * math.sin(a), 0.0))
    return out


def curve(*pts, n=8):
    """A smooth line through points (Catmull-Rom), of as many numbers as they have."""
    out = []
    P = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(P) - 2):
        a, b, c, d = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t ** 3) for q in range(len(b))))
    out.append(tuple(pts[-1]))
    return out


def flat_uv(pts, n):
    """Metres across and up a flat face."""
    u = unit(cross((0, 1, 0), n)) if abs(n[1]) < 0.9 else (1.0, 0.0, 0.0)
    v = cross(n, u)
    o = pts[0]
    return [(dot(add(p, o, -1), u), dot(add(p, o, -1), v)) for p in pts]
