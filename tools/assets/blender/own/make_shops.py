"""The rooms behind our shops' glass: sixteen shops modelled with their goods (goods.py), each rendered
once through its open front into one picture sheet, which openings.gdshader unfolds as a room again as
the player walks past.

    python3 tools/assets/blender/own/make_shops.py [--only 0,3] [--samples 48] [--size 1024] [--sheet]

assets/models/own/shops/shop_rooms_2k.jpg (two across, eight down), its half-size copy and
shop_depth.png, how far in everything stands. The room is
W x D x H below and the eye stands EYE metres out from the glass: the shader has the same numbers."""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from goods import *      # noqa: F401,F403
import goods as g
from PIL import Image

W, D, H, EYE = 5.6, 4.0, 2.85, 6.0
OUT = os.path.join(g.ROOT, "assets", "models", "own", "shops")
R = g.R


def room(wall=(0.86, 0.82, 0.74), floor=(0.62, 0.55, 0.46), ceil=(0.9, 0.89, 0.86), light=(1.0, 0.95, 0.86), power=1.0, tiles=True, wainscot=None):
    t = 0.05
    box((0, D + t / 2, 0), (W + 0.2, t, H), mat(wall, 0.9, bump=0.12, scale=6))
    for s in (-1, 1):
        box((s * (W / 2 + t / 2), D / 2, 0), (t, D, H), mat(wall, 0.9, bump=0.12, scale=6))
        if wainscot:
            box((s * (W / 2 - 0.01), D / 2, 0), (0.02, D, 0.95), mat(wainscot, 0.5))
    if wainscot:
        box((0, D - 0.01, 0), (W, 0.02, 0.95), mat(wainscot, 0.5))
    box((0, D / 2, -t), (W, D, t), mat(floor, 0.35))
    if tiles:
        n = 9
        for i in range(n):
            for j in range(7):
                if (i + j) % 2:
                    box((-W / 2 + (i + 0.5) * W / n, (j + 0.5) * D / 7, 0), (W / n, D / 7, 0.001), mat(tuple(c * 0.82 for c in floor), 0.3))
    box((0, D / 2, H), (W, D, t), mat(ceil, 0.9))
    for y in (1.0, 2.7):
        box((0, y, H - 0.05), (2.6, 0.09, 0.04), mat(light, 0.5, glow=7.0 * power))
        box((0, y, H - 0.012), (2.7, 0.16, 0.012), mat((0.8, 0.8, 0.8), 0.5))
        l = bpy.data.lights.new("a", "AREA")
        l.shape, l.size, l.size_y, l.energy, l.color = "RECTANGLE", 3.6, 0.5, 62 * power, light
        o = bpy.data.objects.new("a", l)
        o.location = (0, y, H - 0.08)
        bpy.context.scene.collection.objects.link(o)
    # The day coming in from the street.
    l = bpy.data.lights.new("day", "AREA")
    l.shape, l.size, l.size_y, l.energy, l.color = "RECTANGLE", 5.4, 2.6, 34, (0.86, 0.93, 1.0)
    o = bpy.data.objects.new("day", l)
    o.location, o.rotation_euler = (0, -0.7, 1.7), (math.radians(78), 0, 0)
    bpy.context.scene.collection.objects.link(o)


def side_shelf(s, y0, y1, z0, z1, rows, depth, col, what):
    """Shelves down a side wall: the wall's own boards, filled along y. `what(at, room)` places a thing
    and gives its width."""
    m = mat(col, 0.55, bump=0.3, scale=14)
    gap = (z1 - z0) / rows
    x = s * (W / 2 - depth / 2)
    for k in range(rows + 1):
        box((x, (y0 + y1) / 2, z0 + gap * k), (depth, y1 - y0, 0.024), m)
        if k < rows:
            y = y0 + 0.05
            while y < y1 - 0.08:
                y += what((x - s * depth * 0.05, y + 0.05, z0 + gap * k + 0.024), gap - 0.03)
    for k in range(4):
        box((x, y0 + (y1 - y0) * k / 3, z0), (depth, 0.024, z1 - z0), m)


def counter(x0, x1, y, h=0.95, d=0.55, top=(0.35, 0.22, 0.12), front=(0.55, 0.36, 0.2), glass=False, inside=None):
    if glass:
        box(((x0 + x1) / 2, y, 0), (x1 - x0, d, 0.30), mat(front, 0.45, bump=0.2, scale=12))
        for zz in (0.30, 0.62):
            box(((x0 + x1) / 2, y, zz), (x1 - x0 - 0.02, d - 0.02, 0.012), mat((0.85, 0.9, 0.9), 0.1))
        for x in (x0, x1):
            box((x, y, 0.3), (0.02, d, h - 0.3), mat((0.75, 0.76, 0.78), 0.25, 0.9))
        box(((x0 + x1) / 2, y - d / 2, h - 0.02), (x1 - x0, 0.03, 0.03), mat((0.75, 0.76, 0.78), 0.25, 0.9))
        box(((x0 + x1) / 2, y - d / 2 + 0.04, h - 0.045), (x1 - x0 - 0.1, 0.02, 0.012), mat((1.0, 0.95, 0.85), 0.5, glow=5.0))
        if inside:
            for zz in (0.314, 0.634):
                x = x0 + 0.06
                while x < x1 - 0.1:
                    x += inside((x, y - 0.08, zz), 0.28)
        box(((x0 + x1) / 2, y + 0.1, h), (x1 - x0, d * 0.6, 0.02), mat((0.7, 0.75, 0.76), 0.06))
    else:
        box(((x0 + x1) / 2, y, 0), (x1 - x0, d, h - 0.04), mat(front, 0.5, bump=0.35, scale=9))
        for k in range(int((x1 - x0) / 0.6)):
            box((x0 + 0.3 + k * 0.6, y - d / 2 - 0.004, 0.14), (0.5, 0.012, h - 0.3), mat(tuple(c * 0.82 for c in front), 0.5, bump=0.35, scale=9))
        box(((x0 + x1) / 2, y, h - 0.04), (x1 - x0 + 0.06, d + 0.06, 0.04), mat(top, 0.25, bump=0.2, scale=9))


def till(at):
    box(at, (0.34, 0.3, 0.1), mat((0.2, 0.2, 0.21), 0.5))
    box((at[0], at[1] + 0.05, at[2] + 0.1), (0.26, 0.05, 0.2), mat((0.12, 0.13, 0.15), 0.3), (-0.2, 0, 0))
    box((at[0], at[1] + 0.02, at[2] + 0.13), (0.21, 0.012, 0.14), mat((0.3, 0.6, 0.75), 0.4, glow=0.8), (-0.2, 0, 0))


# what goes on a board: each places one or a stack and returns the width it took
def packs(at, room):
    w, h = R.uniform(0.10, 0.2), min(room * R.uniform(0.55, 0.9), 0.32)
    m = lab("box", 24)
    for k in range(2):
        box((at[0], at[1] + k * 0.09 - 0.05, at[2]), (w * 0.95, 0.08, h), m)
    return w


def packs_y(at, room):
    w, h = R.uniform(0.10, 0.2), min(room * R.uniform(0.55, 0.9), 0.32)
    box(at, (0.14, w * 0.95, h), lab("box", 24))
    return w


def tins(at, room):
    r, h = 0.042, 0.115
    m = R.randrange(14)
    for z in range(max(1, min(2, int(room / h)))):
        obj(g.lathe("tin", [(0, 0), (1, 0), (1, 0.03), (0.96, 0.05), (0.96, 0.95), (1, 0.97), (1, 1), (0.9, 1), (0.9, 0.97), (0, 0.97)], 16), (at[0], at[1], at[2] + z * h), mat((1, 1, 1), 0.35, img=g.label("tin", m)), (0, 0, 0.6), (r, r, h))
    return r * 2.08


_col = [None, 0]


def bottles(at, room):
    if _col[1] <= 0:
        _col[0], _col[1] = R.choice([(0.55, 0.12, 0.05), (0.85, 0.5, 0.05), (0.15, 0.4, 0.15), (0.75, 0.78, 0.8), (0.92, 0.75, 0.2)]), R.randint(3, 7)
    _col[1] -= 1
    bottle(at, 0.038, min(room * 0.9, 0.29), _col[0])
    return 0.08


def mixed(at, room):
    return R.choice([packs, packs, tins, tins, bottles])(at, room)


def mixed_y(at, room):
    return R.choice([packs_y, packs_y, bottles, tins])(at, room)


SPICE = [(0.72, 0.20, 0.06), (0.86, 0.60, 0.10), (0.48, 0.30, 0.14), (0.40, 0.44, 0.18), (0.30, 0.16, 0.08), (0.80, 0.68, 0.42), (0.60, 0.10, 0.08), (0.88, 0.80, 0.56), (0.22, 0.17, 0.13), (0.55, 0.22, 0.30)]


def jars(at, room):
    r = min(0.075, room * 0.24)
    jar(at, r, min(room * 0.86, 0.26), R.choice(SPICE), R.choice([(0.75, 0.6, 0.25), (0.6, 0.12, 0.1), (0.7, 0.7, 0.72)]))
    return r * 2.15


def cloths(at, room):
    h = 0.045
    for k in range(int(room * 0.88 / h)):
        folded((at[0] + 0.14, at[1], at[2] + k * h), 0.30, 0.3, h)
    return 0.32


def cloths_y(at, room):
    h = 0.05
    for k in range(int(room * 0.88 / h)):
        box((at[0], at[1] + 0.12, at[2] + k * h), (0.32, 0.28, h * 0.9), mat(R.choice(g.CLOTH), 0.85, bump=0.3, scale=150))
    return 0.31


def perfume(at, room):
    c = R.choice([(0.80, 0.52, 0.12), (0.60, 0.22, 0.08), (0.75, 0.70, 0.55), (0.35, 0.12, 0.25), (0.20, 0.35, 0.45)])
    w, h = R.uniform(0.05, 0.075), R.uniform(0.09, 0.15)
    box(at, (w, 0.035, h), mat(c, 0.08))
    box((at[0], at[1], at[2] + h), (w * 0.35, 0.02, 0.035), mat((0.85, 0.66, 0.28), 0.2, 1.0))
    return w + 0.03


def books(at, room):
    w, h = R.uniform(0.025, 0.055), min(room * R.uniform(0.7, 0.95), R.uniform(0.2, 0.27))
    box(at, (w * 0.95, 0.17, h), lab("book", 30, 0.7))
    return w


def books_y(at, room):
    w, h = R.uniform(0.025, 0.055), min(room * R.uniform(0.7, 0.95), R.uniform(0.2, 0.27))
    box(at, (0.17, w * 0.95, h), lab("book", 30, 0.7))
    return w


def cases(at, room):
    box((at[0], at[1], at[2] + 0.02), (0.075, 0.012, 0.15), lab("case", 26, 0.25))
    return 0.105


def phone_flat(at, room):
    box(at, (0.07, 0.03, 0.02), mat((0.9, 0.9, 0.9)))
    box((at[0], at[1], at[2] + 0.02), (0.072, 0.012, 0.148), mat((0.05, 0.05, 0.06), 0.2), (-0.35, 0, 0))
    box((at[0], at[1] - 0.008, at[2] + 0.028), (0.064, 0.008, 0.13), mat((1, 1, 1), 0.3, img=g.label("case", R.randrange(26)), glow=1.2), (-0.35, 0, 0))
    return 0.13


def sweets(at, room):
    c = R.choice([(0.78, 0.50, 0.16), (0.62, 0.34, 0.10), (0.86, 0.70, 0.36), (0.45, 0.55, 0.20)])
    box((at[0] + 0.15, at[1], at[2]), (0.30, 0.36, 0.015), mat((0.75, 0.76, 0.78), 0.2, 1.0))
    for k in range(3):
        n = 5 - k
        for i in range(n):
            for j in range(n):
                box((at[0] + 0.15 + (i - (n - 1) / 2) * 0.052, at[1] + (j - (n - 1) / 2) * 0.06, at[2] + 0.015 + k * 0.034), (0.046, 0.052, 0.032), mat(tuple(round(v * R.uniform(0.85, 1.1), 1) for v in c), 0.35, bump=0.4, scale=60), (0, 0, 0.0))
    return 0.33


def brass(at, room):
    r = min(R.uniform(0.07, 0.12), room * 0.36)
    c = R.choice([(0.80, 0.58, 0.22), (0.72, 0.40, 0.20), (0.76, 0.76, 0.78)])
    k = R.randrange(3)
    if k == 0:
        obj(g.lathe("pot", g.POT, 24), at, mat(c, 0.25, 1.0), scale=(r, r, r * 2.1))
    elif k == 1:
        obj(g.lathe("bowl", g.BOWL, 24), at, mat(c, 0.25, 1.0), scale=(r * 1.2, r * 1.2, r * 0.9))
    else:
        obj(g.lathe("tray", [(0, 0), (0.85, 0), (1, 0.05), (1, 0.09), (0.84, 0.04), (0, 0.04)], 28), (at[0], at[1] + 0.05, at[2] + r * 1.2), mat(c, 0.25, 1.0), (math.pi / 2 - 0.15, 0, 0), (r * 1.25, r * 1.25, r))
        return r * 2.6
    return r * 2.4


PLASTIC = [(0.85, 0.15, 0.12), (0.10, 0.40, 0.75), (0.95, 0.75, 0.10), (0.15, 0.62, 0.35), (0.90, 0.45, 0.65), (0.95, 0.95, 0.93), (0.45, 0.75, 0.85)]


def plastics(at, room):
    c = R.choice(PLASTIC)
    r = R.uniform(0.10, 0.15)
    for k in range(R.randint(3, 6)):
        z = at[2] + k * 0.03
        if z + r * 0.9 > at[2] + room:
            break
        obj(g.lathe("bowl", g.BOWL, 24), (at[0] + r * 0.9, at[1], z), mat(c, 0.3), scale=(r, r, r * 0.85))
    return r * 2.05


def meds(at, room):
    w, h = R.uniform(0.05, 0.10), R.uniform(0.06, 0.13)
    c = R.choice([(0.95, 0.95, 0.94), (0.90, 0.94, 0.96), (0.80, 0.90, 0.84), (0.95, 0.90, 0.75), (0.78, 0.84, 0.93)])
    b = R.choice([(0.12, 0.45, 0.62), (0.10, 0.55, 0.40), (0.80, 0.22, 0.20), (0.90, 0.55, 0.12), (0.35, 0.25, 0.55)])
    for k in range(min(3, int(room / h))):
        box((at[0], at[1], at[2] + k * h), (w * 0.96, 0.09, h * 0.97), mat(c, 0.5))
        box((at[0], at[1] - 0.046, at[2] + k * h + h * 0.18), (w * 0.96, 0.002, h * 0.28), mat(b, 0.5))
    return w


def meds_y(at, room):
    w, h = R.uniform(0.05, 0.10), R.uniform(0.06, 0.13)
    for k in range(min(3, int(room / h))):
        box((at[0], at[1], at[2] + k * h), (0.1, w * 0.96, h * 0.97), mat(R.choice([(0.95, 0.95, 0.94), (0.80, 0.90, 0.84), (0.6, 0.78, 0.86), (0.93, 0.76, 0.5)]), 0.5))
    return w


def back(rows, what, z0=0.35, z1=2.45, depth=0.34, x0=-W / 2 + 0.1, x1=W / 2 - 0.1, **k):
    for z, rm in shelf(x0, x1, D, z0, z1, rows, depth, **k):
        g.fill(x0, x1, D, z, rm, what, depth)


# --- the shops --------------------------------------------------------------------------------------

def grocer():
    room((0.88, 0.85, 0.76), (0.72, 0.68, 0.60))
    back(6, mixed, 0.12, 2.5, x1=1.1, col=(0.82, 0.82, 0.80), metal=0.3)
    side_shelf(-1, 0.4, 3.6, 0.1, 2.3, 5, 0.36, (0.82, 0.82, 0.80), mixed_y)
    # Two drinks fridges, lit, by the back wall.
    for k in range(2):
        x = 1.55 + k * 0.82
        box((x, 3.62, 0), (0.78, 0.7, 2.1), mat((0.75, 0.12, 0.1) if k else (0.15, 0.35, 0.65), 0.4))
        box((x, 3.262, 0.2), (0.68, 0.006, 1.6), mat((0.85, 0.92, 0.95), 0.2, glow=0.5))
        for r_ in range(5):
            box((x, 3.22, 0.215 + r_ * 0.32), (0.68, 0.09, 0.012), mat((0.8, 0.8, 0.8), 0.3))
            c = R.choice([(0.7, 0.1, 0.05), (0.9, 0.55, 0.05), (0.15, 0.45, 0.2), (0.8, 0.85, 0.9)])
            for i in range(7):
                bottle((x - 0.29 + i * 0.097, 3.21, 0.23 + r_ * 0.32), 0.042, 0.26, c if i < 4 else (0.55, 0.3, 0.1))
    counter(-1.7, 0.5, 2.35, top=(0.78, 0.76, 0.72), front=(0.30, 0.48, 0.42))
    till((-0.1, 2.35, 0.95))
    for i in range(5):
        jar((-1.5 + i * 0.19, 2.25, 0.95), 0.08, 0.2, R.choice([(0.85, 0.2, 0.3), (0.95, 0.75, 0.2), (0.3, 0.6, 0.3), (0.9, 0.5, 0.2)]), (0.8, 0.15, 0.12))
    for i in range(3):
        sack((0.9 + i * 0.42, 1.55 + 0.2 * i, 0), 0.21, 0.42, (0.85, 0.82, 0.74), [(0.93, 0.90, 0.82), (0.75, 0.45, 0.2), (0.6, 0.5, 0.3)][i])


def spices():
    room((0.74, 0.60, 0.42), (0.50, 0.40, 0.30), light=(1.0, 0.80, 0.55), power=0.9)
    back(6, jars, 0.85, 2.5, col=(0.36, 0.22, 0.12))
    side_shelf(1, 0.5, 3.6, 0.9, 2.4, 4, 0.3, (0.36, 0.22, 0.12), jars)
    side_shelf(-1, 0.5, 3.6, 0.9, 2.4, 4, 0.3, (0.36, 0.22, 0.12), jars)
    k = 0
    for j, (y, z) in enumerate(((0.65, 0), (1.25, 0.18), (1.85, 0.36))):
        box((0, y, 0), (W - 1.0, 0.6, z + 0.001), mat((0.36, 0.22, 0.12), 0.7, bump=0.5, scale=12))
        for i in range(8):
            sack((-2.1 + i * 0.6 + 0.02 * j, y, z), 0.255, 0.42, R.choice([(0.66, 0.54, 0.36), (0.72, 0.62, 0.46)]), SPICE[(k * 3 + j) % len(SPICE)])
            k += 1
    for i in range(6):
        g.obj(g.lathe("bundle", [(0.1, 1), (0.5, 0.8), (1, 0.15), (0.8, 0), (0, 0)], 12), (-2.2 + i * 0.88, 2.4, 2.15), mat(R.choice([(0.45, 0.42, 0.22), (0.62, 0.30, 0.22), (0.70, 0.62, 0.40)]), 0.95, bump=0.9, scale=40), scale=(0.09, 0.09, 0.42))


def cloth():
    room((0.90, 0.86, 0.78), (0.52, 0.36, 0.24), tiles=False, light=(1.0, 0.93, 0.82))
    back(5, cloths, 0.3, 2.5, 0.38, col=(0.50, 0.32, 0.18))
    side_shelf(-1, 0.5, 3.6, 0.3, 2.4, 4, 0.36, (0.50, 0.32, 0.18), cloths_y)
    for i in range(17):
        bolt((W / 2 - 0.15 - 0.07 * (i % 2), 0.4 + i * 0.19, 0), R.uniform(1.3, 1.6), 0.075, lean=0.0)
    counter(-1.6, 1.6, 2.0, 0.85, 0.8, (0.55, 0.36, 0.2), (0.45, 0.28, 0.16))
    for i in range(6):
        bolt((-1.35 + (i % 2) * 0.06 + (i // 2) * 0.02, 1.8 + (i % 3) * 0.15, 0.92 + 0.12 * (i // 3)), 1.1, 0.06, upright=False)
    box((0.7, 1.95, 0.85), (1.2, 0.7, 0.012), mat((0.55, 0.08, 0.10), 0.6, bump=0.3, scale=30))
    for x in (-1.9, 1.75):
        for i in range(4):
            bolt((x + 0.17 * i - 0.2, 0.9 + 0.03 * i, 0), R.uniform(0.9, 1.25), 0.08)


def greens():
    room((0.80, 0.84, 0.74), (0.58, 0.56, 0.50), light=(1.0, 0.97, 0.88))
    kinds = ["orange", "tomato", "cucumber", "apple", "lemon", "aubergine", "pomegranate", "pepper", "potato", "onion", "mango", "guava"]
    k = 0
    for j, (y, z) in enumerate(((1.0, 0.35), (1.42, 0.66), (1.84, 0.97), (2.26, 1.28))):
        box((0, y + 0.03, 0), (5.0, 0.42, z - 0.05), mat((0.30, 0.42, 0.26), 0.8))
        for i in range(9):
            crate((-2.2 + i * 0.55, y, z), 0.52, 0.40, 0.16, kinds[(k * 5 + j) % 12], 2, 0.42, R.choice([(0.62, 0.45, 0.27), (0.55, 0.40, 0.24)]))
            k += 1
    for i in range(5):
        pile((-2.2 + i * 0.5, 0.45, 0), 0.5, 0.4, "melon", 2)
    for i in range(4):
        for q in range(9):
            a = q * 0.7
            obj(g.ball(), (0.8 + i * 0.55 + 0.06 * math.cos(a), 2.7 + 0.06 * math.sin(a), 2.15 - q * 0.045), mat((0.93, 0.78, 0.18), 0.45), (0.5, 0.9, a), (0.09, 0.02, 0.02))
        box((0.8 + i * 0.55, 2.7, 2.15), (0.015, 0.015, 0.6), mat((0.4, 0.3, 0.15)))
    box((0, D - 0.1, 1.5), (5.2, 0.05, 1.0), mat((0.45, 0.62, 0.42), 0.8))


def bakery():
    room((0.93, 0.88, 0.78), (0.70, 0.62, 0.52), light=(1.0, 0.86, 0.66), wainscot=(0.82, 0.72, 0.58))
    for z, rm in shelf(-2.6, 2.6, D, 1.0, 2.5, 4, 0.42, (0.60, 0.42, 0.24)):
        x = -2.45
        kind = R.choice(["flat", "round", "long"])
        while x < 2.45:
            for y in (3.7, 3.85):
                if kind == "flat":
                    for q in range(5):
                        loaf((x + 0.02, y - 0.1, z + q * 0.024), 0.13, "flat")
                elif kind == "round":
                    loaf((x, y - 0.06, z), 0.13, "round")
                else:
                    loaf((x, y - 0.1, z), 0.16, "long")
            x += {"flat": 0.29, "round": 0.16, "long": 0.10}[kind]
            if R.random() < 0.10:
                kind = R.choice(["flat", "round", "long"])
    counter(-2.4, 1.5, 1.9, 1.0, 0.6, front=(0.72, 0.52, 0.32), glass=True, inside=sweets)
    till((1.1, 2.0, 1.02))
    for i in range(3):
        for q in range(14):
            loaf((-1.9 + i * 0.5, 1.95, 1.02 + q * 0.024), 0.17, "flat")
    # The oven's mouth, its fire.
    box((2.2, 2.6, 0), (1.0, 1.2, 2.2), mat((0.55, 0.30, 0.20), 0.9, bump=0.6, scale=9))
    box((1.95, 1.99, 0.95), (0.55, 0.03, 0.4), mat((1.0, 0.45, 0.10), 0.5, glow=6))
    box((1.95, 1.98, 0.90), (0.65, 0.08, 0.05), mat((0.3, 0.3, 0.3), 0.5, 0.8))


def phones():
    room((0.94, 0.95, 0.96), (0.80, 0.81, 0.83), light=(0.93, 0.97, 1.0), power=1.25)
    box((0, D - 0.03, 0.9), (W - 0.2, 0.04, 1.6), mat((0.88, 0.90, 0.93), 0.4))
    for r_ in range(7):
        x = -2.6
        while x < 2.6:
            x += cases((x, D - 0.08, 0.95 + r_ * 0.215), 0.2)
    for s in (-1, 1):
        for r_ in range(6):
            for i in range(24):
                box((s * (W / 2 - 0.06), 0.6 + i * 0.125, 0.9 + r_ * 0.24), (0.014, 0.085, 0.16), lab("case", 26, 0.25))
    counter(-2.3, 2.3, 2.3, 0.95, 0.6, front=(0.92, 0.93, 0.95), glass=True, inside=phone_flat)
    till((1.7, 2.4, 0.97))
    for i in range(7):
        phone_flat((-1.8 + i * 0.4, 2.3, 0.98), 1)
    box((0, D - 0.06, 2.5), (4.6, 0.05, 0.18), mat((0.2, 0.55, 0.95), 0.5, glow=2.2))


def pharmacy():
    room((0.95, 0.97, 0.96), (0.86, 0.88, 0.87), light=(0.95, 1.0, 0.99), power=1.2)
    back(9, meds, 0.25, 2.5, 0.26, col=(0.94, 0.95, 0.95))
    side_shelf(-1, 0.5, 3.6, 0.2, 2.4, 8, 0.26, (0.94, 0.95, 0.95), meds_y)
    side_shelf(1, 0.5, 3.6, 0.2, 2.4, 8, 0.26, (0.94, 0.95, 0.95), meds_y)
    counter(-1.9, 1.9, 2.3, 1.0, 0.6, (0.9, 0.92, 0.92), (0.16, 0.55, 0.45))
    till((1.3, 2.3, 1.0))
    for z, s in ((1.9, 1),):
        box((0, D - 0.32, 2.5), (0.12, 0.05, 0.32), mat((0.1, 0.75, 0.45), 0.5, glow=2.5))
        box((0, D - 0.32, 2.6), (0.32, 0.05, 0.12), mat((0.1, 0.75, 0.45), 0.5, glow=2.5))
    for i in range(5):
        bottle((-1.6 + i * 0.12, 2.2, 1.0), 0.03, 0.18, (0.85, 0.9, 0.95))


def sweetshop():
    room((0.90, 0.80, 0.66), (0.62, 0.50, 0.40), light=(1.0, 0.88, 0.70), wainscot=(0.52, 0.14, 0.12))
    back(4, sweets, 1.05, 2.5, 0.42, col=(0.72, 0.56, 0.30))
    counter(-2.5, 2.5, 1.9, 1.05, 0.7, front=(0.52, 0.14, 0.12), glass=True, inside=sweets)
    for i in range(9):
        k = R.randint(3, 6)
        for q in range(k):
            box((-2.1 + i * 0.32, 2.0, 1.07 + q * 0.05), (0.24, 0.2, 0.047), mat((1, 1, 1), 0.4, img=g.label("box", (i * 5) % 24)))
    till((1.6, 2.0, 1.07))
    for x in (-1.6, 0, 1.6):
        lamp((x, 1.4, 2.25), 0.12, 0.38, chain=0.4)


def brassware():
    room((0.66, 0.54, 0.40), (0.42, 0.32, 0.24), light=(1.0, 0.76, 0.48), power=0.75)
    back(5, brass, 0.4, 2.5, 0.42, col=(0.30, 0.18, 0.10))
    side_shelf(1, 0.5, 3.6, 0.4, 2.3, 4, 0.4, (0.30, 0.18, 0.10), brass)
    side_shelf(-1, 0.5, 3.6, 0.4, 2.3, 4, 0.4, (0.30, 0.18, 0.10), brass)
    for i in range(13):
        lamp((-2.3 + i * 0.38, 0.9 + (i * 7 % 5) * 0.42, 2.0 + 0.12 * (i % 3)), R.uniform(0.09, 0.15), R.uniform(0.32, 0.5), R.choice([(0.75, 0.53, 0.2), (0.6, 0.35, 0.18)]),
             R.choice([(1.0, 0.7, 0.35), (1.0, 0.45, 0.2), (0.4, 0.8, 0.6), (0.45, 0.6, 1.0)]), 3.0, 0.6)
    for i in range(9):
        r = R.uniform(0.16, 0.26)
        obj(g.lathe("pot", g.POT, 24), (-2.0 + i * 0.5, 1.2 + 0.25 * (i % 2), 0), mat(R.choice([(0.80, 0.58, 0.22), (0.72, 0.40, 0.20)]), 0.25, 1.0), scale=(r, r, r * 2.2))


def household():
    room((0.86, 0.88, 0.86), (0.66, 0.66, 0.64))
    back(5, plastics, 0.2, 2.5, 0.42, col=(0.8, 0.8, 0.8), metal=0.3)
    side_shelf(1, 0.5, 3.6, 0.2, 2.3, 4, 0.4, (0.8, 0.8, 0.8), lambda a, r_: plastics((a[0] - 0.12, a[1] + 0.1, a[2]), r_))
    side_shelf(-1, 0.5, 3.6, 0.2, 2.3, 4, 0.4, (0.8, 0.8, 0.8), lambda a, r_: plastics((a[0] - 0.12, a[1] + 0.1, a[2]), r_))
    for i in range(7):
        c = R.choice(PLASTIC)
        r = R.uniform(0.2, 0.28)
        for k in range(R.randint(3, 8)):
            obj(g.lathe("bowl", g.BOWL, 24), (-2.0 + i * 0.66, 1.3 + 0.3 * (i % 2), k * 0.05), mat(c, 0.3), scale=(r, r, r * 0.8))
    for i in range(12):
        x = -2.4 + i * 0.42
        box((x, 1.6, 1.75), (0.015, 0.015, 0.9), mat((0.6, 0.45, 0.25)))
        obj(g.lathe("bowl", g.BOWL, 24), (x, 1.6, 1.62), mat(R.choice(PLASTIC), 0.4), (0.4, 0, 0), (0.13, 0.13, 0.16))


def bookshop():
    room((0.80, 0.72, 0.58), (0.45, 0.32, 0.22), tiles=False, light=(1.0, 0.88, 0.68), power=0.9)
    back(7, books, 0.15, 2.55, 0.28, col=(0.34, 0.20, 0.11))
    side_shelf(1, 0.4, 3.7, 0.15, 2.5, 7, 0.28, (0.34, 0.20, 0.11), books_y)
    side_shelf(-1, 0.4, 3.7, 0.15, 2.5, 7, 0.28, (0.34, 0.20, 0.11), books_y)
    counter(-1.7, 1.7, 1.9, 0.78, 1.0, (0.40, 0.24, 0.13), (0.36, 0.21, 0.11))
    for i in range(13):
        for k in range(R.randint(2, 9)):
            box((-1.5 + (i % 7) * 0.5, 1.68 + (i // 7) * 0.4, 0.78 + k * 0.03), (0.2, 0.27, 0.028), lab("book", 30, 0.7), (0, 0, R.uniform(-0.15, 0.15)))


def perfumes():
    room((0.30, 0.20, 0.16), (0.26, 0.19, 0.15), (0.6, 0.55, 0.48), (1.0, 0.84, 0.60), 1.15, tiles=False)
    for z, rm in shelf(-2.6, 2.6, D, 0.8, 2.45, 6, 0.26, (0.70, 0.54, 0.26), metal=0.8):
        g.fill(-2.6, 2.6, D, z, rm, perfume, 0.26)
        box((0, D - 0.02, z), (5.1, 0.01, 0.02), mat((1.0, 0.85, 0.6), 0.5, glow=3.0))
    side_shelf(1, 0.5, 3.6, 0.8, 2.4, 5, 0.24, (0.40, 0.25, 0.14), perfume)
    side_shelf(-1, 0.5, 3.6, 0.8, 2.4, 5, 0.24, (0.40, 0.25, 0.14), perfume)
    counter(-2.0, 2.0, 2.2, 0.95, 0.6, front=(0.30, 0.18, 0.12), glass=True, inside=perfume)
    for i in range(4):
        obj(g.lathe("censer", [(0, 0), (0.7, 0), (0.4, 0.2), (0.3, 0.4), (0.8, 0.6), (1, 1), (0.8, 1), (0.6, 0.7), (0, 0.65)], 4, False), (-1.5 + i * 1.0, 2.25, 0.97), mat((0.80, 0.60, 0.25), 0.25, 1.0), (0, 0, 0.78), (0.09, 0.09, 0.2))


def clothes():
    room((0.92, 0.90, 0.86), (0.60, 0.50, 0.40), tiles=False)
    for z, y in ((1.05, D - 0.25), (2.35, D - 0.25)):
        box((0, y, z), (5.2, 0.03, 0.03), mat((0.75, 0.76, 0.78), 0.25, 1.0))
        for i in range(30):
            garment((-2.45 + i * 0.17, y, z), 0.44, 0.95 if z > 2 else 0.75, turn=1.25)
    for s in (-1, 1):
        box((s * (W / 2 - 0.25), 2.0, 2.2), (0.03, 3.0, 0.03), mat((0.75, 0.76, 0.78), 0.25, 1.0))
        for i in range(12):
            garment((s * (W / 2 - 0.25), 0.6 + i * 0.25, 2.2), 0.42, 1.25, turn=0.25)
    # Two forms in the window in long robes.
    for x, c in ((-1.5, (0.94, 0.93, 0.90)), (1.5, (0.20, 0.24, 0.32))):
        box((x, 0.8, 0), (0.4, 0.4, 0.03), mat((0.2, 0.2, 0.2)))
        garment((x, 0.8, 1.72), 0.56, 1.5, c)
        obj(g.lathe("neck", [(0.6, 0), (0.45, 0.4), (0.8, 0.6), (1.0, 0.8), (0.8, 1.0), (0, 1.05)], 16), (x, 0.8, 1.60), mat((0.72, 0.56, 0.42), 0.5), scale=(0.10, 0.10, 0.32))
    counter(-0.8, 0.8, 2.3, 0.9, 0.55)


def barber():
    room((0.86, 0.90, 0.92), (0.78, 0.78, 0.78), light=(0.97, 0.99, 1.0), wainscot=(0.16, 0.32, 0.46))
    for i in range(3):
        x = -1.7 + i * 1.7
        box((x, D - 0.05, 1.0), (1.2, 0.05, 1.2), mat((0.75, 0.6, 0.3), 0.3, 0.9))
        box((x, D - 0.08, 1.05), (1.1, 0.02, 1.1), mat((0.80, 0.86, 0.88), 0.03, 1.0))
        box((x, D - 0.10, 2.24), (1.0, 0.05, 0.06), mat((1, 0.97, 0.9), 0.5, glow=5))
        box((x, D - 0.22, 0.85), (1.3, 0.4, 0.05), mat((0.92, 0.92, 0.9), 0.2))
        for k in range(7):
            bottle((x - 0.45 + k * 0.14, D - 0.2, 0.9), 0.028, R.uniform(0.12, 0.22), R.choice([(0.2, 0.5, 0.8), (0.8, 0.3, 0.2), (0.3, 0.7, 0.5), (0.9, 0.85, 0.7)]))
        y = 2.4
        red = mat((0.55, 0.08, 0.08), 0.35)
        steel = mat((0.78, 0.79, 0.8), 0.2, 1.0)
        obj(g.lathe("base", [(0, 0), (1, 0), (1, 0.06), (0.3, 0.14), (0.22, 1), (0, 1)], 20), (x, y, 0), steel, scale=(0.32, 0.32, 0.45))
        box((x, y, 0.45), (0.56, 0.56, 0.14), red)
        box((x, y - 0.27, 0.55), (0.52, 0.12, 0.65), red, (0.15, 0, 0))
        box((x, y - 0.38, 1.2), (0.26, 0.09, 0.18), red, (0.15, 0, 0))
        for s in (-1, 1):
            box((x + s * 0.32, y + 0.02, 0.68), (0.08, 0.46, 0.06), red)
            box((x + s * 0.32, y + 0.02, 0.5), (0.03, 0.05, 0.2), steel)
    for i in range(4):
        box((-W / 2 + 0.3, 0.6 + i * 0.6, 0), (0.45, 0.5, 0.45), mat((0.16, 0.2, 0.26), 0.6))
        box((-W / 2 + 0.1, 0.6 + i * 0.6, 0.45), (0.1, 0.5, 0.45), mat((0.16, 0.2, 0.26), 0.6))


def electrics():
    room((0.80, 0.82, 0.84), (0.55, 0.56, 0.58), light=(0.95, 0.98, 1.0))
    for z, rm in shelf(-2.6, 2.6, D, 0.3, 2.4, 3, 0.45, (0.7, 0.72, 0.74), metal=0.5):
        x = -2.4
        while x < 2.3:
            w = R.uniform(0.6, 0.95)
            box((x + w / 2, D - 0.2, z + 0.05), (w * 0.95, 0.05, w * 0.56), mat((0.05, 0.05, 0.06), 0.3))
            box((x + w / 2, D - 0.232, z + 0.07), (w * 0.90, 0.01, w * 0.51), mat((1, 1, 1), 0.3, img=g.label("case", R.randrange(26)), glow=1.6))
            box((x + w / 2, D - 0.2, z), (w * 0.4, 0.18, 0.02), mat((0.05, 0.05, 0.06), 0.3))
            x += w + 0.05
    for s in (-1, 1):
        for i in range(5):
            y = 0.7 + i * 0.62
            box((s * (W / 2 - 0.36), y, 0), (0.6, 0.58, 0.85), mat((0.93, 0.93, 0.92), 0.3))
            obj(g.lathe("drum", [(0.7, 0), (0.78, 0.3), (1, 0.5), (1, 1), (0.8, 1), (0.75, 0.6), (0, 0.6)], 24), (s * (W / 2 - 0.66), y, 0.45), mat((0.6, 0.62, 0.65), 0.2, 0.9), (0, -s * math.pi / 2, 0), (0.2, 0.2, 0.05))
            box((s * (W / 2 - 0.36), y, 0.86), (0.5, 0.42, 0.3), mat(R.choice([(0.15, 0.15, 0.16), (0.7, 0.71, 0.73), (0.75, 0.15, 0.12)]), 0.3))
    for i in range(6):
        x = -2.1 + i * 0.84
        box((x, 1.7, 2.35), (0.012, 0.012, 0.5), mat((0.8, 0.8, 0.8)))
        for k in range(3):
            a = k * 2.094 + i
            box((x + 0.24 * math.cos(a), 1.7 + 0.24 * math.sin(a), 2.33), (0.42, 0.11, 0.01), mat((0.9, 0.88, 0.8), 0.4), (0.12, 0, a))
        obj(g.ball(), (x, 1.7, 2.33), mat((0.75, 0.6, 0.3), 0.3, 0.9), scale=(0.07, 0.07, 0.05))


def cafe():
    room((0.55, 0.40, 0.28), (0.48, 0.38, 0.30), light=(1.0, 0.78, 0.50), power=0.95, wainscot=(0.30, 0.18, 0.10))
    for z, rm in shelf(-1.6, 1.6, D, 1.3, 2.4, 3, 0.26, (0.35, 0.21, 0.11)):
        g.fill(-1.6, 1.6, D, z, rm, lambda a, r_: R.choice([jars, tins, brass])(a, r_), 0.26)
    counter(-1.9, 1.9, 3.05, 1.05, 0.55, (0.28, 0.17, 0.10), (0.42, 0.26, 0.15))
    for x in (-1.1, -0.6):
        obj(g.lathe("samovar", [(0, 0), (0.7, 0), (0.6, 0.1), (0.5, 0.18), (1, 0.32), (1, 0.62), (0.6, 0.76), (0.4, 0.8), (0.45, 0.9), (0.2, 1), (0, 1)], 24), (x, 3.0, 1.05), mat((0.82, 0.62, 0.28), 0.18, 1.0), scale=(0.16, 0.16, 0.55))
    for i in range(12):
        obj(g.lathe("glass", [(0, 0), (0.7, 0), (0.75, 0.05), (0.6, 0.45), (0.85, 1), (0, 0.95)], 14), (0.1 + (i % 6) * 0.1, 2.95 + 0.1 * (i // 6), 1.05), mat((0.55, 0.16, 0.05), 0.1), scale=(0.032, 0.032, 0.09))
    for tx, ty in ((-1.8, 1.3), (0.0, 1.0), (1.8, 1.4), (-0.9, 2.05), (1.0, 2.1)):
        obj(g.lathe("table", [(0, 0), (0.6, 0), (0.62, 0.03), (0.1, 0.08), (0.08, 0.93), (1, 0.95), (1, 1), (0, 1)], 24), (tx, ty, 0), mat((0.78, 0.58, 0.25), 0.3, 0.9), scale=(0.32, 0.32, 0.7))
        for k in range(3):
            obj(g.lathe("glass", [(0, 0), (0.7, 0), (0.75, 0.05), (0.6, 0.45), (0.85, 1), (0, 0.95)], 14), (tx + 0.14 * math.cos(k * 2.1), ty + 0.14 * math.sin(k * 2.1), 0.7), mat((0.55, 0.16, 0.05), 0.1), scale=(0.032, 0.032, 0.09))
        for k in range(2):
            a = 0.4 + k * math.pi + tx
            cx, cy = tx + 0.62 * math.cos(a), ty + 0.5 * math.sin(a)
            w = mat((0.36, 0.20, 0.10), 0.5, bump=0.3, scale=14)
            box((cx, cy, 0.42), (0.38, 0.38, 0.03), mat((0.70, 0.56, 0.34), 0.8, bump=0.5, scale=120), (0, 0, a))
            for sx in (-1, 1):
                for sy in (-1, 1):
                    q = (cx + 0.17 * (sx * math.cos(a) - sy * math.sin(a)), cy + 0.17 * (sx * math.sin(a) + sy * math.cos(a)), 0)
                    box(q, (0.03, 0.03, 0.42 if sx < 0 else 0.86), w)
            box((cx + 0.17 * math.cos(a), cy + 0.17 * math.sin(a), 0.62), (0.025, 0.36, 0.22), w, (0, 0, a))
    for x in (-1.8, 0.0, 1.8):
        lamp((x, 1.3, 2.1), 0.14, 0.42, chain=0.5, glow=3.5)


SHOPS = [grocer, spices, cloth, greens, bakery, phones, pharmacy, sweetshop, brassware, household, bookshop, perfumes, clothes, barber, electrics, cafe]


def render(k, size, samples, depth=False):
    g.reset(100 + k)
    SHOPS[k]()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 5
    sc.cycles.diffuse_bounces = 3
    sc.cycles.caustics_reflective = sc.cycles.caustics_refractive = False
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.82, 0.9, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.35
    cam = bpy.data.cameras.new("c")
    cam.sensor_fit = "HORIZONTAL"
    cam.sensor_width = 36.0
    cam.lens = 36.0 * EYE / W
    # (Nothing before the glass in the picture.)
    cam.clip_start = EYE - 0.02
    o = bpy.data.objects.new("c", cam)
    o.location, o.rotation_euler = (0, -EYE, H / 2), (math.pi / 2, 0, 0)
    sc.collection.objects.link(o)
    sc.camera = o
    # The picture is the open front, W x H, stretched to two by one.
    sc.render.resolution_x, sc.render.resolution_y = size, size // 2
    sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = 1.0, 1.0
    want = H / W * 2.0      # how much taller than size/2 the front is
    if want >= 1:
        sc.render.pixel_aspect_y = want
    else:
        sc.render.pixel_aspect_x = 1 / want
    sc.view_settings.view_transform = "AgX" if "--agx" in sys.argv else "Standard"
    sc.view_settings.exposure = -0.25
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = f"/tmp/own_shops/{k}.png"
    if depth:
        # How far in everything stands (0 the front, 1 the back wall): one plain colour by depth.
        m = bpy.data.materials.new("far")
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        geo, sep = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeSeparateXYZ")
        div, em, o_ = nt.nodes.new("ShaderNodeMath"), nt.nodes.new("ShaderNodeEmission"), nt.nodes.new("ShaderNodeOutputMaterial")
        div.operation = "DIVIDE"
        div.inputs[1].default_value = D
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        nt.links.new(sep.outputs["Y"], div.inputs[0])
        nt.links.new(div.outputs[0], em.inputs["Color"])
        nt.links.new(em.outputs[0], o_.inputs[0])
        sc.view_layers[0].material_override = m
        sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = 1, False, 0
        sc.view_settings.view_transform, sc.view_settings.exposure = "Raw", 0.0
        sc.render.filepath = f"/tmp/own_shops/depth_{k}.png"
    bpy.ops.render.render(write_still=True)


def sheet(size):
    os.makedirs(OUT, exist_ok=True)
    im = Image.new("RGB", (size * 2, size // 2 * 8))
    for k in range(16):
        t = Image.open(f"/tmp/own_shops/{k}.png").convert("RGB").resize((size, size // 2), Image.LANCZOS)
        # (A white room under tubes is no brighter in a street at noon than a panelled one.)
        mean = np.asarray(t.convert("L")).mean() / 255
        if mean > 0.42:
            t = t.point(lambda v, g_=0.42 / mean: int(v * g_))
        im.paste(t, ((k % 2) * size, (k // 2) * (size // 2)))
    d = Image.new("L", (1024, 512 // 2 * 8))
    for k in range(16):
        t = Image.open(f"/tmp/own_shops/depth_{k}.png").convert("L").resize((512, 256), Image.NEAREST)
        d.paste(t, ((k % 2) * 512, (k // 2) * 256))
    d.save(os.path.join(OUT, "shop_depth.png"), optimize=True)
    im.save(os.path.join(OUT, "shop_rooms_2k.jpg"), quality=93)
    im.resize((size, size // 2 * 4), Image.LANCZOS).save(os.path.join(OUT, "shop_rooms_1k.jpg"), quality=93)


if __name__ == "__main__":
    a = sys.argv
    size = int(a[a.index("--size") + 1]) if "--size" in a else 1024
    samples = int(a[a.index("--samples") + 1]) if "--samples" in a else 48
    os.makedirs("/tmp/own_shops", exist_ok=True)
    if "--sheet" in a:
        sheet(1024)
    else:
        for k in ([int(x) for x in a[a.index("--only") + 1].split(",")] if "--only" in a else range(16)):
            if "--depth-only" not in a:
                render(k, size, samples)
            render(k, 512, 1, True)
