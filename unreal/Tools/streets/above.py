"""What hangs over a street and on its walls: tangled wires, washing, bunting, strings of bulbs and lanterns, cloth
and matting for shade, poles and lamps; posters, painted advertisements, plates, meters, goods hung by a shop.

Lines run along x, their ends at the origin's height (-L/2 and L/2): the layout picks the length next to the gap
and stretches it. What is on a wall has the wall at z = 0 and looks along +z."""

import math
import random

from kit import TAU, Shape, add, at, mix, mul, rgb, shade, sub, unit
from market import BRIGHT, GALV, GOWNS, IRON, STEEL, board, bowl, garment, hung, lantern, wood
from sheets import ADVERTS, BANNERS, CARPETS, NUMBERS, PLATES, POSTERS

WIRES = (6, 10, 15, 22)
WASHING = (5, 8)
FLAGS = (8, 13)
BULBS = (8, 13)
LANTERNS = (6, 9)
STRIPS = (4, 6, 8)


def drop(t, sag):
    """How far a hung line lies below its ends (t 0 to 1)."""
    return -4 * sag * t * (1 - t)


def line(s, L, sag, r, q=0.006, n=14, side=0.0, sway=0.3, x0=None, x1=None, y=0.0):
    a, b = (-L / 2 if x0 is None else x0), (L / 2 if x1 is None else x1)
    pts = [(a + (b - a) * i / n, y + drop(i / n, sag), side * math.sin(math.pi * i / n)) for i in range(n + 1)]
    s.tube(pts, q, 4, caps=False, sway=[sway * math.sin(math.pi * i / n) for i in range(n + 1)])
    return pts


def wires(L):
    """A bundle of cables as they are strung from house to house: some tight, some slack, one coiled and tied."""
    s = Shape("wires_%d" % L, "metal")
    r = random.Random(4000 + L)
    k = L / 10
    for i in range(7):
        s.of("cable", r.choice(("#141414", "#1a1a1c", "#232120", "#101418", "#5a5650")))
        line(s, L, k * r.uniform(0.12, 0.75), r, r.choice((0.004, 0.006, 0.006, 0.011)), 16, r.uniform(-0.12, 0.12), 0.22)
    # Two twisted round each other, held to a steel rope by ties.
    s.of("cable", "#161616")
    pts = [(-L / 2 + L * i / 40, drop(i / 40, k * 0.3), 0.0) for i in range(41)]
    for a in (0, math.pi):
        s.tube([(p[0], p[1] + 0.014 * math.cos(i * 1.1 + a), p[2] + 0.014 * math.sin(i * 1.1 + a)) for i, p in enumerate(pts)], 0.007, 4, caps=False)
    for i in range(3, 40, 6):
        s.tube([(pts[i][0], pts[i][1] + 0.03 * math.cos(g), 0.03 * math.sin(g)) for g in [TAU * j / 8 for j in range(8)]], 0.003, 4, close=True)
    # Spare cable, coiled and hung.
    p = pts[r.choice((9, 28))]
    for i in range(4):
        q = r.uniform(0.13, 0.19)
        s.tube([(p[0] + q * math.cos(g), p[1] - 0.18 + q * 1.15 * math.sin(g), 0.012 * i) for g in [TAU * j / 16 for j in range(16)]], 0.006, 4, close=True)
    return s


def washing(L):
    """A line of washing: a sheet, towels, shirts, a galabeya, a child's things, pegs."""
    s = Shape("washing_%d" % L, "cloth")
    r = random.Random(4100 + L)
    s.of("cable", "#d8d4c8")
    line(s, L, 0.22 * L / 6, r, 0.004, 16, 0, 0.1)
    x = -L / 2 + 0.6
    while x < L / 2 - 0.7:
        t = (x + L / 2) / L
        y = drop(t, 0.22 * L / 6)
        kind = r.random()
        if kind < 0.42:
            w, h = (r.uniform(1.2, 1.7), r.uniform(1.1, 1.5)) if r.random() < 0.5 else (r.uniform(0.5, 0.7), r.uniform(0.7, 1.0))
            w = min(w, L / 2 - 0.3 - x)
            if w < 0.3:
                break
            p = r.uniform(0, 9)
            col = shade(rgb(r.choice(("#e8e6e0", "#dfe6ec", "#d8c8b8", "#b8c8d8", "#c8584a", "#e0d49a", "#8aa8a0", "#e8e6e0"))), r.uniform(0.85, 1.0))
            bars = r.random() < 0.3
            dark = shade(col, 0.6)
            s.of("hung", col)
            s.sheet(lambda u, v: (x + u * w, y + drop((x + u * w + L / 2) / L, 0.22 * L / 6) - y - h * v - 0.012 * math.sin(u * TAU * 2) * (1 - v), (0.02 + 0.05 * v) * math.sin(u * 9 + p) + 0.012), 16, 10, True,
                    uv=lambda u, v: (u * w, v * h), sway=lambda u, v: v ** 1.3 * min(1.0, h / 1.3), col=(lambda u, v: dark if int(v * 10 + 0.1) in (2, 8) else col) if bars else None)
            x += w
        else:
            col = shade(rgb(r.choice(GOWNS + BRIGHT[:6])), r.uniform(0.85, 1.05))
            long_ = r.choice((0.55, 0.65, 0.7, 1.2))
            garment(s, x + 0.35, y - 0.02, 0.0, r, col, long_, r.uniform(0.38, 0.5), r.uniform(-7, 7), wind=1.0, sleeve=0.4)
            x += 0.72
        x += r.uniform(0.06, 0.2)
    s.of("wood", "#b89a68")
    for i in range(int(L * 1.6)):
        q = -L / 2 + 0.6 + (L - 1.2) * i / (L * 1.6)
        s.box((q, drop((q + L / 2) / L, 0.22 * L / 6) - 0.012, 0), (0.01, 0.06, 0.016), 0.0)
    return s


def flags(L):
    """Bunting: small cut flags across the lane, the two colours of the feast (its paint and white by turns)."""
    s = Shape("flags_%d" % L, "cloth")
    r = random.Random(4200 + L)
    s.of("cable", "#d0c8b0")
    line(s, L, L * 0.05, r, 0.003, 16)
    n = int(L / 0.3)
    hues = ("#c8362a", "#e0a82a", "#2a7a4a", "#2a62a0", "#e4e0d4", "#8a2a6a")
    for i in range(n):
        t = (i + 0.5) / n
        x, y = -L / 2 + L * t, drop(t, L * 0.05)
        s.of("cloth", shade(rgb(hues[i % 6]), r.uniform(0.75, 1.0)))
        tw = r.uniform(-0.35, 0.35)
        s.sheet(lambda u, v: (x + (u - 0.5) * 0.2 * (1 - v * 0.94), y - 0.27 * v, tw * 0.12 * v * math.sin(u * 3 + i)), 2, 3, True, uv=lambda u, v: (u * 0.2, v * 0.27), sway=lambda u, v: 0.12 + 0.8 * v)
    return s


def bulbs(L):
    """Bulbs on a wire from side to side, lit by night."""
    s = Shape("bulbs_%d" % L, "metal")
    r = random.Random(4300 + L)
    s.of("cable", "#1c1c1c")
    line(s, L, L * 0.055, r, 0.006, 18, 0, 0.0)
    n = int(L / 0.62)
    for i in range(n):
        t = (i + 0.5) / n
        with s.go(at(-L / 2 + L * t, drop(t, L * 0.055) - 0.05, 0)):
            s.of("plastic", "#1c1c1c")
            s.lathe([(0.0, 0.05), (0.013, 0.045), (0.013, 0.0)], 7)
            s.of("glow", "#ffd9a0" if L == 8 else ("#ffd9a0", "#ff9a70", "#ffe0b0", "#a8d8ff", "#b8ffb0")[i % 5])
            s.ball((0, -0.026, 0), 0.027, 8, 6, 1.15)
    for t in (0.3, 0.7):
        s.bulb((-L / 2 + L * t, drop(t, L * 0.055) - 0.3, 0))
    return s


def lanterns(L):
    """Lanterns on a line (Old Cairo's month of them; kept up all the year round in the bazaar)."""
    s = Shape("lanterns_%d" % L, "metal")
    r = random.Random(4400 + L)
    s.of("cable", "#2a2420")
    line(s, L, L * 0.045, r, 0.006, 16, 0, 0.0)
    n = int(L / 0.95)
    hues = ("#c23a20", "#2a7a54", "#2858a0", "#d8962a", "#8a2a6a")
    for i in range(n):
        t = (i + 0.5) / n
        h = r.choice((0.34, 0.42, 0.5, 0.62))
        lantern(s, (-L / 2 + L * t, drop(t, L * 0.045) - h * 1.07, 0), h, hues[i % 5], r, 8 if i % 2 else 6)
    s.bulb((0, -L * 0.045 - 0.7, 0), (1.0, 0.66, 0.36))
    return s


def strips(L):
    """A length of canvas across a lane, for shade; tied at its four corners."""
    s = Shape("strip_%d" % L, "cloth")
    r = random.Random(4500 + L)
    w = 1.7
    p = r.uniform(0, 9)

    def f(u, v):
        # (Over its ropes: its middle hangs, and its edges a little more.)
        t = u
        z = (v - 0.5) * w * (1 - 0.1 * math.sin(math.pi * t))
        return (-L / 2 + 0.25 + (L - 0.5) * u, drop(t, 0.075 * L) - 0.1 * math.cos((v - 0.5) * math.pi) * math.sin(math.pi * t) + 0.02 * math.sin(u * 19 + p) * math.sin(v * 5 + p), z)
    s.of("cloth", (1, 1, 1), 1.0)
    s.sheet(f, 20, 8, True, uv=lambda u, v: (u * L, v * w), sway=lambda u, v: 0.45 * math.sin(math.pi * u))
    s.of("sack", "#b0a080")
    for sx in (0, 1):
        for sv in (0, 1):
            e = f(sx, sv)
            s.tube([e, ((-1, 1)[sx] * L / 2, 0.03, (sv - 0.5) * w * 1.1)], 0.006, 5)
    return s


def mats(L):
    """Reed matting and palm branches laid over poles from wall to wall (the old souks of Najd and the Gulf)."""
    s = Shape("mats_%d" % L, "wood")
    r = random.Random(4600 + L)
    d = 2.6
    for z in (-0.95, 0.0, 0.95):
        s.of("bark", shade(rgb("#7a6446"), r.uniform(0.85, 1.1)))
        s.tube([(-L / 2 - 0.1, 0.02, z), (0, -0.05, z + r.uniform(-0.05, 0.05)), (L / 2 + 0.1, 0.0, z)], [0.055, 0.048, 0.042], 8)
    n = int(L / 0.075)
    for i in range(n):
        x = -L / 2 + L * (i + 0.5) / n
        s.of("reed", shade(rgb(r.choice(("#a89468", "#94805a", "#b8a478", "#86734c"))), r.uniform(0.75, 1.1)))
        if r.random() < 0.12:
            continue
        a = (x + r.uniform(-0.04, 0.04), 0.055 + r.uniform(0, 0.03), -d / 2 - r.uniform(-0.15, 0.2))
        b = (x + r.uniform(-0.07, 0.07), 0.055 + r.uniform(0, 0.03), d / 2 + r.uniform(-0.15, 0.2))
        s.beam(a, b, 0.05 * r.uniform(0.7, 1.35), 0.014, 0.0)
    return s


# ---- Poles

def pole_wires():
    """A steel or timber pole with its cross-arms, insulators, a box and a tangle running up it."""
    s = Shape("pole_wires", "metal")
    r = random.Random(4700)
    h = 7.6
    s.of("bark", "#7a6650")
    s.pole((0, -0.2, 0), (0.04, h, 0), 0.13, 12, 0.095)
    s.of("metal", GALV)
    for y in (h - 0.35, h - 0.95):
        s.beam((-0.8, y, 0.12), (0.8, y, 0.12), 0.07, 0.07)
        s.beam((-0.45, y, 0.12), (0.0, y - 0.4, 0.1), 0.012, 0.03, 0.0)
        s.beam((0.45, y, 0.12), (0.0, y - 0.4, 0.1), 0.012, 0.03, 0.0)
        for x in (-0.72, -0.4, 0.4, 0.72):
            s.of("enamel", "#6a3a24")
            with s.go(at(x, y + 0.035, 0.12)):
                s.lathe([(0.012, 0), (0.012, 0.05), (0.035, 0.055), (0.045, 0.075), (0.03, 0.09), (0.04, 0.105), (0.028, 0.13), (0.03, 0.15), (0, 0.16)], 10)
            s.of("metal", GALV)
    s.of("cable", "#151515")
    for i in range(6):
        a = r.uniform(0, TAU)
        pts = [(0.14 * math.cos(a + j * 0.25) + r.uniform(-0.015, 0.015), 2.2 + (h - 3.2) * j / 9, 0.14 * math.sin(a + j * 0.25)) for j in range(10)]
        s.tube(pts, r.choice((0.006, 0.009, 0.013)), 5)
    for i in range(3):
        q = r.uniform(0.14, 0.22)
        s.tube([(0.16 + 0.01 * i, 4.6 + q * math.sin(g), q * math.cos(g)) for g in [TAU * j / 16 for j in range(16)]], 0.008, 4, close=True)
    s.of("paint", "#8a9088")
    s.box((0, 2.0, 0.2), (0.36, 0.5, 0.16), 0.012)
    s.of("metal", IRON)
    for y in (1.85, 2.15):
        s.box((0, y, 0.13), (0.34, 0.03, 0.29), 0.004)
    s.box((0.12, 2.0, 0.286), (0.03, 0.06, 0.02), 0.004)
    s.stop((0, 1.5, 0), (0.24, 3.4, 0.24))
    return s


def pole_lamp(k):
    """A street lamp: 0 of the boulevard (an arm and a lit head), 1 of the old quarter (iron, with a lantern)."""
    s = Shape("pole_lamp_%d" % k, "metal")
    if k == 0:
        s.of("metal", "#8a8f90")
        s.lathe([(0.17, 0), (0.17, 0.05), (0.1, 0.09), (0.095, 0.7), (0.075, 0.74)], 14)
        s.pole((0, 0.7, 0), (0, 6.6, 0), 0.07, 12, 0.045)
        s.tube([(0, 6.5, 0), (0, 6.95, 0.12), (0, 7.15, 0.55), (0, 7.2, 1.3)], [0.045, 0.042, 0.036, 0.03], 10)
        s.of("metal", "#a8acac")
        s.box((0, 7.19, 1.6), (0.26, 0.09, 0.62), 0.03)
        s.of("glow", "#ffd8a0")
        s.box((0, 7.138, 1.62), (0.19, 0.012, 0.46), 0.0)
        s.bulb((0, 6.6, 1.6), (1.0, 0.74, 0.46))
        s.stop((0, 1.5, 0), (0.2, 3.0, 0.2))
        return s
    s.of("metal", "#22282a")
    s.lathe([(0.24, 0), (0.24, 0.12), (0.2, 0.16), (0.17, 0.42), (0.12, 0.5), (0.14, 0.56), (0.085, 0.64), (0.07, 0.9), (0.09, 0.94), (0.07, 0.98), (0.055, 2.5), (0.08, 2.55), (0.08, 2.62), (0.05, 2.68), (0.045, 3.05), (0, 3.06)], 16, 40)
    for sx in (-1, 1):
        s.tube([(0, 2.75, 0), (sx * 0.18, 2.86, 0), (sx * 0.36, 3.04, 0), (sx * 0.5, 3.0, 0), (sx * 0.52, 2.9, 0)], [0.022, 0.02, 0.018, 0.016, 0.014], 8)
        s.tube([(sx * 0.1 + sx * 0.07 * math.cos(g), 2.66 + 0.07 * math.sin(g), 0) for g in [i * 0.55 for i in range(9)]], 0.01, 6)
        with s.go(at(sx * 0.52, 2.38, 0)):
            q = 0.115
            s.of("metal", "#22282a")
            for i in range(6):
                a, b = TAU * i / 6, TAU * (i + 1) / 6
                s.beam((q * 0.72 * math.cos(a), 0.06, q * 0.72 * math.sin(a)), (q * math.cos(a), 0.34, q * math.sin(a)), 0.012, 0.012, 0.0)
                s.of("lampglass", "#ffe2b0")
                am = (a + b) / 2
                c = [(q * 0.7 * math.cos(a), 0.06, q * 0.7 * math.sin(a)), (q * 0.7 * math.cos(b), 0.06, q * 0.7 * math.sin(b)), (q * 0.97 * math.cos(b), 0.34, q * 0.97 * math.sin(b)), (q * 0.97 * math.cos(a), 0.34, q * 0.97 * math.sin(a))]
                s.quad(*c, (math.cos(am), 0, math.sin(am)))
                s.of("metal", "#22282a")
            s.lathe([(0, 0), (0.02, 0.01), (0.03, 0.03), (q * 0.8, 0.05), (q * 0.8, 0.065)], 6, 10)
            s.lathe([(q * 1.2, 0.335), (q * 1.2, 0.355), (q * 0.6, 0.45), (q * 0.35, 0.47), (0.02, 0.5), (0.015, 0.54), (0, 0.55)], 6, 10)
        s.bulb((sx * 0.52, 2.3, 0), (1.0, 0.72, 0.42))
    s.stop((0, 0.5, 0), (0.42, 1.0, 0.42)).stop((0, 2.0, 0), (0.15, 2.2, 0.15))
    return s


def wall_lamp():
    """A lantern on an iron bracket, by a door or an arch."""
    s = Shape("wall_lamp", "metal")
    s.of("metal", "#2a2826")
    s.box((0, 0, 0.012), (0.1, 0.34, 0.024), 0.006)
    s.tube([(0, 0.1, 0.02), (0, 0.16, 0.2), (0, 0.14, 0.38), (0, 0.06, 0.42)], [0.013, 0.012, 0.011, 0.009], 7)
    s.tube([(0, -0.12, 0.02), (0, -0.06, 0.13), (0, 0.1, 0.24)], 0.009, 6)
    r = random.Random(4800)
    lantern(s, (0, -0.46, 0.42), 0.46, "#d8a040", r, 6)
    s.bulb((0, -0.5, 0.46), (1.0, 0.7, 0.4))
    return s


def arm_lamp():
    """A street lamp on an arm from a house's wall: its plate, its conduit up from below, the head over the road."""
    s = Shape("arm_lamp", "metal")
    s.of("metal", "#6b6f70")
    s.box((0, 0.1, 0.012), (0.16, 0.42, 0.024), 0.004)
    s.tube([(0, 0.0, 0.02), (0, 0.10, 0.36), (0, 0.26, 0.86), (0, 0.33, 1.16)], 0.024, 8)
    s.tube([(0, 0.26, 0.02), (0, 0.27, 0.46)], 0.010, 6)
    s.of("cable", "#1c1c1c")
    s.tube([(0.05, -1.5, 0.014), (0.05, -0.08, 0.014)], 0.012, 6)
    s.of("metal", "#8b8f8e")
    s.box((0, 0.36, 1.40), (0.20, 0.085, 0.56), 0.03)
    s.box((0, 0.385, 1.16), (0.12, 0.07, 0.16), 0.02)
    s.of("glow", (1.0, 0.80, 0.56))
    s.box((0, 0.308, 1.46), (0.15, 0.024, 0.36), 0.008)
    return s


# ---- On walls

def posters(k):
    """Bills pasted by a corner, over one another, one half torn away."""
    s = Shape("posters_%d" % k, "plaster")
    r = random.Random(4900 + k)
    n = (4, 6, 3)[k]
    for i in range(n):
        u0, v0, u1, v1 = POSTERS[(i * 3 + k * 5) % 16]
        w = r.uniform(0.42, 0.62)
        h = w * r.uniform(1.25, 1.4)
        x = (i - (n - 1) / 2) * 0.5 + r.uniform(-0.05, 0.05)
        y = r.uniform(-0.18, 0.18) + (0.35 if k == 1 and i % 2 else 0)
        roll = r.uniform(-4, 4)
        torn = r.random() < 0.35
        ph = r.uniform(0, 9)
        s.of("print", (0.94, 0.92, 0.88))
        with s.go(at(x, y, 0.006 + 0.0025 * i, roll=roll)):
            # (Cut square prints out of the sheet's square cells: the paper is taller than wide, so its cell is stretched.)
            edge = (lambda u: 0.0) if not torn else (lambda u: 0.42 * max(0.0, u - 0.45) + 0.05 * math.sin(u * 17 + ph) * (u > 0.4))
            s.sheet(lambda u, v: ((u - 0.5) * w, -h / 2 + h * (v * (1 - edge(u))), 0.004 * math.sin(u * 9 + ph) * math.sin(v * 7) + (0.05 * max(0, v - 0.85) if torn else 0)), 10, 6,
                    uv=lambda u, v: (u0 + (u1 - u0) * u, v1 - (v1 - v0) * v * (1 - edge(u))))
    return s


def advert(k):
    """An advertisement painted on the wall, sun-bleached (3.4 by 1.7 m)."""
    s = Shape("advert_%d" % k, "plaster")
    u0, v0, u1, v1 = ADVERTS[k]
    s.of("mural", (1, 1, 1))
    s.quad((-1.7, -0.85, 0.008), (1.7, -0.85, 0.008), (1.7, 0.85, 0.008), (-1.7, 0.85, 0.008), (0, 0, 1), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
    return s


def name_board():
    """A shop's name on the painted band over its window (2.5 by 0.34 m): which one is the instance's own."""
    from sheets import BOARDS
    s = Shape("name_board", "metal")
    s.of("metal", "#4a4a48")
    s.box((0, 0, 0.012), (2.56, 0.4, 0.024), 0.004)
    board(s, (0, 0, 0.0255), 2.5, 0.34, BOARDS[0], mat="sign")
    return s


def plate(k):
    """A street's name on its corner (each city's own style: sheet `print`, PLATES)."""
    s = Shape("plate_%d" % k, "metal")
    w, h = 0.86, 0.215
    s.of("metal", "#b8b8b4")
    s.box((0, 0, 0.012), (w + 0.03, h + 0.03, 0.02), 0.004)
    board(s, (0, 0, 0.0235), w, h, PLATES[k])
    for x in (-w / 2 + 0.03, w / 2 - 0.03):
        s.of("metal", IRON)
        with s.go(at(x, 0, 0.024, pitch=90)):
            s.lathe([(0, 0), (0.008, 0), (0.006, 0.004), (0, 0.005)], 8)
    return s


def number(k):
    """A house's number, enamelled."""
    s = Shape("number_%d" % k, "metal")
    s.of("metal", "#d8d8d4")
    s.box((0, 0, 0.006), (0.17, 0.17, 0.01), 0.003)
    board(s, (0, 0, 0.012), 0.16, 0.16, NUMBERS[k])
    return s


def banner(k):
    """A cloth banner lettered by hand, tied across a front."""
    s = Shape("banner_%d" % k, "cloth")
    r = random.Random(5000 + k)
    u0, v0, u1, v1 = BANNERS[k]
    L, h = 4.2, 0.7
    p = r.uniform(0, 9)
    s.of("printcloth", (1, 1, 1))
    s.sheet(lambda u, v: ((u - 0.5) * L, drop(u, 0.1) - h * v, 0.05 + 0.045 * math.sin(u * 13 + p) * (0.4 + v)), 28, 5, False, uv=lambda u, v: (u0 + (u1 - u0) * u, v0 + (v1 - v0) * v), sway=lambda u, v: 0.16 + 0.35 * v * math.sin(math.pi * u))
    # (Its back, a finger's breadth behind: the cloth is drawn from both sides.)
    s.sheet(lambda u, v: ((0.5 - u) * L, drop(1 - u, 0.1) - h * v, 0.04 + 0.045 * math.sin((1 - u) * 13 + p) * (0.4 + v)), 28, 5, False, uv=lambda u, v: (u0 + 0.0002, v0 + (v1 - v0) * 0.02), sway=lambda u, v: 0.16 + 0.35 * v * math.sin(math.pi * u))
    s.of("sack", "#b0a080")
    for sx in (-1, 1):
        for y in (0.0, -h):
            s.tube([(sx * L / 2, y, 0.05), (sx * (L / 2 + 0.3), y + 0.05, 0.01)], 0.005, 5)
    return s


def meters():
    """Electricity meters in a row under a tin roof, their pipes going everywhere."""
    s = Shape("meters", "metal")
    r = random.Random(5100)
    s.of("wood", "#6a5238")
    s.box((0, 0, 0.02), (1.3, 0.62, 0.03), 0.004)
    for i in range(4):
        x = (i - 1.5) * 0.31
        s.of("paint", ("#5a605c", "#2f3436", "#b8b4a8", "#4a5254")[i])
        s.box((x, r.uniform(-0.03, 0.03), 0.1), (0.19, 0.3, 0.13), 0.012)
        s.of("glass", "#c8ccc4")
        s.box((x, 0.05, 0.168), (0.13, 0.09, 0.01), 0.002)
        s.of("cable", "#161616")
        for j in range(2):
            q = x + (j - 0.5) * 0.06
            s.tube([(q, -0.14, 0.09), (q + r.uniform(-0.05, 0.05), -0.3, 0.05), (q + r.uniform(-0.12, 0.12), -0.5, 0.03), (0.6, -0.62 - 0.02 * i, 0.03)], 0.008, 5)
    s.of("tin", "#8a8a84")
    s.sheet(lambda u, v: ((0.5 - u) * 1.45, 0.42 - 0.09 * v + 0.012 * math.sin(u * 60), 0.0 + 0.32 * v), 40, 2, True)
    s.of("metal", "#8c8c88")
    s.pole((0.6, -0.6, 0.03), (0.6, 2.4, 0.03), 0.02, 8)
    s.pole((-0.55, 0.3, 0.03), (-0.55, 2.4, 0.03), 0.014, 8)
    return s


def drip():
    """An air conditioner's water pipe down a wall, its green stain, a tin under it."""
    s = Shape("drip", "metal")
    s.of("plastic", "#c8c8c0")
    s.tube([(0, 2.7, 0.02), (0.01, 2.0, 0.025), (-0.015, 1.1, 0.02), (0.0, 0.35, 0.03), (0.02, 0.25, 0.09)], 0.009, 6)
    s.of("tin", "#a8a49a")
    with s.go(at(0.03, 0, 0.12)):
        s.lathe([(0, 0), (0.09, 0), (0.12, 0.2), (0.122, 0.2), (0.115, 0.19), (0.088, 0.015), (0, 0.015)], 16)
        s.of("water", "#4a5a58")
        s.disc(0.1, 0.12, True, 14)
    return s


def dish(k):
    """A satellite dish: 0 on a wall's arm, 1 on a roof's foot."""
    s = Shape("dish_%d" % k, "metal")
    s.of("rust" if k else "metal", "#8a8074" if k else GALV)
    if k == 0:
        s.box((0, 0, 0.01), (0.14, 0.2, 0.02), 0.004)
        s.tube([(0, 0, 0.02), (0, 0.02, 0.3), (0, 0.25, 0.38)], 0.02, 8)
        c = (0, 0.42, 0.4)
    else:
        s.pole((0, 0, 0), (0, 0.8, 0), 0.03, 10)
        for i in range(3):
            a = TAU * i / 3
            s.beam((0, 0.45, 0), (0.45 * math.cos(a), 0.02, 0.45 * math.sin(a)), 0.03, 0.03)
            s.of("concrete", "#9a958a")
            s.box((0.45 * math.cos(a), 0.06, 0.45 * math.sin(a)), (0.2, 0.12, 0.2), 0.01)
            s.of("rust", "#8a8074")
        c = (0, 0.95, 0.08)
    q = 0.45 if k == 0 else 0.62
    with s.go(at(*c, yaw=25, pitch=52)):
        s.of("paint", "#d4d2c8")
        prof = [(0.0, 0.0), (q * 0.35, 0.02), (q * 0.7, 0.075), (q, 0.155)]
        s.lathe(prof, 26, 60)
        s.lathe([(q, 0.155), (q * 0.995, 0.162), (q * 0.7, 0.085), (q * 0.35, 0.03), (0, 0.01)], 26, 60)
        s.of("metal", GALV)
        s.tube([(0, 0.1, -q), (0, 0.42, -q * 0.35), (0, 0.5, -0.03)], 0.012, 6)
        s.of("plastic", "#c8c8c4")
        s.pole((0, 0.5, -0.05), (0, 0.4, 0.0), 0.03, 10)
    return s


def wall_goods(k):
    """What a shop hangs on the wall beside its door: 0 gowns on a rail, 1 brooms, buckets and pots, 2 carpets, 3 copper
    trays, 4 baskets, bags and hats of palm leaf, 5 shoes and belts."""
    s = Shape("wall_goods_%d" % k, "cloth" if k in (0, 2) else "metal")
    r = random.Random(5200 + k)
    w = 2.2
    if k == 0:
        s.of("metal", STEEL)
        s.pole((-w / 2, 2.25, 0.3), (w / 2, 2.25, 0.3), 0.013, 7)
        for x in (-w / 2 + 0.1, w / 2 - 0.1):
            s.beam((x, 2.25, 0.0), (x, 2.25, 0.32), 0.02, 0.02, 0.0)
        x = -w / 2 + 0.18
        while x < w / 2 - 0.1:
            garment(s, x, 2.15, 0.3, r, shade(rgb(r.choice(BRIGHT + GOWNS)), r.uniform(0.85, 1.05)), r.uniform(1.0, 1.4), 0.46, r.uniform(55, 80), shade(rgb("#c8a450"), 0.9) if r.random() < 0.4 else None)
            x += r.uniform(0.1, 0.16)
        for x in (-0.72, 0.0, 0.72):
            garment(s, x, 2.75, 0.06, r, rgb(r.choice(BRIGHT)), 1.1, 0.5, r.uniform(-3, 3), rgb("#d8c070"), wind=0.2)
    elif k == 1:
        for i in range(7):
            x = -w / 2 + 0.12 + i * 0.12
            s.of("wood", "#b89a68")
            s.pole((x, 0.1, 0.16), (x + r.uniform(-0.03, 0.03), 1.5, 0.04), 0.012, 6)
            s.of("reed", r.choice(("#c8a860", "#a83a2a", "#3a6a9a")))
            with s.go(at(x, 0.0, 0.17)):
                s.lathe([(0.075, 0.0), (0.05, 0.22), (0.02, 0.3)], 9)
        cols = ("#2a6ab0", "#c83a2a", "#2a8a4a", "#d8a82a", "#a83a7a")
        for i in range(9):
            x, y = -0.05 + (i % 3) * 0.42, 0.55 + (i // 3) * 0.62
            s.of("plastic", cols[i % 5])
            with s.go(at(x, y, 0.2, pitch=68)):
                q = r.uniform(0.14, 0.19)
                s.lathe([(q * 0.7, -0.12), (q, 0.12), (q * 1.05, 0.125), (q * 1.0, 0.135), (q * 0.68, -0.11), (0, -0.11)], 18)
                s.disc(q * 0.7, -0.12, False, 18)
        for i in range(5):
            s.of("metal", "#b8bab6")
            with s.go(at(-0.9 + i * 0.36, 2.35, 0.03, pitch=82)):
                q = 0.1 + 0.02 * i
                s.lathe([(0, 0), (q, 0.0), (q * 1.05, 0.08), (q, 0.08), (q * 0.95, 0.01), (0, 0.01)], 18)
    elif k == 2:
        for i in range(2):
            s.of("wood", "#5c4228")
            hung(s, (i - 0.5) * 1.12, 2.7, 0.08, 1.06, 1.9, CARPETS[(i * 5 + 3) % 12], r, back=0.04)
        s.of("wood", "#5c4228")
        s.pole((-w / 2, 2.68, 0.08), (w / 2, 2.68, 0.08), 0.022, 8)
    elif k == 3:
        for i in range(11):
            q = r.uniform(0.13, 0.3)
            x, y = -0.85 + (i % 4) * 0.56 + (i // 4) * 0.1, 1.0 + (i // 4) * 0.62 + r.uniform(-0.06, 0.06)
            s.of("brass", r.choice(("#b98a44", "#b4713c", "#a8a49a")))
            with s.go(at(x, y, 0.02 + 0.02 * (i % 2), pitch=88)):
                s.lathe([(0, 0), (q * 0.3, 0.0), (q * 0.32, 0.006), (q * 0.8, 0.004), (q * 0.86, 0.018), (q, 0.03), (q * 0.99, 0.034), (q * 0.86, 0.024), (0, 0.008)], 28, 30)
    elif k == 4:
        for i in range(10):
            q = r.uniform(0.14, 0.24)
            x, y = -0.85 + (i % 4) * 0.55, 1.05 + (i // 4) * 0.62 + r.uniform(-0.06, 0.06)
            s.of("reed", shade(rgb(r.choice(("#c8a868", "#b0905a", "#d0b478"))), r.uniform(0.8, 1.1)))
            with s.go(at(x, y, 0.03, pitch=80)):
                s.lathe([(0, 0), (q * 0.6, 0.0), (q, 0.16), (q * 1.02, 0.17), (q * 0.97, 0.17), (q * 0.58, 0.012), (0, 0.012)] if i % 3 else [(q * 1.2, 0.0), (q * 0.6, 0.012), (q * 0.5, 0.12), (0.0, 0.14)], 20, 30)
                s.of("reed", r.choice(("#8a2a24", "#2a5a4a", "#c8a868")))
                s.lathe([(q * 0.8, 0.082), (q * 0.86, 0.11)], 20) if i % 3 else None
    else:
        for j in range(4):
            s.of("wood", "#8a7050")
            s.box((0, 0.7 + j * 0.42, 0.1), (w, 0.02, 0.2), 0.003)
            for i in range(9):
                x = (i - 4) * 0.23
                for q in (-0.045, 0.045):
                    s.of("leather", shade(rgb(r.choice(("#5a3018", "#7a4a24", "#2a1c14", "#a8783a", "#8a2a1c"))), r.uniform(0.8, 1.1)))
                    with s.go(at(x + q, 0.715 + j * 0.42, 0.1)):
                        s.sheet(lambda u, v: (0.036 * math.cos(TAU * -u) * (0.75 + 0.35 * v), 0.045 * (0.4 + math.sin(math.pi * 0.5 * (1 - v))) * max(0, math.sin(TAU * -u)) , -0.11 + 0.22 * v), 8, 5, True)
    return s


def spray(s, p, way, long_, r, green, petal=None, leaf=0.075):
    """One shoot of a climber from `p` along `way`, hanging more the longer it is: leaves by turns on its two sides,
    folded along the middle and pointed, dark at its foot and light at its tip; `petal`: its last leaves are bracts, in threes."""
    n = max(4, int(long_ / 0.026))
    q, w = p, unit(way)
    pts = [q]
    tone = r.uniform(0.75, 1.1)
    for i in range(n):
        t = (i + 1) / n
        w = unit((w[0] + r.uniform(-0.09, 0.09), w[1] - 0.075 - 0.05 * t, w[2] + r.uniform(-0.06, 0.05)))
        q = add(q, w, long_ / n)
        q = (q[0], q[1], max(0.025, q[2]))
        pts.append(q)
        head = math.degrees(math.atan2(w[0], w[2]))
        flower = petal and t > 0.45 and r.random() < 0.85
        for turn in ((r.uniform(0, 360), 120, 240) if flower else ((-1) ** i,)):
            big = leaf * r.uniform(0.7, 1.15) * (0.72 if flower else 1.0 - 0.3 * t)
            if flower:
                s.of("leaf", shade(rgb(petal), r.uniform(0.72, 1.12) * tone))
                yaw, pitch, roll = turn if turn > 119 else 0, (r.uniform(30, 78) if w[1] < -0.35 else r.uniform(-75, -25)), r.uniform(-25, 25)
            else:
                c = rgb(green)
                s.of("leaf", shade((c[0] * (1 + 0.35 * t), c[1] * (1 + 0.12 * t), c[2]), r.uniform(0.7, 1.05) * tone * (0.62 + 0.5 * t)))
                yaw, pitch, roll = head + turn * r.uniform(35, 80), r.uniform(5, 60), r.uniform(-35, 35)
            with s.go(at(*q, yaw=yaw, pitch=pitch, roll=roll)):
                s.sheet(lambda u, v: ((2 * u - 1) * big * 0.42 * math.sin(math.pi * v ** 0.72) ** 0.85, (0.10 if flower else 0.16) * big * abs(2 * u - 1) - 0.22 * big * v * v, big * v), 2, 3 if flower else 2, sway=lambda u, v: 0.05 + 0.10 * t)
    s.of("bark", "#6d6238")
    s.tube(pts[::3] + ([pts[-1]] if (len(pts) - 1) % 3 else []), [0.0035] * (len(pts[::3]) + (1 if (len(pts) - 1) % 3 else 0)), 3, caps=False)


def vine(k):
    """Bougainvillea or jasmine up a wall and over a door (0 magenta, 1 white): old stems, boughs along the wall's top, shoots
    from all along them, hanging, the flowers where the sun is."""
    s = Shape("vine_%d" % k, "cloth")
    r = random.Random(5300 + k)
    boughs = []
    for i in range(3):
        x = r.uniform(-0.1, 0.1)
        top = (x * 2 + (i - 1) * 0.24, 2.0 + 0.1 * i, 0.06)
        boughs.append(([(x, 0, 0.08), (x + r.uniform(-0.08, 0.08), 0.7, 0.05), (x * 1.5 + (i - 1) * 0.08, 1.4, 0.06), top], [0.034, 0.028, 0.022, 0.017]))
        for e in (-1, 1, -1, 1):
            far = r.uniform(0.35, 1.45) * e
            y = r.uniform(2.05, 2.9)
            boughs.append(([top, (top[0] + far * 0.3, top[1] + (y - top[1]) * 0.7, 0.09), (top[0] * 0.5 + far * 0.7, y, 0.11), (far, y - r.uniform(0.05, 0.22), 0.13)], [0.016, 0.012, 0.008, 0.004]))
    s.of("bark", "#75644c")
    for pts, w in boughs:
        s.tube(pts, w, 7)
    petal, green = ("#c02a6c", "#4c7030") if k == 0 else ("#ece8dc", "#3f662c")
    count = 0
    while count < (400 if k == 0 else 380):
        pts, _ = boughs[r.randrange(len(boughs))]
        g = r.uniform(0, len(pts) - 1.001)
        i = int(g)
        p = add(pts[i], sub(pts[i + 1], pts[i]), g - i)
        if p[1] < 1.2 or p[1] < 1.8 and r.random() < 0.6:
            continue
        count += 1
        a = r.gauss(0, 0.9)
        up = r.uniform(-0.5, 1.0) if p[1] > 2.3 else r.uniform(-0.7, 0.4)
        long_ = r.uniform(0.18, 0.44) * (1.35 if r.random() < 0.12 else 1.0)
        spray(s, p, (math.sin(a) * 1.0 + 0.35 * p[0], up, r.uniform(0.15, 0.95)), long_, r, green, petal if r.random() < (0.62 if k == 0 else 0.34) else None, 0.07 if k == 0 else 0.055)
    return s


def make():
    out = [wires(L) for L in WIRES] + [washing(L) for L in WASHING] + [flags(L) for L in FLAGS] + [bulbs(L) for L in BULBS] + [lanterns(L) for L in LANTERNS]
    out += [strips(L) for L in STRIPS] + [mats(L) for L in (4, 6)] + [pole_wires(), pole_lamp(0), pole_lamp(1), wall_lamp(), arm_lamp()]
    out += [posters(k) for k in range(3)] + [advert(k) for k in range(4)] + [name_board()] + [plate(k) for k in range(32)] + [number(k) for k in range(12)] + [banner(k) for k in range(4)]
    out += [meters(), drip(), dish(0), dish(1)] + [wall_goods(k) for k in range(6)] + [vine(0), vine(1)]
    return out
