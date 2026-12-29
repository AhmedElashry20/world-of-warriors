"""What stands about in a street besides its market: the cafe's tables and pipes, chairs, gas bottles, the water
jars of the sabil, bins, plants in oil tins, scooters, tuk-tuks, builders' heaps, what the broom left by the kerb."""

import math
import random

from kit import TAU, Shape, add, at, mix, mul, rgb, shade
from market import GALV, IRON, STEEL, board, bowl, crate, full_sack, garment, gas, hanging_bulb, wheel, wood


# ---- The cafe

def glass_of_tea(s, x, y, z, r, saucer=True):
    if saucer:
        s.of("metal", "#c8c8c4")
        with s.go(at(x, y, z)):
            s.lathe([(0, 0.0), (0.03, 0.0), (0.052, 0.009), (0.05, 0.011), (0.028, 0.004), (0, 0.004)], 14)
    s.of("glass", "#7a2a0c")
    with s.go(at(x, y + (0.005 if saucer else 0), z)):
        s.lathe([(0, 0), (0.021, 0), (0.024, 0.02), (0.02, 0.038), (0.026, 0.066)], 12, 50)
        s.disc(0.025, 0.06, True, 12)
        s.of("glass", "#d8dcd8")
        s.lathe([(0.0262, 0.06), (0.0272, 0.078), (0.0262, 0.078), (0.0252, 0.06)], 12)


def round_table(s, r, brass=True):
    """A low table with a brass tray, and what is on it."""
    if brass:
        s.of("wood", "#5a3c24")
        for i in range(6):
            a = TAU * i / 6
            s.beam((0.24 * math.cos(a), 0.0, 0.24 * math.sin(a)), (0.2 * math.cos(a), 0.54, 0.2 * math.sin(a)), 0.035, 0.035)
            b = TAU * (i + 1) / 6
            for y in (0.12, 0.48):
                s.beam((0.225 * math.cos(a), y, 0.225 * math.sin(a)), (0.225 * math.cos(b), y, 0.225 * math.sin(b)), 0.02, 0.04)
        s.of("brass", "#b98f48")
        with s.go(at(0, 0.54, 0)):
            s.lathe([(0, 0), (0.3, 0.0), (0.33, 0.012), (0.36, 0.034), (0.352, 0.036), (0.325, 0.018), (0.3, 0.008), (0.2, 0.007), (0.19, 0.01), (0.1, 0.008), (0, 0.01)], 30, 25)
        return 0.552
    s.of("metal", "#6a6c6a")
    s.lathe([(0, 0), (0.2, 0), (0.2, 0.02), (0.04, 0.05), (0.028, 0.08), (0.028, 0.66), (0.06, 0.69), (0, 0.69)], 16)
    s.of("stone", "#d8d4ca")
    with s.go(at(0, 0.69, 0)):
        s.lathe([(0, 0), (0.3, 0.0), (0.305, 0.005), (0.305, 0.022), (0.3, 0.027), (0, 0.027)], 28)
    return 0.717


def kettle(s, x, y, z, r, k=1.0, col="#3f6ea0"):
    with s.go(at(x, y, z, yaw=r.uniform(0, 360), scale=k)):
        s.of("enamel", col)
        s.lathe([(0, 0), (0.075, 0), (0.09, 0.02), (0.095, 0.07), (0.07, 0.12), (0.055, 0.13), (0.055, 0.14), (0.02, 0.155), (0.014, 0.17), (0.016, 0.18), (0, 0.185)], 18, 45)
        s.tube([(0.085, 0.05, 0), (0.13, 0.08, 0), (0.15, 0.14, 0)], [0.02, 0.013, 0.009], 8)
        s.of("metal", STEEL)
        s.tube([(-0.07, 0.11, 0), (-0.06, 0.2, 0), (0, 0.235, 0), (0.06, 0.2, 0), (0.07, 0.11, 0)], 0.005, 6)


def cafe_chair(s, r, col=None, seat="reed"):
    """The cafe's wooden chair with a plaited seat (its back to -z, it looks to +z)."""
    w = col or shade(rgb("#7a5230"), r.uniform(0.8, 1.15))
    s.of("wood", w)
    for x in (-0.19, 0.19):
        s.beam((x, 0, 0.18), (x * 0.96, 0.45, 0.17), 0.034, 0.034)
        s.beam((x, 0, -0.2), (x * 0.96, 0.45, -0.18), 0.034, 0.034)
        s.beam((x * 0.96, 0.45, -0.18), (x * 0.9, 0.9, -0.25), 0.032, 0.03)
        s.beam((x, 0.17, -0.19), (x, 0.17, 0.18), 0.018, 0.024)
        s.beam((x * 0.96, 0.43, -0.18), (x * 0.96, 0.43, 0.17), 0.028, 0.045)
    for y, z in ((0.24, 0.18), (0.43, 0.17), (0.43, -0.18)):
        s.beam((-0.18, y, z), (0.18, y, z), 0.024, 0.03 if y < 0.3 else 0.045)
    for y, z in ((0.86, -0.245), (0.72, -0.222), (0.6, -0.204)):
        s.beam((-0.175, y, z), (0.175, y, z), 0.016, 0.055 if y > 0.8 else 0.035)
    s.of(seat, "#b89a5c")
    s.box((0, 0.462, 0), (0.37, 0.02, 0.36), 0.008)
    return s


def shisha(s, r, hose=True):
    """A water pipe: its glass, brass stem, clay head with coals under a foil, and the hose."""
    glassy = r.choice(("#1f5a8a", "#1f7a4a", "#8a2a2a", "#c8a03a"))
    s.of("glass", glassy)
    s.lathe([(0, 0), (0.075, 0), (0.085, 0.015), (0.1, 0.06), (0.09, 0.11), (0.05, 0.17), (0.034, 0.22), (0.036, 0.26), (0.03, 0.262)], 20, 45)
    s.of("brass", "#b98f48")
    s.lathe([(0.04, 0.24), (0.042, 0.285), (0.03, 0.295), (0.02, 0.31), (0.034, 0.34), (0.034, 0.37), (0.016, 0.39), (0.014, 0.5), (0.026, 0.52), (0.026, 0.54), (0.014, 0.56), (0.013, 0.68), (0.022, 0.69), (0.02, 0.71), (0.012, 0.72), (0.012, 0.78)], 14, 40)
    with s.go(at(0, 0.755, 0)):
        s.lathe([(0.012, 0), (0.09, 0.006), (0.1, 0.018), (0.096, 0.02), (0.085, 0.01), (0.012, 0.004)], 20)
    s.of("clay", "#a8603a")
    with s.go(at(0, 0.775, 0)):
        s.lathe([(0.012, 0), (0.016, 0.02), (0.036, 0.045), (0.04, 0.07), (0.034, 0.072), (0, 0.068)], 16)
        s.of("ember", "#d8541c")
        for i in range(3):
            with s.go(at(0.016 * math.cos(i * 2.1), 0.08, 0.016 * math.sin(i * 2.1), yaw=i * 50)):
                s.box((0, 0, 0), (0.02, 0.014, 0.018), 0.004)
    if hose:
        s.of("carpet_plain", r.choice(("#8a1f2a", "#1f4a7a", "#2a6a3a")))
        pts = []
        for i in range(19):
            t = i / 18
            a = t * 4.6
            q = 0.05 + 0.16 * math.sin(math.pi * min(1, t * 1.05))
            y = 0.355 - 0.33 * math.sin(math.pi * 0.5 * min(1, t * 2.2)) + (0.62 * max(0, t - 0.6) / 0.4 if t > 0.6 else 0)
            pts.append((q * math.cos(a) + 0.03, max(0.014, y), q * math.sin(a) * 1.1))
        s.tube(pts, 0.0105, 7)
        s.of("wood", "#3a2416")
        e, f = pts[-1], pts[-2]
        s.tube([e, add(e, mul((e[0] - f[0], e[1] - f[1], e[2] - f[2]), 2.6))], [0.011, 0.006], 7)
    s.steam((0, 0.88, 0))
    return s


def cafe(k):
    """A table outside a cafe: chairs as people left them, tea, a pipe, dominoes or backgammon."""
    s = Shape("cafe_%d" % k, "wood")
    r = random.Random(2000 + k)
    brass = k % 3 != 1
    top = round_table(s, r, brass)
    n = 3 if k % 2 == 0 else 2
    paint = (None, rgb("#2f6a78"), rgb("#7a2f26"), None)[k % 4]
    for i in range(n):
        a = TAU * i / n + r.uniform(-0.3, 0.3) + (0.5 if n == 2 else 0)
        q = r.uniform(0.62, 0.78)
        with s.go(at(q * math.sin(a), 0, q * math.cos(a), yaw=math.degrees(a) + 180 + r.uniform(-25, 25))):
            cafe_chair(s, r, paint and shade(paint, r.uniform(0.85, 1.1)))
    if k in (0, 2):
        a = 1.15
        with s.go(at(0.62 * math.sin(a), 0, 0.62 * math.cos(a), yaw=r.uniform(0, 360))):
            shisha(s, r)
    for i in range(n):
        a = TAU * i / n + 0.35
        glass_of_tea(s, 0.2 * math.sin(a), top, 0.2 * math.cos(a), r)
    if brass:
        kettle(s, -0.03, top, 0.02, r, 0.85, "#2f6ea8" if k == 0 else "#a8322a")
        s.steam((0.05, top + 0.2, 0.0))
    else:
        # Backgammon, open.
        for sx in (-1, 1):
            with s.go(at(sx * 0.112, top + 0.002, 0)):
                s.of("wood", "#6a3f20")
                s.box((0, 0.006, 0), (0.22, 0.012, 0.32), 0.002)
                for q in (-1, 1):
                    s.box((q * 0.105, 0.02, 0), (0.01, 0.03, 0.32), 0.002)
                    s.box((0, 0.02, q * 0.155), (0.22, 0.03, 0.01), 0.002)
                for i in range(6):
                    for q in (-1, 1):
                        s.of("paint", "#2c1a10" if (i + (q > 0)) % 2 else "#d8b878")
                        x = (i - 2.5) * 0.033
                        s.face(*[s.corner(p, (0, 1, 0), (0, 0)) for p in ((x - 0.015, 0.0132, q * 0.148), (x + 0.015, 0.0132, q * 0.148), (x, 0.0132, q * 0.03))])
                for i in range(11):
                    s.of("paint", "#e8dcc0" if r.random() < 0.5 else "#1f1410")
                    with s.go(at((r.randrange(6) - 2.5) * 0.033, 0.0135, r.choice((-1, 1)) * r.uniform(0.05, 0.13))):
                        s.lathe([(0, 0), (0.0145, 0), (0.0145, 0.008), (0, 0.008)], 12)
    s.stop((0, top / 2, 0), (0.55, top, 0.55))
    return s


def dikka(k):
    """The long wooden bench before a coffee house, with its mat and cushions."""
    s = Shape("dikka_%d" % k, "wood")
    r = random.Random(2100 + k)
    w, d = 1.9, 0.62
    col = rgb("#6e4a2a") if k == 0 else rgb("#3f6a72")
    mat = "wood" if k == 0 else "paint"
    s.of(mat, col)
    for x in (-w / 2 + 0.05, 0.0, w / 2 - 0.05):
        for z in (-d / 2 + 0.05, d / 2 - 0.05):
            s.box((x, 0.21, z), (0.065, 0.42, 0.065), 0.006)
    for q in range(5):
        s.of(mat, shade(col, r.uniform(0.85, 1.1)))
        s.box((0, 0.43, -d / 2 + 0.06 + q * 0.125), (w, 0.03, 0.115), 0.004)
    s.of(mat, col)
    s.box((0, 0.36, d / 2 - 0.045), (w - 0.1, 0.1, 0.025), 0.004)
    for x in (-w / 2 + 0.03, w / 2 - 0.03):
        s.box((x, 0.6, -0.02), (0.045, 0.045, d), 0.012)
        for z in (-0.2, 0.0, 0.2):
            s.box((x, 0.51, z), (0.03, 0.16, 0.03), 0.006)
    # The back: turned spindles between two rails.
    s.box((0, 0.86, -d / 2 + 0.03), (w, 0.07, 0.04), 0.008)
    s.box((0, 0.56, -d / 2 + 0.03), (w, 0.04, 0.035), 0.006)
    for i in range(15):
        x = -w / 2 + 0.08 + (w - 0.16) * i / 14
        with s.go(at(x, 0.57, -d / 2 + 0.03)):
            s.lathe([(0.011, 0), (0.011, 0.04), (0.02, 0.06), (0.012, 0.09), (0.021, 0.13), (0.012, 0.17), (0.02, 0.2), (0.011, 0.22), (0.011, 0.26)], 8, 60)
    s.of("carpet_plain", "#8a3428" if k == 0 else "#b89858")
    s.sheet(lambda u, v: ((0.5 - u) * (w - 0.18), 0.452 + 0.004 * math.sin(u * 40), -d / 2 + 0.07 + v * (d - 0.09)), 12, 3, uv=lambda u, v: (u * w, v * d))
    s.sheet(lambda u, v: ((u - 0.5) * (w - 0.18), 0.452 - 0.13 * v, d / 2 - 0.02 + 0.008 * math.sin(u * 23) * v), 12, 2, True, uv=lambda u, v: (u * w, v * 0.13))
    for x in (-w / 2 + 0.26, w / 2 - 0.3):
        s.of("carpet_plain", "#c8a24a" if k == 0 else "#7a2a2a")
        with s.go(at(x, 0.61, -d / 2 + 0.17, pitch=-14, yaw=r.uniform(-9, 9))):
            pillow(s, 0.42, 0.32, 0.13)
    s.stop((0, 0.23, 0), (w, 0.46, d)).stop((0, 0.68, -d / 2 + 0.05), (w, 0.44, 0.1))
    return s


def pillow(s, w, h, t):
    def f(u, v, k):
        x, y = 2 * u - 1, 2 * v - 1
        g = ((1 - x ** 4) * (1 - y ** 4)) ** 0.5
        return (x * w / 2 * (1 - 0.06 * (1 - y * y)), y * h / 2 * (1 - 0.06 * (1 - x * x)), k * t / 2 * g)
    s.sheet(lambda u, v: f(u, v, 1), 8, 6, uv=lambda u, v: (u * w, v * h))
    s.sheet(lambda u, v: f(1 - u, v, -1), 8, 6, uv=lambda u, v: (u * w, v * h))


def plastic_chair(s, r, col=None):
    """The white monobloc chair of every pavement (its colour is the instance's when `col` is None)."""
    if col is None:
        s.of("plastic", (1, 1, 1), 1.0)
    else:
        s.of("plastic", col)

    def seat(u, v):
        x, z = (u - 0.5) * 0.42, 0.22 - v * 0.42
        return (x, 0.43 - 0.02 * math.sin(math.pi * u) * math.sin(math.pi * v) + (0.012 if v < 0.06 else 0) - (0.02 if v < 0.01 else 0), z)
    s.sheet(seat, 8, 8, thick=0.006)

    def back(u, v):
        q = (u - 0.5)
        return (q * (0.42 + 0.03 * math.sin(math.pi * v)), 0.43 + v * 0.42 - 0.05 * (2 * abs(q)) ** 2.5 * v, -0.2 - 0.1 * v + 0.07 * (2 * q) ** 2)
    # The back is slats between its frame.
    for i in range(5):
        a, b = 0.12 + i * 0.16, 0.12 + i * 0.16 + 0.105
        s.sheet(lambda u, v, a=a, b=b: back(1 - (a + (b - a) * u), 0.1 + 0.68 * v), 2, 6, thick=0.006)
    s.sheet(lambda u, v: back(1 - u, 0.76 + 0.24 * v), 10, 3, thick=0.007)
    s.sheet(lambda u, v: back(1 - u, 0.0 + 0.12 * v), 10, 2, thick=0.007)
    for sx in (-1, 1):
        for z0, z1 in ((0.2, 0.25), (-0.19, -0.27)):
            s.tube([(sx * 0.19, 0.42, z0), (sx * 0.235, 0.0, z1)], [0.022, 0.017], 6)
        s.sheet(lambda u, v, sx=sx: (sx * (0.2 + 0.055 * u), 0.63 + 0.02 * math.sin(math.pi * v), 0.2 - 0.42 * v), 2, 6, thick=0.008) if sx < 0 else \
            s.sheet(lambda u, v, sx=sx: (sx * (0.255 - 0.055 * u), 0.63 + 0.02 * math.sin(math.pi * v), 0.2 - 0.42 * v), 2, 6, thick=0.008)
        s.tube([(sx * 0.225, 0.63, 0.19), (sx * 0.215, 0.42, 0.2)], [0.018, 0.02], 6)
        s.tube([back(0.5 + sx * 0.5, t) for t in (0, 0.25, 0.5, 0.75, 0.96)], 0.012, 6)
    return s


def chairs(k):
    """Plastic chairs: 0 one alone, 1 two and a crate for a table with a radio, 2 a stack of them."""
    s = Shape("chairs_%d" % k, "wood")
    r = random.Random(2200 + k)
    if k == 0:
        plastic_chair(s, r)
        s.stop((0, 0.22, 0), (0.45, 0.45, 0.45))
    elif k == 1:
        for x, yaw in ((-0.62, 24), (0.62, -30)):
            with s.go(at(x, 0, -0.04, yaw=yaw)):
                plastic_chair(s, r)
        crate(s, (0, 0, 0.08), 0.44, 0.34, 0.44, r)
        s.of("wood", wood(r))
        s.box((0, 0.452, 0.08), (0.48, 0.018, 0.4), 0.003)
        glass_of_tea(s, -0.14, 0.461, 0.15, r)
        glass_of_tea(s, 0.15, 0.461, 0.13, r)
        radio(s, 0.0, 0.461, -0.01, r)
        s.stop((0, 0.24, 0.08), (0.48, 0.48, 0.4)).stop((-0.62, 0.22, -0.04), (0.45, 0.45, 0.45)).stop((0.62, 0.22, -0.04), (0.45, 0.45, 0.45))
    else:
        for i in range(6):
            with s.go(at(r.uniform(-0.01, 0.01), i * 0.095, i * 0.012, yaw=r.uniform(-2, 2))):
                plastic_chair(s, r)
        s.stop((0, 0.55, 0), (0.46, 1.1, 0.5))
    return s


def radio(s, x, y, z, r):
    with s.go(at(x, y, z, yaw=r.uniform(-15, 15))):
        s.of("plastic", "#3a2a20")
        s.box((0, 0.075, 0), (0.26, 0.15, 0.075), 0.01)
        s.of("sack", "#b0a078")
        s.box((-0.05, 0.082, 0.036), (0.13, 0.1, 0.006), 0.001)
        s.of("metal", "#c8c4b8")
        s.box((0.07, 0.11, 0.037), (0.09, 0.035, 0.005), 0.001)
        for q in (0.045, 0.095):
            with s.go(at(q, 0.05, 0.036, pitch=90)):
                s.lathe([(0, 0), (0.016, 0), (0.014, 0.012), (0, 0.012)], 12)
        s.tube([(0.11, 0.15, -0.02), (0.2, 0.42, -0.04)], 0.0018, 5)


# ---- Gas, water, bins, plants

def gases(k):
    s = Shape("gas_%d" % k, "metal")
    r = random.Random(2300 + k)
    for i, (x, z) in enumerate((((0, 0),), ((-0.17, 0), (0.17, 0.03)), ((-0.36, 0), (-0.02, -0.02), (0.32, 0.01), (-0.18, 0.3), (0.18, 0.31)))[k]):
        gas(s, (x, 0, z), r.choice(("#2f6fa0", "#3a7a5a", "#9a9a94", "#b05a2a")), r)
    s.stop(*(((0, 0.32, 0), (0.3, 0.64, 0.3)), ((0, 0.32, 0), (0.65, 0.64, 0.32)), ((0, 0.32, 0.14), (1.0, 0.64, 0.62)))[k])
    return s


def zeer(k):
    """Water for whoever passes: big clay jars in an iron or wooden stand, a tin cup on a chain."""
    s = Shape("zeer_%d" % k, "clay")
    r = random.Random(2400 + k)
    n = 2 + k
    w = n * 0.56
    s.of("metal" if k else "wood", "#4a5a5a" if k else "#6a4a2c")
    for x in (-w / 2, w / 2):
        for z in (-0.25, 0.25):
            s.box((x, 0.36 if z > 0 else 0.62, z), (0.045, 0.72 if z > 0 else 1.24, 0.045), 0.004)
    for z in (-0.25, 0.25):
        s.box((0, 0.7, z), (w, 0.045, 0.045), 0.004)
        s.box((0, 0.14, z), (w, 0.04, 0.04), 0.004)
    for i in range(n + 1):
        s.box((-w / 2 + w * i / n, 0.7, 0), (0.04, 0.045, 0.5), 0.004)
    s.box((0, 1.22, -0.1), (w + 0.1, 0.03, 0.42), 0.004)
    for i in range(n):
        x = -w / 2 + w * (i + 0.5) / n
        s.of("clay", shade(rgb("#b88a68"), r.uniform(0.85, 1.05)))
        with s.go(at(x, 0.24, 0)):
            s.lathe([(0, 0), (0.06, 0.01), (0.15, 0.12), (0.22, 0.32), (0.235, 0.48), (0.2, 0.62), (0.15, 0.7), (0.15, 0.73), (0.185, 0.75), (0.18, 0.765), (0.13, 0.74)], 22, 50)
        s.of("wood", "#8a6a42")
        with s.go(at(x, 1.0, 0)):
            s.lathe([(0, 0), (0.19, 0), (0.19, 0.018), (0, 0.02)], 18)
        s.of("metal", "#c0c2be")
        with s.go(at(x + 0.05, 1.018, 0.03)):
            s.lathe([(0, 0), (0.036, 0), (0.04, 0.09), (0.038, 0.09), (0.034, 0.006), (0, 0.006)], 12)
    s.of("mud", "#5c5348")
    s.disc(0.55, 0.004, True, 16)
    s.stop((0, 0.62, 0), (w, 1.24, 0.52))
    return s


def dumpster(k):
    """A steel bin on wheels, full: bags and cartons on it and round it."""
    s = Shape("dumpster_%d" % k, "metal")
    r = random.Random(2500 + k)
    w, d, h = 1.36, 1.0, 1.15
    s.of("paint", (1, 1, 1), 1.0)

    def ring(q, y, e=0.0):
        a, b = w / 2 * q + e, d / 2 * q + e
        return [(-a, y, b), (a, y, b), (a, y, -b), (-a, y, -b)]
    lo, hi, il, ih = ring(0.82, 0.18), ring(1.0, h), ring(0.8, 0.22, -0.01), ring(1.0, h, -0.025)
    for i in range(4):
        j = (i + 1) % 4
        s.quad(lo[i], lo[j], hi[j], hi[i])
        s.quad(ih[i], ih[j], il[j], il[i])
        # Pressed ribs.
        for t in (0.28, 0.72):
            a, b = mix(lo[i], lo[j], t), mix(hi[i], hi[j], t)
            s.beam(add(a, (0, 0.06, 0)), add(b, (0, -0.1, 0)), 0.09, 0.03, 0.008)
        s.beam(add(hi[i], (0, 0, 0)), add(hi[j], (0, 0, 0)), 0.07, 0.05, 0.01)
    s.box((0, 0.17, 0), (w * 0.82, 0.03, d * 0.82), 0.004)
    s.of("metal", IRON)
    for x in (-w / 2 - 0.05, w / 2 + 0.05):
        s.pole((x, h - 0.12, -0.2), (x, h - 0.12, 0.2), 0.022, 8)
    for x in (-0.42, 0.42):
        for z in (-0.3, 0.3):
            s.of("rubber", "#262422")
            with s.go(at(x, 0.085, z).then(at(0, 0, 0, roll=90))):
                s.lathe([(0, -0.025), (0.07, -0.025), (0.085, -0.012), (0.085, 0.012), (0.07, 0.025), (0, 0.025)], 14)
            s.of("metal", IRON)
            s.box((x, 0.14, z), (0.09, 0.05, 0.09), 0.004)
    for i in range(9):
        bag(s, (r.uniform(-0.45, 0.45), h - 0.16 + r.uniform(0, 0.2), r.uniform(-0.3, 0.3)), r.uniform(0.2, 0.3), r)
    for x, z in ((0.95, 0.3), (0.88, -0.2), (-0.9, 0.35)):
        bag(s, (x, 0.0, z), r.uniform(0.24, 0.32), r)
    carton(s, (0.12, h + 0.1, 0.1), 0.5, 0.3, 0.36, r, 20, 14)
    carton(s, (-0.95, 0.0, -0.2), 0.42, 0.34, 0.36, r, 12)
    s.stop((0, h / 2, 0), (w, h, d))
    return s


def bag(s, c, q, r, col=None):
    """A tied rubbish bag, slumped."""
    s.of("bag", col or r.choice(("#17181a", "#1b1c1f", "#141517", "#24405a", "#c8c8c2")))
    ph = [r.uniform(0, 9) for _ in range(6)]

    def f(u, v):
        a, b = TAU * u, math.pi * v
        y = -math.cos(b)
        w = math.sin(b) ** 0.7
        k = 1 + 0.09 * math.sin(3 * a + ph[0]) * w + 0.05 * math.sin(7 * a + ph[1] + 3 * v) + 0.03 * math.sin(13 * a + ph[2] + 9 * v)
        yy = max(-0.62, y) * 0.72 + 0.45
        if v > 0.86:
            t = (v - 0.86) / 0.14
            w, yy = w * (1 - t) + 0.12 * t, yy + 0.35 * t * t
        return (q * k * w * math.cos(a), q * yy * (1 + 0.05 * math.sin(2 * a + ph[3])), -q * k * w * math.sin(a))
    with s.go(at(*c, yaw=r.uniform(0, 360), roll=r.uniform(-9, 9))):
        s.sheet(f, 22, 14, uv=lambda u, v: (u * q * 5, v * q * 3))


def carton(s, c, w, h, d, r, yaw=0.0, roll=0.0, open_=True):
    s.of("carton", shade(rgb("#a8845a"), r.uniform(0.85, 1.12)))
    with s.go(at(*c, yaw=yaw, roll=roll)):
        s.box((0, h / 2, 0), (w, h, d), 0.003, skip="Y" if open_ else "")
        if open_:
            q = 0.004
            for a, b in (((-1, 1), (1, 1)), ((1, 1), (1, -1)), ((1, -1), (-1, -1)), ((-1, -1), (-1, 1))):
                a, b = (a[0] * (w / 2 - q), a[1] * (d / 2 - q)), (b[0] * (w / 2 - q), b[1] * (d / 2 - q))
                s.quad((a[0], h, a[1]), (b[0], h, b[1]), (b[0], 0, b[1]), (a[0], 0, a[1]), ((-(a[0] + b[0])), 0, -(a[1] + b[1])))
            for sx in (-1, 1):
                with s.go(at(sx * w / 2, h, 0, roll=-sx * r.uniform(15, 70))):
                    s.box((sx * w * 0.23, 0, 0), (w * 0.46, 0.004, d), 0.0)
            for sz in (-1, 1):
                with s.go(at(0, h, sz * d / 2, pitch=sz * r.uniform(15, 70))):
                    s.box((0, 0, sz * d * 0.2), (w, 0.004, d * 0.4), 0.0)
            s.of("carton", "#5a452e")
            s.box((0, h * 0.35, 0), (w - 0.01, 0.004, d - 0.01), 0.0)
        s.of("paint", "#b8a070")
        s.box((0, h / 2, 0), (0.055, h + 0.002, d + 0.002), 0.0, skip="Y" if open_ else "")


def cartons(k):
    s = Shape("cartons_%d" % k, "cloth")
    r = random.Random(2600 + k)
    if k == 0:
        carton(s, (-0.3, 0, 0), 0.55, 0.42, 0.42, r, 4, open_=False)
        carton(s, (0.32, 0, 0.02), 0.5, 0.36, 0.4, r, -9)
        carton(s, (-0.27, 0.42, -0.01), 0.46, 0.34, 0.36, r, 13)
        s.stop((-0.3, 0.36, 0), (0.55, 0.72, 0.42)).stop((0.32, 0.18, 0), (0.5, 0.36, 0.4))
    else:
        for i in range(5):
            s.of("carton", shade(rgb("#a8845a"), r.uniform(0.85, 1.1)))
            with s.go(at(r.uniform(-0.05, 0.05), 0.02 + i * 0.012, r.uniform(-0.05, 0.05), yaw=r.uniform(-20, 20))):
                s.box((0, 0, 0), (1.0, 0.008, 0.7), 0.0)
        carton(s, (0.2, 0.075, 0), 0.42, 0.3, 0.34, r, 30)
    return s


def tin(s, c, r, h=0.24, q=0.115, square=True):
    """An olive-oil tin that holds a plant now."""
    from sheets import PAPERS
    s.of("tin", shade(rgb(r.choice(("#c8a83a", "#3a7a4a", "#b04a3a", "#c8c4b8", "#2f5f8a"))), r.uniform(0.8, 1.1)))
    if square:
        with s.go(at(*c, yaw=r.uniform(-12, 12))):
            s.box((0, h / 2, 0), (q * 2, h, q * 1.6), 0.006, skip="Y")
            board(s, (0, h * 0.5, q * 0.8 + 0.001), q * 1.7, h * 0.72, PAPERS[r.randrange(8)])
            s.of("mud", "#4a3a2a")
            s.box((0, h - 0.03, 0), (q * 1.9, 0.004, q * 1.5), 0.0)
    else:
        with s.go(at(*c)):
            s.lathe([(0, 0), (q, 0), (q, 0.01), (q * 0.985, 0.015), (q * 0.985, h * 0.5), (q, h * 0.5 + 0.008), (q * 0.985, h * 0.5 + 0.016), (q * 0.985, h - 0.01), (q, h), (q * 0.95, h), (q * 0.95, h - 0.03), (0, h - 0.03)], 18)
    return h - 0.03


def bush(s, c, tall, wide, n, r, col="#4f7a34", leaf=(0.05, 0.1), droop=0.5):
    """A plant of plain leaves on thin stems."""
    for _ in range(n):
        a = r.uniform(0, TAU)
        t = r.uniform(0.12, 1.0) ** 0.8
        q = wide * r.uniform(0.15, 1.0) * (0.4 + 0.6 * t)
        tip = (c[0] + q * math.cos(a), c[1] + tall * t, c[2] + q * math.sin(a))
        lw, ll = leaf[0] * r.uniform(0.7, 1.2), leaf[1] * r.uniform(0.7, 1.3)
        s.of("leaf", shade(rgb(col), r.uniform(0.55, 0.8) + 0.45 * t))
        with s.go(at(*tip, yaw=math.degrees(-a) + 90 + r.uniform(-50, 50), pitch=r.uniform(-15, 60) * droop, roll=r.uniform(-35, 35))):
            s.sheet(lambda u, v: ((u - 0.5) * lw * 2 * math.sin(math.pi * (0.08 + 0.92 * v)) ** 0.8, -0.35 * ll * v * v + 0.18 * lw * abs(2 * u - 1), ll * v), 2, 2, sway=lambda u, v: 0.08 + 0.12 * v)
    s.of("bark", "#6a5a3c")
    for _ in range(max(2, n // 14)):
        a, q = r.uniform(0, TAU), wide * r.uniform(0.2, 0.6)
        s.tube([c, (c[0] + q * 0.4 * math.cos(a), c[1] + tall * 0.5, c[2] + q * 0.4 * math.sin(a)), (c[0] + q * math.cos(a), c[1] + tall * 0.9, c[2] + q * math.sin(a))], [0.007, 0.005, 0.002], 5)
    return s


def flowers(s, c, tall, wide, n, r, col="#c8283a"):
    for _ in range(n):
        a, t = r.uniform(0, TAU), r.uniform(0.6, 1.1)
        q = wide * r.uniform(0.3, 1.0)
        s.of("leaf", shade(rgb(col), r.uniform(0.8, 1.15)))
        with s.go(at(c[0] + q * math.cos(a), c[1] + tall * t, c[2] + q * math.sin(a), pitch=r.uniform(-40, 40), roll=r.uniform(-40, 40))):
            for i in range(5):
                with s.go(at(0, 0, 0, yaw=72 * i)):
                    s.sheet(lambda u, v: ((u - 0.5) * 0.03 * math.sin(math.pi * (0.1 + 0.85 * v)), 0.012 * v * v, 0.028 * v), 1, 2)


def pots(k):
    """Plants by a door: in oil tins, in clay, in a cut barrel."""
    s = Shape("pots_%d" % k, "clay")
    r = random.Random(2700 + k)
    if k == 0:
        for i, x in enumerate((-0.42, -0.12, 0.2, 0.5)):
            y = tin(s, (x, 0, r.uniform(-0.03, 0.03)), r, r.uniform(0.2, 0.27), r.uniform(0.095, 0.12), i % 3 != 2)
            bush(s, (x, y, 0), r.uniform(0.25, 0.5), r.uniform(0.14, 0.22), 110, r, r.choice(("#4f7a34", "#3f6a3a", "#6a8a3a")), (0.03, 0.06))
            if i % 2:
                flowers(s, (x, y, 0), 0.35, 0.16, 7, r, ("#c8283a", "#d86a8a")[i // 2])
        s.stop((0.04, 0.15, 0), (1.15, 0.3, 0.26))
    elif k == 1:
        for x, q in ((-0.36, 1.25), (0.25, 1.0)):
            s.of("clay", shade(rgb("#a8603a"), r.uniform(0.85, 1.05)))
            with s.go(at(x, 0, 0, scale=q)):
                s.lathe([(0, 0), (0.11, 0), (0.165, 0.27), (0.185, 0.27), (0.185, 0.32), (0.16, 0.32), (0.15, 0.27), (0, 0.27)], 22)
                s.of("mud", "#4a3a2a")
                s.disc(0.155, 0.285, True, 18)
            bush(s, (x, 0.29 * q, 0), 0.75 * q, 0.3 * q, 300, r, "#456f34", (0.035, 0.1))
        flowers(s, (-0.36, 0.36, 0), 0.75, 0.32, 26, r, "#c02a7a")
        s.stop((-0.36, 0.2, 0), (0.42, 0.4, 0.42)).stop((0.25, 0.16, 0), (0.36, 0.32, 0.36))
    else:
        # A steel drum, painted, with an oleander or a small palm.
        s.of("paint", (1, 1, 1), 1.0)
        s.lathe([(0, 0), (0.29, 0), (0.295, 0.012), (0.29, 0.025), (0.285, 0.29), (0.297, 0.3), (0.285, 0.31), (0.285, 0.57), (0.297, 0.585), (0.27, 0.585), (0.27, 0.54), (0, 0.54)], 26)
        s.of("mud", "#4a3a2a")
        s.disc(0.27, 0.545, True, 20)
        bush(s, (0, 0.55, 0), 1.25, 0.55, 520, r, "#4a7038", (0.028, 0.15), 0.8)
        flowers(s, (0, 0.6, 0), 1.2, 0.5, 34, r, "#e0a0a8")
        s.stop((0, 0.3, 0), (0.58, 0.6, 0.58))
    return s


def planter(k):
    """A long planter of a paved street: 0 rendered and painted, 1 stone, with a clipped hedge."""
    s = Shape("planter_%d" % k, "concrete")
    r = random.Random(2800 + k)
    w, d, h = 2.0, 0.62, 0.55
    s.of("concrete" if k == 0 else "stone", "#c8c0b0" if k == 0 else "#cbb892")
    for z in (-d / 2 + 0.05, d / 2 - 0.05):
        s.box((0, h / 2, z), (w, h, 0.1), 0.012)
    for x in (-w / 2 + 0.05, w / 2 - 0.05):
        s.box((x, h / 2, 0), (0.1, h, d - 0.2), 0.012)
    s.box((0, h - 0.03, d / 2), (w + 0.05, 0.07, 0.03), 0.01)
    s.box((0, h - 0.03, -d / 2), (w + 0.05, 0.07, 0.03), 0.01)
    if k == 0:
        s.of("paint", "#2f6a58")
        s.box((0, 0.1, d / 2 + 0.003), (w - 0.1, 0.09, 0.006), 0.0)
        s.box((0, 0.1, -d / 2 - 0.003), (w - 0.1, 0.09, 0.006), 0.0)
    s.of("mud", "#4a3a2a")
    s.box((0, h - 0.07, 0), (w - 0.2, 0.02, d - 0.2), 0.0)
    for i in range(4):
        bush(s, ((i - 1.5) * 0.44, h - 0.05, 0), 0.6, 0.3, 420, r, "#3f6a30" if k == 0 else "#5a7a40", (0.03, 0.06), 0.4)
    if k == 1:
        flowers(s, (-0.4, h, 0), 0.55, 0.5, 26, r, "#d8486a")
        flowers(s, (0.5, h, 0), 0.55, 0.4, 20, r, "#e8d8d0")
    s.stop((0, h / 2, 0), (w, h, d))
    return s


def barrels(k):
    """Steel drums: 0 one, 1 three together, one on its side."""
    s = Shape("barrels_%d" % k, "metal")
    r = random.Random(2900 + k)

    def drum(turn, col=None):
        s.of("rust" if col is None else "paint", col or "#8a5a3a", 0.0)
        with s.go(turn):
            s.lathe([(0, 0.01), (0.27, 0.01), (0.27, 0), (0.29, 0), (0.29, 0.02), (0.284, 0.025), (0.284, 0.28), (0.297, 0.292), (0.284, 0.304), (0.284, 0.57), (0.297, 0.582), (0.284, 0.594), (0.284, 0.855), (0.29, 0.86), (0.29, 0.88), (0.27, 0.88), (0.27, 0.865), (0, 0.865)], 28)
            s.of("metal", IRON)
            with s.go(at(0.17, 0.865, 0)):
                s.lathe([(0, 0), (0.03, 0), (0.03, 0.01), (0, 0.012)], 10)
    drum(at(0, 0, 0), rgb("#2f5f80"))
    if k:
        drum(at(0.62, 0, 0.08, yaw=40))
        drum(at(0.1, 0.29, 0.72, yaw=25).then(at(0, 0, 0, roll=90)).then(at(0, -0.44, 0)), rgb("#a83a2a"))
        s.stop((0.31, 0.44, 0.04), (1.2, 0.88, 0.6)).stop((0.1, 0.29, 0.72), (0.9, 0.58, 0.58), 25)
    else:
        s.stop((0, 0.44, 0), (0.55, 0.88, 0.55))
    return s


# ---- Builders' things, and dirt

def mound(s, w, d, h, mat, col, r, peaks=1, rough=0.03):
    """A heap of sand, earth or broken stone, thin at its edge."""
    ph = [r.uniform(0, 9) for _ in range(8)]
    tops = [(r.uniform(-0.18, 0.18) * (peaks > 1), r.uniform(-0.15, 0.15) * (peaks > 1), r.uniform(0.75, 1.0)) for _ in range(peaks)]
    s.of(mat, col)

    def f(u, v):
        a, q = TAU * u, v
        edge = 1 + 0.12 * math.sin(3 * a + ph[0]) + 0.07 * math.sin(5 * a + ph[1])
        x, z = q * math.cos(a), q * math.sin(a)
        y = max(k * max(0.0, 1 - math.hypot(x - px, z - pz) * 1.02) ** 0.86 for px, pz, k in tops)
        y += rough * (math.sin(x * 11 + ph[2]) * math.sin(z * 9 + ph[3]) + 0.5 * math.sin(x * 23 + ph[4]) * math.sin(z * 27 + ph[5])) * (1 - q)
        return (x * edge * w / 2, h * max(0.0, y) + (0.004 if q < 0.97 else -0.03), z * edge * d / 2)
    s.sheet(f, 40, 14, uv=lambda u, v: (v * math.cos(TAU * u) * w / 2, v * math.sin(TAU * u) * d / 2))
    return f


def stones(s, n, w, d, r, sizes, mat, cols, f=None, h=0.0):
    """Broken pieces lying about, each a box with its corners knocked off."""
    for _ in range(n):
        a, q = r.uniform(0, TAU), r.uniform(0, 1.0) ** 0.6
        x, z = q * math.cos(a) * w / 2, q * math.sin(a) * d / 2
        k = r.uniform(*sizes)
        y = f(a / TAU, min(q, 0.99))[1] if f else 0.0
        s.of(mat, shade(rgb(r.choice(cols)), r.uniform(0.8, 1.15)))
        with s.go(at(x, max(0.0, y) + k * 0.2, z, yaw=r.uniform(0, 360), pitch=r.uniform(-40, 40), roll=r.uniform(-40, 40))):
            s.box((0, 0, 0), (k * r.uniform(0.7, 1.4), k * r.uniform(0.4, 0.8), k * r.uniform(0.6, 1.0)), k * 0.14)


def heaps(k):
    """0 broken brick and plaster, 1 builders' sand with a shovel, 2 fallen stone, 3 rubble with bent bars."""
    s = Shape("heap_%d" % k, "gravel" if k != 1 else "sand")
    r = random.Random(3000 + k)
    if k == 0:
        f = mound(s, 2.6, 1.7, 0.62, "mud", "#a08a70", r, 2)
        stones(s, 90, 2.7, 1.8, r, (0.08, 0.2), "clay", ("#9c5a40", "#a86a4c", "#8a4c36"), f)
        stones(s, 60, 2.9, 2.0, r, (0.06, 0.26), "plaster", ("#c8bca4", "#b8ac94", "#d0c6b0"), f)
        s.stop((0, 0.16, 0), (2.1, 0.32, 1.3)).stop((0, 0.36, 0), (1.2, 0.3, 0.8))
    elif k == 1:
        mound(s, 2.3, 2.0, 0.8, "sand", "#c8aa78", r, 1, 0.015)
        s.of("wood", "#8a6a42")
        s.pole((0.35, 0.35, 0.1), (0.95, 1.35, 0.35), 0.017, 8)
        s.of("metal", "#6a6660")
        with s.go(at(0.35, 0.35, 0.1, yaw=20, roll=-31)):
            s.sheet(lambda u, v: ((u - 0.5) * 0.24, -0.28 * v, 0.02 * math.cos((u - 0.5) * 3)), 4, 2, True)
        s.stop((0, 0.2, 0), (1.7, 0.4, 1.5)).stop((0, 0.5, 0), (0.8, 0.3, 0.7))
    elif k == 2:
        stones(s, 34, 2.4, 1.5, r, (0.22, 0.5), "stone", ("#c8b48c", "#b8a47c", "#d0be98"))
        f = mound(s, 2.2, 1.4, 0.34, "mud", "#b0a082", r, 2)
        stones(s, 26, 1.5, 0.9, r, (0.25, 0.48), "stone", ("#c8b48c", "#b8a47c"), f)
        s.stop((0, 0.22, 0), (1.7, 0.44, 1.0))
    else:
        f = mound(s, 3.0, 2.0, 0.85, "mud", "#9a9488", r, 3)
        stones(s, 120, 3.1, 2.1, r, (0.1, 0.42), "concrete", ("#a8a49a", "#98948a", "#b8b4aa"), f)
        s.of("rust", "#7a4a30")
        for i in range(12):
            a = r.uniform(0, TAU)
            p = (r.uniform(-0.9, 0.9), 0.3, r.uniform(-0.5, 0.5))
            m = add(p, (0.3 * math.cos(a), r.uniform(0.4, 0.7), 0.3 * math.sin(a)))
            s.tube([p, m, add(m, (0.4 * math.cos(a + 1), r.uniform(-0.2, 0.2), 0.4 * math.sin(a + 1)))], 0.007, 5)
        s.stop((0, 0.24, 0), (2.4, 0.48, 1.5)).stop((0, 0.6, 0), (1.3, 0.3, 0.8))
    return s


def bricks(k):
    """0 a pallet of red brick, 1 of grey block, some taken."""
    s = Shape("bricks_%d" % k, "concrete")
    r = random.Random(3100 + k)
    s.of("wood", "#8a7454")
    for z in (-0.36, 0, 0.36):
        s.box((0, 0.05, z), (1.0, 0.08, 0.09), 0.004)
    for i in range(6):
        s.box((-0.42 + i * 0.168, 0.105, 0), (0.12, 0.022, 0.86), 0.003)
    a, b, h = (0.24, 0.115, 0.068) if k == 0 else (0.39, 0.19, 0.19)
    nx, nz, ny = (4, 7, 9) if k == 0 else (2, 4, 4)
    y0 = 0.118
    for j in range(ny):
        for i in range(nx):
            for q in range(nz):
                if j >= ny - 2 and r.random() < (0.3 if j == ny - 2 else 0.65):
                    continue
                if j < ny - 2 and 0 < i < nx - 1 and 0 < q < nz - 1:
                    continue
                s.of("clay" if k == 0 else "concrete", shade(rgb("#a85a3e" if k == 0 else "#a4a098"), r.uniform(0.8, 1.12)))
                s.box(((i - (nx - 1) / 2) * (a + 0.006) + r.uniform(-0.004, 0.004), y0 + h * (j + 0.5), (q - (nz - 1) / 2) * (b + 0.004)), (a, h - 0.002, b), 0.004)
    top = y0 + h * (ny - 1)
    s.stop((0, top / 2, 0), (1.0, top, 0.86))
    return s


def litter(k):
    """What gathers by a kerb: papers, leaves, a cup, a crushed can, peel; nothing one walks into."""
    from sheets import PAPERS
    s = Shape("litter_%d" % k, "gravel")
    r = random.Random(3200 + k)
    L = 2.2
    for _ in range(12):
        x, z = r.gauss(0, L * 0.26), r.gauss(0, 0.14)
        u0, v0, u1, v1 = PAPERS[8 + r.randrange(8)]
        w, d = r.uniform(0.09, 0.26), r.uniform(0.07, 0.18)
        p = [r.uniform(0, 9) for _ in range(3)]
        s.of("print", (0.86, 0.84, 0.78))
        with s.go(at(x, 0.008, z, yaw=r.uniform(0, 360))):
            s.sheet(lambda u, v: ((u - 0.5) * w, 0.016 * abs(math.sin(u * 5 + p[0]) * math.sin(v * 4 + p[1])) + 0.05 * max(0, u - 0.8) * p[2] / 9, (v - 0.5) * d), 4, 3, True, uv=lambda u, v: (u0 + (u1 - u0) * u, v0 + (v1 - v0) * v))
    for _ in range(70):
        x, z = r.gauss(0, L * 0.25), r.gauss(0, 0.11)
        s.of("leaf", shade(rgb(r.choice(("#8a6a34", "#6e5a30", "#a08244", "#5c6a34"))), r.uniform(0.7, 1.1)))
        with s.go(at(x, 0.01, z, yaw=r.uniform(0, 360), pitch=r.uniform(-25, 25), roll=r.uniform(-25, 25))):
            q = r.uniform(0.02, 0.045)
            s.sheet(lambda u, v: ((u - 0.5) * q * math.sin(math.pi * (0.1 + 0.85 * v)), 0.006 * math.sin(v * 3), (v - 0.5) * q * 2), 1, 2, True)
    for _ in range(5):
        with s.go(at(r.gauss(0, L * 0.25), 0.03, r.gauss(0, 0.12), yaw=r.uniform(0, 360), roll=90)):
            s.of("tin", r.choice(("#a83028", "#2f6a9a", "#c8c8c4", "#3a7a3a")))
            s.lathe([(0, -0.055), (0.026, -0.055), (0.032, -0.045), (0.029, 0.0), (0.032, 0.045), (0.026, 0.055), (0, 0.055)], 10)
    for _ in range(3):
        with s.go(at(r.gauss(0, L * 0.25), 0.034, r.gauss(0, 0.12), yaw=r.uniform(0, 360), roll=84)):
            s.of("plastic", "#d8d8d2")
            s.lathe([(0.026, -0.045), (0.036, 0.045), (0.035, 0.045), (0.025, -0.043), (0, -0.043)], 10)
    f = mound(s, L, 0.42, 0.028, "sand", "#a8967a", r, 2, 0.02)
    stones(s, 26, L, 0.44, r, (0.012, 0.035), "stone", ("#a89a84", "#8c8070"), f)
    return s


# ---- Wheels of the street

def scooter(k):
    """A motor scooter leaning on its stand."""
    s = Shape("scooter_%d" % k, "metal")
    r = random.Random(3300 + k)
    with s.go(at(0, 0, 0, roll=8)):
        for z in (0.62, -0.62):
            with s.go(at(0, 0.23, z).then(at(0, 0, 0, roll=90))):
                s.of("rubber", "#1f1e1d")
                s.lathe([(0.14, -0.045), (0.19, -0.05), (0.225, -0.03), (0.23, 0), (0.225, 0.03), (0.19, 0.05), (0.14, 0.045), (0.14, -0.045)], 26, 40)
                s.of("metal", STEEL)
                s.lathe([(0, -0.035), (0.05, -0.04), (0.06, -0.015), (0.13, -0.01), (0.142, -0.03), (0.142, 0.03), (0.13, 0.01), (0.06, 0.015), (0.05, 0.04), (0, 0.035)], 20, 30)
        s.of("paint", (1, 1, 1), 1.0)
        # The tail: a rounded shell over the engine.
        def tail(u, v):
            a = math.pi * u
            z = -0.86 + v * 0.62
            w = 0.155 * (0.35 + 0.65 * math.sin(math.pi * min(1, v * 0.8 + 0.18)))
            h = 0.31 * (0.55 + 0.45 * math.sin(math.pi * min(1.0, v * 0.6 + 0.3)))
            return (w * math.cos(a) * 1.15, 0.38 + h * math.sin(a) ** 0.6, z)
        s.sheet(lambda u, v: tail(1 - u, v), 14, 9, thick=0.01)
        # The front shield, the floor and the mudguard.
        s.sheet(lambda u, v: ((0.5 - u) * (0.36 - 0.08 * v), 0.26 + 0.62 * v, 0.33 + 0.12 * v + 0.05 * math.cos((u - 0.5) * 3.0)), 8, 6, thick=0.014)
        s.box((0, 0.27, 0.06), (0.27, 0.035, 0.6), 0.012)
        s.sheet(lambda u, v: ((u - 0.5) * 0.13, 0.23 + 0.265 * math.sin(math.pi * (0.12 + 0.72 * v)), 0.62 - 0.265 * math.cos(math.pi * (0.12 + 0.72 * v))), 4, 10, thick=0.008)
        s.of("rubber", "#262422")
        s.sheet(lambda u, v: ((0.5 - u) * 0.28 * (0.8 + 0.2 * v), 0.72 + 0.035 * math.sin(math.pi * u) + 0.03 * v, -0.82 + 0.66 * v), 8, 8, thick=0.07)
        s.of("metal", IRON)
        s.pole((0, 0.26, 0.6), (0, 0.98, 0.42), 0.02, 9)
        s.pole((-0.31, 0.99, 0.39), (0.31, 0.99, 0.39), 0.012, 8)
        for x in (-0.31, 0.31):
            s.of("rubber", "#1f1e1d")
            s.pole((x * 0.68, 0.99, 0.39), (x, 0.985, 0.38), 0.018, 8)
            s.of("metal", STEEL)
            s.pole((x * 0.6, 1.0, 0.4), (x * 0.78, 1.17, 0.4), 0.005, 5)
            with s.go(at(x * 0.8, 1.19, 0.39)):
                s.box((0, 0, 0), (0.1, 0.06, 0.012), 0.005)
        s.of("glass", "#d8d8d0")
        with s.go(at(0, 0.93, 0.5, pitch=80)):
            s.lathe([(0.075, 0), (0.07, 0.03), (0.04, 0.045), (0, 0.05)], 16)
        s.of("glass", "#a01c18")
        s.box((0, 0.56, -0.89), (0.12, 0.06, 0.03), 0.008)
        s.of("metal", STEEL)
        s.tube([(0.12, 0.24, -0.2), (0.14, 0.2, -0.5), (0.14, 0.24, -0.9)], [0.02, 0.035, 0.033], 9)
        s.of("metal", IRON)
        s.box((0, 0.3, -0.45), (0.2, 0.18, 0.34), 0.02)
        for z in (-0.95, -1.1):
            s.pole((-0.12, 0.66, z), (0.12, 0.66, z), 0.008, 6)
        for x in (-0.12, 0.12):
            s.pole((x, 0.68, -0.8), (x, 0.66, -1.12), 0.008, 6)
    s.of("metal", IRON)
    s.pole((-0.05, 0.28, 0.0), (-0.24, 0.0, 0.05), 0.01, 6)
    if k:
        crate(s, (-0.14, 0.67, -0.98), 0.4, 0.34, 0.28, r)
    s.stop((0, 0.45, -0.1), (0.4, 0.9, 1.6))
    return s


def bicycle(k):
    """A roadster bicycle leaning a little; 1 with a tray of bread on its carrier."""
    s = Shape("bicycle_%d" % k, "metal")
    r = random.Random(3400 + k)
    with s.go(at(0, 0, 0, roll=6)):
        for z in (0.55, -0.52):
            with s.go(at(0, 0.34, z)):
                wheel(s, (0, 0, 0), 0.34, 22, 0.032, 0.09, "#8a8a86", rim="metal")
        s.of("paint", (1, 1, 1), 1.0)
        head, seat, foot = (0, 0.83, 0.37), (0, 0.78, -0.2), (0, 0.3, -0.06)
        for a, b, q in ((head, seat, 0.013), (add(head, (0, -0.08, 0.02)), foot, 0.015), (seat, foot, 0.013), (foot, (0.05, 0.34, -0.52), 0.008), (foot, (-0.05, 0.34, -0.52), 0.008),
                        (seat, (0.05, 0.34, -0.52), 0.007), (seat, (-0.05, 0.34, -0.52), 0.007), ((0.045, 0.7, 0.42), (0.045, 0.34, 0.55), 0.01), ((-0.045, 0.7, 0.42), (-0.045, 0.34, 0.55), 0.01)):
            s.pole(a, b, q, 8)
        for z in (0.55, -0.52):
            s.sheet(lambda u, v, z=z: ((u - 0.5) * 0.05, 0.34 + 0.365 * math.sin(math.pi * (0.1 + 0.75 * v)), z + (0.365 if z > 0 else 0.365) * math.cos(math.pi * (0.1 + 0.75 * v)) * (-1 if z > 0 else 1) * -1), 2, 12, True)
        s.of("metal", STEEL)
        s.pole((0, 0.68, 0.43), (0, 0.98, 0.33), 0.012, 8)
        s.tube([(-0.28, 0.98, 0.14), (-0.24, 1.0, 0.28), (0, 1.0, 0.34), (0.24, 1.0, 0.28), (0.28, 0.98, 0.14)], 0.011, 7)
        s.pole((0, 0.76, -0.2), (0, 0.9, -0.24), 0.012, 8)
        s.of("rubber", "#3a2416")
        s.sheet(lambda u, v: ((0.5 - u) * (0.17 - 0.12 * v), 0.92 + 0.02 * math.sin(math.pi * u), -0.36 + 0.28 * v), 5, 5, thick=0.035)
        s.of("metal", IRON)
        with s.go(at(0.03, 0.3, -0.06).then(at(0, 0, 0, roll=90))):
            s.lathe([(0, 0), (0.095, 0), (0.095, 0.006), (0, 0.006)], 20)
        s.pole((0.05, 0.3, -0.06), (0.05, 0.16, 0.03), 0.008, 6)
        s.pole((-0.05, 0.3, -0.06), (-0.05, 0.44, -0.15), 0.008, 6)
        for x in (-0.07, 0.07):
            s.box((x * 1.5, 0.155 if x > 0 else 0.445, 0.03 if x > 0 else -0.15), (0.09, 0.02, 0.06), 0.004)
            s.pole((x, 0.72, -0.25), (x, 0.72, -0.8), 0.006, 6)
            s.pole((x, 0.72, -0.76), (x * 0.7, 0.34, -0.52), 0.005, 6)
        for i in range(4):
            s.pole((-0.07, 0.72, -0.3 - i * 0.15), (0.07, 0.72, -0.3 - i * 0.15), 0.005, 5)
        if k:
            crate(s, (0, 0.73, -0.55), 0.62, 0.42, 0.14, r)
            for i in range(18):
                s.of("bread", shade(rgb(r.choice(("#c89a5c", "#b8854a", "#d4aa70"))), r.uniform(0.85, 1.1)))
                with s.go(at((i % 3 - 1) * 0.19, 0.76 + (i // 6) * 0.028, -0.55 + (i // 3 % 2 - 0.5) * 0.19, yaw=r.uniform(0, 360), pitch=r.uniform(-8, 8))):
                    s.lathe([(0, 0.0), (0.09, 0.002), (0.1, 0.009), (0.09, 0.018), (0, 0.032)], 12, 80)
    s.of("metal", IRON)
    s.pole((-0.03, 0.3, -0.12), (-0.19, 0.0, -0.1), 0.008, 6)
    s.stop((0, 0.45, 0), (0.2, 0.9, 1.7))
    return s


def tuktuk(k):
    """A three-wheeled taxi: 0 Cairo's tuk-tuk (black, yellow top), 1 Khartoum's raksha, painted and fringed."""
    s = Shape("tuktuk_%d" % k, "metal")
    r = random.Random(3500 + k)
    body = "#1c1e20" if k == 0 else None

    def paint(c=None):
        if c or body:
            s.of("paint", c or body)
        else:
            s.of("paint", (1, 1, 1), 1.0)
    W = 0.64      # half its width at the back

    def tyre(x, z, q=0.225):
        with s.go(at(x, q, z).then(at(0, 0, 0, roll=90))):
            s.of("rubber", "#1f1e1d")
            s.lathe([(q * 0.6, -0.05), (q * 0.86, -0.055), (q * 0.98, -0.035), (q, 0), (q * 0.98, 0.035), (q * 0.86, 0.055), (q * 0.6, 0.05), (q * 0.6, -0.05)], 26, 40)
            s.of("metal", STEEL)
            s.lathe([(0, -0.04), (0.05, -0.045), (0.06, -0.02), (q * 0.58, -0.012), (q * 0.61, -0.035), (q * 0.61, 0.035), (q * 0.58, 0.012), (0.06, 0.02), (0.05, 0.045), (0, 0.04)], 20, 30)
    tyre(0, 1.02)
    tyre(-W + 0.1, -0.72)
    tyre(W - 0.1, -0.72)

    # The hull: a tub, wide behind, drawn in to the nose.
    def half(z):
        if z < 0.15:
            return W
        t = min(1.0, (z - 0.15) / 1.0)
        return W * (1 - t ** 1.7) + 0.24 * t ** 1.7

    paint()
    s.box((0, 0.29, -0.3), (2 * W - 0.06, 0.05, 1.5), 0.01)
    # The rear box with its wheel arches.
    for sx in (-1, 1):
        def side(u, v, sx=sx):
            z = -1.22 + 1.02 * u
            arch = 0.29 + max(0.0, 0.3 ** 2 - (z + 0.72) ** 2) ** 0.5 * 0.75
            y = arch + (0.86 - arch) * v
            return (sx * (W + 0.02 * math.sin(math.pi * v)), y, z)
        s.sheet(side, 16, 5, True)
        # The front apron's sides.
        s.sheet(lambda u, v, sx=sx: (sx * half(0.3 + 0.92 * u) * (1.0 - 0.06 * v), 0.3 + (0.2 + 0.42 * u ** 1.5) * v, 0.3 + 0.92 * u), 12, 4, True)
    s.sheet(lambda u, v: ((0.5 - u) * 2 * W, 0.34 + 0.52 * v, -1.22 - 0.03 * math.sin(math.pi * u)), 8, 4, True)
    # The nose: bowed, up to the windscreen.
    s.sheet(lambda u, v: (0.27 * math.sin((u - 0.5) * math.pi) * (1 + 0.35 * v), 0.36 + 0.6 * v, 1.2 - 0.22 * v + 0.1 * math.cos((u - 0.5) * math.pi)), 14, 6, True)
    s.sheet(lambda u, v: ((u - 0.5) * 0.17, 0.225 + 0.27 * math.sin(math.pi * (0.1 + 0.7 * v)), 1.02 - 0.27 * math.cos(math.pi * (0.1 + 0.7 * v))), 5, 10, True)
    band = "#e0b020" if k == 0 else "#e8d44a"
    s.of("paint", band)
    for sx in (-1, 1):
        s.box((sx * (W + 0.018), 0.8, -0.71), (0.012, 0.06, 1.0), 0.002)
    if k:
        # The raksha's painted flowers and hearts.
        for sx in (-1, 1):
            for i in range(4):
                s.of("paint", ("#d83a4a", "#2f8a4a", "#e8e0d0", "#2f6ab0")[i])
                with s.go(at(sx * (W + 0.024), 0.68, -1.05 + i * 0.22, yaw=90 * sx)):
                    s.plate([(0.05 * math.cos(TAU * j / 10) * (1 if j % 2 else 0.55), 0.05 * math.sin(TAU * j / 10) * (1 if j % 2 else 0.55)) for j in range(10)], 0.0, 0.003)
    # Seats.
    s.of("rubber", "#5a1f1c" if k == 0 else "#2f3f6a")
    s.box((0, 0.5, -0.62), (1.05, 0.16, 0.46), 0.05)
    with s.go(at(0, 0.78, -0.9, pitch=-12)):
        s.box((0, 0, 0), (1.05, 0.46, 0.12), 0.045)
    s.box((0, 0.56, 0.32), (0.46, 0.12, 0.34), 0.045)
    # The frame and the hood.
    s.of("metal", "#3a3a38")
    top = 1.68
    for sx in (-1, 1):
        s.tube([(sx * 0.33, 0.93, 1.03), (sx * 0.36, 1.45, 0.82), (sx * 0.4, top - 0.04, 0.68)], 0.014, 7)
        s.tube([(sx * (W - 0.03), 0.86, -0.22), (sx * (W - 0.05), top - 0.06, -0.24)], 0.014, 7)
        s.tube([(sx * (W - 0.03), 0.84, -1.16), (sx * (W - 0.06), top - 0.1, -1.12)], 0.014, 7)
        s.tube([(sx * 0.4, top - 0.05, 0.68), (sx * (W - 0.05), top - 0.05, -0.24), (sx * (W - 0.06), top - 0.09, -1.12)], 0.014, 7)
    s.of("glass", "#a8b4b4")
    s.sheet(lambda u, v: ((u - 0.5) * (0.64 + 0.12 * v), 0.97 + 0.62 * v, 1.0 - 0.3 * v + 0.05 * math.cos((u - 0.5) * 3)), 8, 3, True)
    hood = "#e0b020" if k == 0 else None
    if hood:
        s.of("cloth", hood)
    else:
        s.of("cloth", (1, 1, 1), 1.0)

    def roof(u, v):
        z = 0.76 - 2.0 * v
        w = 0.44 + (W - 0.4) * min(1, max(0, v * 2.2)) ** 0.7
        bow = 1 - abs(2 * u - 1) ** 3
        return ((u - 0.5) * 2 * w, top - 0.1 + 0.13 * bow - 0.05 * max(0, v - 0.7), z)
    s.sheet(roof, 14, 12, True, uv=lambda u, v: (u * 1.2, v * 2))
    s.sheet(lambda u, v: ((0.5 - u) * 2 * (W - 0.02), top - 0.12 - 0.72 * v, -1.24), 6, 5, True, uv=lambda u, v: (u * 1.2, v * 0.7))
    for sx in (-1, 1):
        s.sheet(lambda u, v, sx=sx: (sx * (W - 0.02), top - 0.12 - (0.2 + 0.5 * max(0, u - 0.55) / 0.45) * v, -0.2 - 1.04 * u), 8, 3, True, uv=lambda u, v: (u, v * 0.5))
    if k:
        s.of("cloth", "#e8c83a")
        for i in range(34):
            u = i / 33
            p = roof(u, 0.0)
            s.sheet(lambda a, b: (p[0] + (a - 0.5) * 0.02, p[1] - 0.09 * b, p[2] + 0.006), 1, 1, True, sway=lambda a, b: 0.4 * b)
    from sheets import PLATES
    s.of("glass", "#e8e4d0")
    with s.go(at(0, 0.72, 1.24, pitch=85)):
        s.lathe([(0.085, 0), (0.08, 0.03), (0.05, 0.05), (0, 0.055)], 18)
    for sx in (-1, 1):
        s.of("glass", "#a01c18")
        s.box((sx * 0.52, 0.74, -1.25), (0.1, 0.07, 0.03), 0.006)
        s.of("metal", IRON)
        s.tube([(sx * 0.37, 1.2, 0.93), (sx * 0.52, 1.24, 0.98)], 0.007, 5)
        s.box((sx * 0.56, 1.24, 0.98), (0.1, 0.13, 0.02), 0.006)
    s.of("metal", IRON)
    s.tube([(-0.26, 0.95, 0.72), (0, 0.98, 0.84), (0.26, 0.95, 0.72)], 0.012, 6)
    s.pole((0, 0.5, 0.98), (0, 0.97, 0.84), 0.02, 8)
    s.stop((0, 0.58, -0.62), (1.28, 0.64, 1.25)).stop((0, 0.5, 0.65), (0.8, 0.55, 1.15)).stop((0, top - 0.03, -0.25), (1.2, 0.14, 1.95))
    return s


# ---- Water

def fountain():
    """An eight-sided marble basin with an inlaid rim, a bowl on a stem, and water running."""
    s = Shape("fountain", "rock")
    n, q, h = 8, 1.75, 0.52
    pts = [(q * math.cos(TAU * (i + 0.5) / n), q * math.sin(TAU * (i + 0.5) / n)) for i in range(n)]
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        long_ = math.hypot(a[0] - b[0], a[1] - b[1])
        yaw = math.degrees(math.atan2(m[0], m[1]))
        with s.go(at(m[0], 0, m[1], yaw=yaw)):
            s.of("marble", "#d8d0c0")
            s.box((0, h / 2, -0.08), (long_, h, 0.18), 0.008)
            s.box((0, h + 0.03, -0.08), (long_ + 0.12, 0.07, 0.3), 0.018)
            s.box((0, 0.05, -0.03), (long_ + 0.1, 0.1, 0.26), 0.012)
            # The inlay: a star and a cross, again and again, in red, black and ochre stone.
            for j in range(5):
                x = (j - 2) * long_ / 5.2
                s.of("stone", ("#8a3a2c", "#2c2a2a")[j % 2])
                with s.go(at(x, 0.28, 0.0112)):
                    s.plate([(0.085 * (1 if t % 2 == 0 else 0.62) * math.cos(TAU * t / 16 + 0.0), 0.085 * (1 if t % 2 == 0 else 0.62) * math.sin(TAU * t / 16)) for t in range(16)], 0.0, 0.003)
                    s.of("stone", "#c8a468")
                    s.plate([(0.036 * math.cos(TAU * t / 8 + 0.39), 0.036 * math.sin(TAU * t / 8 + 0.39)) for t in range(8)], 0.003, 0.005)
            s.of("stone", "#2c2a2a")
            for y in (0.16, 0.4):
                s.box((0, y, 0.011), (long_ - 0.02, 0.018, 0.004), 0.0)
    s.of("tile", "#2f7a86")
    with s.go(at(0, 0, 0, yaw=180 / n)):
        s.lathe([(q - 0.12, h), (q - 0.12, 0.06), (0, 0.06)], n)
    s.of("marble", "#ddd6c8")
    s.lathe([(0.34, 0.06), (0.34, 0.12), (0.2, 0.18), (0.13, 0.3), (0.12, 0.6), (0.17, 0.72), (0.2, 0.78), (0.5, 0.88), (0.66, 0.98), (0.68, 1.02), (0.63, 1.02), (0.48, 0.93), (0.12, 0.88), (0.08, 0.92), (0.06, 1.1), (0.09, 1.14), (0.03, 1.2), (0, 1.2)], 24, 40)
    s.of("water", "#3a6a6a")
    with s.go(at(0, 0, 0, yaw=180 / n)):
        s.disc(q - 0.12, 0.43, True, n)
    s.lathe([(0.64, 1.0), (0.1, 1.0)], 24)
    # Falling water: thin sheets from the bowl's lip, a jet over it.
    s.of("fall", "#cfdcdc")
    for i in range(16):
        a = TAU * i / 16
        w = 0.05 if i % 2 else 0.09
        s.sheet(lambda u, v: ((0.67 + 0.14 * v ** 0.6) * math.cos(a) - (u - 0.5) * w * math.sin(a), 1.02 - 0.59 * v ** 1.6, (0.67 + 0.14 * v ** 0.6) * math.sin(a) + (u - 0.5) * w * math.cos(a)), 2, 8, True, uv=lambda u, v: (u + i * 0.37, v))
    for i in range(5):
        a = TAU * i / 5
        s.sheet(lambda u, v: ((0.02 + 0.22 * v) * math.cos(a) - (u - 0.5) * 0.03 * math.sin(a), 1.2 + 0.36 * math.sin(math.pi * (0.08 + 0.92 * v)) - 0.2 * v * v, (0.02 + 0.22 * v) * math.sin(a) + (u - 0.5) * 0.03 * math.cos(a)), 2, 9, True, uv=lambda u, v: (u + i * 0.21, v))
    s.stop((0, 0.29, 0), (2 * q * 0.92, 0.58, 2 * q * 0.76)).stop((0, 0.29, 0), (2 * q * 0.76, 0.58, 2 * q * 0.92)).stop((0, 0.29, 0), (2 * q * 0.8, 0.58, 2 * q * 0.8), 45).stop((0, 0.8, 0), (0.6, 0.6, 0.6))
    return s


def vapour(kind):
    """Steam or smoke: the cards the material sets going (WowStreets.ush, WowSteamRise)."""
    s = Shape(kind, "cloth", nanite=False)
    n = 5 if kind == "steam" else 9
    top = 1.2 if kind == "steam" else 4.2
    for i in range(n):
        s.of("steam", (1, 1, 1), i / n, float(kind == "smoke"))
        y, q = top * i / (n - 1), 0.3 if kind == "steam" else 0.9       # (only so that its bounds hold all of its rise)
        s.quad((-q, y - q * 0.5, 0), (q, y - q * 0.5, 0), (q, y + q * 0.5, 0), (-q, y + q * 0.5, 0), (0, 0, 1), ((0, 1), (1, 1), (1, 0), (0, 0)))
    return s


def make():
    out = [cafe(k) for k in range(4)] + [dikka(0), dikka(1)] + [chairs(k) for k in range(3)] + [gases(k) for k in range(3)] + [zeer(0), zeer(1), dumpster(0)]
    out += [cartons(0), cartons(1)] + [pots(k) for k in range(3)] + [planter(0), planter(1), barrels(0), barrels(1)] + [heaps(k) for k in range(4)] + [bricks(0), bricks(1)]
    out += [litter(k) for k in range(3)] + [scooter(0), scooter(1), bicycle(0), bicycle(1), tuktuk(0), tuktuk(1), fountain(), vapour("steam"), vapour("smoke")]
    return out
