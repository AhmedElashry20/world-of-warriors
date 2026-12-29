"""What stands on the houses' roofs, as shapes: water tanks, dishes, washing, pigeon lofts, stair heads,
the bars of a floor still to come, coolers, solar heaters, shades of reed, bricks and junk; and a metre of
coping for the parapets. Plain Python:
    python3 unreal/Tools/make_roofs.py
Writes unreal/Import/Look/roofs.json and .bin (as city.json and city.bin are); Tools/import_roofs.py sets
them down. Our own work. Metres, y up, each about its own foot; colours sRGB, and in the alpha what it is:
255 dull (cement, paint, wood), 190 bare metal, 128 cloth (its colour the instance's own), 64 plastic."""

import json
import math
import os
import random

from make_horizon import Shape, OUT
import array

DULL, METAL, CLOTH, PLASTIC = 255, 190, 128, 64


def rgb(h):
    return [int(h[i:i + 2], 16) for i in (1, 3, 5)]


def turned(p, yaw, pitch=0.0, at=(0, 0, 0)):
    x, y, z = p
    c, s = math.cos(pitch), math.sin(pitch)
    y, z = y * c - z * s, y * s + z * c
    c, s = math.cos(yaw), math.sin(yaw)
    return (x * c + z * s + at[0], y + at[1], -x * s + z * c + at[2])


def box(shape, at, size, colour, kind=DULL, yaw=0.0, pitch=0.0):
    """`at`: the middle of its foot."""
    w, h, d = size[0] / 2.0, size[1], size[2] / 2.0
    c = [(-w, 0, -d), (w, 0, -d), (w, 0, d), (-w, 0, d), (-w, h, -d), (w, h, -d), (w, h, d), (-w, h, d)]
    for ids, n in (((0, 1, 5, 4), (0, 0, -1)), ((1, 2, 6, 5), (1, 0, 0)), ((2, 3, 7, 6), (0, 0, 1)), ((3, 0, 4, 7), (-1, 0, 0)), ((4, 5, 6, 7), (0, 1, 0)), ((3, 2, 1, 0), (0, -1, 0))):
        shape.add([turned(c[k], yaw, pitch, at) for k in ids], turned(n, yaw, pitch), [(0, 0), (1, 0), (1, 1), (0, 1)], colour, kind)


def rod(shape, a, b, r, colour, kind=METAL, sides=6):
    """A round bar from `a` to `b`."""
    d = [b[k] - a[k] for k in range(3)]
    long = math.sqrt(sum(v * v for v in d)) or 1.0
    d = [v / long for v in d]
    side = (d[2], 0.0, -d[0]) if abs(d[1]) < 0.95 else (1.0, 0.0, 0.0)
    m = math.sqrt(sum(v * v for v in side))
    side = [v / m for v in side]
    up = [d[1] * side[2] - d[2] * side[1], d[2] * side[0] - d[0] * side[2], d[0] * side[1] - d[1] * side[0]]
    for k in range(sides):
        t = [2 * math.pi * q / sides for q in (k, k + 1)]
        n = [[side[i] * math.cos(q) + up[i] * math.sin(q) for i in range(3)] for q in t]
        shape.add([[a[i] + r * n[0][i] for i in range(3)], [a[i] + r * n[1][i] for i in range(3)], [b[i] + r * n[1][i] for i in range(3)], [b[i] + r * n[0][i] for i in range(3)]],
                  [n[0], n[1], n[1], n[0]], [(0, 0), (1, 0), (1, 1), (0, 1)], colour, kind)


def turn_round(shape, at, profile, colour, kind, sides=18, inside=False):
    """A round thing about its upright axis, from [(radius, height)]."""
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        lean = math.atan2(r0 - r1, y1 - y0) if abs(y1 - y0) + abs(r1 - r0) > 1e-6 else 0.0
        for k in range(sides):
            a, b = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
            n = [(math.cos(t) * math.cos(lean), math.sin(lean), math.sin(t) * math.cos(lean)) for t in (a, b, b, a)]
            if inside:
                n = [tuple(-v for v in q) for q in n]
            p = [(at[0] + r * math.cos(t), at[1] + y, at[2] + r * math.sin(t)) for r, y, t in ((r0, y0, a), (r0, y0, b), (r1, y1, b), (r1, y1, a))]
            if r1 < 1e-4:
                p, n = p[:3], n[:3]
            elif r0 < 1e-4:
                p, n = [p[0], p[2], p[3]], [n[0], n[2], n[3]]
            shape.add(p, n, [(0, 0)] * len(p), colour, kind)


def steel_tank(s):
    """Galvanised drum on an angle-iron stand, as over every Levantine roof."""
    grey, iron = rgb("#9ea3a4"), rgb("#6b4a38")
    for x in (-0.42, 0.42):
        for z in (-0.42, 0.42):
            rod(s, (x, 0, z), (x, 0.75, z), 0.025, iron, METAL, 4)
    for a, b in (((-0.42, 0.72, -0.42), (0.42, 0.72, -0.42)), ((0.42, 0.72, -0.42), (0.42, 0.72, 0.42)), ((0.42, 0.72, 0.42), (-0.42, 0.72, 0.42)), ((-0.42, 0.72, 0.42), (-0.42, 0.72, -0.42)),
                 ((-0.42, 0.1, -0.42), (0.42, 0.65, -0.42)), ((0.42, 0.1, 0.42), (-0.42, 0.65, 0.42))):
        rod(s, a, b, 0.02, iron, METAL, 4)
    turn_round(s, (0, 0.76, 0), [(0.0, 0.0), (0.55, 0.0), (0.565, 0.04), (0.55, 0.08), (0.55, 0.40), (0.57, 0.43), (0.55, 0.46), (0.55, 0.80), (0.57, 0.83), (0.55, 0.86), (0.55, 1.18), (0.30, 1.30), (0.18, 1.31), (0.18, 1.36), (0.0, 1.37)], grey, METAL)
    rod(s, (0.55, 0.9, 0), (0.80, 0.9, 0), 0.016, iron, METAL, 5)
    rod(s, (0.80, 0.9, 0), (0.80, 0.02, 0), 0.016, iron, METAL, 5)


def plastic_tank(s, colour):
    c = rgb(colour)
    for x in (-0.35, 0.0, 0.35):
        box(s, (x, 0, 0), (0.2, 0.2, 1.0), rgb("#8d877c"))
    ribs = [(0.0, 0.2)]
    y = 0.2
    for _ in range(4):
        ribs += [(0.60, y), (0.62, y + 0.04), (0.60, y + 0.08), (0.60, y + 0.26)]
        y += 0.27
    ribs += [(0.60, y), (0.50, y + 0.12), (0.24, y + 0.20), (0.22, y + 0.21), (0.22, y + 0.28), (0.0, y + 0.29)]
    turn_round(s, (0, 0, 0), ribs, c, PLASTIC, 20)
    rod(s, (0.6, 0.32, 0.1), (0.85, 0.32, 0.1), 0.02, rgb("#c9c4b8"), PLASTIC, 5)
    rod(s, (0.85, 0.32, 0.1), (0.85, 0.01, 0.1), 0.02, rgb("#c9c4b8"), PLASTIC, 5)


def cement_tank(s):
    c = rgb("#a59c8c")
    for x in (-0.7, 0.7):
        box(s, (x, 0, 0), (0.22, 0.5, 1.5), rgb("#958b7b"))
    box(s, (0, 0.5, 0), (1.8, 1.15, 1.6), c)
    box(s, (0, 1.65, 0), (1.9, 0.07, 1.7), rgb("#b0a797"))
    box(s, (0.4, 1.72, 0.2), (0.62, 0.05, 0.62), rgb("#6b5a4a"), METAL)
    rod(s, (0.95, 0.65, 0.3), (0.95, 0.0, 0.3), 0.02, rgb("#6e5342"), METAL, 5)


def dish(s, r, tall, up=0.72):
    """A dish on its pole, looking south and up (its instance's turn does the rest)."""
    pale, iron = rgb("#b9b5aa"), rgb("#5d4a3e")
    box(s, (0, 0, 0), (0.34, 0.10, 0.34), rgb("#9b9488"))
    rod(s, (0, 0.05, 0), (0, tall, 0), 0.028, iron)
    c, n = (0.0, tall + 0.05, 0.10), (0.0, math.sin(up), math.cos(up))
    side, high = (1.0, 0.0, 0.0), (0.0, math.cos(up), -math.sin(up))
    rings = [(0.0, 0.0), (0.45, 0.05), (0.78, 0.15), (1.0, 0.25)]
    at = lambda q, t, back: tuple(c[i] + (side[i] * math.cos(t) + high[i] * math.sin(t)) * r * q[0] + n[i] * (r * q[1] - back) for i in range(3))   # noqa: E731
    for q, p in zip(rings, rings[1:]):
        for k in range(16):
            a, b = 2 * math.pi * k / 16, 2 * math.pi * (k + 1) / 16
            for back, sign in ((0.0, 1.0), (0.012, -1.0)):
                pts = [at(q, a, back), at(q, b, back), at(p, b, back), at(p, a, back)]
                nor = [tuple(sign * (n[i] - (side[i] * math.cos(t) + high[i] * math.sin(t)) * 0.45 * p[0]) for i in range(3)) for t in (a, b, b, a)]
                if q[0] == 0.0:
                    pts, nor = pts[1:], nor[1:]
                s.add(pts, nor, [(0, 0)] * len(pts), pale, DULL)
    tip = tuple(c[i] + n[i] * r * 0.85 for i in range(3))
    rod(s, at((1.0, 0.25), -math.pi / 2, 0.0), tip, 0.012, iron, METAL, 4)
    box(s, (tip[0], tip[1] - 0.05, tip[2]), (0.07, 0.12, 0.10), rgb("#cfcbc0"), PLASTIC)


def washing(s, seed, long):
    r = random.Random(seed)
    wood = rgb("#6d5b48")
    for x in (-long / 2, long / 2):
        rod(s, (x, 0, 0), (x, 1.95, 0), 0.03, wood, DULL, 5)
        rod(s, (x, 1.85, -0.35), (x, 1.85, 0.35), 0.022, wood, DULL, 4)
    for z in (-0.30, 0.30):
        rod(s, (-long / 2, 1.86, z), (long / 2, 1.86, z), 0.005, rgb("#c9c6bd"), DULL, 3)
        x = -long / 2 + 0.2
        while x < long / 2 - 0.4:
            w, h = r.uniform(0.35, 0.95), r.uniform(0.5, 1.25)
            if r.random() < 0.8:
                shade = r.randrange(256)
                n, m = 5, 4
                sag = lambda i, j: (x + w * i / n + 0.02 * math.sin(j * 2.0), 1.86 - h * j / m, z + 0.05 * math.sin(i * 2.1 + seed) * (j / m) + 0.10 * (j / m) ** 2)   # noqa: E731, B023
                for i in range(n):
                    for j in range(m):
                        q = [sag(i, j), sag(i + 1, j), sag(i + 1, j + 1), sag(i, j + 1)]
                        for sign in (1.0, -1.0):
                            s.add(q, (0.15 * math.cos(i * 2.1), 0.1, sign), [(0, 0)] * 4, [shade, 200, 200], CLOTH)
            x += w + r.uniform(0.05, 0.4)


def stair_head(s, door):
    wall, slab = rgb("#c3b499"), rgb("#a69c8b")
    box(s, (0, 0, 0), (2.7, 2.45, 2.3), wall)
    box(s, (0, 2.45, 0.1), (3.0, 0.14, 2.7), slab)
    box(s, (0.3, 0.02, 1.13), (0.98, 2.05, 0.07), rgb(door), METAL)
    box(s, (0.3, 2.07, 1.13), (1.12, 0.08, 0.09), slab)
    box(s, (-0.85, 1.3, 1.14), (0.5, 0.5, 0.04), rgb("#2d2d2b"), PLASTIC)
    box(s, (-0.85, 1.24, 1.17), (0.62, 0.06, 0.12), slab)


def bars(s, seed):
    """A column's stub with its steel left standing for the floor the son will build."""
    r = random.Random(seed)
    box(s, (0, 0, 0), (0.30, r.uniform(0.35, 1.0), 0.30), rgb("#97918a"))
    top = 0.6
    for x in (-0.11, 0.11):
        for z in (-0.11, 0.11):
            rod(s, (x, 0.2, z), (x + r.uniform(-0.06, 0.06), top + r.uniform(0.75, 1.25), z + r.uniform(-0.06, 0.06)), 0.010, rgb("#5a3626"), METAL, 4)
    for y in (0.95, 1.2):
        for a, b in (((-0.12, -0.12), (0.12, -0.12)), ((0.12, -0.12), (0.12, 0.12)), ((0.12, 0.12), (-0.12, 0.12)), ((-0.12, 0.12), (-0.12, -0.12))):
            rod(s, (a[0], y, a[1]), (b[0], y, b[1]), 0.006, rgb("#5a3626"), METAL, 3)


def cooler(s):
    body, dark = rgb("#cfcdc4"), rgb("#34332f")
    for x in (-0.3, 0.3):
        box(s, (x, 0, 0), (0.08, 0.12, 0.34), rgb("#7c766b"))
    box(s, (0, 0.12, 0), (0.92, 0.66, 0.34), body, PLASTIC)
    for k in range(18):
        a, b = 2 * math.pi * k / 18, 2 * math.pi * (k + 1) / 18
        s.add([(-0.14, 0.45, 0.176), (-0.14 + 0.25 * math.cos(a), 0.45 + 0.25 * math.sin(a), 0.176), (-0.14 + 0.25 * math.cos(b), 0.45 + 0.25 * math.sin(b), 0.176)], (0, 0, 1), [(0, 0)] * 3, dark, PLASTIC)
    rod(s, (0.46, 0.3, 0.05), (0.7, 0.05, 0.05), 0.022, rgb("#d8d5cb"), PLASTIC, 5)


def desert_cooler(s):
    """The square one that drips, its sides of wet straw."""
    box(s, (0, 0.35, 0), (0.95, 0.95, 0.95), rgb("#b9b39f"), METAL)
    for x, z, w, d in ((0, 0.481, 0.76, 0.02), (0, -0.481, 0.76, 0.02), (0.481, 0, 0.02, 0.76), (-0.481, 0, 0.02, 0.76)):
        box(s, (x, 0.47, z), (w, 0.70, d), rgb("#6d5c40"))
    for x in (-0.42, 0.42):
        for z in (-0.42, 0.42):
            rod(s, (x, 0, z), (x, 0.36, z), 0.022, rgb("#6b4a38"), METAL, 4)
    box(s, (0, 0.55, -0.85), (0.5, 0.5, 0.8), rgb("#a7a493"), METAL)


def solar(s):
    """Black panels tipped to the south, the drum over them."""
    iron = rgb("#8c8f8f")
    for x in (-0.55, 0.55):
        box(s, (x, 0.18, 0.0), (0.98, 0.07, 1.9), rgb("#11161c"), PLASTIC, 0.0, 0.62)
        box(s, (x, 0.155, 0.0), (1.04, 0.05, 1.96), rgb("#a8abab"), METAL, 0.0, 0.62)
    for x in (-1.0, 1.0):
        rod(s, (x, 0.0, -0.8), (x, 1.45, -0.8), 0.02, iron, METAL, 4)
        rod(s, (x, 0.0, 0.8), (x, 1.3, -0.8), 0.018, iron, METAL, 4)
    rod(s, (-0.95, 1.5, -0.85), (0.95, 1.5, -0.85), 0.27, rgb("#c4c5c0"), METAL, 14)
    for x, n in ((-0.95, -1), (0.95, 1)):
        for k in range(14):
            a, b = 2 * math.pi * k / 14, 2 * math.pi * (k + 1) / 14
            s.add([(x, 1.5, -0.85), (x, 1.5 + 0.27 * math.sin(a), -0.85 + 0.27 * math.cos(a)), (x, 1.5 + 0.27 * math.sin(b), -0.85 + 0.27 * math.cos(b))], (n, 0, 0), [(0, 0)] * 3, rgb("#b4b5b0"), METAL)


def pigeon_loft(s):
    """Cairo's: a tower of slats on legs over the roofs, painted by its owner, for his birds to come home to."""
    r = random.Random(5)
    wood, paint = rgb("#7a6048"), [rgb("#8a5340"), rgb("#5c7f86"), rgb("#a08a5a")]
    w, floor, top = 1.35, 2.3, 5.6
    for x in (-w, w):
        for z in (-w, w):
            rod(s, (x * 1.08, 0, z * 1.08), (x, top + 0.2, z), 0.055, wood, DULL, 5)
    for a, b in (((-w, 0.3, -w), (w, 2.0, -w)), ((w, 0.3, w), (-w, 2.0, w)), ((w, 0.3, -w), (w, 2.0, w)), ((-w, 0.3, w), (-w, 2.0, -w))):
        rod(s, a, b, 0.035, wood, DULL, 4)
    box(s, (0, floor - 0.08, 0), (2 * w + 0.5, 0.08, 2 * w + 0.5), wood)
    y = floor
    while y < top - 0.1:
        c = paint[int((y - floor) / 0.55) % 3] if r.random() < 0.85 else wood
        for x, z, sx, sz in ((0, w, 2 * w, 0.03), (0, -w, 2 * w, 0.03), (w, 0, 0.03, 2 * w), (-w, 0, 0.03, 2 * w)):
            if r.random() < 0.94:
                box(s, (x, y, z), (sx, 0.15, sz), c)
        y += 0.185
    for k, (x, z) in enumerate(((0.4, w + 0.02), (-w - 0.02, 0.3), (w + 0.02, -0.4), (-0.4, -w - 0.02))):
        box(s, (x, 3.4 + 0.3 * k, z), (0.5 if z else 0.05, 0.5, 0.05 if abs(z) > 1 else 0.5), rgb("#17130f"))
    box(s, (0, top, 0), (2 * w + 0.4, 0.06, 2 * w + 0.4), rgb("#8b7a62"))
    for x in (-w, w):
        rod(s, (x, top, 0), (x, top + 1.3, 0), 0.025, wood, DULL, 4)
    rod(s, (-w, top + 1.2, 0), (w, top + 1.2, 0), 0.02, wood, DULL, 4)


def shade(s, sheet, kind):
    """Four posts and a roof of reeds or iron sheet, to sit under in the evening."""
    wood = rgb("#6e5a44")
    for x in (-1.5, 1.5):
        for z in (-1.2, 1.2):
            rod(s, (x, 0, z), (x, 2.15 if z < 0 else 2.35, z), 0.04, wood, DULL, 5)
    n = 14
    for k in range(n):
        x = -1.75 + 3.5 * (k + 0.5) / n
        box(s, (x, 2.25, 0), (3.5 / n * 0.94, 0.025 if k % 2 else 0.05, 3.0), rgb(sheet), kind, 0.0, -0.08)
    box(s, (0.2, 0.0, -0.6), (1.7, 0.38, 0.7), rgb("#7b4b3a"))
    box(s, (0.2, 0.38, -0.6), (1.66, 0.10, 0.66), rgb("#96604a"), CLOTH)


def bricks(s):
    r = random.Random(3)
    for y in range(6):
        for i in range(5):
            for j in range(3):
                if y > 3 and r.random() < 0.35 * (y - 3):
                    continue
                k = r.uniform(0.82, 1.1)
                box(s, (-0.52 + 0.26 * i + r.uniform(-0.008, 0.008), 0.125 * y, -0.27 + 0.27 * j), (0.25, 0.12, 0.25 if (i + y) % 2 else 0.24), [min(255, int(v * k)) for v in rgb("#a85b40")])
    for _ in range(14):
        box(s, (r.uniform(-1.3, 1.3), 0.0, r.uniform(0.6, 1.2)), (0.25, 0.11, 0.12), rgb("#a05338"), DULL, r.uniform(0, 3.1), r.uniform(-0.3, 0.3))


def junk(s, seed):
    r = random.Random(seed)
    for k in range(5):
        box(s, (r.uniform(-0.3, 0.3), 0.02 + 0.05 * k, r.uniform(-0.15, 0.15)), (r.uniform(1.6, 2.6), 0.035, 0.14), rgb(r.choice(["#8a7458", "#75624a", "#9a8567"])), DULL, r.uniform(-0.25, 0.25))
    box(s, (0.9, 0.0, 0.6), (0.62, 0.55, 0.45), rgb("#8f7a55"), DULL, 0.4)
    turn_round(s, (-0.9, 0.0, 0.55), [(0.0, 0.0), (0.20, 0.0), (0.24, 0.42), (0.22, 0.42), (0.19, 0.03)], rgb(r.choice(["#3f6f8c", "#8c3f36", "#4d7a57"])), PLASTIC, 12)
    rod(s, (-1.1, 0.12, -0.55), (0.7, 0.12, -0.5), 0.12, rgb("#8d5a4c"), CLOTH, 9)
    rod(s, (-0.8, 0.32, -0.58), (0.8, 0.30, -0.55), 0.10, rgb("#8d5a4c"), CLOTH, 9)
    for k in range(3):
        turn_round(s, (1.25, 0.18 * k, -0.35), [(0.14, 0.0), (0.33, 0.02), (0.35, 0.09), (0.33, 0.16), (0.14, 0.18)], rgb("#232322"), PLASTIC, 14)


def vent(s):
    rod(s, (0, 0, 0), (0, 0.85, 0), 0.055, rgb("#8f8b80"), DULL, 8)
    turn_round(s, (0, 0.85, 0), [(0.055, 0.0), (0.12, 0.02), (0.12, 0.05), (0.0, 0.16)], rgb("#8a867b"), METAL, 10)


def mast(s):
    iron = rgb("#7b7d7c")
    rod(s, (0, 0, 0), (0, 3.4, 0), 0.018, iron, METAL, 5)
    for y, w in ((3.3, 0.55), (3.0, 0.7), (2.6, 0.45)):
        rod(s, (-0.55, y, 0), (0.55, y, 0), 0.010, iron, METAL, 3)
        for k in range(5):
            x = -0.5 + 0.25 * k
            rod(s, (x, y, -w / 2 * (1 - 0.12 * k)), (x, y, w / 2 * (1 - 0.12 * k)), 0.006, iron, METAL, 3)
    for a in (0.3, 2.4, 4.5):
        rod(s, (0, 2.2, 0), (1.5 * math.cos(a), 0, 1.5 * math.sin(a)), 0.004, iron, METAL, 3)


def coping(s):
    """A metre of a parapet's capping, its upper edges worn round, its under edge throwing the drip clear."""
    c = rgb("#c4b89f")
    w, h, e = 0.17, 0.075, 0.018
    p = [(-w, 0.0), (-w, h - e), (-w + e, h), (w - e, h), (w, h - e), (w, 0.0)]
    for (z0, y0), (z1, y1) in zip(p, p[1:]):
        nz, ny = -(y1 - y0), (z1 - z0)
        m = math.hypot(nz, ny)
        s.add([(-0.5, y0, z0), (0.5, y0, z0), (0.5, y1, z1), (-0.5, y1, z1)], (0.0, ny / m, nz / m), [(0, 0), (1, 0), (1, 1), (0, 1)], c, DULL)
    s.add([(-0.5, 0, -w), (0.5, 0, -w), (0.5, 0, w), (-0.5, 0, w)], (0, -1, 0), [(0, 0)] * 4, c, DULL)
    for x, n in ((-0.5, -1), (0.5, 1)):
        s.add([(x, y, z) for z, y in p], (n, 0, 0), [(0, 0)] * 6, c, DULL)


# Name: how it is made. (import_roofs.py knows them by these names.)
THINGS = {
    "steel": lambda s: steel_tank(s), "black": lambda s: plastic_tank(s, "#26272a"), "white": lambda s: plastic_tank(s, "#d9d8d0"), "blue": lambda s: plastic_tank(s, "#33608c"),
    "cement": cement_tank, "dish": lambda s: dish(s, 0.62, 0.8), "dish_small": lambda s: dish(s, 0.40, 0.55), "washing": lambda s: washing(s, 4, 4.2), "washing2": lambda s: washing(s, 9, 3.0),
    "stairs": lambda s: stair_head(s, "#5f7a70"), "stairs2": lambda s: stair_head(s, "#7a4e38"), "bars": lambda s: bars(s, 1), "bars2": lambda s: bars(s, 8), "cooler": cooler, "desert": desert_cooler,
    "solar": solar, "loft": pigeon_loft, "reeds": lambda s: shade(s, "#a08c5e", DULL), "sheet": lambda s: shade(s, "#8f8d86", METAL), "bricks": bricks, "junk": lambda s: junk(s, 2),
    "junk2": lambda s: junk(s, 7), "vent": vent, "mast": mast, "coping": coping,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    meshes, at = [], 0
    with open(os.path.join(OUT, "roofs.bin"), "wb") as f:
        for name, make in THINGS.items():
            s = Shape()
            make(s)
            count = len(s.v) // 3
            for part in (s.v, s.n, s.uv, array.array("f", bytes(8 * count)), s.c, s.i):
                part.tofile(f)
            meshes.append({"name": "SM_Roof_" + name, "sections": [{"material": 0, "at": at, "vertices": count, "indices": len(s.i)}]})
            at += count * 44 + 4 * len(s.i)
    with open(os.path.join(OUT, "roofs.json"), "w", encoding="utf-8") as f:
        json.dump({"meshes": meshes}, f)
    print("roofs: %d things, %d triangles" % (len(meshes), sum(m["sections"][0]["indices"] // 3 for m in meshes)))


if __name__ == "__main__":
    main()
