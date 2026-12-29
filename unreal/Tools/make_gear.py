"""Makes the things that lie about a combat operation, as glTF under unreal/Import/Op
(Tools/import_plane.py brings them in): vests, helmets and backpacks of three levels, an ammunition
box, a roll of bandage, a first-aid kit, a syringe, a bottle of pills, the three grenades, and the ring of
light round each. No maker's mark on any. The weapons are the soldier's own models.

    python3 unreal/Tools/make_gear.py          (plain Python, no packages)

Each stands or lies on the ground at the origin (metres; x right, y up, z back)."""

import math
import os

from op_mesh import Mesh, lerp, noise, smooth, turned

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Import", "Op")
PI = math.pi
DIRT = (0.35, 0, 0, 1)


def pillow(m, c, size, slot, e=0.5, turn=None, rough=0.006, seg=(14, 26)):
    """A stuffed cloth shape: a box with its corners rounded away, a little uneven."""
    t = turn or (lambda p: p)
    f = lambda v, p: math.copysign(abs(v) ** p, v)
    rows = []
    for i in range(seg[0] + 1):
        a = PI * i / seg[0]
        row = []
        for j in range(seg[1]):
            b = 2 * PI * j / seg[1]
            p = [f(math.sin(a), e) * f(math.cos(b), e) * size[0] / 2, f(math.cos(a), e) * size[1] / 2, f(math.sin(a), e) * f(math.sin(b), e) * size[2] / 2]
            w = 1 + rough / max(size[0], 0.05) * noise((c[0] + p[0]) * 22, (c[1] + p[1]) * 22, (c[2] + p[2]) * 22) * 4
            q = t((p[0] * w, p[1] * w, p[2] * w))
            row.append((c[0] + q[0], c[1] + q[1], c[2] + q[2]))
        rows.append(row)
    m.patch(rows, slot, None, lambda p, n: (0.2 + 0.4 * smooth(0.12, 0.0, p[1]), 0, 0, 1), True, True)


def vest(level):
    """A plate carrier laid on its back: the front plate up, its pouches, shoulder straps, side bands."""
    m = Mesh()
    cloth = "cloth%d" % level
    wide, long = (0.27, 0.32, 0.35)[level - 1], (0.33, 0.38, 0.42)[level - 1]
    pillow(m, (0, 0.045, 0.02), (wide * 1.12, 0.07, long * 1.05), cloth, 0.42)
    pillow(m, (0, 0.105, 0.0), (wide, 0.085, long), cloth, 0.40)
    for s in (-1, 1):
        path = [(s * wide * 0.30, 0.135, -long * 0.42), (s * wide * 0.33, 0.15, -long * 0.56), (s * wide * 0.34, 0.11, -long * 0.66), (s * wide * 0.33, 0.055, -long * 0.60)]
        m.patch([[(p[0] - 0.036, p[1], p[2]), (p[0], p[1] + 0.010, p[2]), (p[0] + 0.036, p[1], p[2])] for p in path], cloth, None, None, False, True, True)
        band = [(s * wide * 0.46, 0.115, 0.06), (s * wide * 0.62, 0.085, 0.06), (s * wide * 0.60, 0.035, 0.07)]
        m.patch([[(p[0], p[1], p[2] - 0.06), (p[0], p[1], p[2] + 0.06)] for p in band], cloth, None, None, False, True, True)
    # Rows of webbing across it, and what is hung on them.
    for k in range(4 if level < 3 else 5):
        m.box((0, 0.1485, -long * 0.30 + k * 0.05), (wide * 0.86, 0.004, 0.024), "webbing", None, DIRT, 0.0015)
    n = (0, 3, 4)[level - 1]
    for k in range(n):
        x = lerp(-0.10, 0.10, k / max(1, n - 1)) if n else 0
        pillow(m, (x, 0.165, long * 0.24), (0.072, 0.055, 0.135), cloth, 0.45, None, 0.004, (10, 18))
        m.box((x, 0.196, long * 0.24 - 0.02), (0.024, 0.005, 0.10), "webbing", None, DIRT, 0.0015)
    if level == 3:
        for s in (-1, 1):
            pillow(m, (s * 0.24, 0.075, -long * 0.42), (0.15, 0.05, 0.17), cloth, 0.45, turned(0, 0, s * -0.5), 0.004, (10, 18))
        pillow(m, (0, 0.15, -long * 0.40), (0.15, 0.05, 0.07), cloth, 0.45, None, 0.003, (10, 18))
    m.write(OUT, "loot_vest_%d" % level)


def helmet(level):
    """A helmet standing on its rim: the shell cut up over the ears, rails and a mount on the better ones."""
    m = Mesh()
    slot = "shell%d" % level
    n, k = 22, 44
    rows, inner = [], []
    for i in range(n + 1):
        t = i / n
        row, rin = [], []
        for j in range(k):
            b = 2 * PI * j / k
            side = abs(math.cos(b))
            front = max(0.0, -math.sin(b))
            low = 0.012 + (0.055 if level > 1 else 0.02) * smooth(0.75, 0.98, side) + 0.045 * smooth(0.6, 1.0, front)
            a = PI / 2 * t
            y = 0.175 * math.cos(a) ** 0.92 + 0.0
            y = lerp(low, 0.185, max(0.0, math.cos(a)) ** 0.85)
            r = math.sin(a) ** 0.92
            flare = 1 + 0.05 * smooth(0.85, 1.0, t)
            row.append((math.cos(b) * 0.122 * r * flare, y, math.sin(b) * 0.148 * r * flare + 0.004))
            rin.append((math.cos(b) * 0.112 * r * flare, y - 0.010 * math.cos(a) + 0.001, math.sin(b) * 0.138 * r * flare + 0.004))
        rows.append(row)
        inner.append(rin)
    m.patch(rows, slot, None, lambda p, nn: (0.2 + 0.3 * smooth(0.05, 0.0, p[1]), 0, 0, 1), True, True)
    m.patch(inner, "webbing", None, None, True, False)
    m.patch([rows[-1], inner[-1]], slot, None, None, True, True)
    if level > 1:
        for s in (-1, 1):
            m.box((s * 0.127, 0.088, 0.01), (0.012, 0.024, 0.13), "plastic", None, DIRT, 0.003)
        m.box((0, 0.118, -0.148), (0.045, 0.05, 0.014), "plastic", turned(0, -0.35), DIRT, 0.004)
    if level == 3:
        # Its heavier brow plate and a lamp on the rail.
        m.box((0, 0.095, -0.156), (0.10, 0.028, 0.012), "plastic", turned(0, -0.2), DIRT, 0.004)
        m.tube([(0.141, 0.10, -0.075), (0.141, 0.10, -0.01)], 0.013, "plastic", 12)
        pillow(m, (0, 0.10, 0.158), (0.11, 0.05, 0.03), "cloth3", 0.5, None, 0.002, (8, 16))
    m.write(OUT, "loot_helmet_%d" % level)


def backpack(level):
    m = Mesh()
    cloth = "cloth%d" % level
    h, w, d = ((0.36, 0.28, 0.15), (0.45, 0.32, 0.20), (0.56, 0.36, 0.24))[level - 1]
    lean = turned(0, 0.10)
    pillow(m, (0, h / 2, 0), (w, h, d), cloth, 0.46, lean)
    pillow(m, (0, h * 0.30, -d * 0.52), (w * 0.72, h * 0.42, d * 0.5), cloth, 0.46, lean)
    pillow(m, (0, h * 0.93, 0.0), (w * 0.92, h * 0.20, d * 0.98), cloth, 0.5, lean)
    if level > 1:
        for s in (-1, 1):
            pillow(m, (s * w * 0.55, h * 0.34, 0), (0.09, h * 0.44, d * 0.7), cloth, 0.46, lean, 0.004, (10, 18))
    if level == 3:
        m.tube([(-w * 0.52, h * 1.06, 0.0), (w * 0.52, h * 1.06, 0.0)], 0.062, "cloth1", 18)
        for x in (-0.09, 0.09):
            m.lathe([(0, 0.066), (0.02, 0.066)], (x - 0.01, h * 1.06, 0.0), "x", "webbing", 18)
    for x in (-w * 0.24, w * 0.24):
        m.box((x, h * 0.62, -d * 0.53), (0.026, h * 0.62, 0.006), "webbing", turned(0, 0.10), DIRT, 0.002)
        m.box((x, h * 0.56, -d * 0.555), (0.034, 0.03, 0.010), "plastic", turned(0, 0.10), DIRT, 0.003)
    for s in (-1, 1):
        path = [(s * w * 0.26, h * 0.92, d * 0.42), (s * w * 0.30, h * 0.80, d * 0.72), (s * w * 0.33, h * 0.45, d * 0.80), (s * w * 0.36, h * 0.12, d * 0.50)]
        m.patch([[(p[0] - 0.03, p[1], p[2]), (p[0] + 0.03, p[1], p[2])] for p in path], "webbing", None, None, False, False, True)
    m.write(OUT, "loot_backpack_%d" % level)


def small():
    m = Mesh()       # an ammunition box: pressed steel, its lid, its latch and handle, a yellow band
    m.box((0, 0.085, 0), (0.155, 0.165, 0.28), "tin_green", None, DIRT, 0.008)
    m.box((0, 0.176, 0), (0.165, 0.024, 0.292), "tin_green", None, (0.25, 0, 0, 1), 0.006)
    for z in (-0.08, 0.08):
        m.box((0.079, 0.085, z), (0.006, 0.12, 0.018), "tin_green", None, DIRT, 0.002)
        m.box((-0.079, 0.085, z), (0.006, 0.12, 0.018), "tin_green", None, DIRT, 0.002)
    m.box((0, 0.10, -0.1435), (0.05, 0.07, 0.008), "steel", None, DIRT, 0.003)
    m.tube([(0, 0.19, -0.06), (0, 0.205, -0.055), (0, 0.208, 0.0), (0, 0.205, 0.055), (0, 0.19, 0.06)], 0.006, "steel", 8)
    m.box((0, 0.052, 0), (0.157, 0.018, 0.282), "band_yellow", None, DIRT, 0.002)
    # Two magazines lying on it, brass showing.
    for x, a in ((-0.034, 0.2), (0.036, -0.15)):
        m.box((x, 0.203, 0.02), (0.026, 0.026, 0.12), "plastic", turned(a), DIRT, 0.004)
        m.tube([(x + 0.012, 0.206, -0.055), (x + 0.012, 0.206, -0.035)], 0.0045, "brass", 8)
    m.write(OUT, "loot_ammo")

    m = Mesh()       # rolled bandages, one end loose
    for x, z, r in ((0, 0, 0.034), (0.062, 0.03, 0.030)):
        m.lathe([(0, 0.004), (0.002, r * 0.9), (0.006, r), (0.056, r), (0.060, r * 0.9), (0.062, 0.004)], (x, 0.0, z), "y", "gauze", 26)
    m.patch([[(0.034 + 0.10 * t, 0.012 + 0.018 * abs(math.sin(t * 5)) * (1 - t) - 0.010 * t, -0.03 + y - 0.05 * t) for y in (0, 0.028, 0.056)] for t in [i / 10 for i in range(11)]], "gauze", None, None, False, False, True)
    m.write(OUT, "loot_bandage")

    m = Mesh()       # the first-aid kit: a red pouch, a white mark of two bars (a plus: no emblem)
    pillow(m, (0, 0.062, 0), (0.24, 0.12, 0.17), "kit_red", 0.36)
    m.box((0, 0.1235, 0.0), (0.078, 0.004, 0.024), "gauze", None, (0, 0, 0, 1), 0.001)
    m.box((0, 0.1240, 0.0), (0.024, 0.004, 0.078), "gauze", None, (0, 0, 0, 1), 0.001)
    m.tube([(-0.118, 0.062, -0.07), (-0.118, 0.062, 0.07)], 0.004, "steel", 6)
    m.tube([(-0.05, 0.118, 0.06), (-0.045, 0.14, 0.075), (0.045, 0.14, 0.075), (0.05, 0.118, 0.06)], 0.007, "webbing", 8)
    m.write(OUT, "loot_kit")

    m = Mesh()       # the syringe, on its side
    m.lathe([(0, 0.003), (0.001, 0.013), (0.09, 0.013), (0.095, 0.008), (0.10, 0.003)], (-0.05, 0.016, 0), "x", "clear", 18)
    m.lathe([(0, 0.001), (0.001, 0.0095), (0.055, 0.0095), (0.056, 0.001)], (0.0 - 0.012, 0.016, 0), "x", "kit_red", 14)
    m.lathe([(0, 0.0), (0.0005, 0.016), (0.003, 0.016), (0.0035, 0.004), (0.045, 0.004)], (-0.095, 0.016, 0), "x", "plastic", 14)
    m.tube([(0.05, 0.016, 0), (0.092, 0.016, 0)], [0.0012, 0.0008], "steel", 6)
    m.write(OUT, "loot_syringe")

    m = Mesh()       # the bottle of pills
    m.lathe([(0, 0.004), (0.001, 0.027), (0.004, 0.029), (0.072, 0.029), (0.080, 0.021), (0.082, 0.021)], (0, 0, 0), "y", "amber", 26)
    m.lathe([(0.080, 0.024), (0.081, 0.026), (0.101, 0.026), (0.104, 0.023), (0.1045, 0.002)], (0, 0, 0), "y", "gauze", 26)
    m.lathe([(0.018, 0.0293), (0.060, 0.0293)], (0, 0, 0), "y", "gauze", 26)
    m.write(OUT, "loot_pills")

    m = Mesh()       # the frag: a ribbed body, its lever and ring
    prof = [(0, 0.003), (0.002, 0.016)]
    for k in range(6):
        y = 0.006 + k * 0.0115
        r = 0.030 * math.sin(PI * (0.2 + 0.62 * k / 5)) ** 0.6 + 0.001
        prof += [(y, r - 0.0025), (y + 0.0018, r), (y + 0.0092, r), (y + 0.011, r - 0.0025)]
    prof += [(0.078, 0.013), (0.094, 0.012), (0.096, 0.003)]
    m.lathe(prof, (0, 0, 0), "y", "tin_green", 22)
    m.patch([[(x, y, z) for x in (-0.006, 0.006)] for y, z in ((0.098, 0.0), (0.099, -0.014), (0.088, -0.026), (0.060, -0.036), (0.030, -0.034))], "steel", None, None, False, False, True)
    m.tube([(0.020 + 0.012 * math.cos(2 * PI * k / 16), 0.090 + 0.012 * math.sin(2 * PI * k / 16), 0.004) for k in range(17)], 0.0011, "steel", 5, caps=False)
    m.write(OUT, "loot_grenade")

    for name, body, band, r, h in (("smoke", "tin_grey", "band_white", 0.031, 0.118), ("flash", "plastic", "band_yellow", 0.026, 0.112)):
        m = Mesh()
        m.lathe([(0, 0.003), (0.001, r * 0.92), (0.004, r), (h - 0.004, r), (h, r * 0.9), (h + 0.001, 0.012), (h + 0.018, 0.011), (h + 0.020, 0.003)], (0, 0, 0), "y", body, 24)
        m.lathe([(h * 0.60, r + 0.0004), (h * 0.60 + 0.012, r + 0.0004)], (0, 0, 0), "y", band, 24)
        if name == "flash":
            for k in range(6):
                for y in (0.035, 0.056):
                    a = 2 * PI * k / 6
                    m.lathe([(0, 0.0055), (0.0004, 0.0001)], (math.cos(a) * r, y, math.sin(a) * r), "y", "brass", 8)
        m.patch([[(x, y, z) for x in (-0.007, 0.007)] for y, z in ((h + 0.022, 0.0), (h + 0.022, -0.016), (h + 0.008, -r - 0.004), (h * 0.55, -r - 0.004), (h * 0.35, -r - 0.003))], "steel", None, None, False, False, True)
        m.tube([(0.020 + 0.012 * math.cos(2 * PI * k / 16), h + 0.014 + 0.012 * math.sin(2 * PI * k / 16), 0.004) for k in range(17)], 0.0011, "steel", 5, caps=False)
        m.write(OUT, "loot_" + name)


def light():
    """The ring of light round a thing on the ground, and the closing circle's wall (a metre round and a
    metre high: the game stretches it)."""
    m = Mesh()
    m.face([(-0.6, 0, 0.6), (0.6, 0, 0.6), (0.6, 0, -0.6), (-0.6, 0, -0.6)], "ring", (0, 0, 0, 1), [(-1, -1), (1, -1), (1, 1), (-1, 1)])
    m.write(OUT, "ring")
    m = Mesh()
    n = 256
    for inside in (False, True):
        m.patch([[(math.cos(2 * PI * j / n), y, math.sin(2 * PI * j / n)) for j in range(n)] for y in (0, 0.05, 0.15, 0.4, 1.0)], "zone", lambda i, j, p: (j / n, p[1]), None, True, inside)
    m.write(OUT, "zone")


if __name__ == "__main__":
    for lv in (1, 2, 3):
        vest(lv)
        helmet(lv)
        backpack(lv)
    small()
    light()
