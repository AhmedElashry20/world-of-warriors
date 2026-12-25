"""What stands out on the streets of our cities, light enough for a phone and ours throughout: a
greengrocer's stand, a trader's table under an umbrella, a rail of clothes, stacked plastics, an ahwa's
tables, a foul cart, a tea seller's stall, a kiosk, the rubbish container and its heaps, the water jars'
stand, a lantern seller, a shade of poles and mats. Each stands in the same room as the plain-coloured
model it takes the place of (assets/models/cairene_*), its street side +z. They wear the wares' sheet
(make_wares.py), so a square of street with all of them in it is one mesh and one material.

Run through make_wares.py (its --street options); tiles and flat colours are added to its sheet."""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import goods as g
from goods import mat, obj, box, lathe, R
from meshkit import Mesh

TILES = {}
_x = 0
for n in ("wood_old", "wood_blue", "wood_red", "wood_green", "umbrella_a", "umbrella_b", "bag", "marble"):
    TILES[n] = (_x, 1088, 256, 256)
    _x += 256
_x = 0
for n, w in (("bin_front", 320), ("bin_side", 256), ("bin_lid", 320), ("clay", 256), ("tray", 256), ("lantern", 128), ("mat", 256), ("rope", 256)):
    TILES[n] = (_x, 1344, w, 256)
    _x += w
TILES["kiosk_front"] = (0, 1600, 448, 448)
TILES["kiosk_side"] = (448, 1600, 320, 448)
for i in range(6):
    TILES["shirt_%d" % i] = (768 + (i % 3) * 128, 1600 + (i // 3) * 224, 128, 224)
for i in range(4):
    TILES["trousers_%d" % i] = (1152 + (i % 2) * 96, 1600 + (i // 2) * 224, 96, 224)
TILES["cart_panel"] = (1344, 1600, 448, 144)
TILES["stall_face"] = (1344, 1744, 448, 144)
TILES["top_books"] = (1344, 1888, 224, 160)
TILES["top_clothes"] = (1568, 1888, 224, 160)
TILES["goods_shelf"] = (1792, 1600, 256, 256)
TILES["glasses"] = (1792, 1856, 256, 192)
TILES["ac_front"] = (1664, 448, 128, 128)
TILES["tank"] = (1536, 576, 256, 64)
FLATS = {"orange": (0.90, 0.46, 0.10), "turquoise": (0.14, 0.52, 0.55), "cream": (0.88, 0.83, 0.70), "rubber": (0.07, 0.07, 0.07), "tea": (0.46, 0.15, 0.04), "cane": (0.76, 0.60, 0.36), "oldred": (0.52, 0.14, 0.11), "navy": (0.10, 0.14, 0.26)}

# --- pictures --------------------------------------------------------------------------------------


def noise(w, h, cells, seed, octaves=5):
    """Cloudy noise 0..1, `cells` across the width."""
    r = np.random.default_rng(seed)
    out, amp, tot = np.zeros((h, w)), 1.0, 0.0
    for o in range(octaves):
        c = max(2, int(cells * 2 ** o))
        n = r.random((max(2, round(c * h / w)) + 1, c + 1)).astype(np.float32)
        out += amp * np.asarray(Image.fromarray(n).resize((w, h), Image.BICUBIC))
        tot += amp
        amp *= 0.55
    return np.clip(out / tot, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _load(n):
    return np.asarray(Image.open("/tmp/own_wares/%s.png" % n).convert("RGBA")).astype(np.float32) / 255


def _save(n, a):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA").save("/tmp/own_wares/%s.png" % n)


def grime(n, seed, dirt=0.5, rust=0.0, low=0.5, dust=(0.55, 0.47, 0.37), wet=0.22):
    """Dust from the street up, runs of dirt down, rust where the paint is knocked."""
    a = _load(n)
    h, w = a.shape[:2]
    y = np.linspace(0, 1, h)[:, None]
    f = noise(w, h, 5, seed)
    fine = noise(w, h, 30, seed + 1)
    runs = np.asarray(Image.fromarray(noise(w, 8, 60, seed + 2).astype(np.float32)[:2]).resize((w, h), Image.BICUBIC))
    d = dirt * np.clip(step(low, 1.1, y) * (0.5 + f) + 0.55 * step(0.55, 0.8, f) * fine, 0, 1)
    c = a[..., :3] * (1 - wet * step(0.5, 0.75, runs)[..., None] * step(0.05, 0.6, 1 - abs(y - 0.4))[..., None])
    c = c * (1 - d[..., None]) + np.array(dust) * (0.55 + 0.5 * fine[..., None]) * d[..., None]
    if rust:
        m = step(0.62 - 0.1 * rust, 0.70, f * 0.6 + fine * 0.4) * rust
        c = c * (1 - m[..., None]) + np.array((0.30, 0.15, 0.08)) * (0.5 + fine[..., None]) * m[..., None]
    a[..., :3] = c
    _save(n, a)


def painted(src, dst, paint, seed, worn=0.5):
    """`src`'s boards under old paint, worn off along their edges and in patches."""
    a = _load(src)
    h, w = a.shape[:2]
    lum = a[..., :3].mean(-1)
    lum = lum / lum.mean()
    f = noise(w, h, 4, seed) * 0.55 + noise(w, h, 40, seed + 5) * 0.45
    m = step(0.44 + 0.10 * worn, 0.36 + 0.10 * worn, f - 0.12 * (lum - 1))
    m = 1 - m
    bare = 1 - m
    keep = step(0.60 - 0.16 * worn, 0.52 - 0.16 * worn, f)
    p = np.array(paint) * (0.72 + 0.28 * lum[..., None]) * (0.86 + 0.28 * noise(w, h, 3, seed + 9)[..., None])
    a[..., :3] = p * (1 - keep[..., None] * 0.9) + a[..., :3] * keep[..., None] * 0.9
    _save(dst, a)


def word(n, text, at, size, col, back=None):
    """A word of our own painted on tile picture `n` (its place and size as shares of the picture)."""
    im = Image.open("/tmp/own_wares/%s.png" % n).convert("RGBA")
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(g.FONT, int(size * im.height))
    d.text((at[0] * im.width, at[1] * im.height), text, font=f, fill=col, anchor="mm")
    im.save("/tmp/own_wares/%s.png" % n)


def pictures(shoot, samples, only=None):
    def do(n, build, centre, look, wide, tall, light=1.0):
        if only is None or n in only:
            shoot(n, build, centre, look, wide, tall, samples, light)

    def planks():
        for i in range(5):
            c = (0.40 + R.uniform(-0.05, 0.05), 0.31 + R.uniform(-0.04, 0.04), 0.23 + R.uniform(-0.03, 0.03))
            box((0, R.uniform(-0.003, 0.003), 0.004 + i * 0.1), (0.62, 0.03, 0.092), mat(c, 0.9, bump=0.75, scale=9 + i))
            for s in (-0.2, 0.2):
                obj(g.ball(), (s + R.uniform(-0.01, 0.01), -0.017, 0.05 + i * 0.1), mat((0.2, 0.19, 0.18), 0.5, 0.6), scale=(0.005, 0.003, 0.005))
        box((0, 0.02, 0), (0.62, 0.01, 0.5), mat((0.08, 0.06, 0.05)))
    do("wood_old", planks, (0, 0, 0.25), "front", 0.5, 0.5)

    def umbrella(cols):
        def f():
            n = 8
            for i in range(n):
                a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
                v, fc = [(0, 0, 0.35)], []
                m = 10
                for j in range(1, m + 1):
                    for k in range(5):
                        a = a0 + (a1 - a0) * k / 4
                        r = j / m
                        sag = 0.045 * math.sin(k / 4 * math.pi) * r
                        rr = r * (math.cos((a1 - a0) / 2) / math.cos(a - (a0 + a1) / 2) * 0.35 + 0.65)
                        v.append((rr * math.cos(a), rr * math.sin(a), 0.35 * (1 - r) - sag))
                for k in range(4):
                    fc.append((0, 1 + k, 2 + k))
                for j in range(m - 1):
                    for k in range(4):
                        b = 1 + j * 5 + k
                        fc.append((b, b + 5, b + 6, b + 1))
                obj(g._new("panel", v, fc, smooth=True), (0, 0, 0), mat(cols[i % len(cols)], 0.9, bump=0.25, scale=60))
                box((0.5 * math.cos(a0), 0.5 * math.sin(a0), 0.17), (1.02, 0.012, 0.012), mat((0.75, 0.72, 0.66), 0.8), (0, 0.33, a0))
        return f
    do("umbrella_a", umbrella([(0.80, 0.20, 0.12), (0.90, 0.86, 0.74)]), (0, 0, 0), "down", 2.0, 2.0)
    do("umbrella_b", umbrella([(0.12, 0.42, 0.44), (0.90, 0.72, 0.22), (0.12, 0.42, 0.44), (0.88, 0.85, 0.78)]), (0, 0, 0), "down", 2.0, 2.0)

    def bag():
        n = 90
        v, f = [], []
        r = np.random.default_rng(3)
        ph = r.random((14, 3)) * 6.28
        for i in range(n + 1):
            for j in range(n + 1):
                x, z = i / n * 0.6 - 0.3, j / n * 0.6
                y = 0
                for k in range(14):
                    a = ph[k, 0]
                    y += 0.007 * abs(math.sin((x * math.cos(a) + z * math.sin(a)) * (14 + 6 * k) + ph[k, 1] + 1.4 * math.sin(z * 9 + ph[k, 2]))) / (1 + k * 0.18)
                v.append((x, y, z))
        for i in range(n):
            for j in range(n):
                f.append((i * (n + 1) + j, (i + 1) * (n + 1) + j, (i + 1) * (n + 1) + j + 1, i * (n + 1) + j + 1))
        obj(g._new("bag", v, f, smooth=True), (0, 0, 0), mat((0.075, 0.075, 0.085), 0.28))
    do("bag", bag, (0, 0, 0.3), "front", 0.6, 0.6, 1.5)

    def marble():
        box((0, 0, 0), (0.7, 0.7, 0.02), mat((0.83, 0.81, 0.77), 0.35, bump=0.12, scale=5))
        for x, y, r_ in ((-0.12, 0.10, 0.032), (0.10, -0.06, 0.032), (0.14, 0.13, 0.03)):
            obj(lathe("glass", [(0.8, 0), (1, 1), (0.92, 1), (0, 0.8)], 20), (x, y, 0.02), mat((0.42, 0.13, 0.03), 0.15), scale=(r_, r_, 0.02))
    do("marble", marble, (0, 0, 0), "down", 0.6, 0.6)

    green = (0.10, 0.30, 0.17)

    def ribs(w, h, n):
        def f():
            m = mat(green, 0.6, bump=0.12, scale=20)
            box((0, 0.02, 0), (w, 0.02, h), m)
            for i in range(n):
                box((-w / 2 + (i + 0.5) * w / n, 0, 0.12), (w / n * 0.34, 0.035, h - 0.26), m)
            box((0, -0.01, h - 0.09), (w, 0.05, 0.05), m)
            box((0, -0.01, 0.02), (w, 0.05, 0.05), m)
            box((0, -0.03, h * 0.62), (w * 0.34, 0.03, 0.03), mat((0.3, 0.3, 0.3), 0.4, 0.7))
        return f
    do("bin_front", ribs(1.3, 0.95, 7), (0, 0, 0.475), "front", 1.3, 0.95)
    do("bin_side", ribs(0.95, 0.95, 4), (0, 0, 0.475), "front", 0.95, 0.95)

    def lid():
        m = mat((0.11, 0.33, 0.19), 0.5, bump=0.1, scale=16)
        box((0, 0, 0), (1.34, 0.9, 0.02), m)
        for i in range(5):
            box((-0.5 + i * 0.25, 0, 0.02), (0.05, 0.78, 0.02), m)
        for s in (-0.42, 0.42):
            box((0, s, 0.02), (1.34, 0.05, 0.02), m)
    do("bin_lid", lid, (0, 0, 0), "down", 1.34, 0.9)

    def clay():
        n = 40
        box((0, 0.01, 0), (1.0, 0.02, 0.8), mat((0.62, 0.34, 0.20), 0.95, bump=0.5, scale=7))
        for k in range(n):
            box((0, -0.001, k * 0.02), (1.0, 0.006, 0.008), mat((0.60 + R.uniform(-0.05, 0.05), 0.33 + R.uniform(-0.03, 0.03), 0.20), 0.95, bump=0.5, scale=9))
        for i in range(16):
            box((-0.5 + i / 16 + 0.03, -0.006, 0.56 + 0.012 * (i % 2)), (0.03, 0.004, 0.012), mat((0.40, 0.21, 0.13), 0.95), (0, 0.6 * (1 if i % 2 else -1), 0))
    do("clay", clay, (0, 0, 0.4), "front", 1.0, 0.8)

    def tray():
        m, dk = mat((0.80, 0.58, 0.24), 0.35, 0.35), mat((0.42, 0.27, 0.09), 0.6, 0.2)
        obj(lathe("tray", [(0, 0), (0.9, 0), (0.93, 0.02), (0.97, 0.06), (1.0, 0.05)], 48), (0, 0, 0), m, scale=(0.5, 0.5, 0.5))
        for r_, n, s in ((0.10, 8, 0.05), (0.19, 12, 0.055), (0.29, 16, 0.06), (0.385, 24, 0.045)):
            for i in range(n):
                a = 2 * math.pi * i / n
                for tw in (0.55, -0.55):
                    box((r_ * math.cos(a), r_ * math.sin(a), 0.001), (s, 0.008, 0.006), dk, (0, 0, a + tw))
            obj(lathe("ring%d" % n, [(0.985, 0), (0.985, 1), (1, 1), (1, 0)], 48), (0, 0, 0.001), dk, scale=(r_ + 0.045, r_ + 0.045, 0.006))
        for k in range(4):
            box((0, 0, 0.001), (0.12, 0.010, 0.006), dk, (0, 0, k * math.pi / 4))
    do("tray", tray, (0, 0, 0), "down", 1.0, 1.0)

    def lantern():
        m = mat((0.72, 0.50, 0.20), 0.4, 0.4)
        for i, c in enumerate([(0.85, 0.18, 0.12), (0.14, 0.55, 0.40), (0.92, 0.64, 0.14)]):
            for j in range(4):
                box((-0.06 + i * 0.06, 0.0, 0.03 + j * 0.06), (0.05, 0.01, 0.05), mat(c, 0.3, glow=0.55))
        box((0, 0.01, 0), (0.2, 0.01, 0.3), mat((0.2, 0.12, 0.05)))
        for i in range(4):
            box((-0.09 + i * 0.06, -0.006, 0), (0.010, 0.014, 0.3), m)
        for j in range(6):
            box((0, -0.006, 0.0 + j * 0.06 - 0.006), (0.2, 0.014, 0.010), m)
        for i in range(3):
            for j in range(4):
                for tw in (0.78, -0.78):
                    box((-0.06 + i * 0.06, -0.004, 0.055 + j * 0.06), (0.066, 0.006, 0.005), m, (0, tw, 0))
    do("lantern", lantern, (0, 0, 0.13), "front", 0.18, 0.26)

    def woven():
        for i in range(24):
            for j in range(24):
                c = (0.66 + R.uniform(-0.08, 0.08), 0.52 + R.uniform(-0.07, 0.07), 0.30 + R.uniform(-0.05, 0.05))
                up = (i + j) % 4 < 2
                box((-0.5 + (i + 0.5) / 24, -0.5 + (j + 0.5) / 24, 0.004 * up), (0.046 if up else 0.036, 0.036 if up else 0.046, 0.006), mat(c, 0.95), (0, 0.10 * up, 0))
        box((0, 0, -0.01), (1, 1, 0.01), mat((0.25, 0.18, 0.10)))
    do("mat", woven, (0, 0, 0), "down", 1.0, 1.0)

    def ropes():
        box((0, 0, -0.02), (0.6, 0.6, 0.01), mat((0.10, 0.08, 0.06)))
        for i in range(15):
            for s in (0, 1):
                c = (0.74 + R.uniform(-0.06, 0.06), 0.64 + R.uniform(-0.06, 0.06), 0.46)
                obj(lathe("rope", [(1, 0), (1, 1)], 8), ((-0.3 + i * 0.043, -0.3, 0.012 * ((i + s) % 2)) if s else (-0.3, -0.3 + i * 0.043, 0.012 * ((i + s) % 2))), mat(c, 0.95, bump=0.8, scale=30),
                    (-math.pi / 2, 0, 0) if s else (0, math.pi / 2, 0), (0.013, 0.013, 0.62))
    do("rope", ropes, (0, 0, 0), "down", 0.58, 0.58)

    # The kiosk: a painted counter with ribs, shelves of made-up packs behind its opening, a head board.
    def shelf_goods():
        for z, rm in g.shelf(-0.72, 0.72, 0.36, 0.0, 0.93, 4, 0.22, (0.80, 0.80, 0.76), back=(0.30, 0.30, 0.30)):
            kinds = [lambda at, r_: (g.tin(at, 0.036, min(0.11, r_ * 0.7)), 0.082)[1], lambda at, r_: (box((at[0] + 0.03, at[1], at[2]), (0.075, 0.05, min(0.15, r_ * 0.85)), g.lab("box", 24)), 0.086)[1],
                     lambda at, r_: (g.bottle(at, 0.032, min(0.2, r_ * 0.95)), 0.075)[1], lambda at, r_: (g.jar(at, 0.05, 0.13, R.choice([(0.8, 0.3, 0.1), (0.9, 0.7, 0.2), (0.5, 0.2, 0.4)])), 0.115)[1]]
            x = -0.70
            while x < 0.66:
                w = R.choice([0.35, 0.45, 0.5])
                g.fill(x, min(x + w, 0.70), 0.36, z, rm, R.choice(kinds), 0.2)
                x += w
        for i in range(9):
            box((-0.62 + i * 0.155, 0.08, 0.80), (0.11, 0.01, 0.13), g.lab("box", 24))
    do("goods_shelf", shelf_goods, (0, 0, 0.465), "front", 1.44, 0.93, 1.25)

    def panels(w, h, col, rows):
        def f():
            m = mat(col, 0.55, bump=0.1, scale=14)
            trim = mat((0.86, 0.80, 0.62), 0.6)
            box((0, 0.02, 0), (w, 0.02, h), m)
            for z0, z1, n in rows:
                for i in range(n):
                    x = -w / 2 + (i + 0.5) * w / n
                    ww = w / n - 0.07
                    for s in (-1, 1):
                        box((x + s * ww / 2, 0, z0), (0.02, 0.03, z1 - z0), trim)
                    for zz in (z0, z1 - 0.02):
                        box((x, 0, zz), (ww, 0.03, 0.02), trim)
            for i in range(int(h / 0.05)):
                box((0, 0.008, i * 0.05), (w, 0.012, 0.006), mat(tuple(c * 0.7 for c in col), 0.7))
        return f
    do("kiosk_front", panels(1.6, 1.6, (0.12, 0.40, 0.42), [(0.08, 0.78, 3), (0.92, 1.52, 1)]), (0, 0, 0.8), "front", 1.6, 1.6)
    do("kiosk_side", panels(1.0, 1.4, (0.12, 0.40, 0.42), [(0.08, 0.62, 2), (0.72, 1.32, 1)]), (0, 0, 0.7), "front", 1.0, 1.4)

    for i, (c, stripe) in enumerate([((0.90, 0.90, 0.88), None), ((0.20, 0.36, 0.58), (0.86, 0.86, 0.84)), ((0.62, 0.12, 0.13), None), ((0.16, 0.17, 0.20), None), ((0.30, 0.46, 0.34), (0.82, 0.78, 0.66)), ((0.84, 0.66, 0.30), None)]):
        def shirt():
            g.garment((0, 0, 0), 0.46, 0.70, c)
            for k in range(6):
                obj(g.ball(), (0, -0.118 - 0.005 * k, -0.16 - k * 0.095), mat((0.95, 0.94, 0.9), 0.3), scale=(0.007, 0.004, 0.007))
            box((0, -0.105, -0.76), (0.012, 0.012, 0.66), mat(tuple(v * 0.8 for v in c), 0.8))
            if stripe:
                for k in range(6):
                    box((0, -0.107 - 0.004 * k, -0.20 - k * 0.1), (0.36, 0.012, 0.028), mat(stripe, 0.85))
            for s in (-1, 1):
                box((s * 0.045, -0.095, -0.12), (0.09, 0.03, 0.035), mat(tuple(min(1, v * 1.1) for v in c), 0.8), (0, s * 0.5, 0))
        do("shirt_%d" % i, shirt, (0, 0, -0.41), "front", 0.56, 0.82)
    for i, c in enumerate([(0.17, 0.25, 0.42), (0.11, 0.12, 0.14), (0.60, 0.50, 0.34), (0.34, 0.45, 0.60)]):
        def trousers():
            m = mat(c, 0.9, bump=0.35, scale=90)
            for s in (-1, 1):
                obj(lathe("leg", [(0.72, 0), (0.80, 0.3), (0.95, 0.7), (1.0, 1.0)], 18), (s * 0.095, 0, -1.02), m, (0, s * -0.02, 0), (0.105, 0.06, 0.92))
                box((s * 0.095, -0.058, -1.0), (0.004, 0.006, 0.85), mat(tuple(v * 0.7 for v in c), 0.9))
            box((0, 0, -0.18), (0.38, 0.12, 0.16), m)
            box((0, -0.004, -0.06), (0.39, 0.125, 0.04), mat(tuple(v * 0.8 for v in c), 0.8))
            for s in (-1, 1):
                box((s * 0.11, -0.062, -0.13), (0.09, 0.004, 0.008), mat((0.72, 0.52, 0.24), 0.6), (0, s * 0.5, 0))
        do("trousers_%d" % i, trousers, (0, 0, -0.52), "front", 0.46, 1.06)

    def cart():
        # Our own pattern of stars and leaves in the carts' bright paints.
        box((0, 0.02, 0), (1.6, 0.02, 0.5), mat((0.10, 0.34, 0.24), 0.5, bump=0.1, scale=16))
        gold, red, cream = mat((0.90, 0.68, 0.18), 0.5), mat((0.74, 0.16, 0.12), 0.5), mat((0.92, 0.88, 0.74), 0.5)
        for z in (0.02, 0.44):
            box((0, 0, z), (1.6, 0.03, 0.035), gold)
        for i in range(5):
            x = -0.64 + i * 0.32
            for k in range(4):
                box((x, -0.002 * k, 0.17), (0.16, 0.012, 0.16), red if i % 2 else gold, (0, k * math.pi / 8, 0)) if k < 2 else None
            for k in range(2):
                box((x, -0.008, 0.205), (0.09, 0.012, 0.09), cream, (0, k * math.pi / 4, 0))
            obj(g.ball(), (x, -0.016, 0.25), red if i % 2 == 0 else gold, scale=(0.022, 0.006, 0.022))
        for i in range(4):
            x = -0.48 + i * 0.32
            for s in (-1, 1):
                obj(g.ball(), (x, 0, 0.25 + s * 0.065), cream, (0, 0, 0), (0.018, 0.008, 0.05))
                obj(g.ball(), (x + s * 0.035, 0, 0.25), gold, (0, 0, 0), (0.03, 0.008, 0.014))
    do("cart_panel", cart, (0, 0, 0.25), "front", 1.6, 0.5)

    def stall():
        cols = [(0.16, 0.42, 0.60), (0.18, 0.46, 0.64)]
        for i in range(12):
            box((-0.7 + (i + 0.5) * 1.4 / 12, R.uniform(-0.003, 0.003), 0), (1.4 / 12 - 0.004, 0.02, 0.7), mat(cols[i % 2], 0.7, bump=0.35, scale=10 + i))
        for z in (0.04, 0.60):
            box((0, -0.012, z), (1.4, 0.02, 0.06), mat((0.86, 0.82, 0.70), 0.7, bump=0.3, scale=12))
    do("stall_face", stall, (0, 0, 0.35), "front", 1.4, 0.7)

    def table(kind):
        def f():
            box((0, 0, -0.02), (1.3, 0.8, 0.02), mat((0.46, 0.12, 0.10) if kind == "books" else (0.16, 0.24, 0.40), 0.95, bump=0.4, scale=60))
            for i in range(6):
                for j in range(3):
                    at = (-0.52 + i * 0.205 + R.uniform(-0.012, 0.012), -0.25 + j * 0.25 + R.uniform(-0.01, 0.01), 0)
                    if kind == "books":
                        for k in range(1 + R.randrange(3)):
                            box((at[0], at[1], k * 0.02), (0.14, 0.2, 0.02), g.lab("book", 24) if R.random() < 0.5 else g.lab("box", 24), (0, 0, R.uniform(-0.06, 0.06)))
                    else:
                        for k in range(2):
                            g.folded((at[0], at[1], k * 0.045), 0.19, 0.22, 0.045)
        return f
    do("top_books", table("books"), (0, 0, 0), "down", 1.2, 0.76)
    do("top_clothes", table("clothes"), (0, 0, 0), "down", 1.2, 0.76)

    def glasses():
        obj(lathe("t", [(0, 0), (0.96, 0), (1, 0.1), (1, 0.0)], 40), (0, 0, -0.01), mat((0.78, 0.79, 0.80), 0.3, 0.5), scale=(0.29, 0.21, 0.1))
        for i in range(6):
            for j in range(4):
                x, y = -0.2 + i * 0.08 + 0.04 * (j % 2) * 0.6, -0.12 + j * 0.08
                if (x / 0.27) ** 2 + (y / 0.19) ** 2 > 0.8:
                    continue
                full = R.random() < 0.6
                obj(lathe("cup", [(0.8, 0), (1, 1), (0.86, 1), (0.8, 0.7), (0, 0.7)], 18), (x, y, 0), mat((0.45, 0.14, 0.03) if full else (0.82, 0.88, 0.88), 0.12), scale=(0.03, 0.03, 0.07))
    do("glasses", glasses, (0, 0, 0), "down", 0.6, 0.45)

    if only is None or "mat" in only:
        a = _load("mat")
        a[..., :3] *= 0.82
        _save("mat", a)

    def ac():
        shell = mat((0.80, 0.79, 0.74), 0.5, bump=0.08, scale=20)
        box((0, 0.02, 0), (0.84, 0.02, 0.62), shell)
        box((-0.10, 0.012, 0.05), (0.54, 0.01, 0.52), mat((0.06, 0.06, 0.07), 0.8))
        for k in range(5):
            a = k * 2 * math.pi / 5
            obj(g.ball(), (-0.10 + 0.12 * math.cos(a), 0.008, 0.31 + 0.12 * math.sin(a)), mat((0.30, 0.31, 0.33), 0.5), (0, -a + 0.4, 0), (0.12, 0.004, 0.05))
        for k in range(1, 9):
            r_ = 0.03 * k
            for j in range(28):
                a = 2 * math.pi * j / 28
                box((-0.10 + r_ * math.cos(a), -0.002, 0.31 + r_ * math.sin(a) - 0.002), (2 * math.pi * r_ / 28 * 1.05, 0.006, 0.0045), shell, (0, -a + math.pi / 2, 0))
        for k in range(4):
            box((-0.10, -0.002, 0.31 - 0.26), (0.008, 0.006, 0.52), shell, (0, 0, 0)) if k == 0 else None
        box((-0.10, -0.002, 0.306), (0.52, 0.006, 0.008), shell)
        for k in range(9):
            box((0.29, 0.004, 0.10 + k * 0.045), (0.17, 0.012, 0.016), shell)
        box((0.29, 0.0, 0.52), (0.13, 0.006, 0.045), mat((0.25, 0.38, 0.52), 0.5))
    do("ac_front", ac, (0, 0, 0.31), "front", 0.84, 0.62, 1.2)

    def tank():
        for k in range(16):
            box((0, 0.004 * (k % 4 == 0), k * 0.09), (4.2, 0.02 + 0.02 * (k % 4 == 0), 0.086), mat((0.84, 0.83, 0.79), 0.6, bump=0.1, scale=9))
    do("tank", tank, (0, 0, 0.7), "front", 4.2, 1.4)

    # Old paint and dust.
    if only is None or "wood_old" in only:
        painted("wood_old", "wood_blue", (0.16, 0.44, 0.52), 11, 0.55)
        painted("wood_old", "wood_red", (0.56, 0.15, 0.11), 23, 0.5)
        painted("wood_old", "wood_green", (0.18, 0.40, 0.24), 37, 0.6)
    for n, s, d, ru, low in (("bin_front", 3, 0.75, 0.8, 0.35), ("bin_side", 5, 0.75, 0.8, 0.35), ("bin_lid", 7, 0.5, 0.6, 0.0), ("kiosk_front", 9, 0.5, 0.25, 0.6), ("kiosk_side", 13, 0.5, 0.35, 0.5),
                             ("cart_panel", 17, 0.35, 0.2, 0.5), ("stall_face", 19, 0.5, 0.0, 0.4), ("clay", 27, 0.3, 0.0, 0.7), ("ac_front", 47, 0.55, 0.35, 0.3), ("tank", 53, 0.55, 0.0, 0.25), ("umbrella_a", 41, 0.3, 0.0, 0.2), ("umbrella_b", 43, 0.3, 0.0, 0.2)):
        if only is None or n in only:
            grime(n, s, d, ru, low, wet=0.0 if n.startswith("umbrella") else 0.22)
            if n == "kiosk_front":
                word(n, "كشك الواحة", (0.5, 0.235), 0.145, (246, 226, 150, 255))


# --- the light shapes (game axes: x right, y up, the street +z) --------------------------------------
UV = None       # make_wares.uv


def fl(n):
    return UV("flat_" + n, 0.5, 0.5)


def rect(n, u0=0.0, v0=0.0, u1=1.0, v1=1.0):
    return (*UV(n, u0, v0), *UV(n, u1, v1))


def rot(ax, a):
    c, s = math.cos(a), math.sin(a)
    return np.array({"x": [[1, 0, 0], [0, c, -s], [0, s, c]], "y": [[c, 0, s], [0, 1, 0], [-s, 0, c]], "z": [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[ax])


def put(m, o, at=(0, 0, 0), r=None, size=1.0):
    r = np.eye(3) if r is None else r
    at, size = np.asarray(at, float), np.asarray(size, float)
    m.add(o, lambda p: r @ (np.asarray(p) * size) + at)


def slab(m, lo, hi, uv, at=(0, 0, 0), r=None, **k):
    b = Mesh()
    b.new_group()
    b.box(lo, hi, uv, crease=0.9, **k)
    put(m, b, at, r)


def rod(m, a, b, rad, uv, seg=6, r1=None):
    """A bar from `a` to `b`."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    l = np.linalg.norm(d)
    d /= l
    t = np.cross(d, [0, 0, 1] if abs(d[2]) < 0.9 else [1, 0, 0])
    t /= np.linalg.norm(t)
    s = np.cross(d, t)
    r1 = rad if r1 is None else r1
    m.new_group()
    ring = [t * math.cos(2 * math.pi * i / seg) + s * math.sin(2 * math.pi * i / seg) for i in range(seg + 1)]
    pts = [[a + v * rad for v in ring], [b + v * r1 for v in ring]]
    m.grid(pts, [[uv] * (seg + 1)] * 2, tuple((a + b) / 2), mirror=False, crease=0.4 if seg > 4 else 0.9)


def turn(prof, uvf, seg=14, crease=0.5):
    """A turned shape about y; uvf(share round, k, angle, r, y)."""
    m = Mesh()
    m.new_group()
    pts, us = [], []
    for i in range(seg + 1):
        a = 2 * math.pi * i / seg
        pts.append([(r * math.cos(a), y, r * math.sin(a)) for r, y in prof])
        us.append([uvf(i / seg, k, a, r, y) for k, (r, y) in enumerate(prof)])
    for i in range(seg):
        for j in range(len(prof) - 1):
            m.quad(pts[i][j], pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j], us[i][j], us[i][j + 1], us[i + 1][j + 1], us[i + 1][j], crease=crease)
    return m


def plain(prof, col, seg=12, crease=0.5):
    c = fl(col)
    return turn(prof, lambda t, k, a, r, y: c, seg, crease)


def round_top(n, r, y, seg=14, w=None):
    """A flat round of picture `n` facing up."""
    w = w or r * 2
    return turn([(r, y), (0.0005, y)], lambda t, k, a, r_, y_: UV(n, 0.5 + math.cos(a) * r_ / w, 0.5 + math.sin(a) * r_ / w), seg)


def cloth(n, w, tall, half, deep=0.06, rows=6, cols=5):
    """A garment hung by its picture: `half(y)` its outline's half width, both faces, a little full."""
    m = Mesh()
    ys = np.linspace(0.03, tall - 0.01, rows)
    for s in (1, -1):
        m.new_group()
        pts, us = [], []
        for y in ys:
            e = half(y)
            pts.append([(t * e, -y, s * deep * math.sqrt(max(0, 1 - t * t)) * (0.7 + 0.4 * y)) for t in np.linspace(-1, 1, cols)])
            us.append([UV(n, 0.5 + t * e / w, y / tall) for t in np.linspace(-1, 1, cols)])
        m.grid(pts, us, ("dir", (0, 0, s)), mirror=False, crease=0.2)
    return m


def shirt(i):
    return cloth("shirt_%d" % i, 0.56, 0.82, lambda y: 0.11 if y < 0.08 else (0.265 if 0.12 < y < 0.60 else (0.21 if y < 0.12 else 0.185)), rows=7)


def trousers(i):
    """Waist and seat, then the two legs apart."""
    n, w, tall = "trousers_%d" % i, 0.46, 1.06
    m = Mesh()
    for x0, x1, ys in ((-0.19, 0.19, (0.03, 0.20, 0.36)), (-0.195, -0.008, (0.36, 0.7, 1.04)), (0.008, 0.195, (0.36, 0.7, 1.04))):
        for s in (1, -1):
            m.new_group()
            ts = np.linspace(-1, 1, 5 if ys[0] < 0.1 else 3)
            pts = [[((x0 + x1) / 2 + t * (x1 - x0) / 2 * (1 if y < 0.5 else 0.94 if y < 0.9 else 0.86), -y, s * (0.05 if y < 0.9 else 0.04) * math.sqrt(max(0, 1 - t * t))) for t in ts] for y in ys]
            m.grid(pts, [[UV(n, 0.5 + p[0] / w, -p[1] / tall) for p in row] for row in pts], ("dir", (0, 0, s)), mirror=False, crease=0.2)
    return m


def crate(f, back=False):
    import make_wares as mw
    return mw.m_crate(f)


def umbrella(m, tile, at, r=0.78, top=2.28, tilt=0.06):
    """The canvas, its flap, ribs and pole; `at` its foot."""
    n = 16
    b = Mesh()
    def u(t, k, a, r_, y):
        return UV(tile, 0.5 + 0.485 * math.cos(a) * r_ / r, 0.5 + 0.485 * math.sin(a) * r_ / r)
    prof = [(r, -0.30), (r * 0.66, -0.175), (r * 0.33, -0.07), (0.0005, 0.0)]
    top_ = turn(prof, u, n, 0.6)
    # (Pulled in between its ribs.)
    b.add(top_, lambda p: np.asarray(p) * np.array([1, 1, 1]) - np.array([0, 0.035 * math.hypot(p[0], p[2]) / r * (0.5 - 0.5 * math.cos(8 * math.atan2(p[2], p[0]))), 0]))
    under = Mesh()
    under.add(b, flip=True)
    b.add(under, lambda p: np.asarray(p) - np.array([0, 0.008, 0]))
    flap = turn([(r * 1.01, -0.38), (r, -0.30)], lambda t, k, a, r_, y: UV(tile, 0.5 + 0.485 * math.cos(a), 0.5 + 0.485 * math.sin(a)), n, 0.4)
    b.add(flap, lambda p: np.asarray(p) + np.array([0, 0.035 * abs(math.cos(8 * math.atan2(p[2], p[0]))) if p[1] < -0.33 else -0.035 * (0.5 - 0.5 * math.cos(8 * math.atan2(p[2], p[0]))), 0]))
    f2 = Mesh()
    f2.add(b_tail(b, len(flap.tris)), flip=True)
    b.add(f2, lambda p: np.asarray(p) * np.array([0.992, 1, 0.992]))
    for i in range(8):
        a = 2 * math.pi * i / 8
        rod(b, (0.02, -0.06, 0), (0.02, -0.06, 0.001), 0.001, fl("white")) if False else None
        rod(b, (0.03 * math.cos(a), -0.42, 0.03 * math.sin(a)), (r * 0.55 * math.cos(a), -0.155, r * 0.55 * math.sin(a)), 0.006, fl("white"), 3)
    rod(b, (0, -top, 0), (0, 0.05, 0), 0.02, fl("white"), 8)
    put(m, b, (at[0], top, at[2]), rot("x", tilt))
    put(m, plain([(0.19, 0), (0.19, 0.05), (0.06, 0.09), (0.05, 0.22), (0.02, 0.23)], "iron", 12), at)


def b_tail(b, n):
    """The last `n` triangles of `b`, as a mesh of their own."""
    t = Mesh()
    t.tris, t.uvs, t.parts, t.smooth, t.group = b.tris[-n:], b.uvs[-n:], b.parts[-n:], b.smooth[-n:], b.group[-n:]
    t._g = b._g
    return t


def wheel(rad, wide=0.05, spokes=14):
    """A spoked wheel lying in the x-y plane, its middle at 0."""
    m = Mesh()
    n = 20
    c = fl("rubber")
    m.new_group()
    tyre = [(rad - 0.045, -wide / 2), (rad - 0.008, -wide / 2), (rad, 0), (rad - 0.008, wide / 2), (rad - 0.045, wide / 2)]
    pts = [[(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n), z) for r, z in tyre] for i in range(n + 1)]
    # (Tyre and the inner side of its rim, each looking its own way.)
    for i in range(n):
        for j in range(4):
            a, b, d, e = pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]
            m.quad(a, b, d, e, c, c, c, c, crease=0.5)
    s = fl("steel")
    m.new_group()
    for i in range(n):
        a, b, d, e = pts[i][0], pts[i][4], pts[i + 1][4], pts[i + 1][0]
        m.quad(a, b, d, e, s, s, s, s, crease=0.5)
    for i in range(spokes):
        a = 2 * math.pi * i / spokes
        z = 0.035 * (1 if i % 2 else -1)
        rod(m, (0.03 * math.cos(a + 0.5), 0.03 * math.sin(a + 0.5), z), ((rad - 0.04) * math.cos(a), (rad - 0.04) * math.sin(a), 0), 0.0035, s, 3)
    put(m, plain([(0.0005, -0.055), (0.022, -0.055), (0.034, -0.03), (0.034, 0.03), (0.022, 0.055), (0.0005, 0.055)], "steel", 8), (0, 0, 0), rot("x", math.pi / 2))
    return m


def planks(m, lo, hi, tile, along="x", **k):
    """A board with its picture laid along it (a strip of the tile, one plank wide)."""
    v = 0.2 * (int(abs(lo[0] * 97 + lo[1] * 61 + hi[2] * 31)) % 5)
    slab(m, lo, hi, rect(tile, 0.0, v + 0.01, 1.0, v + 0.19), **k)


def fruit_stand(which):
    """Trestles, a shelf at the back and one before it, crates of three kinds on each, a lamp's post."""
    m = Mesh()
    kinds = [["orange", "tomato", "lemon", "mango", "cucumber", "apple"], ["pomegranate", "aubergine", "potato", "pepper", "onion", "date"], ["apple", "cucumber", "orange", "tomato", "mango", "aubergine"]][which]
    paint = ["wood_old", "wood_green", "wood_blue"][which]
    for x in (-0.74, 0.74):
        for z, h in ((-0.42, 0.78), (-0.02, 0.76), (0.33, 0.42)):
            slab(m, (x - 0.03, 0, z - 0.025), (x + 0.03, h, z + 0.025), rect(paint, 0, 0.21, 0.12, 0.39))
        slab(m, (x - 0.022, 0.30, -0.42), (x + 0.022, 0.36, 0.33), rect(paint, 0, 0.41, 0.7, 0.59))
    for k, z in enumerate((-0.40, -0.26, -0.12)):
        planks(m, (-0.8, 0.78, z), (0.8, 0.80, z + 0.13), paint)
    for k, z in enumerate((0.04, 0.18)):
        planks(m, (-0.8, 0.42, z), (0.8, 0.44, z + 0.13), paint)
    planks(m, (-0.78, 0.60, 0.005), (0.78, 0.74, 0.025), paint)
    planks(m, (-0.78, 0.26, 0.325), (0.78, 0.40, 0.345), paint)
    for i in range(3):
        x = -0.525 + i * 0.525
        put(m, crate(kinds[i]), (x, 0.815, -0.21), rot("x", 0.20))
        put(m, crate(kinds[3 + i]), (x, 0.455, 0.185), rot("x", 0.26))
    # Empty crates stacked under it.
    for k in range(3):
        slab(m, (-0.55, 0.01 + k * 0.17, -0.34), (-0.05, 0.17 + k * 0.17, -0.02), rect("crate_side"), r=rot("y", 0.03 * k))
    rod(m, (-0.76, 0, -0.43), (-0.76, 1.88, -0.43), 0.022, UV("wood_old", 0.3, 0.3), 6)
    rod(m, (-0.76, 1.86, -0.43), (-0.02, 1.88, -0.36), 0.014, UV("wood_old", 0.3, 0.3), 5)
    put(m, plain([(0.05, -0.10), (0.052, -0.06), (0.026, 0.0), (0.012, 0.03)], "white", 10), (-0.04, 1.85, -0.36))
    # A pair of scales on the lower crates' end.
    put(m, plain([(0.07, 0), (0.075, 0.02), (0.03, 0.05), (0.03, 0.11), (0.09, 0.12), (0.13, 0.15), (0.09, 0.13), (0.0005, 0.125)], "steel", 12), (0.62, 0.80, -0.36))
    return m


def vendor_table(which):
    m = Mesh()
    cl = ["oldred", "navy", "turquoise"][which]
    top = "top_books" if which == 0 else "top_clothes"
    # The table and its cloth, hanging in folds at the front and the ends.
    h = 0.74
    m.new_group()
    slab(m, (-0.60, h - 0.03, -0.36), (0.60, h, 0.36), fl(cl), skip=("+y",))
    b = Mesh()
    b.new_group()
    b.grid([[(x, h + 0.002, z) for z in (-0.36, 0.36)] for x in (-0.60, 0.60)], [[UV(top, u, v) for v in (0, 1)] for u in (0, 1)], ("dir", (0, 1, 0)), mirror=False)
    m.add(b)
    def fall(p0, p1, out, deep):
        n = 14
        p0, p1, out = np.asarray(p0, float), np.asarray(p1, float), np.asarray(out, float)
        g_ = Mesh()
        g_.new_group()
        rows = []
        for j, y in enumerate((h, h - 0.05, h - deep)):
            rows.append([p0 + (p1 - p0) * i / n + out * (0.004 + (0 if j == 0 else 0.012 * j * (1 + math.cos(i * 1.9)))) + np.array([0, y, 0]) for i in range(n + 1)])
        c = fl(cl)
        g_.grid(rows, [[c] * (n + 1)] * 3, ("dir", tuple(out)), mirror=False, crease=0.4)
        m.add(g_)
        k_ = Mesh()
        k_.add(g_, flip=True)
        m.add(k_, lambda p: np.asarray(p) - out * 0.004)
    fall((-0.60, 0, 0.36), (0.60, 0, 0.36), (0, 0, 1), 0.34)
    fall((0.60, 0, 0.36), (0.60, 0, -0.36), (1, 0, 0), 0.30)
    fall((-0.60, 0, -0.36), (-0.60, 0, 0.36), (-1, 0, 0), 0.30)
    for x in (-0.52, 0.52):
        for s in (-1, 1):
            rod(m, (x, 0, 0.30 * s), (x, h - 0.03, -0.30 * s), 0.011, fl("iron"), 5)
    # What stands up from it: stacks of folded clothes, or of books.
    r = np.random.default_rng(which + 4)
    for i in range(6):
        x, z = -0.47 + (i % 3) * 0.44 + r.uniform(-0.03, 0.03), -0.22 + (i // 3) * 0.30
        tall = r.uniform(0.08, 0.17)
        if which == 0:
            for k in range(int(tall / 0.035)):
                slab(m, (-0.075, k * 0.035, -0.105), (0.075, k * 0.035 + 0.033, 0.105), fl(["blue", "white", "oldred", "green", "cream", "navy", "orange"][int(r.integers(7))]), at=(x, h, z), r=rot("y", r.uniform(-0.2, 0.2)))
            slab(m, (-0.074, 0, -0.104), (0.074, 0.02, 0.104), rect("carton", 0.5, 0.2, 0.95, 0.8), at=(x, h + int(tall / 0.035) * 0.035, z), r=rot("y", r.uniform(-0.3, 0.3)))
        else:
            slab(m, (-0.13, 0, -0.11), (0.13, tall, 0.11), rect("cloth_" + "ab"[i % 2], 0.02, 1 - tall / 0.65, 0.49, 1.0), at=(x, h, z), r=rot("y", r.uniform(-0.12, 0.12)), skip=("-y", "+y"))
            slab(m, (-0.13, tall - 0.001, -0.11), (0.13, tall + 0.006, 0.11), fl(["wool_a", "wool_b", "wool_c", "wool_d", "navy", "white"][int(r.integers(6))]), at=(x, h, z), r=rot("y", r.uniform(-0.12, 0.12)), skip=("-y",))
    umbrella(m, "umbrella_a" if which != 1 else "umbrella_b", (0.02, 0, -0.10) if False else (0.0, 0, -0.06), 0.80, 2.27)
    # Boxes of more beside it, a stool behind.
    import make_wares as mw
    put(m, mw.m_cartons(), (0.74, 0, 0.12), rot("y", 0.4), 0.72)
    put(m, plain([(0.14, 0), (0.12, 0.38), (0.15, 0.40), (0.15, 0.42), (0.0005, 0.425)], ["blue", "red", "white"][which], 12), (-0.25, 0, -0.52) if which else (0.28, 0, -0.52))
    # A stand of scarves at one end.
    rod(m, (-0.78, 0, -0.10), (-0.78, 1.52, -0.10), 0.013, fl("steel"), 6)
    put(m, plain([(0.10, 0), (0.10, 0.03), (0.02, 0.05)], "iron", 10), (-0.78, 0, -0.10))
    rod(m, (-0.92, 1.50, -0.10), (-0.64, 1.50, -0.10), 0.008, fl("steel"), 5)
    for i, c in enumerate(["wool_a", "cream", "turquoise", "wool_b", "orange"]):
        slab(m, (-0.022, -0.42 - 0.05 * (i % 2), -0.02), (0.022, 0.01, 0.02), fl(c), at=(-0.89 + i * 0.055, 1.50, -0.10), taper=(0.8, 0.9))
    return m


def clothes_rack(which):
    m = Mesh()
    s = fl("steel")
    for x in (-0.76, 0.76):
        rod(m, (x, 0.03, 0), (x, 1.74, 0), 0.016, s, 7)
        rod(m, (x, 0.04, -0.26), (x, 0.04, 0.30), 0.014, s, 6)
        for z in (-0.25, 0.29):
            put(m, plain([(0.0005, 0), (0.03, 0.0), (0.03, 0.04), (0.0005, 0.045)], "rubber", 8), (x, 0, z))
    rod(m, (-0.80, 1.74, 0), (0.80, 1.74, 0), 0.016, s, 7)
    r = np.random.default_rng(which + 1)
    for i in range(11):
        x = -0.66 + i * 0.132
        o = shirt(int(r.integers(6))) if (i + which) % 3 else trousers(int(r.integers(4)))
        yaw = math.pi / 2 + r.uniform(-0.30, 0.30)
        put(m, o, (x, 1.70, 0.0), rot("y", yaw), (1, 1, 0.8))
        rod(m, (x, 1.70, 0), (x, 1.765, 0), 0.004, s, 3)
    # One shown to the street, one more behind it.
    put(m, shirt(1 + which), (0.36, 1.68, 0.17), rot("x", 0.05))
    put(m, trousers(which), (-0.40, 1.70, 0.17), rot("x", 0.05))
    slab(m, (-0.55, 0, -0.18), (-0.15, 0.30, 0.16), rect("carton"), r=rot("y", 0.1))
    slab(m, (0.05, 0, -0.18), (0.45, 0.26, 0.16), rect("cloth_b", 0, 0.55, 1, 1), r=rot("y", -0.08))
    return m


def bucket(c, h=0.28, r=0.15, n=3):
    m = Mesh()
    for k in range(n):
        y = k * 0.07
        a = y if k == 0 else y + h - 0.11
        prof = [(r * (0.74 if k == 0 else 0.86), a), (r * 0.98, y + h - 0.02), (r * 1.06, y + h - 0.02), (r * 1.05, y + h)]
        m.add(plain(prof + ([(r * 0.92, y + h), (r * 0.90, y + h - 0.05)] if k == n - 1 else []), c[k % len(c)], 12))
    y = (n - 1) * 0.07
    m.add(plain([(r * 0.90, y + h - 0.05), (r * 0.72, y + 0.03), (0.0005, y + 0.03)], c[(n - 1) % len(c)], 12))
    return m


def plastics(which):
    m = Mesh()
    import make_wares as mw
    sets = [["blue", "pink", "white"], ["red", "turquoise", "yellow"], ["yellow", "blue", "red"], ["green", "white", "orange"]]
    for i in range(4):
        put(m, bucket(sets[(i + which) % 4], n=3 + (i * 2 + which) % 3), (-0.42 + 0.30 * i, 0, -0.10 + 0.05 * (i % 2)))
    for i, c in enumerate(["green", "pink"] if which else ["red", "blue"]):
        put(m, mw.m_basins(c), (-0.36 + 0.52 * i, 0, 0.26), None, 0.92)
    # Jerrycans, a crate, a sheaf of brooms.
    for i, c in enumerate(["yellow", "blue"]):
        slab(m, (-0.09, 0, -0.07), (0.09, 0.30, 0.07), fl(c), at=(-0.60 + 0.02 * i, 0, 0.0 + i * 0.2), r=rot("y", 0.3 * i), taper=(0.92, 0.9))
        put(m, plain([(0.025, 0), (0.025, 0.03), (0.0005, 0.032)], "white", 8), (-0.64 + 0.02 * i, 0.30, 0.0 + i * 0.2))
    for i, c in enumerate(["cane", "red", "blue", "green"]):
        x = 0.36 + i * 0.055
        rod(m, (x, 0.13, 0.30 - 0.02 * i), (x - 0.06, 1.24, -0.16 - 0.02 * i), 0.011, fl("cane") if i % 2 == 0 else fl(c), 5)
        slab(m, (-0.13, 0, -0.025), (0.13, 0.12, 0.025), fl("cane") if i == 0 else fl(["cane", "yellow", "pink", "turquoise"][i]), at=(x, 0.01, 0.30 - 0.02 * i), r=rot("y", 0.1 * i), taper=(0.7, 0.8))
    return m


def chair(m, at, yaw):
    b = Mesh()
    w = UV("wood_old", 0.4, 0.5)
    for sx in (-1, 1):
        rod(b, (0.18 * sx, 0, 0.17), (0.17 * sx, 0.44, 0.16), 0.016, w, 5, 0.019)
        rod(b, (0.18 * sx, 0, -0.20), (0.165 * sx, 0.46, -0.16), 0.017, w, 5, 0.018)
        rod(b, (0.165 * sx, 0.46, -0.16), (0.17 * sx, 0.89, -0.24), 0.018, w, 5, 0.013)
        rod(b, (0.178 * sx, 0.20, 0.165), (0.172 * sx, 0.20, -0.18), 0.010, w, 4)
    for y, z in ((0.20, 0.165), (0.24, -0.182)):
        rod(b, (-0.175, y, z), (0.175, y, z), 0.010, w, 4)
    slab(b, (-0.205, 0.43, -0.19), (0.205, 0.455, 0.20), w, skip=("+y",))
    t = Mesh()
    t.new_group()
    t.grid([[(x, 0.457, z) for z in (-0.19, 0.20)] for x in (-0.205, 0.205)], [[UV("rope", u, v) for v in (0, 1)] for u in (0, 1)], ("dir", (0, 1, 0)), mirror=False)
    b.add(t)
    for y in (0.62, 0.72):
        rod(b, (-0.168, y, -0.196 - (y - 0.62) * 0.18), (0.168, y, -0.196 - (y - 0.62) * 0.18), 0.010, w, 4)
    slab(b, (-0.185, 0.80, -0.245), (0.185, 0.885, -0.222), rect("wood_old", 0, 0.21, 0.4, 0.39))
    put(m, b, at, rot("y", yaw))


def shisha(m, at):
    b = Mesh()
    b.add(plain([(0.075, 0), (0.085, 0.03), (0.10, 0.10), (0.075, 0.17), (0.03, 0.22), (0.032, 0.25)], "turquoise", 12))
    b.add(plain([(0.032, 0.25), (0.022, 0.28), (0.035, 0.33), (0.018, 0.40), (0.030, 0.48), (0.014, 0.56), (0.014, 0.66), (0.075, 0.68), (0.0005, 0.685)], "brass", 10))
    b.add(plain([(0.018, 0.68), (0.040, 0.72), (0.042, 0.75), (0.0005, 0.76)], "oldred", 10))
    p = [np.array(q) for q in ((0.03, 0.27, 0), (0.12, 0.34, 0.03), (0.21, 0.20, 0.08), (0.24, 0.05, 0.14), (0.30, 0.06, 0.24), (0.33, 0.30, 0.30), (0.30, 0.48, 0.30))]
    for a, c in zip(p, p[1:]):
        rod(b, a, c, 0.011, fl("oldred"), 5)
    rod(b, p[-1], p[-1] + np.array([-0.05, 0.16, 0]), 0.009, fl("cane"), 5)
    put(m, b, at)


def cafe():
    m = Mesh()
    for tx, chairs in ((-0.62, [(-0.98, -0.18, 1.35), (-0.55, -0.42, 0.1)]), (0.62, [(0.18, 0.02, 1.7), (0.62, -0.44, -0.1), (1.06, 0.06, -1.5)])):
        put(m, plain([(0.16, 0), (0.15, 0.03), (0.03, 0.06), (0.025, 0.40), (0.035, 0.62), (0.11, 0.69)], "iron", 10), (tx, 0, 0.08))
        put(m, plain([(0.30, 0.69), (0.31, 0.70), (0.30, 0.715)], "white", 18), (tx, 0, 0.08))
        put(m, round_top("marble", 0.30, 0.715, 18, 0.62), (tx, 0, 0.08))
        for i, (x, z) in enumerate(((-0.08, 0.06), (0.10, -0.05), (0.05, 0.13))):
            put(m, plain([(0.022, 0), (0.028, 0.055), (0.0245, 0.055), (0.0005, 0.05)], "tea", 9), (tx + x, 0.717, 0.08 + z))
        for x, z, a in chairs:
            chair(m, (x, 0, z), a)
    shisha(m, (-0.20, 0, 0.26))
    return m


def foul_cart():
    """The bean seller's cart: painted sides, two bicycle wheels, the copper pot, bowls and bread."""
    m = Mesh()
    w, d, y0, y1 = 0.80, 0.42, 0.74, 1.02
    for z in (d, -d):
        slab(m, (-w, y0, z - 0.012), (w, y1, z + 0.012), rect("cart_panel"))
    for x in (-w, w):
        slab(m, (x - 0.012, y0, -d), (x + 0.012, y1, d), rect("cart_panel", 0.0, 0, 0.52, 1))
    planks(m, (-w, y0 + 0.01, -d), (w, y0 + 0.035, d), "wood_old")
    for z in (d, -d):
        slab(m, (-w - 0.02, y1, z - 0.022), (w + 0.02, y1 + 0.022, z + 0.022), fl("yellow"))
    for x in (-w, w):
        slab(m, (x - 0.022, y1, -d), (x + 0.022, y1 + 0.022, d), fl("yellow"))
    for z in (-0.33, 0.33):
        slab(m, (-0.78, y0 - 0.06, z - 0.025), (0.86, y0, z + 0.025), rect("wood_old", 0, 0.41, 1, 0.59))
    for z in (0.36, -0.36):
        put(m, wheel(0.36), (-0.42, 0.36, z * 1.08))
    rod(m, (-0.42, 0.36, -0.36), (-0.42, 0.36, 0.36), 0.016, fl("iron"), 6)
    for z in (-0.30, 0.30):
        rod(m, (-0.42, 0.36, z), (-0.60, y0 - 0.04, z), 0.012, fl("iron"), 4)
        rod(m, (-0.42, 0.36, z), (-0.24, y0 - 0.04, z), 0.012, fl("iron"), 4)
        slab(m, (0.60, 0, z - 0.025), (0.65, y0, z + 0.025), rect("wood_old", 0, 0.01, 0.4, 0.19))
        rod(m, (0.80, y0 + 0.02, z), (0.86, y0 + 0.02, z), 0.017, fl("cane"), 6) if False else rod(m, (0.78, y0 + 0.06, z), (0.88, y0 + 0.10, z), 0.018, fl("cane"), 6)
    put(m, turn([(0.17, 0), (0.23, 0.05), (0.265, 0.16), (0.23, 0.29), (0.12, 0.38), (0.085, 0.42), (0.10, 0.46), (0.085, 0.47), (0.0005, 0.48)], lambda t, k, a, r, y: fl("copper"), 18, 0.4), (-0.40, y0 + 0.17, 0.02))
    put(m, plain([(0.19, 0), (0.19, 0.17)], "iron", 14), (-0.40, y0 + 0.03, 0.02))
    # Its counter: a board with bread, bowls, onions and jars.
    planks(m, (-0.02, y1 - 0.03, -0.38), (0.74, y1 - 0.005, 0.38), "wood_old")
    import make_wares as mw
    put(m, mw.m_bread(), (0.42, y1 - 0.005, -0.14), rot("y", 0.05), 0.80)
    for i in range(3):
        put(m, plain([(0.03, 0), (0.07, 0.045), (0.078, 0.048), (0.06, 0.035), (0.0005, 0.03)], ["cream", "oldred", "white"][i], 12), (0.12 + i * 0.19, y1, 0.22))
    for i, c in enumerate(["green", "tea", "yellow", "oldred"]):
        put(m, plain([(0.038, 0), (0.042, 0.10), (0.030, 0.13), (0.036, 0.13), (0.036, 0.155), (0.0005, 0.16)], c, 10), (0.08, y1, -0.30 + i * 0.105))
    rod(m, (-0.40, y0 + 0.52, 0.04), (-0.22, y0 + 0.68, 0.10), 0.008, fl("steel"), 4)
    return m


def tea_stall():
    m = Mesh()
    slab(m, (-0.62, 0, -0.40), (0.42, 0.52, 0.06), rect("stall_face"))
    planks(m, (-0.66, 0.52, -0.44), (0.46, 0.55, 0.10), "wood_red")
    t = Mesh()
    t.new_group()
    t.grid([[(x, 0.556, z) for z in (-0.33, 0.03)] for x in (-0.12, 0.36)], [[UV("glasses", u, v) for v in (0, 1)] for u in (0, 1)], ("dir", (0, 1, 0)), mirror=False)
    m.add(t) if False else None
    put(m, plain([(0.20, 0), (0.22, 0.014), (0.205, 0.014)], "steel", 16), (0.10, 0.55, -0.14))
    put(m, round_top("glasses", 0.205, 0.566, 16, 0.52), (0.10, 0, -0.14))
    for i in range(5):
        a = i * 1.3
        put(m, plain([(0.022, 0), (0.028, 0.07), (0.024, 0.07), (0.0005, 0.055)], "tea" if i % 2 else "white", 8), (0.10 + 0.12 * math.cos(a), 0.566, -0.14 + 0.12 * math.sin(a)))
    for i, c in enumerate(["cane", "tea", "white", "yellow"]):
        put(m, plain([(0.045, 0), (0.05, 0.01), (0.05, 0.12), (0.042, 0.14), (0.047, 0.14), (0.047, 0.17), (0.0005, 0.175)], c, 10), (-0.54 + i * 0.115, 0.55, -0.32))
    # The brazier and its kettle, a flask, a low stool to sit on.
    put(m, plain([(0.08, 0.0), (0.05, 0.06), (0.05, 0.16), (0.13, 0.22), (0.145, 0.27), (0.12, 0.27), (0.0005, 0.22)], "iron", 12), (-0.60, 0, 0.36))
    k = Mesh()
    k.add(plain([(0.09, 0), (0.11, 0.03), (0.10, 0.10), (0.055, 0.14), (0.03, 0.15), (0.012, 0.18), (0.0005, 0.182)], "steel", 14))
    rod(k, (0.09, 0.05, 0), (0.18, 0.14, 0), 0.016, fl("steel"), 6, 0.008)
    for a, b in (((-0.07, 0.10, 0), (-0.07, 0.21, 0)), ((-0.07, 0.21, 0), (0.05, 0.22, 0)), ((0.05, 0.22, 0), (0.06, 0.12, 0))):
        rod(k, a, b, 0.006, fl("iron"), 4)
    put(m, k, (-0.60, 0.27, 0.36), rot("y", 0.6))
    put(m, k, (-0.36, 0.55, -0.10), rot("y", 2.4), 0.8)
    put(m, plain([(0.05, 0), (0.052, 0.20), (0.03, 0.24), (0.035, 0.24), (0.035, 0.285), (0.0005, 0.29)], "turquoise", 12), (0.37, 0.55, -0.33))
    for at in ((0.10, 0, 0.40), (0.62, 0, -0.02)):
        for sx in (-1, 1):
            for sz in (-1, 1):
                rod(m, (at[0] + 0.12 * sx, 0, at[2] + 0.10 * sz), (at[0] + 0.105 * sx, 0.26, at[2] + 0.085 * sz), 0.014, UV("wood_old", 0.4, 0.5), 5)
        s = Mesh()
        s.new_group()
        slab(m, (-0.14, 0.255, -0.115), (0.14, 0.275, 0.115), UV("wood_old", 0.4, 0.5), at=at, skip=("+y",))
        s.grid([[(x, 0.277, z) for z in (-0.115, 0.115)] for x in (-0.14, 0.14)], [[UV("rope", u, v) for v in (0, 0.8)] for u in (0, 1)], ("dir", (0, 1, 0)), mirror=False)
        put(m, s, at)
    return m


def kiosk():
    """A painted street kiosk: counter, a lit opening full of made-up packs, its flap propped up."""
    m = Mesh()
    w, z0, z1 = 0.80, -0.45, 0.45
    y1, y2, y3 = 0.92, 1.72, 2.12
    # Front: under the opening, over it, its posts; the sides and back.
    slab(m, (-w, 0.06, z1 - 0.05), (w, y1, z1), rect("kiosk_front", 0, 0.48, 1, 1))
    slab(m, (-w, y2, z1 - 0.05), (w, y3, z1), rect("kiosk_front", 0, 0.035, 1, 0.44))
    c = UV("kiosk_side", 0.02, 0.55)
    for s in (-1, 1):
        x0, x1 = sorted((s * w, s * (w - 0.07)))
        slab(m, (x0, y1, z1 - 0.05), (x1, y2, z1), c)
        x0, x1 = sorted((s * w, s * (w - 0.03)))
        slab(m, (x0, 0.06, z0), (x1, y3, z1 - 0.05), rect("kiosk_side"))
    slab(m, (-w, 0.06, z0), (w, y3, z0 + 0.03), rect("kiosk_side"))
    slab(m, (-w - 0.03, 0, z0 - 0.03), (w + 0.03, 0.06, z1 + 0.03), fl("iron"))
    # Inside: shelves of goods set back, the ceiling, the sides.
    i_ = Mesh()
    i_.new_group()
    b = z1 - 0.34
    i_.grid([[(x, y, b) for y in (y1, y2)] for x in (-w + 0.07, w - 0.07)], [[UV("goods_shelf", u, v) for v in (1, 0)] for u in (0, 1)], ("dir", (0, 0, 1)), mirror=False)
    dark = fl("dark")
    i_.grid([[(x, y2, z) for z in (b, z1 - 0.05)] for x in (-w, w)], [[fl("cream")] * 2] * 2, ("dir", (0, -1, 0)), mirror=False)
    for s in (-1, 1):
        i_.new_group()
        x = s * (w - 0.07)
        i_.grid([[(x, y, z) for z in (b, z1 - 0.05)] for y in (y1, y2)], [[UV("goods_shelf", 0.02 + 0.2 * k, v) for k in (0, 1)] for v in (1, 0)], ("dir", (-s, 0, 0)), mirror=False)
    m.add(i_)
    slab(m, (-w - 0.02, y1 - 0.02, b), (w + 0.02, y1 + 0.02, z1 + 0.16), rect("wood_red", 0, 0.21, 1, 0.39))
    # On the counter: jars of sweets, stacks of packs.
    for k, cc in enumerate(["orange", "pink", "yellow"]):
        put(m, plain([(0.06, 0), (0.068, 0.02), (0.068, 0.13), (0.05, 0.15), (0.055, 0.15), (0.055, 0.18), (0.0005, 0.185)], cc, 12), (-0.62 + 0.16 * k, y1 + 0.02, z1 + 0.02))
    slab(m, (0.28, y1 + 0.02, z1 - 0.10), (0.66, y1 + 0.20, z1 + 0.08), rect("goods_shelf", 0.0, 0.50, 0.5, 0.74), skip=("-y",))
    # The flap, held up by two stays, a striped canvas on it; the roof with its lip.
    a = rot("x", 0.22)
    f = Mesh()
    f.new_group()
    slab(f, (-w, -0.012, 0.0), (w, 0.012, 0.52), rect("umbrella_b", 0.30, 0.30, 0.70, 0.70)) if False else slab(f, (-w, -0.012, 0.0), (w, 0.012, 0.52), UV("kiosk_side", 0.02, 0.35))
    for k in range(5):
        slab(f, (-w + 0.02 + k * 0.32 + 0.0, 0.012, 0.01), (-w + 0.16 + k * 0.32, 0.018, 0.51), fl("cream"))
    put(m, f, (0, y2 + 0.06, z1), a)
    for s in (-1, 1):
        rod(m, (s * (w - 0.04), y2 - 0.32, z1), (s * (w - 0.04), y2 - 0.03, z1 + 0.44), 0.009, fl("steel"), 5)
    slab(m, (-w - 0.05, y3, z0 - 0.05), (w + 0.05, y3 + 0.06, z1 + 0.07), UV("kiosk_side", 0.02, 0.45))
    slab(m, (-w + 0.06, y3 + 0.06, z0 + 0.06), (w - 0.06, y3 + 0.10, z1 - 0.05), fl("steel"))
    # Papers hung at its side.
    for k in range(4):
        slab(m, (-0.002, -0.30, -0.10), (0.004, 0, 0.10), rect("top_books", 0.06 + 0.17 * k, 0.05, 0.19 + 0.17 * k, 0.33), at=(w + 0.004, 1.62 - 0.36 * (k // 2), -0.18 + 0.27 * (k % 2)))
    return m


def wall(m, at, ux, uy, n, r, cut=2):
    """A flat wall in cut x cut pieces, its shade then falling off at its corners only."""
    at, ux, uy = (np.asarray(v, float) for v in (at, ux, uy))
    p = [[at + ux * (i / cut) + uy * (j / cut) for j in range(cut + 1)] for i in range(cut + 1)]
    u = [[(r[0] + (r[2] - r[0]) * i / cut, r[3] + (r[1] - r[3]) * j / cut) for j in range(cut + 1)] for i in range(cut + 1)]
    m.new_group()
    m.grid(p, u, ("dir", n), mirror=False)


def promenade_kiosk(which):
    """The Maghreb's square kiosk (2.6 m each way, 2.84 high): painted boards, a wide hatch full of goods under
    its flap, a flat roof out over it, a chest of ice cream and crates of bottles at its sides."""
    import make_wares as mw
    m = Mesh()
    h, y1, y2, y3 = 1.30, 0.94, 1.98, 2.70
    paint = ["wood_blue", "wood_red"][which]
    white = fl("cream")
    # Boards up to the sill, plaster over them, corner posts, a skirting of iron.
    for s in (-1, 1):
        x0, x1 = sorted((s * h, s * (h - 0.05)))
        wall(m, (s * h, 0.10, -h), (0, 0, 2 * h), (0, y1 - 0.10, 0), (s, 0, 0), rect(paint))
        wall(m, (s * h, y1, -h), (0, 0, 2 * h), (0, y3 - y1, 0), (s, 0, 0), (*white, *white))
        for z in (-h, h - 0.09):
            a, b = sorted((s * (h + 0.015), s * (h - 0.08)))
            slab(m, (a, 0.10, z - (0.015 if z < 0 else 0)), (b, y3, z + (0.105 if z > 0 else 0.09)), rect(paint, 0, 0, 0.1, 1))
    wall(m, (-h, 0.10, -h), (2 * h, 0, 0), (0, y1 - 0.10, 0), (0, 0, -1), rect(paint))
    wall(m, (-h, y1, -h), (2 * h, 0, 0), (0, y3 - y1, 0), (0, 0, -1), (*white, *white))
    slab(m, (-h - 0.03, 0, -h - 0.03), (h + 0.03, 0.10, h + 0.03), fl("iron"))
    wall(m, (-h, 0.10, h), (2 * h, 0, 0), (0, y1 - 0.10, 0), (0, 0, 1), rect(paint))
    wall(m, (-h, y2, h), (2 * h, 0, 0), (0, y3 - y2, 0), (0, 0, 1), rect("kiosk_front", 0, 0.035, 1, 0.44))
    for s in (-1, 1):
        x0, x1 = sorted((s * h, s * (h - 0.28)))
        slab(m, (x0, y1, h - 0.05), (x1, y2, h), white)
    w = h - 0.28
    i_ = Mesh()
    b = h - 0.42
    for q in range(2):
        i_.new_group()
        x0, x1 = (-w, 0.0) if q == 0 else (0.0, w)
        i_.grid([[(x, y, b) for y in (y1, y2)] for x in (x0, x1)], [[UV("goods_shelf", u if q == 0 else 1 - u, v) for v in (1, 0)] for u in (0, 1)], ("dir", (0, 0, 1)), mirror=False)
    i_.new_group()
    i_.grid([[(x, y2, z) for z in (b, h - 0.05)] for x in (-w, w)], [[fl("cream")] * 2] * 2, ("dir", (0, -1, 0)), mirror=False)
    for s in (-1, 1):
        i_.new_group()
        i_.grid([[(s * w, y, z) for z in (b, h - 0.05)] for y in (y1, y2)], [[UV("goods_shelf", 0.02 + 0.2 * k, v) for k in (0, 1)] for v in (1, 0)], ("dir", (-s, 0, 0)), mirror=False)
    m.add(i_)
    slab(m, (-w - 0.08, y1 - 0.03, b), (w + 0.08, y1 + 0.02, h + 0.24), UV("wood_old", 0.3, 0.5))
    for k, cc in enumerate(["orange", "pink", "yellow", "orange"]):
        put(m, plain([(0.06, 0), (0.068, 0.02), (0.068, 0.13), (0.05, 0.15), (0.055, 0.15), (0.055, 0.18), (0.0005, 0.185)], cc, 10), (-0.82 + 0.17 * k, y1 + 0.02, h + 0.10))
    slab(m, (0.30, y1 + 0.02, h - 0.06), (0.86, y1 + 0.22, h + 0.14), rect("goods_shelf", 0.0, 0.50, 0.5, 0.74), skip=("-y",))
    # The flap, striped; its stays; the roof slab with its lip.
    f = Mesh()
    f.new_group()
    slab(f, (-w - 0.06, -0.015, 0.0), (w + 0.06, 0.015, 0.74), rect(paint, 0, 0, 1, 0.6))
    for k in range(6):
        slab(f, (-w + k * 0.36, 0.015, 0.01), (-w + 0.16 + k * 0.36, 0.021, 0.73), white)
    put(m, f, (0, y2 + 0.08, h), rot("x", 0.20))
    for s in (-1, 1):
        rod(m, (s * (w - 0.02), y2 - 0.42, h), (s * (w - 0.02), y2 - 0.07, h + 0.62), 0.011, fl("steel"), 5)
    slab(m, (-1.65, y3, -1.65), (1.65, y3 + 0.14, 1.65), rect(paint, 0, 0, 1, 0.15))
    slab(m, (-1.62, y3 - 0.012, -1.62), (1.62, y3, 1.62), white)
    # Beside it: a chest freezer, crates of bottles and fruit.
    slab(m, (1.40, 0.04, -0.98), (2.10, 0.80, -0.38 + 0.62), fl("cream"))
    slab(m, (1.38, 0.80, -1.0), (2.12, 0.86, 0.26), fl("steel"))
    slab(m, (1.44, 0.30, 0.24), (2.06, 0.66, 0.246), rect("goods_shelf", 0.1, 0.02, 0.7, 0.24))
    put(m, mw.m_crate(["orange", "lemon"][which]), (-1.68, 0.02, 0.35), rot("y", 1.57))
    put(m, mw.m_crate(["apple", "mango"][which]), (-1.68, 0.21, 0.35), rot("y", 1.52))
    put(m, mw.m_cartons(), (-1.70, 0, -0.45), rot("y", 1.4), 0.9)
    return m


def bags(m, spots, seed):
    r = np.random.default_rng(seed)
    for x, z, s in spots:
        ph = r.uniform(0, 6.28, 4)
        yaw = r.uniform(0, 6.28)
        b = turn([(0.16, 0), (0.30, 0.03), (0.35, 0.14), (0.31, 0.27), (0.18, 0.37), (0.055, 0.42), (0.035, 0.45), (0.075, 0.50), (0.03, 0.49)],
                 lambda t, k, a, r_, y: UV("bag", abs((t * 2) % 2 - 1), 1 - min(1.0, y / 0.52)), 12, 0.3)
        def lump(p, ph=ph):
            a = math.atan2(p[2], p[0])
            k = 1 + (0.09 * math.sin(3 * a + ph[0]) + 0.07 * math.sin(5 * a + ph[1] + p[1] * 9)) * (1 if p[1] < 0.36 else 0.3)
            return np.array([p[0] * k, p[1] * (1 + 0.10 * math.sin(2 * a + ph[2]) * (p[1] > 0.02)), p[2] * k])
        o = Mesh()
        o.add(b, lump)
        put(m, o, (x, 0, z), rot("y", yaw) @ rot("z", r.uniform(-0.10, 0.10)), s)


def bin_():
    """The street's big wheeled container, one lid thrown back."""
    m = Mesh()
    w, d, y0, y1 = 0.66, 0.46, 0.14, 1.08
    f = Mesh()
    f.new_group()
    f.box((-w, y0, -d), (w, y1, d), rect("bin_front"), skip=("+y", "+x", "-x"), crease=0.9)
    f.box((-w, y0, -d), (w, y1, d), rect("bin_side"), skip=("+y", "-y", "+z", "-z"), crease=0.9)
    m.add(f, lambda p: np.array([p[0] * (0.93 if p[1] < 0.5 else 1.0), p[1], p[2] * (0.86 if p[1] < 0.5 else 1.0)]))
    c = UV("bin_lid", 0.5, 0.06)
    # The rim, the dark inside, bags showing at its mouth.
    for z in (-d - 0.02, d - 0.02):
        slab(m, (-w - 0.03, y1 - 0.02, z), (w + 0.03, y1 + 0.04, z + 0.04), c)
    for x in (-w - 0.03, w - 0.01):
        slab(m, (x, y1 - 0.02, -d), (x + 0.04, y1 + 0.04, d), c)
    slab(m, (-w + 0.01, y1 - 0.16, -d + 0.01), (w - 0.01, y1 - 0.15, d - 0.01), fl("dark"), skip=("-y", "+x", "-x", "+z", "-z"))
    bags(m, [], 0)
    o = Mesh()
    bags(o, [(0.28, 0.02, 0.85), (0.02, 0.10, 0.7)], 5)
    put(m, o, (0.12, y1 - 0.20, 0))
    # Two lids: one shut, one leaning back.
    l = Mesh()
    slab(l, (0, 0, 0), (w - 0.005, 0.03, 0.96), rect("bin_lid", 0, 0, 0.5, 1))
    put(m, l, (-w, y1 + 0.045, -d))
    put(m, l, (0.005, y1 + 0.045, -d), rot("x", -0.66))
    for s in (-1, 1):
        rod(m, (s * (w + 0.0), 0.86, -0.2), (s * (w + 0.09), 0.86, -0.2), 0.025, fl("iron"), 6)
        rod(m, (s * w * 0.8, y1 + 0.03, -d - 0.05), (s * w * 0.3, y1 + 0.03, -d - 0.05), 0.014, fl("iron"), 5)
        for z in (-0.32, 0.32):
            t = plain([(0.0005, -0.025), (0.055, -0.025), (0.065, -0.012), (0.065, 0.012), (0.055, 0.025), (0.0005, 0.025)], "rubber", 10)
            put(m, t, (s * 0.52, 0.066, z), rot("z", math.pi / 2))
            slab(m, (s * 0.52 - 0.035, 0.07, z - 0.02), (s * 0.52 + 0.035, 0.15, z + 0.02), fl("iron"))
    bags(m, [(0.82, 0.10, 0.62)], 9)
    return m


def trash(which):
    m = Mesh()
    bags(m, [[(-0.10, -0.10, 1.0), (0.42, -0.02, 0.92), (0.10, 0.26, 0.74)], [(-0.42, 0.0, 0.95), (0.05, -0.12, 1.02), (0.50, 0.08, 0.7)]][which], 20 + which)
    x = -0.60 if which == 0 else 0.58
    slab(m, (-0.17, 0, -0.14), (0.17, 0.27, 0.14), rect("carton"), at=(x, 0, 0.02), r=rot("y", 0.35))
    slab(m, (-0.13, 0, -0.11), (0.13, 0.03, 0.11), rect("carton", 0.05, 0.05, 0.6, 0.6), at=(x + (0.18 if which == 0 else -0.16), 0, 0.34), r=rot("y", -0.4))
    for k in range(5):
        a = k * 1.9 + which
        slab(m, (-0.035, 0, -0.03), (0.035, 0.012 + 0.02 * (k % 2), 0.03), fl(["white", "blue", "red", "cream", "green"][k]), at=(0.62 * math.cos(a), 0, 0.12 + 0.30 * math.sin(a)), r=rot("y", a))
    return m


def zeer(at, h=0.62, r=0.24):
    b = turn([(0.05, 0), (0.12, 0.05), (0.215, 0.20), (0.24, 0.34), (0.215, 0.47), (0.15, 0.56), (0.135, 0.585), (0.16, 0.615), (0.13, 0.62)], lambda t, k, a, r_, y: UV("clay", (t * 1.6) % 0.9999 if t < 0.62 else 1 - (t - 0.62) * 1.6, 1 - y / 0.64), 16, 0.4)
    return b


def zeer_stand():
    m = Mesh()
    c = fl("iron")
    for x in (-0.60, 0.60):
        for z in (-0.26, 0.26):
            rod(m, (x, 0, z), (x, 1.66 + (0.10 if z < 0 else 0), z), 0.018, c, 6)
    for y in (0.32, 0.62):
        for z in (-0.26, 0.26):
            rod(m, (-0.60, y, z), (0.60, y, z), 0.014, c, 5)
        for x in (-0.60, 0.0, 0.60):
            rod(m, (x, y, -0.26), (x, y, 0.26), 0.014, c, 5)
    for s in (-1, 1):
        put(m, zeer(0), (0.30 * s, 0.30, 0))
        # A cloth tied over its mouth, a cup on it.
        put(m, plain([(0.19, 0.54), (0.175, 0.60), (0.155, 0.645), (0.0005, 0.655)], "cream" if s < 0 else "blue", 14), (0.30 * s, 0.30, 0))
        put(m, plain([(0.028, 0), (0.036, 0.075), (0.032, 0.075), (0.0005, 0.02)], "steel", 9), (0.30 * s + 0.05, 0.955, 0.03))
    # The roof of ribbed sheet, sloped to the street.
    n = 24
    g_ = Mesh()
    g_.new_group()
    st = UV("bin_lid", 0.5, 0.06)
    cc = fl("steel")
    rows = [[(-0.72 + 1.44 * i / n, 0.012 * (1 if i % 2 else -1), z) for i in range(n + 1)] for z in (-0.44, 0.42)]
    g_.grid(rows, [[cc] * (n + 1)] * 2, ("dir", (0, 1, 0)), mirror=False, crease=0.9)
    u_ = Mesh()
    u_.add(g_, flip=True)
    g_.add(u_, lambda p: np.asarray(p) - np.array([0, 0.004, 0]))
    put(m, g_, (0, 1.74, 0), rot("x", 0.18))
    # A drip tray and a gourd below.
    planks(m, (-0.58, 0.02, -0.24), (0.58, 0.045, 0.24), "wood_old")
    put(m, plain([(0.09, 0), (0.12, 0.05), (0.13, 0.12), (0.12, 0.12), (0.0005, 0.03)], "copper", 12), (0.1, 0.045, 0.05))
    return m


def lantern(rad=0.075, h=0.26):
    m = Mesh()
    b = turn([(0.03, 0), (rad * 0.75, 0.02), (rad, 0.06), (rad * 0.92, h * 0.62), (rad * 1.12, h * 0.66)], lambda t, k, a, r, y: UV("lantern", (t * 3) % 1.0 if (t * 6) % 2 < 1 else 1 - (t * 3) % 1.0, 1 - (y / h) * 1.2 if y < h * 0.65 else 0.0), 6, 0.9)
    m.add(b)
    m.add(plain([(rad * 1.12, h * 0.66), (rad * 0.62, h * 0.78), (rad * 0.40, h * 0.80), (rad * 0.30, h * 0.92), (0.0005, h)], "brass", 6, 0.9))
    m.add(plain([(0.0005, -0.03), (0.03, 0)], "brass", 6, 0.9))
    return m


def lantern_shop():
    m = Mesh()
    for x in (-0.77, 0.77):
        slab(m, (x - 0.03, 0, -0.32), (x + 0.03, 2.26, -0.26), rect("wood_old", 0, 0.21, 1, 0.39))
        slab(m, (x - 0.03, 0, 0.20), (x + 0.03, 2.26, 0.26), rect("wood_old", 0, 0.41, 1, 0.59))
        slab(m, (x - 0.025, 2.20, -0.32), (x + 0.025, 2.27, 0.26), rect("wood_old", 0, 0.61, 1, 0.79))
    for z in (-0.29, 0.23):
        planks(m, (-0.81, 2.22, z - 0.03), (0.81, 2.29, z + 0.03), "wood_old")
    for k in range(3):
        planks(m, (-0.79, 0.78, -0.32 + k * 0.195), (0.79, 0.805, -0.14 + k * 0.195), "wood_old")
        planks(m, (-0.77, 0.20, -0.32 + k * 0.195), (0.77, 0.225, -0.14 + k * 0.195), "wood_old")
    planks(m, (-0.79, 0.64, 0.25), (0.79, 0.80, 0.27), "wood_red")
    def tray(r, at, tilt, yaw=0.0):
        b = plain([(r * 0.95, 0), (r, 0.025), (r * 0.97, 0.03), (r * 0.92, 0.012)], "brass", 20)
        b.add(round_top("tray", r * 0.93, 0.012, 20, r * 2.0))
        put(m, b, at, rot("y", yaw) @ rot("x", tilt))
    tray(0.26, (-0.42, 1.06, -0.20), 1.32)
    tray(0.20, (0.02, 1.00, -0.16), 1.28)
    tray(0.27, (0.44, 1.07, -0.20), 1.32)
    tray(0.15, (-0.14, 0.95, 0.02), 1.15)
    tray(0.16, (0.22, 0.96, 0.02), 1.15)
    import make_wares as mw
    for i, (x, z, k) in enumerate(((-0.62, 0.10, "copper"), (-0.40, 0.14, "brass"), (0.52, 0.12, "copper"), (0.68, 0.02, "brass"))):
        put(m, mw.m_pots(k), (x, 0.805, z), None, 0.62)
    for i, (x, k) in enumerate(((-0.52, "brass"), (-0.10, "copper"), (0.36, "brass"), (0.64, "copper"))):
        put(m, mw.m_pots(k), (x, 0.225, 0.02), None, 1.1)
    r = np.random.default_rng(2)
    for i in range(9):
        x, z = -0.66 + i * 0.165, (-0.20 if i % 2 else 0.12)
        drop = r.uniform(0.10, 0.42)
        s = r.uniform(0.8, 1.5)
        put(m, lantern(), (x, 2.22 - drop - 0.26 * s, z), rot("y", r.uniform(0, 6)), s)
        rod(m, (x, 2.22 - drop, z), (x, 2.24, z), 0.004, fl("brass"), 3)
    return m


def rakuba():
    """A shade of poles and woven mats, a rope bed under it, a water jar."""
    m = Mesh()
    w = UV("wood_old", 0.45, 0.45)
    posts = [(-1.08, -0.66, 2.05), (1.08, -0.66, 2.0), (-1.08, 0.66, 1.92), (1.08, 0.66, 1.88), (0.02, -0.68, 2.03)]
    for x, z, h in posts:
        rod(m, (x, 0, z), (x + 0.02 * (1 if x < 0 else -1), h, z * 0.97), 0.045, w, 7, 0.036)
        rod(m, (x, h - 0.02, z * 0.97), (x + 0.07, h + 0.10, z * 0.97), 0.02, w, 5)
    for a, b in (((-1.18, 2.06, -0.66), (1.18, 2.00, -0.66)), ((-1.18, 1.94, 0.66), (1.18, 1.89, 0.66))):
        rod(m, a, b, 0.032, w, 6)
    for i in range(8):
        x = -1.08 + i * 0.31
        rod(m, (x, 2.10 - 0.01 * i, -0.76), (x + 0.03, 1.97 - 0.01 * i, 0.80), 0.018, w, 5)
    # Two mats laid over, sagging, their edges uneven.
    for k, (x0, x1) in enumerate(((-1.22, 0.10), (-0.04, 1.20))):
        g_ = Mesh()
        g_.new_group()
        nx, nz = 7, 6
        pts, us = [], []
        for i in range(nx + 1):
            row, ur = [], []
            for j in range(nz + 1):
                u, v = i / nx, j / nz
                x, z = x0 + (x1 - x0) * u, -0.80 + 1.62 * v
                y = 2.145 - 0.05 * u * (1 if k == 0 else 1) - 0.135 * v + 0.018 * math.sin(i * 2.1 + j * 1.3 + k) + 0.012 * k - (0.03 if k else 0)
                row.append((x + 0.02 * math.sin(j * 2.3 + k), y, z + 0.03 * math.sin(i * 1.7 + k)))
                ur.append(UV("mat", u, v))
            pts.append(row)
            us.append(ur)
        g_.grid(pts, us, ("dir", (0, 1, 0)), mirror=False, crease=0.4)
        u_ = Mesh()
        u_.add(g_, flip=True)
        g_.add(u_, lambda p: np.asarray(p) - np.array([0, 0.015, 0]))
        m.add(g_)
    # The bed: turned legs, a frame, ropes, a folded sheet and a pillow.
    for x in (-0.86, 0.70):
        for z in (-0.40, 0.32):
            put(m, turn([(0.028, 0), (0.035, 0.10), (0.026, 0.16), (0.04, 0.30), (0.038, 0.46), (0.0005, 0.465)], lambda t, k, a, r, y: w, 8), (x, 0, z))
    for z in (-0.40, 0.32):
        rod(m, (-0.86, 0.40, z), (0.70, 0.40, z), 0.028, w, 6)
    for x in (-0.86, 0.70):
        rod(m, (x, 0.40, -0.40), (x, 0.40, 0.32), 0.028, w, 6)
    b = Mesh()
    b.new_group()
    for k in range(2):
        b.grid([[(x, 0.405 - 0.03 * (1 if 0.1 < u < 0.9 else 0), z) for z in (-0.39, 0.31)] for u, x in ((0.0, -0.85 + 0.775 * k), (1.0, -0.075 + 0.775 * k))], [[UV("rope", u, v) for v in (0, 1)] for u in (0, 1)], ("dir", (0, 1, 0)), mirror=False)
    m.add(b)
    slab(m, (0.36, 0.41, -0.32), (0.64, 0.52, 0.24), fl("cream"), taper=(0.7, 0.86))
    slab(m, (-0.80, 0.41, -0.30), (-0.42, 0.47, 0.22), rect("cloth_a", 0, 0.8, 0.5, 1))
    put(m, zeer(0), (-0.98, 0.10, 0.52) if False else (0.98, 0.0, 0.34), None, 0.95)
    put(m, plain([(0.12, 0.0), (0.13, 0.03), (0.0005, 0.03)], "iron", 10), (0.98, 0, 0.34))
    return m


def loft(m, secs, uv, seg=12, crease=0.5, caps=True):
    """A body along x: `secs` of (x, y middle, half height, half width, squareness 2 round .. 6 boxy)."""
    pts = []
    for x, y, h, w, q in secs:
        row = []
        for i in range(seg + 1):
            a = 2 * math.pi * i / seg
            c, s_ = math.cos(a), math.sin(a)
            k = (abs(c) ** q + abs(s_) ** q) ** (-1 / q)
            row.append((x, y + h * k * s_, w * k * c))
        pts.append(row)
    m.new_group()
    mid = np.mean([[s_[0], s_[1], 0] for s_ in secs], 0)
    b = Mesh()
    b.new_group()
    b.grid(pts, [[uv] * (seg + 1)] * len(pts), tuple(mid), mirror=False, crease=crease)
    if caps:
        for k, row in ((0, pts[0]), (-1, pts[-1])):
            c = (secs[k][0], secs[k][1], 0.0)
            for i in range(seg):
                q = [c, row[i], row[i + 1]]
                n = np.cross(np.subtract(q[1], q[0]), np.subtract(q[2], q[0]))
                if n[0] * (-1 if k == 0 else 1) < 0:
                    q = [q[0], q[2], q[1]]
                b.tri(*q, uv, uv, uv, crease=crease)
    m.add(b)


def road_wheel(m, at, rad=0.24, wide=0.10, hub="steel"):
    b = plain([(rad * 0.60, -wide * 0.34), (rad * 0.92, -wide / 2), (rad, -wide * 0.28), (rad, wide * 0.28), (rad * 0.92, wide / 2), (rad * 0.60, wide * 0.34)], "rubber", 16)
    for s in (1, -1):
        c = plain([(rad * 0.62, 0.0), (rad * 0.50, -0.012), (rad * 0.20, -0.008), (rad * 0.18, 0.02), (0.0005, 0.022)], hub, 12)
        d = Mesh()
        d.add(c, lambda p: np.array([p[0], p[1] + wide * 0.34, p[2]]))
        put(b, d, r=np.eye(3) if s > 0 else rot("x", math.pi))
    put(m, b, at, rot("x", math.pi / 2))


def scooter(which):
    """A delivery scooter, its front +x."""
    m = Mesh()
    c = fl(["red", "cream", "blue"][which])
    blk, st = fl("rubber"), fl("steel")
    road_wheel(m, (0.60, 0.235, 0), 0.235, 0.09)
    road_wheel(m, (-0.56, 0.235, 0), 0.235, 0.10)
    loft(m, [(-0.86, 0.60, 0.06, 0.06, 3), (-0.80, 0.58, 0.13, 0.12, 3), (-0.60, 0.55, 0.19, 0.17, 3), (-0.30, 0.52, 0.20, 0.17, 3), (-0.10, 0.46, 0.17, 0.12, 3), (-0.02, 0.38, 0.10, 0.10, 4)], c)
    loft(m, [(-0.78, 0.745, 0.025, 0.09, 3), (-0.66, 0.765, 0.045, 0.14, 3), (-0.34, 0.755, 0.050, 0.145, 3), (-0.10, 0.735, 0.045, 0.10, 3), (-0.05, 0.725, 0.02, 0.06, 3)], blk, 10)
    slab(m, (-0.08, 0.25, -0.15), (0.40, 0.29, 0.15), c)
    slab(m, (-0.04, 0.29, -0.12), (0.36, 0.296, 0.12), blk, skip=("-y",))
    # The shield before the legs, curved round them, both its sides.
    ys = [(0.27, 0.40, 0.13), (0.45, 0.42, 0.19), (0.68, 0.40, 0.20), (0.86, 0.34, 0.15), (0.93, 0.31, 0.09)]
    for d, o in ((0.0, 1), (-0.02, -1)):
        g_ = Mesh()
        g_.new_group()
        g_.grid([[(x + 0.07 * (1 - t * t) + d, y, t * w) for t in np.linspace(-1, 1, 7)] for y, x, w in ys], [[c] * 7] * 5, ("dir", (o, 0, 0)), mirror=False, crease=0.4)
        m.add(g_)
    loft(m, [(0.36, 0.42, 0.03, 0.05, 2), (0.45, 0.475, 0.045, 0.07, 3), (0.62, 0.50, 0.035, 0.075, 3), (0.80, 0.42, 0.03, 0.06, 3), (0.86, 0.34, 0.015, 0.04, 2)], c, 8)
    for s in (-1, 1):
        rod(m, (0.60, 0.235, 0.065 * s), (0.44, 0.62, 0.05 * s), 0.018, st, 6)
        rod(m, (0.30, 0.98, 0.06 * s), (0.22, 1.00, 0.28 * s), 0.013, st, 6)
        rod(m, (0.245, 0.995, 0.20 * s), (0.21, 1.002, 0.31 * s), 0.020, blk, 7)
        rod(m, (0.27, 1.0, 0.16 * s), (0.27, 1.12, 0.22 * s), 0.005, blk, 4)
        slab(m, (-0.006, -0.03, -0.045), (0.006, 0.035, 0.045), blk, at=(0.27, 1.13, 0.235 * s))
        put(m, plain([(0.0005, 0), (0.022, 0.004), (0.0005, 0.02)], "orange", 8), (0.40, 0.80, 0.15 * s), rot("z", -math.pi / 2))
    loft(m, [(0.24, 0.98, 0.05, 0.07, 3), (0.33, 0.985, 0.065, 0.085, 3), (0.39, 0.97, 0.05, 0.065, 2)], c, 10)
    put(m, plain([(0.052, 0), (0.045, 0.012), (0.0005, 0.02)], "white", 12), (0.385, 0.97, 0), rot("z", -math.pi / 2))
    loft(m, [(-0.62, 0.27, 0.045, 0.04, 2), (-0.90, 0.33, 0.05, 0.045, 2)], fl("iron"), 8)
    for i in range(1):
        slab(m, (-0.88, 0.60, -0.05), (-0.855, 0.66, 0.05), fl("red"))
        slab(m, (-0.90, 0.42, -0.09), (-0.89, 0.53, 0.09), fl("white"))
    # The box of a delivery round, its lid and a strap.
    bx = fl(["white", "oldred", "yellow"][which])
    slab(m, (-0.98, 0.80, -0.22), (-0.55, 1.10, 0.22), bx, taper=(1.04, 1.04))
    slab(m, (-0.995, 1.10, -0.235), (-0.535, 1.15, 0.235), fl("iron"))
    slab(m, (-0.80, 0.80, -0.226), (-0.74, 1.10, 0.226), fl("navy"), taper=(1.0, 1.04))
    rod(m, (-0.20, 0.26, 0.10), (-0.28, 0.01, 0.20), 0.011, blk, 5)
    return m


def raksha(which):
    """A three-wheeled cab, its front +x: painted sides, two benches, a canvas roof with a fringe."""
    m = Mesh()
    body = fl(["blue", "green"][which])
    trim = fl(["yellow", "orange"][which])
    blk, st = fl("rubber"), fl("steel")
    road_wheel(m, (0.92, 0.25, 0), 0.25, 0.11)
    for s in (-1, 1):
        road_wheel(m, (-0.68, 0.25, 0.50 * s), 0.25, 0.11)
    slab(m, (-1.12, 0.28, -0.58), (0.72, 0.34, 0.58), fl("iron"))
    # The cowl round the driver's knees, both sides of it; its mudguard, lamp and plate.
    for o in (1, -1):
        g_ = Mesh()
        g_.new_group()
        k = 0.0 if o > 0 else 0.025
        rows = []
        for y, f, w in ((0.30, 0.20, 0.60), (0.55, 0.30, 0.62), (0.80, 0.26, 0.60), (0.94, 0.16, 0.57)):
            rows.append([(0.66 + (f * math.sqrt(max(0.0, 1 - t ** 4))) - k, y, t * (w - k)) for t in np.linspace(-1, 1, 11)])
        g_.grid(rows, [[body] * 11] * 4, ("dir", (o, 0, 0)), mirror=False, crease=0.4)
        m.add(g_)
    loft(m, [(0.66, 0.44, 0.03, 0.06, 2), (0.78, 0.53, 0.04, 0.10, 3), (0.98, 0.54, 0.035, 0.10, 3), (1.16, 0.44, 0.03, 0.08, 3), (1.22, 0.34, 0.015, 0.05, 2)], trim, 9)
    put(m, plain([(0.085, 0), (0.09, 0.03), (0.075, 0.05), (0.0005, 0.06)], "white", 12), (0.92, 0.74, 0), rot("z", -math.pi / 2))
    for s in (-1, 1):
        put(m, plain([(0.03, 0), (0.026, 0.02), (0.0005, 0.025)], "orange", 8), (0.86, 0.80, 0.32 * s), rot("z", -math.pi / 2))
        # Low side panels in the carts' paint, the wheel arches under them, the trim along the top.
        z0, z1 = sorted((0.60 * s, 0.635 * s))
        slab(m, (-1.14, 0.40, z0), (-0.28, 0.80, z1), rect("cart_panel", 0.0, 0, 0.56, 1))
        slab(m, (-1.15, 0.80, z0 - 0.005), (-0.27, 0.83, z1 + 0.005), trim)
        slab(m, (-0.28, 0.34, z0), (0.66, 0.40, z1), body)
        # The roof's posts.
        for x0, y0, x1 in ((0.76, 0.93, 0.62), (-0.28, 0.40, -0.28), (-1.12, 0.80, -1.10)):
            rod(m, (x0, y0, 0.60 * s), (x1, 1.62, 0.60 * s), 0.017, st, 6)
        rod(m, (0.62, 1.60, 0.60 * s), (-1.10, 1.60, 0.60 * s), 0.014, st, 5)
        rod(m, (0.80, 0.92, 0.50 * s), (0.84, 1.10, 0.66 * s), 0.006, blk, 4)
        slab(m, (-0.006, -0.05, -0.06), (0.006, 0.05, 0.06), blk, at=(0.84, 1.12, 0.66 * s) if False else (0.84, 1.12, 0.60 * s))
        slab(m, (-1.185, 0.56, 0.50 * s - 0.05), (-1.17, 0.68, 0.50 * s + 0.05), fl("red"))
    slab(m, (-1.17, 0.34, -0.63), (-1.13, 0.86, 0.63), body)
    slab(m, (-1.185, 0.44, -0.18), (-1.17, 0.54, 0.18), fl("white"))
    slab(m, (-1.19, 0.28, -0.60), (-1.15, 0.34, 0.60), st)
    rod(m, (0.62, 1.58, -0.60), (0.62, 1.58, 0.60), 0.015, st, 5)
    # Benches: the driver's, the riders' and its back, piped along the edge.
    seat = fl(["navy", "oldred"][which])
    for lo, hi in (((0.06, 0.34, -0.26), (0.36, 0.60, 0.26)), ((-0.98, 0.34, -0.58), (-0.55, 0.58, 0.58))):
        slab(m, lo, hi, fl("iron"), skip=("-y",))
        loft(m, [(lo[0] - 0.02, hi[1] + 0.03, 0.03, abs(lo[2]) - 0.02, 6), (lo[0], hi[1] + 0.04, 0.05, abs(lo[2]), 6), (hi[0], hi[1] + 0.04, 0.05, abs(lo[2]), 6), (hi[0] + 0.03, hi[1] + 0.03, 0.03, abs(lo[2]) - 0.02, 6)], seat, 12)
    b = Mesh()
    loft(b, [(0, 0.24, 0.20, 0.54, 6), (0.03, 0.24, 0.24, 0.57, 6), (0.09, 0.24, 0.24, 0.57, 6), (0.12, 0.24, 0.20, 0.54, 6)], seat, 14)
    put(m, b, (-1.04, 0.62, 0), rot("z", 0.16))
    # The bars.
    rod(m, (0.70, 0.60, 0), (0.56, 1.00, 0), 0.022, blk, 6)
    for s in (-1, 1):
        rod(m, (0.56, 1.00, 0), (0.46, 1.03, 0.27 * s), 0.014, st, 6)
        rod(m, (0.485, 1.022, 0.20 * s), (0.45, 1.032, 0.31 * s), 0.021, blk, 7)
    # The roof: canvas over bows, its fringe hanging in points.
    nx, nz = 7, 6
    def top(u, v):
        x, t = -1.20 + 2.04 * u, 2 * v - 1
        return (x, 1.60 + 0.135 * (1 - t ** 4) * (0.80 + 0.20 * math.cos((u - 0.45) * 2.6)) + 0.012 * math.cos(u * 6 * math.pi), 0.655 * t)
    g_ = Mesh()
    g_.new_group()
    can = "umbrella_a" if which == 0 else "umbrella_b"
    g_.grid([[top(i / nx, j / nz) for j in range(nz + 1)] for i in range(nx + 1)], [[blk if which == 0 else fl("turquoise")] * (nz + 1)] * (nx + 1), ("dir", (0, 1, 0)), mirror=False, crease=0.3)
    u_ = Mesh()
    u_.add(g_, flip=True)
    g_.add(u_, lambda p: np.asarray(p) - np.array([0, 0.01, 0]))
    m.add(g_)
    n = 14
    for s in (-1, 1):
        for o in (1, -1):
            f = Mesh()
            f.new_group()
            z = s * (0.657 + 0.002 * o)
            for i in range(n):
                a, b_ = top(i / n, 0 if s < 0 else 1), top((i + 1) / n, 0 if s < 0 else 1)
                q = [(a[0], a[1], z), (b_[0], b_[1], z), ((a[0] + b_[0]) / 2, a[1] - 0.11, z)]
                if (np.cross(np.subtract(q[1], q[0]), np.subtract(q[2], q[0]))[2] > 0) != (s * o > 0):
                    q = [q[0], q[2], q[1]]
                cc = trim if i % 2 else fl("red")
                f.tri(*q, cc, cc, cc)
            m.add(f)
    return m


def dish():
    """A satellite dish on a roof, a metre across, its arm and its feet weighted with blocks."""
    m = Mesh()
    b = Mesh()
    prof = [(0.0005, 0.0), (0.18, 0.012), (0.34, 0.045), (0.50, 0.105)]
    face = turn(prof, lambda t, k, a, r, y: fl("cream"), 18, 0.3)
    b.add(face, flip=True)
    b.add(turn(prof, lambda t, k, a, r, y: fl("steel"), 18, 0.3), lambda p: np.asarray(p) - np.array([0, 0.006, 0]))
    b.add(turn([(0.50, 0.099), (0.512, 0.10), (0.512, 0.110), (0.50, 0.111)], lambda t, k, a, r, y: fl("steel"), 18, 0.5))
    for a in (0.5, 2.2, 4.0):
        rod(b, (0.44 * math.cos(a), 0.09, 0.44 * math.sin(a)), (0.03 * math.cos(a), 0.46, 0.03 * math.sin(a)), 0.008, fl("iron"), 4)
    put(b, plain([(0.0005, 0.42), (0.035, 0.42), (0.035, 0.52), (0.025, 0.55), (0.0005, 0.555)], "white", 8))
    slab(b, (-0.09, -0.12, -0.05), (0.09, -0.005, 0.05), fl("iron"))
    put(m, b, (0, 0.95, 0.03), rot("x", 0.85))
    rod(m, (0, 0.05, 0), (0, 0.98, 0), 0.028, fl("steel"), 7)
    for a in range(4):
        d = np.array([math.cos(a * math.pi / 2 + 0.785), 0, math.sin(a * math.pi / 2 + 0.785)])
        rod(m, (0, 0.05, 0), d * 0.46 + np.array([0, 0.05, 0]), 0.02, fl("steel"), 5)
        slab(m, (-0.10, 0, -0.07), (0.10, 0.11, 0.07), UV("clay", 0.3, 0.9), at=d * 0.42, r=rot("y", a * 1.3))
        if a % 2:
            rod(m, d * 0.34 + np.array([0, 0.06, 0]), (0, 0.55, 0), 0.014, fl("steel"), 4)
    return m


def roof_tank(blue):
    """A roof's water tank on its angle-iron stand, a ladder of ribs round it, its pipe down."""
    m = Mesh()
    r, h, y0 = (0.66, 1.30, 0.70) if not blue else (0.84, 1.02, 0.55)
    side = [(r * 0.96, 0), (r, 0.04)]
    for k in range(4):
        y = 0.04 + (h * 0.74) * (k + 1) / 4
        side += [(r, y - 0.05), (r * 0.965, y - 0.025), (r, y)]
    side += [(r * 0.97, h * 0.84), (r * 0.80, h * 0.93), (r * 0.36, h * 0.975), (r * 0.34, h * 1.0), (0.0005, h * 1.0)]
    uvf = (lambda t, k, a, r_, y: fl("blue")) if blue else (lambda t, k, a, r_, y: UV("tank", abs((t * 2) % 2 - 1) * 0.98 + 0.01, 1 - min(1.0, y / h)))
    put(m, turn(side, uvf, 20, 0.6), (0, y0, 0))
    put(m, plain([(r * 0.32, 0), (r * 0.36, 0.02), (r * 0.36, 0.07), (r * 0.30, 0.10), (0.0005, 0.105)], "navy" if blue else "blue", 14), (0, y0 + h * 0.99, 0))
    f = fl("iron")
    w = r * 0.86
    for sx in (-1, 1):
        for sz in (-1, 1):
            slab(m, (sx * w - 0.025, 0, sz * w - 0.025), (sx * w + 0.025, y0, sz * w + 0.025), f, skip=("+y", "-y"))
        for y in (y0 - 0.05, y0 * 0.35):
            slab(m, (sx * w - 0.02, y, -w), (sx * w + 0.02, y + 0.05, w), f)
            slab(m, (-w, y, sx * w - 0.02), (w, y + 0.05, sx * w + 0.02), f)
    for k in (-0.5, 0.0, 0.5):
        slab(m, (k * w - 0.03, y0 - 0.03, -w), (k * w + 0.03, y0, w), f)
    s = fl("white")
    for a, b in (((r * 0.99, y0 + 0.12, 0), (r * 1.18, y0 + 0.12, 0)), ((r * 1.18, y0 + 0.14, 0), (r * 1.18, 0.02, 0)), ((r * 1.18, 0.04, 0), (r * 1.18, 0.04, r))):
        rod(m, a, b, 0.022, s, 6)
    rod(m, (r * 1.06, y0 + 0.12, -0.04), (r * 1.06, y0 + 0.19, 0.05), 0.012, fl("red"), 4)
    return m


def window_ac():
    """An old window unit: its louvred sides, its back grille, the drip down the wall (street +z)."""
    m = Mesh()
    w, h, d = 0.33, 0.42, 0.44
    y = 0.16
    slab(m, (-w, y, 0.0), (w, y + h, d), UV("tank", 0.5, 0.45), skip=("-z", "+z"))
    slab(m, (-w, y, d - 0.01), (w, y + h, d), rect("ac_front", 0.02, 0.04, 0.72, 0.98), skip=("-z",))
    for s in (-1, 1):
        for k in range(5):
            x0, x1 = sorted((s * w, s * (w + 0.006)))
            slab(m, (x0, y + 0.08 + k * 0.05, 0.12), (x1, y + 0.10 + k * 0.05, d - 0.06), fl("iron"))
        rod(m, (s * w * 0.8, y, d * 0.86), (s * w * 0.8, 0.0, 0.02), 0.014, fl("iron"), 4)
        slab(m, (s * w * 0.8 - 0.02, y - 0.03, 0), (s * w * 0.8 + 0.02, y, d * 0.9), fl("iron"))
    slab(m, (-w - 0.03, y + h, 0), (w + 0.03, y + h + 0.015, d + 0.05), fl("steel"))
    return m


def ac_unit():
    """An outdoor unit on its two brackets, its pipes into the wall."""
    m = Mesh()
    w, h, d0, d1 = 0.42, 0.60, -0.12, 0.17
    y = 0.20
    slab(m, (-w, y, d0), (w, y + h, d1), UV("tank", 0.5, 0.45), skip=("+z",))
    slab(m, (-w, y, d1 - 0.01), (w, y + h, d1), rect("ac_front"), skip=("-z",))
    for s in (-1, 1):
        slab(m, (s * 0.30 - 0.02, y - 0.04, -0.20), (s * 0.30 + 0.02, y, d1 + 0.02), fl("iron"))
        rod(m, (s * 0.30, y - 0.02, d1 - 0.02), (s * 0.30, y - 0.20, -0.20), 0.013, fl("iron"), 4)
    p = [np.array(q) for q in ((w, y + 0.10, -0.02), (w + 0.07, y + 0.08, -0.04), (w + 0.08, y - 0.08, -0.12), (w + 0.05, y - 0.12, -0.22))]
    for a, b in zip(p, p[1:]):
        rod(m, a, b, 0.022, fl("cream"), 6)
    rod(m, (0.1, y - 0.0, 0.1), (0.1, y - 0.20, 0.08), 0.008, fl("cane"), 4)
    return m


def souq_stall(which):
    """A souq stall: four posts, a sagging cloth with a scalloped edge, a counter heaped with goods."""
    import make_wares as mw
    m = Mesh()
    paint = ["wood_red", "wood_blue"][which]
    for x in (-1.36, 1.36):
        for z, h in ((-0.80, 2.72), (0.80, 2.18)):
            rod(m, (x, 0, z), (x, h, z), 0.045, UV("wood_old", 0.4, 0.5), 7, 0.038)
            slab(m, (x - 0.09, 0, z - 0.09), (x + 0.09, 0.07, z + 0.09), UV("clay", 0.3, 0.9))
        rod(m, (x, 2.68, -0.84), (x, 2.13, 0.86), 0.03, UV("wood_old", 0.4, 0.5), 6)
    for z, y in ((-0.80, 2.70), (0.80, 2.16)):
        rod(m, (-1.46, y, z), (1.46, y, z), 0.032, UV("wood_old", 0.4, 0.5), 6)
    nx, nz = 14, 5
    tile = "awning" if which == 0 else "mat"
    pts, us = [], []
    for i in range(nx + 1):
        u = i / nx
        row, ur = [], []
        for j in range(nz + 1):
            v = j / nz
            row.append((-1.5 + 3.0 * u, 2.79 - 0.60 * v - 0.07 * math.sin(v * math.pi) * (0.6 + 0.4 * abs(math.sin(u * math.pi * 2))) + 0.01 * math.sin(i * 2.3), -0.93 + 1.88 * v))
            ur.append(UV(tile, u, v))
        pts.append(row)
        us.append(ur)
    top = Mesh()
    top.new_group()
    top.grid(pts, us, ("dir", (0, 1, 0)), mirror=False, crease=0.3)
    # Its edge hanging in scallops.
    e = Mesh()
    e.new_group()
    e.grid([[pts[i][-1], (pts[i][-1][0], pts[i][-1][1] - (0.12 if i % 2 else 0.24), pts[i][-1][2] + 0.02)] for i in range(nx + 1)], [[UV(tile, i / nx, 0.97), UV(tile, i / nx, 0.75)] for i in range(nx + 1)], ("dir", (0, 0, 1)), mirror=False, crease=0.3)
    top.add(e)
    under = Mesh()
    under.add(top, flip=True)
    top.add(under, lambda p: np.asarray(p) - np.array([0, 0.012, 0.004]))
    m.add(top)
    # The counter: boards, a shelf, the goods.
    slab(m, (-1.28, 0.02, 0.50), (1.28, 0.62, 0.54), rect(paint))
    for x in (-1.28, 1.24):
        slab(m, (x, 0.02, -0.56), (x + 0.04, 0.80, 0.54), rect(paint, 0, 0, 0.5, 1))
    for k in range(5):
        a, b = 0.86 - 0.055 * k, -0.56 + k * 0.22
        planks(m, (-1.30, a - 0.03, b), (1.30, a, b + 0.215), "wood_old")
    kinds = [["orange", "pomegranate", "lemon", "date"], ["mango", "apple", "cucumber", "onion"]][which]
    for i, f in enumerate(kinds):
        x = -0.98 + i * 0.52 + (0.12 if i > 1 else 0)
        put(m, mw.m_crate(f), (x, 0.72, 0.28), rot("x", 0.24))
    for i in range(3):
        put(m, mw.m_sack((i * 3 + which * 2) % 8), (-0.75 + i * 0.72, 0.80, -0.26), None, 0.62)
    put(m, mw.m_sack((5 + which) % 8), (-0.95, 0, 0.78), None, 0.86)
    put(m, mw.m_sack((1 + which) % 8), (-0.40, 0, 0.80), None, 0.80)
    put(m, mw.m_cartons(), (0.85, 0, 0.74), rot("y", 0.2), 0.8)
    for i in range(5):
        x = -1.0 + i * 0.5
        put(m, lantern(), (x, 1.98 - 0.08 * (i % 2), 0.72), None, 0.95)
        rod(m, (x, 2.22, 0.74), (x, 2.16, 0.74), 0.004, fl("brass"), 3)
    return m


def meshes():
    out = {}
    for i in range(3):
        out["fruit_stand_%d" % i] = fruit_stand(i)
        out["vendor_table_%d" % i] = vendor_table(i)
    for i in range(2):
        out["clothes_rack_%d" % i] = clothes_rack(i)
        out["plastics_%d" % i] = plastics(i)
        out["trash_%d" % i] = trash(i)
        out["raksha_%d" % i] = raksha(i)
    for i in range(3):
        out["scooter_%d" % i] = scooter(i)
        if i < 2:
            out["roof_tank_%d" % i] = roof_tank(i == 1)
            out["souq_stall_%d" % i] = souq_stall(i)
    out["dish"], out["window_ac"], out["ac_unit"] = dish(), window_ac(), ac_unit()
    out["promenade_kiosk_0"], out["promenade_kiosk_1"] = promenade_kiosk(0), promenade_kiosk(1)
    out["cafe"], out["foul_cart"], out["tea_stall"], out["kiosk"], out["bin"] = cafe(), foul_cart(), tea_stall(), kiosk(), bin_()
    out["zeer_stand"], out["lantern_shop"], out["rakuba"] = zeer_stand(), lantern_shop(), rakuba()
    return out
