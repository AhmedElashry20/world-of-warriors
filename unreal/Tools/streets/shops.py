"""One-storey fronts that close the open edges of a street or a lot: small shops (open, half shut, shut), kiosks,
yard walls with a gate, a tea house's porch. Each stands with its back at z = 0 and looks along +z; its wall is in
the instance's paint, so one shape serves plaster, limestone or mud brick."""

import math
import random

from kit import TAU, Shape, add, at, mix, rgb, shade
from market import (BRIGHT, FRUIT, GALV, GOWNS, IRON, STEEL, board, bowl, canopy, crate, full_sack, garment, gas, hanging_bulb, heap, label, lantern, reeds, sack, table, wood)
from sheets import BOARDS, PAPERS, POSTERS
from street import carton, glass_of_tea, kettle, plastic_chair, radio, round_table, cafe_chair

W, D, H = 3.6, 2.8, 3.3     # a unit: its width, depth, height


def shell(s, r, deep=D, open_=(-1.45, 1.45), head=2.45, wall="wall", counter=0.0):
    """Side walls, back, roof slab with its parapet, the front over the opening."""
    x0, x1 = open_
    s.of(wall, (1, 1, 1), 1.0)
    t = 0.18
    s.box((-W / 2 + t / 2, H / 2, deep / 2), (t, H, deep), 0.012, uv=(0, 0))
    s.box((W / 2 - t / 2, H / 2, deep / 2), (t, H, deep), 0.012, uv=(1, 0))
    s.box((0, H / 2, t / 2), (W - 2 * t, H, t), 0.0, uv=(0, 1))
    s.box(((x0 - W / 2 + t) / 2, H / 2, deep - t / 2), (x0 + W / 2 - t, H, t), 0.008, uv=(2, 0))
    s.box(((x1 + W / 2 - t) / 2, H / 2, deep - t / 2), (W / 2 - t - x1, H, t), 0.008, uv=(2, 1))
    s.box(((x0 + x1) / 2, (head + H) / 2, deep - t / 2), (x1 - x0, H - head, t), 0.008, uv=(3, 1))
    s.of("concrete", "#a8a296")
    s.box((0, H - 0.1, deep / 2), (W - 0.02, 0.14, deep - 0.02), 0.0)
    s.box((0, 0.045, deep / 2 + 0.02), (W - 0.36, 0.09, deep + 0.05), 0.012)
    # A coping with a drip, and the mark of a belt below it.
    s.of(wall, (0.92, 0.92, 0.92), 1.0)
    s.box((0, H + 0.03, deep - 0.08), (W + 0.06, 0.1, 0.26), 0.015)
    if counter:
        s.box(((x0 + x1) / 2, counter / 2, deep - t / 2), (x1 - x0, counter, t), 0.008)
    # What stops: its walls, and its roof.
    s.stop((-W / 2 + t / 2, H / 2, deep / 2), (t, H, deep)).stop((W / 2 - t / 2, H / 2, deep / 2), (t, H, deep)).stop((0, H / 2, t / 2), (W, H, t))
    s.stop(((x0 - W / 2 + t) / 2, H / 2, deep - t / 2), (x0 + W / 2 - t, H, t)).stop(((x1 + W / 2 - t) / 2, H / 2, deep - t / 2), (W / 2 - t - x1, H, t))
    s.stop((0, (head + H) / 2, deep / 2), (W, H - head, deep))
    # Inside: plaster gone dark, shelves.
    s.of("plaster", "#8c8474")
    for x, n in ((-W / 2 + t + 0.002, 1), (W / 2 - t - 0.002, -1)):
        s.quad((x, 0, t), (x, 0, deep - t), (x, head, deep - t), (x, head, t), (n, 0, 0))
    s.quad((-W / 2 + t, 0, t + 0.002), (W / 2 - t, 0, t + 0.002), (W / 2 - t, head, t + 0.002), (-W / 2 + t, head, t + 0.002), (0, 0, 1))
    s.quad((-W / 2 + t, head, t), (W / 2 - t, head, t), (W / 2 - t, head, deep - t), (-W / 2 + t, head, deep - t), (0, -1, 0))


def shutter(s, x0, x1, top, bottom, z, col="#7a8488"):
    """A rolled steel shutter down to `bottom`, its box over it."""
    s.of("paint", (1, 1, 1) if col is None else col, 1.0 if col is None else 0.0)
    n = int((top - bottom) / 0.075)
    if n > 0:
        s.sheet(lambda u, v: (x0 + (x1 - x0) * u, bottom + (top - bottom) * v, z + 0.013 * abs(math.sin(math.pi * v * n))), 1, n * 4, True, uv=lambda u, v: (u * (x1 - x0), v * (top - bottom)))
        s.box(((x0 + x1) / 2, bottom + 0.03, z + 0.01), (x1 - x0, 0.06, 0.035), 0.006)
    s.of("metal", GALV)
    for x in (x0, x1):
        s.box((x, (top) / 2, z + 0.005), (0.05, top, 0.06), 0.004)
    s.of("paint", "#8d8a80" if col is None else shade(rgb(col), 0.85))
    s.box(((x0 + x1) / 2, top + 0.12, z + 0.06), (x1 - x0 + 0.1, 0.27, 0.26), 0.03)


def sign(s, c, w, h, cell, light=True, any_=False):
    """A shop's board: a box of folded sheet with its rim, brackets, a cap against the rain, its wire, and a lamp or two
    over it. `any_`: which board is the instance's own."""
    x, y, z = c
    s.of("tin", "#54524c")
    s.box((x, y, z - 0.01), (w + 0.05, h + 0.05, 0.08), 0.006)
    s.of("metal", "#8c8a84")
    for q in (-1, 1):      # The rim stands out round the board.
        s.box((x, y + q * (h / 2 + 0.012), z + 0.034), (w + 0.074, 0.03, 0.05), 0.005)
        s.box((x + q * (w / 2 + 0.022), y, z + 0.034), (0.03, h + 0.02, 0.05), 0.005)
    s.of("tin", "#6a665e")
    s.box((x, y + h / 2 + 0.036, z + 0.03), (w + 0.14, 0.012, 0.14), 0.002)
    s.of("metal", IRON)
    for q in (-0.42, 0.42):
        s.box((x + q * w, y - h / 2 - 0.035, z - 0.01), (0.035, 0.05, 0.05), 0.004)
    s.of("cable", "#1c1c1c")
    s.tube([(x + w * 0.46, y + h / 2 + 0.02, z - 0.03), (x + w * 0.465, y + h / 2 + 0.12, z - 0.05), (x + w * 0.43, y + h / 2 + 0.2, z - 0.06), (x + w * 0.2, y + h / 2 + 0.17, z - 0.06)], 0.006, 5)
    board(s, (x, y, z + 0.0325), w, h, cell, mat="sign" if any_ else "print")
    if light:
        for sx in (-0.3, 0.3):
            s.of("metal", IRON)
            s.tube([(x + sx * w, y + h / 2 + 0.04, z), (x + sx * w, y + h / 2 + 0.17, z + 0.10), (x + sx * w, y + h / 2 + 0.18, z + 0.24), (x + sx * w, y + h / 2 + 0.14, z + 0.35)], 0.008, 5)
            s.box((x + sx * w, y + h / 2 + 0.045, z + 0.01), (0.07, 0.012, 0.05), 0.002)
            with s.go(at(x + sx * w, y + h / 2 + 0.1, z + 0.36, pitch=30)):
                s.lathe([(0.055, -0.03), (0.03, 0.03), (0, 0.035)], 10)
                s.of("glow", "#ffe0b0")
                s.disc(0.045, -0.02, False, 10)
        s.bulb((x, y + h / 2 - 0.15, z + 0.6), (1.0, 0.76, 0.48))


def awning(s, x0, x1, y, z, out=1.25, fall=0.42, stripes=None, r=None):
    n = max(1, int((x1 - x0) / 0.28)) if stripes else 1
    s.of("metal", STEEL)
    for x in (x0 + 0.03, x1 - 0.03):
        s.pole((x, y - 0.02, z), (x, y - fall - 0.01, z + out), 0.012, 6)
        s.pole((x, y - fall - 0.55, z), (x, y - fall - 0.01, z + out), 0.01, 6)
    s.pole((x0, y - fall - 0.01, z + out), (x1, y - fall - 0.01, z + out), 0.012, 6)
    for k in range(n):
        s.of("cloth", stripes[k % 2] if stripes else (1, 1, 1), 0.0 if stripes else 1.0)
        a, b = x0 + (x1 - x0) * k / n, x0 + (x1 - x0) * (k + 1) / n
        cut = 3 if stripes else 14
        s.sheet(lambda u, v: (a + (b - a) * (1 - u), y - fall * v - 0.03 * math.sin(math.pi * v) * (1 + 0.4 * math.sin((a + (b - a) * u) * 5)), z + out * v), cut, 5, True, uv=lambda u, v: ((a + (b - a) * u), v * out), sway=lambda u, v: 0.18 * v)
        s.sheet(lambda u, v: (a + (b - a) * u, y - fall - (0.2 - (0.06 * abs(math.sin(math.pi * u)) if stripes else 0)) * v, z + out + 0.01), cut, 2, True, uv=lambda u, v: ((a + (b - a) * u), v * 0.2), sway=lambda u, v: 0.2 + 0.7 * v)


def shelves(s, r, kind, z0=0.24, x0=-1.5, x1=1.5, rows=5, top=2.1):
    """Shelves on the back wall with goods as blocks of colour (tins, jars, cloth, boxes)."""
    for j in range(rows):
        y = 0.25 + (top - 0.25) * j / (rows - 1)
        s.of("wood", "#7a6244")
        s.box((0, y - 0.012, z0 + 0.14), (x1 - x0, 0.022, 0.3), 0.0)
        x = x0 + 0.03
        while x < x1 - 0.1:
            if kind == "cloth":
                w, h, d = 0.28, 0.035 * r.randint(4, 8), 0.24
                for q in range(int(h / 0.035)):
                    s.of("cloth", shade(rgb(r.choice(BRIGHT + GOWNS)), r.uniform(0.75, 1.0)))
                    s.box((x + w / 2, y + 0.018 + q * 0.035, z0 + 0.14), (w, 0.033, d), 0.012)
                x += w + 0.02
            elif kind == "jars":
                s.of("glass", shade(rgb(r.choice(("#b5451a", "#d99a1e", "#7a3b1c", "#c8b06a", "#a32018", "#e0c23c", "#6b7a3a", "#c98a5a"))), r.uniform(0.7, 1.0)))
                with s.go(at(x + 0.07, y, z0 + 0.17)):
                    s.lathe([(0.062, 0.0), (0.062, 0.17), (0.045, 0.19)], 9)
                    s.of("metal", r.choice(("#c8c8c4", "#a83a2a", "#c8a850")))
                    s.lathe([(0.05, 0.185), (0.05, 0.21), (0, 0.212)], 9)
                x += 0.15
            else:
                w, h, d = r.uniform(0.07, 0.24), r.uniform(0.12, 0.3), 0.18
                n = r.randint(1, 4)
                col = shade(rgb(r.choice(("#c8362a", "#e0a82a", "#2a7a4a", "#2a62a0", "#e4e0d4", "#8a2a6a", "#e06a2a", "#2a2a2c", "#7ab0c8"))), r.uniform(0.7, 1.0))
                for q in range(n):
                    if x + w > x1:
                        break
                    s.of("paint", col)
                    s.box((x + w / 2, y + h / 2, z0 + 0.16), (w - 0.006, h, d), 0.0, skip="xzy")
                    s.of("paint", shade(rgb("#e8e0c8"), 0.95))
                    s.box((x + w / 2, y + h * 0.55, z0 + 0.16 + d / 2 + 0.001), (w * 0.7, h * 0.3, 0.001), 0.0, skip="xXyYz")
                    x += w
                x += 0.02


# ---- The shops

def shop_shut(k):
    """Shut: the shutter down, its paint scratched, a bill pasted on it; chairs or cartons left before it."""
    s = Shape("shop_shut_%d" % k, "plaster")
    r = random.Random(6000 + k)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 0.09, D - 0.1, None if k == 0 else ("#4a6a5a", "#8a5a3a")[k - 1])
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[k], k == 0, True)
    for i in range(2 + k):
        board(s, (-0.9 + i * 0.62 + r.uniform(-0.05, 0.05), 1.35 + r.uniform(-0.2, 0.2), D - 0.075), 0.3, 0.4, POSTERS[(k * 3 + i * 5) % 16])
    s.of("metal", IRON)
    s.box((0, 0.13, D - 0.05), (0.1, 0.06, 0.03), 0.006)
    s.stop((0, 1.25, D - 0.1), (2.9, 2.5, 0.1))
    return s


def shop_half(k):
    """Half shut: goods taken in, light within."""
    s = Shape("shop_half_%d" % k, "plaster")
    r = random.Random(6100 + k)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 1.35, D - 0.1, None)
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[k], True, True)
    shelves(s, r, "tins" if k else "jars")
    for i in range(3):
        crate(s, (-1.0 + i * 0.75, 0.09, 1.1 + r.uniform(-0.1, 0.2)), 0.52, 0.38, 0.3, r)
    s.stop((0, 1.95, D - 0.1), (2.9, 1.1, 0.1)).stop((0, 1.2, 0.35), (3.0, 2.2, 0.4))
    hanging_bulb(s, 0.1, 2.44, 1.2, 0.3)
    return s


def shop_grocer():
    """The grocer: shelves to the ceiling, a counter, sacks and tins out on the step."""
    s = Shape("shop_grocer", "plaster")
    r = random.Random(6200)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[21])
    shelves(s, r, "tins", rows=6, top=2.2)
    awning(s, -1.6, 1.6, 2.62, D, 1.2, 0.35, ("#b8352a", "#e8dfc8"))
    s.of("wood", "#7a5a38")
    s.box((0.5, 0.55, 1.75), (1.7, 0.92, 0.5), 0.01)
    s.of("glass", "#a8b8b4")
    s.box((0.5, 1.13, 1.78), (1.6, 0.24, 0.42), 0.004)
    for i, col in enumerate(("#d8c89a", "#7a4a26", "#c8a05a", "#e8e0c8")):
        sack(s, (-1.45 + i * 0.5, 0.09, D - 0.1 + 0.42), 0.2, 0.46, r, col)
        label(s, -1.43 + i * 0.5, 0.62, D + 0.32, 0.17, 0.1, (i, 0))
    for i in range(2):
        crate(s, (0.95, 0.09 + 0.24 * i, D + 0.3), 0.5, 0.36, 0.24, r)
    heap(s, (0.95, 0.5, D + 0.3), 0.46, 0.32, 0.07, "orange", r)
    gas(s, (1.5, 0.0, D + 0.3), "#2f6fa0", r)
    # Balls, brushes and bags of crisps hung from the awning's rail.
    for i in range(8):
        x = -1.45 + i * 0.4
        s.of("plastic", ("#d8382a", "#e8b82a", "#2a8ad0", "#3aa04a")[i % 4])
        with s.go(at(x, 1.82 + 0.05 * (i % 3), D + 1.12)):
            if i % 2:
                s.ball((0, 0, 0), 0.1, 12, 8)
            else:
                s.sheet(lambda u, v: ((u - 0.5) * 0.16, 0.12 - 0.24 * v, 0.03 * math.sin(math.pi * u) * math.sin(math.pi * v)), 5, 5, True, sway=lambda u, v: 0.4)
        s.of("cable", "#d8d4c8")
        s.tube([(x, 2.18, D + 1.12), (x, 1.9, D + 1.12)], 0.002, 3)
    hanging_bulb(s, -0.6, 2.44, 1.6, 0.3)
    hanging_bulb(s, 0.7, 2.44, 1.6, 0.3)
    s.stop((0.5, 0.62, 1.75), (1.7, 1.24, 0.5)).stop((0, 1.2, 0.35), (3.0, 2.3, 0.4)).stop((-0.7, 0.3, D + 0.32), (1.95, 0.5, 0.42)).stop((0.95, 0.3, D + 0.3), (0.5, 0.5, 0.4))
    return s


def shop_cloth():
    """Cloth: bolts on every shelf, gowns outside."""
    s = Shape("shop_cloth", "plaster")
    r = random.Random(6300)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[5])
    shelves(s, r, "cloth", rows=6, top=2.15)
    awning(s, -1.6, 1.6, 2.62, D, 1.1, 0.32)
    table(s, 2.2, 0.7, 0.8, r, z=1.75, cloth="#6a2a30")
    for i in range(9):
        s.of("cloth", shade(rgb(r.choice(BRIGHT)), r.uniform(0.8, 1.05)))
        with s.go(at(-0.95 + i * 0.235, 0.88, 1.72, yaw=r.uniform(-6, 6))):
            s.pole((0, 0.0, -0.3), (0, 0.0, 0.3), 0.07, 12)
    s.of("metal", STEEL)
    s.pole((-1.6, 2.2, D + 0.5), (1.6, 2.2, D + 0.5), 0.013, 7)
    for i in range(10):
        x = -1.5 + i * 0.33
        if -0.45 < x < 0.5:
            continue
        garment(s, x, 2.1, D + 0.5, r, shade(rgb(r.choice(BRIGHT + GOWNS)), r.uniform(0.85, 1.05)), r.uniform(1.1, 1.4), 0.48, r.uniform(-60, 60), rgb("#c8a450") if r.random() < 0.5 else None)
    hanging_bulb(s, 0, 2.44, 1.7, 0.25)
    s.stop((0, 0.42, 1.75), (2.2, 0.84, 0.7)).stop((0, 1.2, 0.35), (3.0, 2.3, 0.4))
    return s


def shop_spice():
    s = Shape("shop_spice", "plaster")
    r = random.Random(6400)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[2])
    shelves(s, r, "jars", rows=7, top=2.2)
    awning(s, -1.6, 1.6, 2.62, D, 1.2, 0.35, ("#2f6a5a", "#e6dabc"))
    hues = ["#b5451a", "#d99a1e", "#7a3b1c", "#c8b06a", "#a32018", "#e0c23c", "#4a5a2a", "#c98a5a", "#8c2030", "#d8c8a0", "#5a3a24", "#cc6a1a"]
    for j in range(2):
        for i in range(6):
            sack(s, (-1.28 + i * 0.51, 0.09 if j == 0 else 0.33, D + 0.45 - j * 0.5), 0.21, 0.44, r, hues[(i + j * 6) % 12], cone=1.0)
            label(s, -1.24 + i * 0.51, 0.6 + 0.24 * j, D + 0.4 - j * 0.5, 0.15, 0.09, (i + j * 6, 0), yaw=r.uniform(-12, 12))
    s.of("wood", "#6a4c30")
    s.box((0, 0.2, D - 0.02), (3.0, 0.26, 0.48), 0.006)
    for i in range(7):
        x = -1.3 + i * 0.43
        s.of("sack", "#8a7a58")
        s.tube([(x, 2.3, D + 0.9), (x, 1.75, D + 0.9)], 0.004, 5)
        for q in range(14):
            g = r.uniform(0, TAU)
            s.of("skin" if i % 3 else "reed", shade(rgb(("#a8a060", "#8c1a14", "#d8ccb4")[i % 3]), r.uniform(0.7, 1.15)))
            with s.go(at(x + 0.026 * math.cos(g), 1.76 + q * 0.03, D + 0.9 + 0.026 * math.sin(g), roll=r.uniform(-70, 70), yaw=math.degrees(g))):
                s.ball((0, 0, 0), 0.022, 6, 4, 1.8)
    hanging_bulb(s, -0.7, 2.44, 1.8, 0.3)
    hanging_bulb(s, 0.7, 2.3, D + 0.5, 0.25)
    s.stop((0, 0.35, D + 0.2), (3.0, 0.7, 0.95)).stop((0, 1.2, 0.35), (3.0, 2.3, 0.4))
    return s


def shop_copper():
    """The coppersmith's and antiquary's: trays, pots, lamps to the ceiling."""
    s = Shape("shop_copper", "plaster")
    r = random.Random(6500)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[18])
    for j in range(4):
        y = 0.35 + j * 0.52
        s.of("wood", "#5a4028")
        s.box((0, y - 0.012, 0.4), (3.0, 0.022, 0.4), 0.0)
        for i in range(10):
            x = -1.35 + i * 0.3
            s.of("brass", r.choice(("#b98a44", "#b4713c", "#c49a52")))
            q = r.uniform(0.06, 0.12)
            with s.go(at(x, y, 0.42)):
                if r.random() < 0.5:
                    s.lathe([(0, 0), (q, 0), (q * 1.1, 0.04), (q * 0.7, 0.16), (q * 0.4, 0.22), (q * 0.6, 0.27), (q * 0.55, 0.27), (0, 0.24)], 14, 45)
                else:
                    s.lathe([(0, 0), (q * 0.6, 0.0), (q * 1.2, 0.09), (q * 1.25, 0.16), (q * 1.15, 0.16), (0, 0.03)], 14, 45)
    hues = ("#c23a20", "#2a7a54", "#2858a0", "#d8962a", "#8a2a6a")
    for i in range(9):
        x, z, h = -1.4 + i * 0.35, D + 0.25 + 0.3 * (i % 3), r.choice((0.34, 0.42, 0.52))
        s.of("brass", "#8a6a30")
        y = 2.42 - h - r.uniform(0.05, 0.4)
        s.tube([(x, 2.62 - 0.1 * (i % 3), z), (x, y + h * 1.06, z)], 0.0025, 4)
        lantern(s, (x, y, z), h, hues[i % 5], r, 8 if i % 2 else 6)
    awning(s, -1.6, 1.6, 2.66, D, 1.25, 0.3)
    table(s, 2.6, 0.6, 0.62, r, z=D + 0.36, col=rgb("#6a4a2e"))
    for i in range(10):
        q = r.uniform(0.07, 0.15)
        s.of("brass", r.choice(("#b98a44", "#b4713c", "#c49a52")))
        with s.go(at(-1.2 + i * 0.265, 0.62, D + 0.36 + r.uniform(-0.15, 0.15))):
            s.lathe([(0, 0), (q * 0.6, 0), (q, 0.05), (q * 0.8, 0.14), (q * 0.4, 0.2), (q * 0.5, 0.24), (0, 0.22)], 16, 45)
    for i in range(6):
        q = r.uniform(0.2, 0.34)
        s.of("brass", r.choice(("#b98a44", "#b4713c")))
        with s.go(at(-1.25 + i * 0.5, q * 0.97, D + 0.75, pitch=76)):
            s.lathe([(0, 0), (q * 0.3, 0.0), (q * 0.32, 0.006), (q * 0.8, 0.004), (q * 0.86, 0.018), (q, 0.03), (q * 0.99, 0.034), (q * 0.86, 0.024), (0, 0.008)], 30, 30)
    s.bulb((0, 1.9, D + 0.4), (1.0, 0.64, 0.34))
    s.stop((0, 0.32, D + 0.36), (2.6, 0.64, 0.6)).stop((0, 1.1, 0.4), (3.0, 2.0, 0.4))
    return s


def shop_cafe():
    """The coffee house: a tiled hatch, kettles on their fire, tables out in front."""
    s = Shape("shop_cafe", "plaster")
    r = random.Random(6600)
    shell(s, r, open_=(-1.45, 1.45), counter=0.0)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[1])
    awning(s, -1.6, 1.6, 2.62, D, 1.5, 0.36)
    s.of("tile", "#3a7a86")
    s.box((-0.7, 0.55, 1.5), (1.4, 0.94, 0.6), 0.006)
    s.of("stone", "#d8d4ca")
    s.box((-0.7, 1.04, 1.5), (1.5, 0.04, 0.68), 0.008)
    s.of("brass", "#b0803e")
    with s.go(at(-1.05, 1.06, 1.45)):
        s.lathe([(0, 0), (0.2, 0), (0.2, 0.3), (0.16, 0.38), (0.05, 0.44), (0.03, 0.5), (0, 0.5)], 20, 40)
    for i in range(3):
        kettle(s, -0.6 + i * 0.26, 1.06, 1.42 + 0.1 * (i % 2), r, 0.95, ("#2f6ea8", "#a8322a", "#3a7a4a")[i])
    for i in range(8):
        glass_of_tea(s, -0.9 + i * 0.13, 1.06, 1.7, r, False)
    s.steam((-0.5, 1.35, 1.45))
    # The glasses and pipes on the wall.
    for j in range(3):
        s.of("wood", "#6a4a2e")
        s.box((0, 1.4 + j * 0.34, 0.3), (2.8, 0.02, 0.2), 0.0)
        for i in range(16):
            s.of("glass", r.choice(("#c8d0cc", "#1f5a8a", "#8a2a2a", "#c8a03a", "#c8d0cc")))
            with s.go(at(-1.3 + i * 0.172, 1.41 + j * 0.34, 0.3)):
                s.lathe([(0.02, 0), (0.05, 0.03), (0.04, 0.09), (0.014, 0.14), (0.014, 0.18)], 10)
    for i, (x, z, brass) in enumerate(((-1.0, D + 0.9, True), (0.95, D + 0.75, False))):
        with s.go(at(x, 0, z)):
            top = round_table(s, r, brass)
            glass_of_tea(s, 0.1, top, 0.08, r)
            glass_of_tea(s, -0.12, top, -0.03, r)
        for q in range(2):
            a = q * 2.6 + i + 0.5
            with s.go(at(x + 0.66 * math.sin(a), 0, z + 0.6 * math.cos(a), yaw=math.degrees(a) + 180 + r.uniform(-20, 20))):
                cafe_chair(s, r, rgb("#2f6a78"))
        s.stop((x, 0.36, z), (0.6, 0.72, 0.6))
    s.of("wood", "#6a4a2e")
    s.box((0.9, 0.48, 1.6), (0.5, 0.78, 0.4), 0.006)
    radio(s, 0.9, 0.87, 1.6, r)
    hanging_bulb(s, -0.7, 2.44, 1.7, 0.3)
    hanging_bulb(s, 0.7, 2.44, 1.9, 0.3)
    s.stop((-0.7, 0.53, 1.5), (1.45, 1.06, 0.65)).stop((0.9, 0.45, 1.6), (0.5, 0.9, 0.4))
    return s


def shop_workshop():
    """A mechanic's or a carpenter's: tyres, a bench, timber, a bare lamp."""
    s = Shape("shop_workshop", "plaster")
    r = random.Random(6700)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#7a5a44")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[30])
    table(s, 2.0, 0.65, 0.85, r, z=0.75, x=0.4)
    s.of("metal", "#4a5a68")
    s.box((0.2, 0.96, 0.75), (0.24, 0.2, 0.18), 0.02)
    s.pole((0.2, 0.98, 0.6), (0.2, 0.98, 1.05), 0.02, 8)
    for i in range(14):
        s.of("metal" if i % 2 else "rust", "#7a7a78" if i % 2 else "#8a5a3a")
        x = -0.6 + i * 0.13
        s.box((x, 1.75 - 0.02 * (i % 4), 0.215), (0.025, 0.24 + 0.05 * (i % 3), 0.012), 0.002)
    for j in range(5):
        s.of("rubber", "#232120")
        with s.go(at(-1.25 + r.uniform(-0.02, 0.02), 0.09 + j * 0.19, D + 0.38)):
            s.lathe([(0.17, 0.0), (0.27, 0.0), (0.31, 0.03), (0.32, 0.09), (0.31, 0.16), (0.27, 0.185), (0.17, 0.185), (0.17, 0.0)], 26, 40)
    for j in range(6):
        s.of("wood", wood(r))
        s.beam((1.25 + r.uniform(-0.1, 0.12), 0.0, D + 0.5), (1.35 + r.uniform(-0.1, 0.1), 2.5, D + 0.06), 0.1, 0.03)
    s.of("paint", "#2f5f80")
    with s.go(at(0.75, 0.0, D + 0.35)):
        s.lathe([(0, 0.01), (0.284, 0.01), (0.284, 0.28), (0.297, 0.292), (0.284, 0.304), (0.284, 0.57), (0.297, 0.582), (0.284, 0.594), (0.284, 0.87), (0, 0.86)], 24)
    hanging_bulb(s, 0.2, 2.44, 1.2, 0.45)
    s.stop((-1.25, 0.52, D + 0.38), (0.62, 1.0, 0.62)).stop((0.75, 0.44, D + 0.35), (0.56, 0.88, 0.56)).stop((0.4, 0.43, 0.75), (2.0, 0.86, 0.65))
    return s


def shop_baker():
    """The bakery: the oven's mouth glowing at the back, bread on racks by the door."""
    s = Shape("shop_baker", "plaster")
    r = random.Random(6800)
    shell(s, r)
    shutter(s, -1.45, 1.45, 2.45, 2.36, D - 0.1, "#6a7478")
    sign(s, (0, 2.95, D + 0.05), 2.9, 0.4, BOARDS[7])
    s.of("brick", "#b87a5c")
    s.box((-0.4, 1.0, 0.65), (2.0, 1.9, 0.95), 0.01)
    s.of("ember", "#e06018")
    s.sheet(lambda u, v: (-0.4 + (u - 0.5) * 0.8, 0.95 + 0.4 * v * math.sin(math.pi * (0.12 + 0.76 * u)), 1.128), 10, 2)
    s.of("stone", "#4a4038")
    for i in range(9):
        a = math.pi * i / 8
        with s.go(at(-0.4 + 0.47 * math.cos(a), 0.95 + 0.46 * math.sin(a) * 0.95, 1.13, roll=math.degrees(a))):
            s.box((0, 0, 0), (0.13, 0.16, 0.06), 0.012)
    s.bulb((-0.4, 1.0, 1.5), (1.0, 0.46, 0.16))
    from market import stall_bread
    s.put(stall_bread(0), at(1.0, 0.0, D + 0.45, yaw=0))
    s.stop((1.0, 1.0, D + 0.45), (1.5, 1.95, 0.75))
    table(s, 1.3, 0.6, 0.85, r, z=D - 0.45, x=-0.6)
    for i in range(20):
        s.of("bread", shade(rgb(r.choice(("#c89a5c", "#b8854a", "#d4aa70"))), r.uniform(0.85, 1.1)))
        with s.go(at(-1.05 + (i % 5) * 0.22, 0.86 + (i // 10) * 0.02, D - 0.58 + (i // 5 % 2) * 0.22, yaw=r.uniform(0, 360))):
            s.lathe([(0, 0.0), (0.095, 0.002), (0.105, 0.009), (0.095, 0.018), (0, 0.034)], 12, 80)
    hanging_bulb(s, -0.6, 2.44, 1.9, 0.3)
    s.stop((-0.4, 1.0, 0.65), (2.0, 1.9, 0.95)).stop((-0.6, 0.43, D - 0.45), (1.3, 0.86, 0.6))
    return s


def kiosk(k):
    """The corner kiosk: papers, sweets, a fridge, everything hung round its hatch."""
    s = Shape("kiosk_%d" % k, "metal")
    r = random.Random(6900 + k)
    w, d, h = 2.2, 1.7, 2.45
    col = rgb("#2f6a58") if k == 0 else rgb("#b8862a")
    s.of("paint", col)
    for x in (-w / 2, w / 2):
        s.box((x, h / 2, d / 2), (0.06, h, d), 0.008)
    s.box((0, h / 2, 0.03), (w, h, 0.06), 0.004)
    s.box((0, 0.5, d - 0.03), (w, 1.0, 0.06), 0.006)
    s.box((0, h - 0.14, d - 0.03), (w, 0.3, 0.06), 0.006)
    s.of("wood", "#8a6a44")
    s.box((0, 1.02, d + 0.1), (w + 0.04, 0.035, 0.42), 0.006)
    s.of("tin", "#9a9a94")
    s.sheet(lambda u, v: ((0.5 - u) * (w + 0.5), h + 0.08 - 0.07 * v + 0.012 * math.sin(u * 95), -0.12 + v * (d + 0.85)), 60, 3, True)
    sign(s, (0, h + 0.27, d + 0.3), w, 0.3, BOARDS[11 + k])
    shelves(s, r, "tins", 0.08, -w / 2 + 0.06, w / 2 - 0.06, 5, 2.0)
    # Papers and magazines pegged up and laid out.
    for i in range(10):
        board(s, (-w / 2 + 0.14 + i * 0.21, 0.72, d + 0.02), 0.19, 0.26, PAPERS[8 + i % 8])
    for i in range(6):
        for q in range(3):
            u0, v0, u1, v1 = PAPERS[8 + (i * 2 + q) % 8]
            s.of("print", (0.95, 0.94, 0.9))
            s.sheet(lambda u, v: (-w / 2 + 0.2 + i * 0.36 + (0.5 - u) * 0.3 + q * 0.01, 1.045 + q * 0.006, d + 0.1 + (v - 0.5) * 0.36), 1, 1, uv=lambda u, v: (u1 - (u1 - u0) * u, v0 + (v1 - v0) * v))
    for i in range(12):
        s.of("paint", shade(rgb(r.choice(("#c8362a", "#e0a82a", "#2a7a4a", "#2a62a0", "#8a2a6a", "#e06a2a"))), r.uniform(0.8, 1.05)))
        x = -w / 2 + 0.12 + i * 0.18
        s.sheet(lambda u, v: (x + (u - 0.5) * 0.13, 1.98 - 0.36 * v, d + 0.06 + 0.012 * math.sin(v * 25)), 2, 9, True, sway=lambda u, v: 0.15 * v)
    # The drinks' fridge.
    s.of("paint", "#b8281c" if k == 0 else "#1f5a9a")
    s.box((w / 2 + 0.42, 0.9, d - 0.4), (0.64, 1.8, 0.62), 0.02)
    s.of("glass", "#8fa8ac")
    s.box((w / 2 + 0.42, 0.92, d - 0.085), (0.54, 1.3, 0.012), 0.002)
    for j in range(4):
        for i in range(6):
            s.of("plastic", r.choice(("#a81c14", "#d87a1a", "#1c6a2a", "#e8e4d8", "#3a1a10")))
            with s.go(at(w / 2 + 0.2 + i * 0.088, 0.34 + j * 0.31, d - 0.076)):
                s.lathe([(0.03, 0), (0.032, 0.13), (0.013, 0.19), (0.013, 0.22)], 7)
    s.of("glow", "#e8f0f0")
    s.box((w / 2 + 0.42, 1.68, d - 0.088), (0.5, 0.1, 0.01), 0.0)
    hanging_bulb(s, 0, h, d + 0.25, 0.25)
    s.stop((0, 0.55, d / 2), (w, 1.1, d + 0.1)).stop((0, h / 2, 0.05), (w, h, 0.1)).stop((-w / 2, h / 2, d / 2), (0.08, h, d)).stop((w / 2, h / 2, d / 2), (0.08, h, d))
    s.stop((w / 2 + 0.42, 0.9, d - 0.4), (0.64, 1.8, 0.62)).stop((0, h + 0.05, d / 2), (w, 0.1, d))
    return s


def yard(k):
    """A yard's wall, 4 m of it: 0 whole, 1 broken down, 2 with a steel gate, 3 of palm branches on poles."""
    s = Shape("yard_%d" % k, "plaster" if k < 3 else "wood")
    r = random.Random(7000 + k)
    L, h, t = 4.0, 2.35, 0.24
    if k == 0:
        s.of("wall", (1, 1, 1), 1.0)
        s.box((0, h / 2, t / 2), (L, h, t), 0.012)
        s.of("wall", (0.9, 0.9, 0.9), 1.0)
        s.box((0, h + 0.03, t / 2), (L, 0.08, t + 0.08), 0.014)
        s.stop((0, h / 2, t / 2), (L, h, t))
    elif k == 1:
        # Course by course, down into a gap where it fell; the plaster torn further back than the bricks, and its edge seen.
        n, m = 18, 31
        dx, dy = L / n, h / m

        def height(x):
            return 0.72 + 1.75 * min(1, abs(x - 0.5) / 1.35) ** 1.3 + 0.07 * math.sin(x * 9.1) + 0.05 * math.sin(x * 23.0)

        def torn(y, e, back=0):
            # Where the plaster ends, at that height, on the left (-1) or the right (1) of the gap.
            wide = 1.35 * max(0.0, (y + 0.10 - 0.72) / 1.75) ** (1 / 1.3)
            rag = 0.075 * math.sin(y * 7.3 + e + back * 2) + 0.05 * math.sin(y * 19.0 + 2 * e + back) + 0.022 * math.sin(y * 47.0 + back)
            foot = 0.62 + 0.25 * math.exp(-y * 5)
            return max(-L / 2 + 0.04, 0.5 - max(foot, wide) - 0.10 + rag) if e < 0 else min(L / 2 - 0.02, 0.5 + max(foot, wide) + 0.10 + rag)
        for j in range(m):
            y = (j + 0.5) * dy
            run = []
            for i in range(n + 1):
                x = -L / 2 + (i + (0.5 if j % 2 else 0.0)) * dx
                x0, x1 = max(-L / 2, x - dx / 2), min(L / 2, x + dx / 2)
                x = (x0 + x1) / 2
                if x1 - x0 < 0.03 or y > height(x) + 0.04 * math.sin(x * 41.0):
                    continue
                run.append((x0, x1))
                if x < torn(y, -1) - 0.6 and x < torn(y, -1, 1) - 0.6 or x > torn(y, 1) + 0.6 and x > torn(y, 1, 1) + 0.6:
                    continue      # (under the plaster: nobody sees it)
                s.of("clay", shade(rgb(r.choice(("#96583c", "#a0634a", "#8a4e36", "#a86e50"))), r.uniform(0.78, 1.08)))
                loose = 0.007 if y > height(x) - 0.16 else 0.003
                with s.go(at(x, y, t / 2 + r.uniform(-loose, loose), yaw=r.uniform(-90, 90) * loose)):
                    s.box((0, 0, 0), (x1 - x0 - 0.011, dy - 0.011, t - 0.046), 0.006)
            # The mortar between them, a little behind their faces.
            s.of("plaster", shade(rgb("#a39a88"), r.uniform(0.9, 1.05)))
            while run:
                k_ = 1
                while k_ < len(run) and run[k_][0] - run[k_ - 1][1] < 0.01:
                    k_ += 1
                s.box(((run[0][0] + run[k_ - 1][1]) / 2, y - 0.004, t / 2), (run[k_ - 1][1] - run[0][0] - 0.03, dy, t - 0.066), 0.0)
                run = run[k_:]
        s.of("wall", (1, 1, 1), 1.0)
        for back in (0, 1):
            z = 0.0 if back else t
            for e in (-1, 1):
                edge = lambda v: torn(v * h, e, back)      # noqa: E731
                span = lambda u, v: (e * L / 2 + (edge(v) - e * L / 2) * u, v * h, z)      # noqa: E731
                flip = (e > 0) != bool(back)
                s.sheet((lambda u, v: span(1 - u, v)) if flip else span, 10, 56, uv=lambda u, v: (span(1 - u if flip else u, v)[0], v * h))
                lip = lambda u, v: (edge(v), v * h, z + (0.023 if back else -0.023) * u)      # noqa: E731
                s.of("wall", (0.82, 0.8, 0.76), 1.0)
                s.sheet((lambda u, v: lip(1 - u, v)) if flip else lip, 1, 56, uv=lambda u, v: (u * 0.02, v * h))
                s.of("wall", (1, 1, 1), 1.0)
        s.box((-L / 2 + 0.01, h / 2, t / 2), (0.02, h, t), 0.0).box((L / 2 - 0.01, h / 2, t / 2), (0.02, h, t), 0.0)
        s.of("wall", (0.9, 0.9, 0.9), 1.0)
        s.box((-L / 2 + 0.36, h + 0.03, t / 2), (0.72, 0.08, t + 0.08), 0.014)
        from street import mound, stones
        with s.go(at(0.5, 0, 0.7)):
            f = mound(s, 1.9, 1.2, 0.34, "mud", "#a08e76", r, 2)
            stones(s, 70, 2.1, 1.4, r, (0.04, 0.11), "clay", ("#96583c", "#8a4e36", "#a86e50"), f)
            stones(s, 60, 2.1, 1.4, r, (0.03, 0.13), "plaster", ("#c4baa6", "#b4a994", "#cfc6b4"), f)
            for _ in range(38):
                a, q = r.uniform(0, TAU), r.uniform(0, 1.0) ** 0.6
                s.of("clay", shade(rgb(r.choice(("#96583c", "#a0634a", "#8a4e36", "#a86e50"))), r.uniform(0.75, 1.1)))
                with s.go(at(q * math.cos(a), max(0.0, f(a / TAU, min(q, 0.99))[1]) + 0.03, q * math.sin(a) * 0.66, yaw=r.uniform(0, 360), pitch=r.uniform(-28, 28), roll=r.uniform(-30, 30))):
                    s.box((0, 0, 0), (0.21 * (0.5 if r.random() < 0.3 else 1.0), 0.064, 0.10), 0.006)
        s.stop((-1.3, 1.0, t / 2), (1.4, 2.0, t)).stop((1.72, 0.9, t / 2), (0.56, 1.8, t)).stop((0.45, 0.42, t / 2), (2.1, 0.84, t))
    elif k == 2:
        s.of("wall", (1, 1, 1), 1.0)
        for x in (-1.75, 1.75):
            s.box((x, h / 2 + 0.12, t / 2), (0.5, h + 0.24, t + 0.12), 0.014)
            s.of("wall", (0.9, 0.9, 0.9), 1.0)
            s.box((x, h + 0.29, t / 2), (0.6, 0.12, t + 0.22), 0.02)
            s.of("wall", (1, 1, 1), 1.0)
        for sx in (-1, 1):
            s.of("paint", "#2f5a4c")
            s.box((sx * 0.745, 1.15, t / 2), (1.47, 2.2, 0.05), 0.006)
            for i in range(5):
                s.box((sx * 0.745 + (i - 2) * 0.29, 1.15, t / 2 + 0.03), (0.035, 2.15, 0.02), 0.004)
            for y in (0.1, 0.85, 1.6, 2.2):
                s.box((sx * 0.745, y, t / 2 + 0.034), (1.45, 0.05, 0.025), 0.004)
            s.of("paint", "#c8a23c")
            for i in range(4):
                with s.go(at(sx * 0.745 + (i - 1.5) * 0.29, 1.9, t / 2 + 0.032)):
                    s.plate([(0.09, 0), (0, 0.16), (-0.09, 0), (0, -0.16)], 0.0, 0.01)
        s.of("metal", IRON)
        s.box((0, 1.1, t / 2 + 0.05), (0.18, 0.05, 0.03), 0.006)
        s.stop((0, h / 2, t / 2), (L, h, t))
    else:
        for i in range(5):
            x = -L / 2 + 0.1 + i * (L - 0.2) / 4
            s.of("bark", shade(rgb("#7a6446"), r.uniform(0.85, 1.1)))
            s.pole((x, 0, 0.1), (x + r.uniform(-0.04, 0.04), 2.25 + r.uniform(-0.1, 0.12), 0.1), 0.05, 8, 0.04)
        n = int(L / 0.05)
        for i in range(n):
            x = -L / 2 + L * (i + 0.5) / n
            s.of("reed", shade(rgb(r.choice(("#a89468", "#94805a", "#b8a478", "#86734c"))), r.uniform(0.75, 1.1)))
            s.beam((x + r.uniform(-0.03, 0.03), 0.02, 0.16 + 0.025 * (i % 2)), (x + r.uniform(-0.05, 0.05), 2.0 + r.uniform(-0.1, 0.35), 0.16 + 0.025 * (i % 2)), 0.05, 0.014, 0.0, up=(0, 0, 1))
        s.of("sack", "#9a8458")
        for y in (0.35, 1.1, 1.8):
            s.pole((-L / 2, y, 0.2), (L / 2, y, 0.2), 0.016, 6)
        s.stop((0, 1.05, 0.14), (L, 2.1, 0.12))
    return s


def shelter():
    """A tin roof on poles against the sun, a bench under it, gas bottles and a cart's wheel."""
    s = Shape("shelter", "metal")
    r = random.Random(7100)
    w, d = 4.0, 2.6
    s.of("rust", "#8a6a50")
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        for z, h in ((0.12, 2.7), (d - 0.1, 2.4)):
            s.pole((x, 0, z), (x, h, z), 0.035, 8)
        s.beam((x, 2.7, 0.0), (x, 2.38, d + 0.1), 0.05, 0.06)
    for z, y in ((0.12, 2.7), (d / 2, 2.55), (d - 0.1, 2.41)):
        s.beam((-w / 2, y, z), (w / 2, y, z), 0.05, 0.05)
    for i in range(4):
        s.of("tin", shade(rgb(r.choice(("#a8a49a", "#8a7a6a", "#b0aca4", "#7a8a8c"))), r.uniform(0.8, 1.05)))
        x0 = -w / 2 - 0.1 + i * (w + 0.2) / 4
        s.sheet(lambda u, v: (x0 + (1 - u) * (w / 4 + 0.12), 2.76 - 0.35 * v + 0.018 * math.sin(u * 57) + 0.012 * i % 0.03, -0.1 + v * (d + 0.35)), 34, 2, True)
    s.stop((0, 2.62, d / 2), (w, 0.12, d))
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        s.stop((x, 1.2, d - 0.1), (0.1, 2.4, 0.1))
    hanging_bulb(s, 0, 2.5, d / 2, 0.4)
    return s


def make():
    every = [shop_shut(k) for k in range(3)] + [shop_half(0), shop_half(1), shop_grocer(), shop_cloth(), shop_spice(), shop_copper(), shop_cafe(), shop_workshop(), shop_baker()] + \
        [kiosk(0), kiosk(1)] + [yard(k) for k in range(4)] + [shelter()]
    for s in every:
        if s.name.startswith("shop_"):
            s.shelter(W / 2 - 0.1, 0.1, D - 0.15)
    return every
