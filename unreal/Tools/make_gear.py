"""Makes the things that lie about a combat operation, as glTF under unreal/Import/Op
(Tools/import_plane.py brings them in): vests, helmets and backpacks of three levels, an ammunition
box, a roll of bandage, a first-aid kit, a syringe, a bottle of pills, the three grenades, and the ring of
light round each. No maker's mark on any. The weapons, the helmets and the vests are the soldier's own models
(unreal/Import/Soldier, written by export_soldier.sh).

    python3 unreal/Tools/make_gear.py          (plain Python, no packages)

Each stands or lies on the ground at the origin (metres; x right, y up, z back)."""

import json
import math
import os
import struct
from array import array

from op_mesh import Mesh, add, noise, smooth, turned, unit

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Import", "Op")
PI = math.pi
DIRT = (0.35, 0, 0, 1)


def pillow(m, c, size, slot, e=0.5, turn=None, rough=0.006, seg=(14, 26), puff=0.0):
    """A stuffed cloth shape: a box with round edges (`e`: rounder), its sides swollen by `puff` of the
    smallest, the cloth a little uneven, its seams piped."""
    t = turn or (lambda p: p)
    h = [s / 2 for s in size]
    r = min(h) * (0.35 + 0.9 * e)
    r = min(r, min(h) * 0.98)
    swell = (puff or 0.10) * min(size)
    n = max(8, seg[0])

    def at(ax, sign, u, v):
        q = [0.0, 0.0, 0.0]
        q[ax], q[(ax + 1) % 3], q[(ax + 2) % 3] = sign * h[ax], u * h[(ax + 1) % 3], v * h[(ax + 2) % 3]
        inner = [max(-(h[k] - r), min(h[k] - r, q[k])) for k in range(3)]
        d = [q[k] - inner[k] for k in range(3)]
        far = math.sqrt(sum(x * x for x in d)) or 1.0
        p = [inner[k] + d[k] / far * r for k in range(3)]
        out = swell * (1 - u * u) * (1 - v * v) + rough * noise((c[0] + p[0]) * 16, (c[1] + p[1]) * 16, (c[2] + p[2]) * 16) + rough * 0.5 * noise(p[0] * 45, p[1] * 45 + 7, p[2] * 45)
        p = [p[k] + d[k] / far * out for k in range(3)]
        g = t(tuple(p))
        return (c[0] + g[0], c[1] + g[1], c[2] + g[2])
    # (The steps gather where the edges bend.)
    steps = [math.sin(PI / 2 * (2 * i / n - 1)) for i in range(n + 1)]
    for ax in range(3):
        for sign in (-1, 1):
            m.patch([[at(ax, sign, u, v) for v in steps] for u in steps], slot, None, lambda p, q: (0.2 + 0.4 * smooth(0.12, 0.0, p[1]), 0, 0, 1), False, sign > 0)


def worn():
    """The helmet and the plates of the soldier's own body (assets/characters/nimr: DanlyVostok, CC BY 4.0;
    docs/ASSETS.md), taken off it: {slot: [(corners, faces) of each piece]}, in this file's frame."""
    path = os.path.join(OUT, "..", "Soldier", "body.glb")
    if not os.path.exists(path):
        return {}
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    head, data = json.loads(raw[20:20 + n]), raw[28 + n:]

    def read(i):
        a = head["accessors"][i]
        v = head["bufferViews"][a["bufferView"]]
        k = {5126: "f", 5123: "H", 5125: "I"}[a["componentType"]]
        w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        x = array(k)
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        x.frombytes(data[at:at + a["count"] * w * x.itemsize])
        return [tuple(x[q * w:q * w + w]) for q in range(a["count"])] if w > 1 else list(x)
    out = {}
    for part in head["meshes"][0]["primitives"]:
        slot = head["materials"][part["material"]]["name"]
        if slot not in ("Mark_Helmet1", "Mark_Plate_1", "Mark_Pouches_1"):
            continue
        g = part["attributes"]
        pos, nor, uv, idx = read(g["POSITION"]), read(g["NORMAL"]), read(g["TEXCOORD_0"]), read(part["indices"])
        # Its loose pieces: corners that share a place belong together.
        same, up = {}, list(range(len(pos)))
        first = [same.setdefault(tuple(round(x, 4) for x in p), i) for i, p in enumerate(pos)]

        def top(a):
            while up[a] != a:
                up[a] = up[up[a]]
                a = up[a]
            return a
        for k in range(0, len(idx), 3):
            for q in idx[k + 1:k + 3]:
                up[top(first[q])] = top(first[idx[k]])
        pieces = {}
        for k in range(0, len(idx), 3):
            pieces.setdefault(top(first[idx[k]]), []).append(tuple(idx[k:k + 3]))
        out[slot] = [([pos[i] for f in faces for i in f], [nor[i] for f in faces for i in f], [uv[i] for f in faces for i in f]) for faces in pieces.values()]
    return out


def lay(m, slot, piece, place, turn):
    """One piece of the soldier's gear put into `m` (his own space: x his left, y up, z ahead)."""
    first = len(m.v)
    m.v += [place(p) for p in piece[0]]
    m.n += [unit(turn(q)) for q in piece[1]]
    m.uv += piece[2]
    m.c += [(0, 0, 0, 1)] * len(piece[0])
    m.parts.setdefault(slot, []).extend((first + k, first + k + 1, first + k + 2) for k in range(0, len(piece[0]), 3))


def reach(piece, axis):
    return min(p[axis] for p in piece[0]), max(p[axis] for p in piece[0])


def vest(level, gear):
    """A plate carrier laid on its back, its front up: the plates alone, with a few pouches, with all."""
    m = Mesh()
    flat = 0.62      # (nobody in it: it lies thinner than it is worn)

    def turn(p):
        return (p[0], p[2] / flat, -p[1])

    def place(p):
        return (p[0], 0.135 + p[2] * flat, 1.30 - p[1])
    for piece in gear["Mark_Plate_1"]:
        lay(m, "vest%d" % level, piece, place, turn)
    for piece in gear["Mark_Pouches_1"]:
        low, high = reach(piece, 1)
        ahead = reach(piece, 2)[1] > 0.12
        if low > 1.03 and high < 1.32 and (level == 3 or (level == 2 and ahead)):
            lay(m, "pouch%d" % level, piece, place, turn)
    m.write(OUT, "loot_vest_%d" % level)


def helmet(level, gear):
    """The soldier's helmet standing on its rim, tipped as it comes to rest; the lamps and rails on the
    better ones."""
    m = Mesh()
    tip = turned(0.0, 0.10, 0.12)

    def turn(p):
        return tip((-p[0], p[1], -p[2]))

    def place(p):
        q = turn((p[0], p[1] - 1.60, p[2]))
        return (q[0], q[1] + 0.012, q[2])
    for piece in gear["Mark_Helmet1"]:
        low, high = reach(piece, 1)
        ahead = reach(piece, 2)[0]
        if low < 1.575 or (level == 1 and (len(piece[0]) < 3 * 140 or low < 1.62)) or (level == 2 and ahead > 0.10):
            continue
        lay(m, "helmet%d" % level, piece, place, turn)
    m.write(OUT, "loot_helmet_%d" % level)


def backpack(level):
    """Standing, leant a little: the main bag, its lid buckled down, a front pocket with its zip, side
    pockets, rows of webbing, the straps behind."""
    m = Mesh()
    cloth = "cloth%d" % level
    h, w, d = ((0.36, 0.27, 0.15), (0.45, 0.31, 0.19), (0.54, 0.34, 0.22))[level - 1]
    lean = turned(0, 0.10)

    def L(x, y, z):
        q = lean((x, y, z))
        return (q[0], q[1] + 0.01, q[2])

    def bag(at, size, slot=cloth, e=0.5, puff=0.10, seg=(12, 0), rough=0.005):
        pillow(m, L(*at), size, slot, e, lean, rough, seg, puff)

    def bar(at, size, slot="webbing", b=0.0015):
        m.box(L(*at), size, slot, lean, DIRT, b)
    front = -d / 2
    bag((0, h * 0.46, 0), (w, h * 0.92, d), cloth, 0.45, 0.13, (16, 0), 0.007)
    # The front pocket, its zip an arch of dark teeth over it.
    ph = h * 0.40
    bag((0, h * 0.25, front - d * 0.17), (w * 0.80, ph, d * 0.42), cloth, 0.5, 0.16)
    zip_line = [L(w * 0.36 * math.cos(a), h * 0.25 + ph * (0.12 + 0.30 * math.sin(a)), front - d * (0.36 + 0.05 * math.sin(a))) for a in [PI * k / 20 for k in range(21)]]
    m.tube(zip_line, 0.0045, "plastic", 6)
    m.box(add(zip_line[4], (0, -0.012, -0.006)), (0.006, 0.03, 0.004), "webbing", lean, DIRT, 0.001)
    # The lid, over the top and down the front.
    bag((0, h * 0.93, -d * 0.02), (w * 0.98, h * 0.17, d * 1.08), cloth, 0.6, 0.15)
    bag((0, h * 0.80, front - 0.020), (w * 0.86, h * 0.20, 0.035), cloth, 0.7, 0.06, (10, 0), 0.003)
    for x in (-w * 0.25, w * 0.25):
        bar((x, h * 0.66, front - 0.036), (0.025, h * 0.42, 0.004))
        bar((x, h * 0.62, front - 0.043), (0.036, 0.034, 0.010), "plastic", 0.003)
        bar((x, h * 0.585, front - 0.045), (0.030, 0.014, 0.012), "plastic", 0.003)
        bar((x + 0.002, h * 0.40, front - d * 0.42), (0.020, 0.07, 0.003))
    # Rows of webbing sewn across the pocket, stitched every few fingers.
    for k in range(3):
        y = h * (0.12 + 0.075 * k)
        bar((0, y, front - d * 0.435 + 0.004 * abs(k - 1)), (w * 0.58, 0.022, 0.004))
        for q in range(-2, 3):
            bar((q * w * 0.115, y, front - d * 0.435 - 0.002), (0.0025, 0.022, 0.003), "plastic", 0.0005)
    # The carrying loop.
    m.tube([L(-0.035, h * 1.0, d * 0.36), L(-0.03, h * 1.06, d * 0.40), L(0.03, h * 1.06, d * 0.40), L(0.035, h * 1.0, d * 0.36)], 0.008, "webbing", 8)
    if level > 1:
        for s in (-1, 1):
            bag((s * w * 0.56, h * 0.27, -0.005), (w * 0.24, h * 0.40, d * 0.70), cloth, 0.55, 0.16, (10, 0))
            bar((s * w * 0.60, h * 0.44, -d * 0.02), (w * 0.20, 0.022, d * 0.74))
            bar((s * w * 0.515, h * 0.66, -d * 0.06), (0.006, 0.022, d * 0.9))
    if level == 3:
        # A rolled mat under its straps on the top, a bottle in the net at the side.
        roll = [L(x, h * 1.07, -0.01) for x in (-w * 0.56, -w * 0.3, 0, w * 0.3, w * 0.56)]
        m.tube(roll, 0.058, "cloth1", 22)
        for k in range(3):
            m.tube(roll[:1] + [add(roll[0], (-0.002, 0, 0))], 0.058 - 0.016 * (k + 1), "webbing", 18)
        for x in (-w * 0.27, w * 0.27):
            m.lathe([(0, 0.0605), (0.024, 0.0605)], L(x - 0.012, h * 1.07, -0.01), "x", "webbing", 22)
            bar((x, h * 1.09, -0.074), (0.030, 0.022, 0.010), "plastic", 0.003)
    # The straps to the shoulders, padded, and their tails.
    for s in (-1, 1):
        path = [(s * w * 0.24, h * 0.90, d * 0.46), (s * w * 0.27, h * 0.84, d * 0.66), (s * w * 0.31, h * 0.60, d * 0.78), (s * w * 0.33, h * 0.36, d * 0.74), (s * w * 0.34, h * 0.14, d * 0.52)]
        for wide, thick, slot in ((0.034, 0.010, cloth), (0.012, 0.0145, "webbing")):
            rows = []
            for p in path:
                rows.append([L(p[0] + wide * math.copysign(abs(math.cos(a)) ** 0.6, math.cos(a)), p[1], p[2] + thick * math.copysign(abs(math.sin(a)) ** 0.6, math.sin(a))) for a in [2 * PI * k / 16 for k in range(16)]])
            m.patch(rows, slot, None, lambda p, n: DIRT, True, False, True)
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
    pillow(m, (0, 0.062, 0), (0.24, 0.12, 0.17), "kit_red", 0.36, None, 0.003)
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
    m.face([(-0.5, 0, 0.5), (0.5, 0, 0.5), (0.5, 0, -0.5), (-0.5, 0, -0.5)], "ring", (0, 0, 0, 1), [(-1, -1), (1, -1), (1, 1), (-1, 1)])
    m.write(OUT, "ring")
    m = Mesh()
    n = 256
    for inside in (False, True):
        m.patch([[(math.cos(2 * PI * j / n), y, math.sin(2 * PI * j / n)) for j in range(n)] for y in (0, 0.05, 0.15, 0.4, 1.0)], "zone", lambda i, j, p: (j / n, p[1]), None, True, inside)
    m.write(OUT, "zone")


if __name__ == "__main__":
    own = worn()
    if not own:
        raise SystemExit("unreal/Import/Soldier/body.glb is not there: run unreal/Tools/export_soldier.sh first")
    for lv in (1, 2, 3):
        vest(lv, own)
        helmet(lv, own)
        backpack(lv)
    small()
    light()
