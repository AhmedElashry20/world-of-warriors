"""What the houses wear on their fronts, pictured straight on from models built here: five shut doors,
three wrought railings, washing on its line, a row of plants and a rug hung out to air. One sheet, clear where
there is nothing (OwnFronts, own_fronts.gdshader).

    python3 tools/assets/blender/own/make_fronts.py [--only a,b]

assets/models/own/fronts/fronts_2k.png and _1k.png."""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
from PIL import Image, ImageFilter
import goods as g
from goods import mat, obj, lathe, ball, R, _new

OUT = os.path.join(g.ROOT, "assets", "models", "own", "fronts")
S = 2048
# name: (x, y, w, h) on the sheet, (width, height) in metres.
DOOR = (1.3, 2.3)
T = {}
for i, n in enumerate(["door_star", "door_glass", "door_steel", "door_studs", "door_teak"]):
    T[n] = ((8 + i * 408, 8, 392, 672), DOOR)
for i, n in enumerate(["rail_scroll", "rail_rings", "rail_steel", "wash_0", "wash_1", "plants"]):
    T[n] = ((8 + (i % 2) * 1020, 696 + (i // 2) * 450, 1004, 434), (2.2, 0.95))


_boxes = [0]


def box(at, size, m, rot=(0, 0, 0)):
    # (Each a hair before the one before it: two faces in one plane came out black where they cross.)
    _boxes[0] += 1
    return g.box((at[0], at[1] - 0.0003 * (_boxes[0] % 40), at[2]), size, m, rot)


def tube(pts, r, m, closed=False, y=0.0):
    """A round bar along (x, z) points."""
    cu = bpy.data.curves.new("t", "CURVE")
    cu.dimensions, cu.bevel_depth, cu.bevel_resolution = "3D", r, 2
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, q in zip(sp.points, pts):
        p.co = (q[0], q[2] if len(q) > 2 else y, q[1], 1)
    sp.use_cyclic_u = closed
    o = bpy.data.objects.new("t", cu)
    cu.materials.append(m)
    bpy.context.scene.collection.objects.link(o)


def bar(x0, z0, x1, z1, r, m, y=0.0):
    tube([(x0, z0), (x1, z1)], r, m, y=y)


def ring(x, z, r, t, m, y=0.0, sx=1.0):
    tube([(x + sx * r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 25)[:-1]], t, m, True, y)


def scroll(x, z, r, turns, start, sense, t, m, y=0.0):
    p = []
    for u in np.linspace(0, 1, 36):
        a = start + sense * turns * 2 * math.pi * u
        q = r * (1 - 0.82 * u)
        p.append((x + q * math.cos(a), z + q * math.sin(a)))
    tube(p, t, m, y=y)
    obj(ball(), (p[-1][0], y, p[-1][1]), m, scale=(t * 2, t * 2, t * 2))


# --- railings (2.2 x 0.95, foot at z 0) ---------------------------------------------------------
def iron(c=(0.10, 0.105, 0.10)):
    return mat(c, 0.55, 0.3, bump=0.25, scale=30)


def rail_ends(m, r=0.017):
    bar(-1.095, 0.925, 1.095, 0.925, 0.022, m)
    bar(-1.095, 0.05, 1.095, 0.05, 0.015, m)
    for x in (-1.08, 0, 1.08):
        bar(x, 0, x, 0.925, r, m)


def rail_scroll():
    m = iron()
    rail_ends(m)
    bar(-1.09, 0.80, 1.09, 0.80, 0.010, m)
    for k in range(4):
        c = -0.81 + k * 0.54
        for s in (-1, 1):
            bar(c + s * 0.24, 0.05, c + s * 0.24, 0.80, 0.009, m)
            # A lyre of two scrolls, heart above, leaves out.
            scroll(c + s * 0.105, 0.21, 0.095, 1.35, math.pi / 2 + (0 if s > 0 else 0), -s, 0.0085, m)
            scroll(c + s * 0.105, 0.62, 0.095, 1.35, -math.pi / 2, s, 0.0085, m)
            tube([(c + s * (0.105 - 0.09 * math.sin(u * math.pi)), 0.305 + 0.22 * u) for u in np.linspace(0, 1, 12)], 0.0085, m)
        ring(c, 0.415, 0.05, 0.008, m)
        obj(ball(), (c, 0, 0.415), m, scale=(0.022, 0.022, 0.022))
        bar(c, 0.05, c, 0.365, 0.008, m)
        bar(c, 0.465, c, 0.80, 0.008, m)
    for k in range(16):
        ring(-1.02 + k * 0.136, 0.862, 0.044, 0.006, m)


def rail_rings():
    m = iron((0.13, 0.15, 0.14))
    rail_ends(m)
    bar(-1.09, 0.76, 1.09, 0.76, 0.010, m)
    n = 19
    for k in range(n):
        x = -1.026 + k * 2.052 / (n - 1)
        # Bars bellied, twisted at the middle, a collar.
        bar(x, 0.05, x, 0.76, 0.0085, m)
        obj(lathe("collar", [(0, -0.03), (0.018, -0.02), (0.022, 0), (0.018, 0.02), (0, 0.03)], 8), (x, 0, 0.42 if k % 2 else 0.34), m)
        if k < n - 1:
            ring(x + 0.057, 0.842, 0.05, 0.007, m)
            if k % 2 == 0:
                for s in (-1, 1):
                    tube([(x + 0.057 + s * 0.052 * math.cos(u), 0.12 + 0.10 * math.sin(u)) for u in np.linspace(0, math.pi / 2, 8)], 0.006, m)


def rail_steel():
    m = mat((0.80, 0.79, 0.74), 0.5, bump=0.5, scale=8)
    rust = mat((0.45, 0.24, 0.12), 0.9, bump=0.5)
    for x0, z0, x1, z1 in ((-1.09, 0.92, 1.09, 0.92), (-1.09, 0.05, 1.09, 0.05), (-1.09, 0.02, -1.09, 0.92), (1.09, 0.02, 1.09, 0.92), (-0.36, 0.05, -0.36, 0.92), (0.36, 0.05, 0.36, 0.92)):
        box(((x0 + x1) / 2, 0, (z0 + z1) / 2 - (0.018 if z0 == z1 else (z1 - z0) / 2)), (max(abs(x1 - x0), 0.036), 0.03, max(abs(z1 - z0), 0.036)), m)
    # Diamonds within squares, sun rays: the welder's own pattern.
    for k in range(3):
        c = -0.725 + k * 0.725
        for d in (0.40, 0.27, 0.14):
            tube([(c - d * 0.82, 0.485), (c, 0.485 + d), (c + d * 0.82, 0.485), (c, 0.485 - d)], 0.010, m, True)
        for sx in (-1, 1):
            for sz in (-1, 1):
                bar(c + sx * 0.33, 0.485 + sz * 0.40, c + sx * 0.18, 0.485 + sz * 0.20, 0.009, m)
        bar(c - 0.34, 0.485, c + 0.34, 0.485, 0.008, m)
        bar(c, 0.06, c, 0.91, 0.008, m)
        obj(ball(), (c + 0.33, -0.008, 0.06), rust, scale=(0.03, 0.012, 0.02))


# --- on the balconies ------------------------------------------------------------------------
def cloth(x, w, h, m, z=0.86, shape="sheet", sag=0.02):
    nx, nz = 22, 18
    v, f = [], []
    ph = R.uniform(0, 6)
    for i in range(nx + 1):
        for j in range(nz + 1):
            u, t = i / nx, j / nz
            half = w / 2
            if shape == "shirt":
                half = w * (0.30 if t > 0.28 else 0.5 - 0.10 * t)
            px = (u - 0.5) * 2 * half
            dy = (0.012 + 0.035 * t) * math.sin(u * 15 + ph + 2.0 * t) + 0.012 * math.sin(u * 31 + ph)
            pz = z - t * h - sag * math.sin(math.pi * u) * (1 - t) - 0.012 * math.sin(u * 9 + ph) * t
            v.append((x + px + 0.02 * math.sin(t * 5 + ph) * t, dy, pz))
    for i in range(nx):
        for j in range(nz):
            f.append((i * (nz + 1) + j, i * (nz + 1) + j + 1, (i + 1) * (nz + 1) + j + 1, (i + 1) * (nz + 1) + j))
    obj(_new("cloth", v, f, smooth=True), (0, 0, 0), m)
    for s in (-0.36, 0.36):
        box((x + s * w, -0.03, z - 0.035), (0.014, 0.012, 0.07), mat((0.75, 0.55, 0.30), 0.7))


def wash(k):
    def build():
        cord = mat((0.75, 0.74, 0.70), 0.8)
        tube([(-1.09 + 2.18 * u, 0.875 - 0.03 * math.sin(math.pi * u)) for u in np.linspace(0, 1, 16)], 0.005, cord)
        C = [(0.86, 0.85, 0.82), (0.30, 0.42, 0.60), (0.72, 0.28, 0.24), (0.90, 0.80, 0.55), (0.25, 0.45, 0.38), (0.16, 0.17, 0.22), (0.80, 0.55, 0.60)]
        f = lambda c: mat(C[c], 0.95, bump=0.12, scale=60)
        if k == 0:
            for x, w, h, c, sh in ((-0.80, 0.50, 0.78, 0, "sheet"), (-0.30, 0.42, 0.50, 1, "shirt"), (0.14, 0.40, 0.48, 3, "shirt"), (0.52, 0.26, 0.62, 5, "sheet"), (0.88, 0.36, 0.55, 2, "sheet")):
                cloth(x, w, h, f(c), 0.865 - 0.02 * math.cos(x), sh)
        else:
            for x, w, h, c, sh in ((-0.86, 0.38, 0.86, 0, "shirt"), (-0.44, 0.38, 0.84, 0, "shirt"), (0.05, 0.50, 0.60, 4, "sheet"), (0.50, 0.30, 0.36, 6, "shirt"), (0.88, 0.38, 0.70, 1, "sheet")):
                cloth(x, w, h, f(c), 0.865 - 0.02 * math.cos(x), sh)
    return build


def plants():
    leaf = _new("lf", [(0, -0.2, 0), (0.5, -0.34, 0.05), (1, 0, -0.08), (0.5, 0.34, 0.05), (0, 0.2, 0)], [(0, 1, 2), (0, 2, 3), (0, 3, 4)])
    gr = [mat(c, 0.6) for c in ((0.22, 0.38, 0.14), (0.30, 0.46, 0.18), (0.17, 0.30, 0.12), (0.38, 0.50, 0.22))]
    fl = [mat(c, 0.7) for c in ((0.80, 0.16, 0.18), (0.88, 0.40, 0.55), (0.92, 0.85, 0.80))]
    clay = mat((0.62, 0.34, 0.20), 0.9, bump=0.3, scale=20)
    tin_ = mat((0.72, 0.70, 0.30), 0.5, bump=0.4, scale=9)
    blue = mat((0.24, 0.42, 0.58), 0.6, bump=0.3, scale=12)
    x = -0.93
    k = 0
    while x < 1.0:
        w = R.uniform(0.10, 0.13)
        h = R.uniform(0.17, 0.22)
        obj(lathe("pot", [(0, 0), (0.72, 0), (0.95, 0.9), (1.08, 0.9), (1.08, 1.0), (0, 1.0)], 20), (x, 0, 0), (clay, tin_, clay, blue)[k % 4], scale=(w, w, h))
        tall = (0.45, 0.25, 0.62, 0.32, 0.50)[k % 5]
        for _ in range(int(130 + 160 * tall)):
            a, b = R.uniform(0, 6.28), R.random()
            q = (0.05 + 0.13 * math.sin(math.pi * min(1, 0.15 + b))) * math.sqrt(R.random()) * 1.15
            s = R.uniform(0.04, 0.085)
            obj(leaf, (x + q * math.cos(a), q * math.sin(a), h + b * tall), gr[R.randrange(4)], (R.uniform(-0.8, 0.8), R.uniform(-1.0, 0.6), a), (s, s, s))
        if k % 2 == 0:
            for _ in range(16):
                a = R.uniform(0, 6.28)
                obj(ball(), (x + 0.15 * math.cos(a) * R.random(), -0.10, h + R.uniform(0.3, 1.0) * tall), fl[(k // 2) % 3], scale=(0.022, 0.018, 0.020))
        x += R.uniform(0.27, 0.34)
        k += 1


# --- doors (1.3 x 2.3) -----------------------------------------------------------------------
def planks(m, n, w=1.3, h=2.3, y=0.0):
    for k in range(n):
        box((-w / 2 + w / n * (k + 0.5), y + 0.02 + 0.004 * (k % 2), 0), (w / n - 0.006, 0.04, h), m[k % len(m)])
    box((0, y + 0.05, 0), (w, 0.02, h), mat((0.05, 0.04, 0.03), 1))


def knocker(x, z, m):
    obj(ball(), (x, -0.02, z), m, scale=(0.035, 0.025, 0.035))
    ring(x, z - 0.055, 0.05, 0.009, m, -0.035)


def star(c, z, r, m1, m2, n=12):
    """A star of n points in strips of wood, its kites and heart."""
    for k in range(n):
        a = 2 * math.pi * k / n
        b = a + math.pi / n
        p = [(r * math.cos(a), r * math.sin(a)), (r * 0.52 * math.cos(b), r * 0.52 * math.sin(b)), (r * math.cos(a + 2 * math.pi / n), r * math.sin(a + 2 * math.pi / n))]
        for u, v in ((p[0], p[1]), (p[1], p[2])):
            tube([(c + u[0], z + u[1]), (c + v[0], z + v[1])], 0.0085, m1, y=-0.012)
        tube([(c + p[1][0], z + p[1][1]), (c + r * 0.26 * math.cos(a), z + r * 0.26 * math.sin(a))], 0.006, m1, y=-0.012)
        tube([(c + p[1][0], z + p[1][1]), (c + r * 0.26 * math.cos(a + 2 * math.pi / n), z + r * 0.26 * math.sin(a + 2 * math.pi / n))], 0.006, m1, y=-0.012)
    ring(c, z, r * 0.24, 0.007, m1, -0.012)
    obj(ball(), (c, -0.01, z), m2, scale=(r * 0.13, 0.03, r * 0.13))


def door_star():
    w1, w2 = mat((0.36, 0.21, 0.11), 0.7, bump=0.5, scale=10), mat((0.27, 0.15, 0.08), 0.7, bump=0.5, scale=10)
    brass = mat((0.70, 0.52, 0.22), 0.4, 0.8, bump=0.2)
    strip = mat((0.52, 0.34, 0.18), 0.6, bump=0.3, scale=14)
    box((0, 0.05, 0), (1.3, 0.04, 2.3), w2)
    for s in (-1, 1):
        c = s * 0.325
        for x in (c - 0.285, c + 0.285):
            box((x, 0.015, 0), (0.07, 0.05, 2.3), w1)
        for z in (0.0, 0.62, 1.63, 2.2):
            box((c, 0.015, z), (0.6, 0.05, 0.10), w1)
        star(c, 1.175, 0.25, strip, brass)
        for z in (0.80, 1.55):
            for q in (-1, 1):
                star(c + q * 0.13, z + (0.0 if z < 1 else 0), 0.085, strip, brass, 8)
        # Panels under and over, an eight-pointed star and lines of script-like scrolls (no words).
        star(c, 0.36, 0.17, strip, brass, 8)
        for k in range(5):
            scroll(c - 0.19 + k * 0.095, 1.965, 0.045, 1.2, k, 1 if k % 2 else -1, 0.006, strip, -0.012)
            obj(ball(), (c - 0.24 + k * 0.12, -0.012, 0.05), brass, scale=(0.016, 0.016, 0.016))
            obj(ball(), (c - 0.24 + k * 0.12, -0.012, 2.25), brass, scale=(0.016, 0.016, 0.016))
        knocker(s * 0.07, 1.25, brass)
    box((0, -0.005, 0), (0.05, 0.04, 2.3), w1)


def door_glass():
    m = iron((0.12, 0.13, 0.13))
    glass = mat((0.10, 0.13, 0.14), 0.12)
    lit = mat((0.20, 0.22, 0.21), 0.2, bump=0.3, scale=3)
    brass = mat((0.70, 0.52, 0.22), 0.35, 0.9)
    box((0, 0.06, 0), (1.3, 0.02, 2.3), glass)
    box((0, 0.055, 1.90), (1.2, 0.02, 0.34), lit)
    for x in (-0.625, 0.625, 0):
        box((x, 0.01, 0), (0.05 if x else 0.07, 0.06, 2.3 if x else 1.84), m)
    for z in (0, 1.82, 2.25):
        box((0, 0.01, z), (1.3, 0.06, 0.05), m)
    for s in (-1, 1):
        c = s * 0.32
        box((c, 0.02, 0.05), (0.52, 0.05, 0.42), m)
        for z in (0.12, 0.38):
            box((c, -0.012, z), (0.42, 0.012, 0.018), m)
        for k in range(5):
            x = c - 0.2 + k * 0.1
            bar(x, 0.46, x, 1.82, 0.008, m)
        for z in (0.62, 1.66):
            for q in (-1, 1):
                scroll(c + q * 0.10, z, 0.085, 1.3, math.pi / 2 if z < 1 else -math.pi / 2, q if z > 1 else -q, 0.008, m, -0.01)
        ring(c, 1.14, 0.15, 0.010, m, -0.01)
        ring(c, 1.14, 0.09, 0.008, m, -0.01)
        for k in range(8):
            a = k * math.pi / 4
            bar(c + 0.09 * math.cos(a), 1.14 + 0.09 * math.sin(a), c + 0.15 * math.cos(a), 1.14 + 0.15 * math.sin(a), 0.007, m, -0.01)
        box((s * 0.075, -0.05, 1.0), (0.022, 0.03, 0.26), brass)
    # The fan light: rays from its middle.
    for k in range(9):
        a = math.pi * k / 8
        bar(0, 1.86, 0.56 * math.cos(a), 1.86 + 0.38 * math.sin(a), 0.008, m, 0.0)
    for r in (0.14, 0.27):
        tube([(1.45 * r * math.cos(a), 1.86 + r * math.sin(a)) for a in np.linspace(0, math.pi, 20)], 0.008, m)


def door_steel():
    # (Pale: the house's own paint goes over it.)
    m = mat((0.80, 0.80, 0.80), 0.45, bump=0.35, scale=5)
    d = mat((0.62, 0.62, 0.62), 0.45, bump=0.3, scale=5)
    gold = mat((0.86, 0.74, 0.36), 0.4, 0.4)
    rust = mat((0.42, 0.24, 0.14), 0.9)
    box((0, 0.05, 0), (1.3, 0.03, 2.3), d)
    for s, w in ((-1, 0.80), (1, 0.46)):
        c = -0.25 if s < 0 else 0.41
        for x in (c - w / 2 + 0.02, c + w / 2 - 0.02):
            box((x, 0.015, 0), (0.045, 0.05, 2.3), m)
        for z in (0, 0.74, 1.50, 2.255):
            box((c, 0.015, z), (w, 0.05, 0.045), m)
        q = w * 0.36
        for z0, z1 in ((0.10, 0.70), (0.84, 1.46), (1.60, 2.20)):
            zc, zh = (z0 + z1) / 2, (z1 - z0) / 2 * 0.86
            for f in (1.0, 0.68, 0.36):
                tube([(c - q * f, zc), (c, zc + zh * f), (c + q * f, zc), (c, zc - zh * f)], 0.011, m, True, 0.0)
            ring(c, zc, 0.05, 0.010, gold, -0.01)
            for a in range(4):
                sx, sz = (1, 1, -1, -1)[a], (1, -1, 1, -1)[a]
                tube([(c + sx * q, zc + sz * zh * 0.55), (c + sx * q, zc + sz * zh), (c + sx * q * 0.45, zc + sz * zh)], 0.010, m)
                obj(ball(), (c + sx * q, -0.005, zc + sz * zh), gold, scale=(0.017, 0.017, 0.017))
    box((0.10, -0.03, 1.02), (0.04, 0.05, 0.22), mat((0.35, 0.34, 0.32), 0.4, 0.7))
    box((0.10, -0.06, 1.12), (0.13, 0.02, 0.022), gold)
    for x in (-0.6, -0.2, 0.3, 0.58):
        obj(ball(), (x, 0.03, 0.03), rust, scale=(0.09, 0.012, 0.05))


def door_studs():
    m = [mat((0.80, 0.80, 0.80), 0.6, bump=0.45, scale=7), mat((0.70, 0.70, 0.70), 0.6, bump=0.45, scale=7)]
    ir = mat((0.13, 0.12, 0.11), 0.5, 0.6, bump=0.3)
    planks(m, 8)
    for s in (-1, 1):
        c = s * 0.33
        for z in (0.16, 0.62, 1.70, 2.14):
            for k in range(7):
                obj(ball(), (c - 0.25 + k * 0.083, 0.0, z), ir, scale=(0.019, 0.022, 0.019))
        # The big nails in a horseshoe arch and a star.
        for a in np.linspace(-0.35, math.pi + 0.35, 17):
            obj(ball(), (c + 0.22 * math.cos(a), 0.0, 1.24 + 0.27 * math.sin(a)), ir, scale=(0.017, 0.02, 0.017))
        for k in range(8):
            for r in (0.06, 0.115):
                obj(ball(), (c + r * math.cos(k * math.pi / 4), 0.0, 1.22 + r * math.sin(k * math.pi / 4)), ir, scale=(0.013, 0.018, 0.013))
        for k in range(5):
            obj(ball(), (c - 0.16 + k * 0.08, 0.0, 0.92 - 0.07 * (2 - abs(k - 2))), ir, scale=(0.015, 0.02, 0.015))
        knocker(s * 0.13, 1.5, ir)
        box((c + s * 0.12, -0.012, 0.36), (0.40, 0.012, 0.045), ir)
        box((c + s * 0.12, -0.012, 1.90), (0.40, 0.012, 0.045), ir)
    box((0, -0.004, 0), (0.035, 0.03, 2.3), m[1])


def door_teak():
    w1, w2 = mat((0.40, 0.25, 0.13), 0.7, bump=0.5, scale=9), mat((0.30, 0.18, 0.09), 0.75, bump=0.5, scale=9)
    br = mat((0.62, 0.46, 0.20), 0.45, 0.7, bump=0.2)
    planks([w1, w2, w1], 6)
    # The middle post carved with rosettes, bands across with rows of studs.
    box((0, -0.02, 0), (0.13, 0.06, 2.3), w1)
    for k in range(13):
        z = 0.12 + k * 0.172
        ring(0, z, 0.045, 0.008, w2, -0.055)
        for q in range(6):
            obj(ball(), (0.024 * math.cos(q * 1.047), -0.052, z + 0.024 * math.sin(q * 1.047)), w2, scale=(0.012, 0.01, 0.012))
    for z in (0.10, 0.62, 1.14, 1.66, 2.12):
        for s in (-1, 1):
            box((s * 0.355, -0.008, z), (0.55, 0.03, 0.085), w2)
            for k in range(6):
                obj(ball(), (s * (0.12 + k * 0.095), -0.026, z + 0.042), br, scale=(0.022, 0.022, 0.022))
    for s in (-1, 1):
        knocker(s * 0.15, 1.36, br)
        for k in range(4):
            c = s * 0.36
            tube([(c - 0.18, 0.80 + k * 0), (c, 0.98), (c + 0.18, 0.80), (c, 0.74)], 0.007, w2, True, -0.004)


def shoot(name, build):
    (x, y, w, h), (mw, mh) = T[name]
    g.reset(sum(map(ord, name)))
    build()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = 32, True
    sc.render.film_transparent = True
    wd = bpy.data.worlds.new("w")
    sc.world = wd
    wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
    wd.node_tree.nodes["Background"].inputs[1].default_value = 0.75
    sun = bpy.data.lights.new("s", "SUN")
    sun.energy, sun.angle = 1.7, 0.7
    o = bpy.data.objects.new("s", sun)
    o.rotation_euler = (0.75, 0.30, 0)
    sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = max(mw, mh)
    c = bpy.data.objects.new("c", cam)
    c.location, c.rotation_euler = (0, -4, mh / 2), (math.pi / 2, 0, 0)
    sc.collection.objects.link(c)
    sc.camera = c
    # (The tile's own shape: the picture is not quite the metres' shape, so it is stretched to it.)
    sc.render.resolution_x, sc.render.resolution_y = int(w * 1.5), int(w * 1.5 * mh / mw)
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    sc.render.filepath = "/tmp/own_fronts/%s.png" % name
    bpy.ops.render.render(write_still=True)


def sheet():
    im = Image.new("RGBA", (S, S))
    for name, ((x, y, w, h), _) in T.items():
        a = np.asarray(Image.open("/tmp/own_fronts/%s.png" % name).convert("RGBA").resize((w, h), Image.LANCZOS)).astype(np.float32)
        # Edges carried 8 px out all round, then colour bled into the clear parts.
        a = np.pad(a, ((8, 8), (8, 8), (0, 0)), "edge")
        al = a[..., 3:] / 255
        if name.startswith("door"):
            al = np.ones_like(al)
        cur, ca = a[..., :3] * al, al.copy()
        for rad in (2, 6, 20, 80):
            f = np.asarray(Image.fromarray(np.concatenate([cur, ca * 255], -1).clip(0, 255).astype(np.uint8), "RGBA").filter(ImageFilter.BoxBlur(rad))).astype(np.float32)
            b, ba = f[..., :3], f[..., 3:] / 255
            m = (ca < 0.99) & (ba > 0.012)
            cur = np.where(m, cur + b / np.maximum(ba, 0.012) * (1 - ca), cur)
            ca = np.where(m, 1.0, ca)
        im.paste(Image.fromarray(np.concatenate([cur, al * 255], -1).clip(0, 255).astype(np.uint8), "RGBA"), (x - 8, y - 8))
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, "fronts_2k.png"), optimize=True)
    # (Its lower half, and the small copy, are make_walls.py's.)
    import make_walls
    make_walls.main()


BUILD = {"door_star": door_star, "door_glass": door_glass, "door_steel": door_steel, "door_studs": door_studs, "door_teak": door_teak,
    "rail_scroll": rail_scroll, "rail_rings": rail_rings, "rail_steel": rail_steel, "wash_0": wash(0), "wash_1": wash(1), "plants": plants}

if __name__ == "__main__":
    os.makedirs("/tmp/own_fronts", exist_ok=True)
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(BUILD)
    for n in only:
        shoot(n, BUILD[n])
    sheet()
