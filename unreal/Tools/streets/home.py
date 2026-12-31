"""What stands in the houses that are open: the majlis (cushions along the walls, with their arm rests), the
rug and the coffee on it, carpets on the walls, a lantern under the ceiling, a chest, a low table, shelves.
Set out in a district by Tools/import_rooms.py. A thing's own +z looks into the room, its back to the wall."""

import math
import random

from kit import TAU, Shape, add, at, rgb, shade
from market import bowl, hung, lantern
from shops import shelves
from sheets import CARPETS

KILIMS = (2, 5, 8, 11)
RUGS = tuple(k for k in range(12) if k not in KILIMS)
# A house's cloth, in the order the map's own five colours have (scenes/maps/city_map.gd _furnish): the plain
# weave, its darker sides, the band's kilim and the cord round its edge.
CLOTHS = (("#8e2018", "#6a1812", 11, "#d8c08a"), ("#6a1424", "#4c0f1a", 2, "#c8a050"), ("#2c4c34", "#1f3626", 8, "#d8c08a"),
          ("#a8752a", "#7c541c", 5, "#5a1c14"), ("#243a62", "#1a2a48", 11, "#d8c8a0"))


def _round(t, p=0.32):
    """Along a cushion's side, -1 to 1: how far out, and how full it is there. Its corners are close together."""
    a = t * math.pi / 2
    return math.copysign(abs(math.sin(a)) ** p, a), abs(math.cos(a)) ** p


def pillow(s, w, h, t, cloth, bands, sides=None, r=None, nu=12, nv=14, flat=False):
    """A stuffed cushion lying in the plane of x and y, its front to +z: `w`, `h`, `t` thick. `bands`: the parts
    of its height (0 to 1) with the kilim woven in. `flat`: its back is flat (it lies on something)."""
    plain, dark, kilim, cord = cloth
    r = r or random.Random(1)
    u0, v0, u1, v1 = CARPETS[kilim]
    slack = [r.uniform(-1, 1) for _ in range(6)]

    def front(u, v):
        x, fx = _round(2 * u - 1)
        y, fy = _round(2 * v - 1)
        # (Sat on: hollows, never quite even.)
        sat = 1.0 - 0.10 * math.exp(-((x - 0.2 * slack[0]) ** 2 * 3 + (y - 0.2 * slack[1]) ** 2 * 3)) + 0.02 * math.sin(5 * x + 3 * slack[2]) * math.sin(4 * y + 3 * slack[3])
        return (w / 2 * x, h / 2 * y, (t if flat else t / 2) * fx * fy * sat)

    def strip(a, b, woven):
        n = max(1, round(nv * (b - a)))
        if woven:
            s.of("carpet", (0.92, 0.92, 0.92))
            long_ = w / 0.98 * 0.62
            s.sheet(lambda u, v: front(u, a + (b - a) * v), nu, n, uv=lambda u, v: (u0 + (u1 - u0) * (0.06 + 0.88 * ((u - 0.5) * min(1.0, long_ * 1.6) + 0.5)), v0 + (v1 - v0) * (0.045 + 0.105 * (1 + round((b - a) / 0.2) * v))))
        else:
            s.of("carpet_plain", plain)
            s.sheet(lambda u, v: front(u, a + (b - a) * v), nu, n, uv=lambda u, v: (u * w, (a + (b - a) * v) * h))
    edge = 0.0
    for a, b in bands:
        if a > edge:
            strip(edge, a, False)
        strip(a, b, True)
        edge = b
    if edge < 1.0:
        strip(edge, 1.0, False)
    s.of("carpet_plain", dark)
    if not flat:
        def back(u, v):
            x, y, z = front(1 - u, v)
            return (x, y, -z)
        s.sheet(back, nu, nv // 2, uv=lambda u, v: (u * w, v * h))
    # The cord sewn round it.
    s.of("carpet_plain", cord)
    ring = []
    for i in range(28):
        a = TAU * i / 28
        c, d = math.cos(a), math.sin(a)
        k = (abs(c) ** 9 + abs(d) ** 9) ** (-1 / 9)
        ring.append((w / 2 * c * k * 1.002, h / 2 * d * k * 1.002, 0.012 if flat else 0.0))
    s.tube(ring, 0.006, 5, close=True)


LYING = dict(pitch=-90)      # (a pillow's front turned up)


def seat(k):
    """A place on the floor against the wall, a metre of it: the mattress and the back's cushion."""
    s = Shape("home_seat_%d" % k, "cloth")
    r = random.Random(40 + k)
    cloth = CLOTHS[k]
    with s.go(at(0, 0.0, 0.37, **LYING)):
        pillow(s, 1.015, 0.72, 0.17, cloth, ((0.10, 0.30),), r=r, flat=True)
    with s.go(at(0, 0.37, 0.115, pitch=-9)):
        pillow(s, 0.985, 0.44, 0.19, cloth, ((0.30, 0.70),), r=r)
    return s


def rest(k):
    """The arm's cushion between two places."""
    s = Shape("home_rest_%d" % k, "cloth")
    plain, dark, kilim, cord = CLOTHS[k]
    with s.go(at(0, 0.285, 0.43, **LYING)):
        pillow(s, 0.26, 0.5, 0.25, (dark, dark, kilim, cord), ((0.2, 0.8),), r=random.Random(60 + k), nu=10, nv=12)
    return s


def rug(k):
    """A carpet one by one (its instance's size is the rug's), long along x, with its fringes."""
    s = Shape("home_rug_%d" % k, "cloth")
    r = random.Random(80 + k)
    u0, v0, u1, v1 = CARPETS[(RUGS + KILIMS[:2])[k]]
    p = [r.uniform(0, 6) for _ in range(4)]

    def f(u, v):
        x, z = u - 0.5, v - 0.5
        lift = 0.0025 * (math.sin(9 * x + p[0]) * math.sin(5 * z + p[1]) + 1) + 0.004 * max(0.0, math.sin(4 * z + p[2])) * max(0.0, abs(x) * 2 - 0.9) * 10
        return (x, 0.012 + lift, -z)
    s.of("carpet", (0.86, 0.83, 0.78))
    s.sheet(f, 24, 16, uv=lambda u, v: (u0 + (u1 - u0) * v, v0 + (v1 - v0) * u))
    s.of("cloth", "#d8caa6")
    for side in (-1, 1):
        for i in range(64):
            z = -0.495 + 0.99 * (i + 0.5) / 64 + r.uniform(-0.002, 0.002)
            y = f(0.5 + side * 0.5, 0.5 - z)[1]
            q, e = r.uniform(0.016, 0.021), r.uniform(-0.004, 0.004)
            a, b = (side * 0.5, y, z - 0.0045), (side * 0.5, y, z + 0.0045)
            c, d = (side * (0.5 + q), 0.003, z + e + 0.002), (side * (0.5 + q), 0.003, z + e - 0.002)
            s.quad(*((a, b, c, d) if side > 0 else (b, a, d, c)), n=(0, 1, 0))
    return s


def dallah(s, c, q, col="#b48a3c", yaw=0.0):
    """The coffee's pot: its waist, its beak, its lid's crescent."""
    with s.go(at(*c, yaw=yaw, scale=q)):
        s.of("brass", col)
        s.lathe([(0, 0.0), (0.075, 0.0), (0.078, 0.012), (0.07, 0.03), (0.086, 0.07), (0.084, 0.1), (0.055, 0.15), (0.042, 0.18), (0.046, 0.2), (0.062, 0.215), (0.064, 0.222), (0.05, 0.236), (0.03, 0.262), (0.012, 0.29), (0.006, 0.31), (0.011, 0.318), (0.004, 0.335), (0, 0.338)], 22, 32)
        s.tube([(0.05, 0.165, 0), (0.085, 0.19, 0), (0.125, 0.225, 0), (0.15, 0.222, 0), (0.158, 0.205, 0)], [0.016, 0.013, 0.009, 0.007, 0.004], 8)
        s.tube([(-0.05, 0.205, 0), (-0.095, 0.212, 0), (-0.122, 0.185, 0), (-0.12, 0.135, 0), (-0.098, 0.095, 0), (-0.08, 0.088, 0)], 0.0075, 7)


def finjan(s, c, r):
    """A coffee cup without a handle."""
    s.of("enamel", "#ece6d8")
    with s.go(at(*c)):
        s.lathe([(0, 0.0), (0.012, 0.0), (0.015, 0.006), (0.025, 0.03), (0.028, 0.046), (0.0255, 0.046), (0.021, 0.026), (0, 0.012)], 12, 40)
        s.of("enamel", r.choice(("#8a2a1c", "#1f4a6a", "#a87a24")))
        s.lathe([(0.0262, 0.032), (0.0283, 0.042)], 12)


def tray(s, r0, y, col="#b89048"):
    s.of("brass", col)
    with s.go(at(0, y, 0)):
        s.lathe([(0, 0.0), (r0 * 0.9, 0.0), (r0, 0.018), (r0 * 1.02, 0.02), (r0 * 0.9, 0.006), (r0 * 0.55, 0.0055), (r0 * 0.54, 0.008), (r0 * 0.5, 0.008), (r0 * 0.49, 0.0055), (0, 0.0055)], 32, 30)


def dates(s, c, r, n=26):
    bowl(s, c, 0.1, 0.05, "#c8c4ba", "metal")
    for i in range(n):
        q = 0.075 * math.sqrt(i / n)
        a = i * 2.4
        s.of("skin", shade(rgb(r.choice(("#4a2210", "#5c2c12", "#3a1a0c"))), r.uniform(0.8, 1.2)))
        with s.go(at(c[0] + q * math.cos(a), c[1] + 0.052 + 0.02 * (1 - q / 0.075), c[2] + q * math.sin(a), yaw=r.uniform(0, 360)).then(at(0, 0, 0, roll=r.uniform(-20, 20)))):
            s.ball((0, 0, 0), 0.012, 7, 5, squash=1.0)


def coffee(k):
    """In the middle of the rug: the coffee on its tray, dates, the incense."""
    s = Shape("home_coffee_%d" % k, "metal")
    r = random.Random(100 + k)
    if k:
        # On a low round table, its legs crossed.
        s.of("wood", "#5a3822")
        for i in range(6):
            a, b = TAU * i / 6, TAU * (i + 1) / 6
            s.beam((0.3 * math.cos(a), 0.0, 0.3 * math.sin(a)), (0.3 * math.cos(b), 0.3, 0.3 * math.sin(b)), 0.028, 0.02)
            s.beam((0.3 * math.cos(b), 0.0, 0.3 * math.sin(b)), (0.3 * math.cos(a), 0.3, 0.3 * math.sin(a)), 0.028, 0.02)
        tray(s, 0.4, 0.3)
        y = 0.307
    else:
        for i in range(3):
            a = TAU * i / 3
            s.of("brass", "#8a6a30")
            s.lathe([(0, 0), (0, 0)], 3) if False else s.ball((0.25 * math.cos(a), 0.012, 0.25 * math.sin(a)), 0.014, 8, 5)
        tray(s, 0.36, 0.024)
        y = 0.031
    dallah(s, (0.02, y, -0.11), 1.0, yaw=-50)
    for i in range(5):
        a = 0.5 + i * 0.42
        finjan(s, (0.21 * math.cos(a), y, 0.21 * math.sin(a)), r)
    dates(s, (-0.17, y, 0.06), r)
    if not k:
        dallah(s, (0.52, 0.0, -0.18), 1.25, "#9a7434", yaw=130)
        # The incense burner, its four horns.
        with s.go(at(-0.5, 0.0, -0.2, yaw=20)):
            s.of("wood", "#5a3420")
            s.box((0, 0.012, 0), (0.12, 0.024, 0.12), 0.004)
            s.box((0, 0.06, 0), (0.05, 0.08, 0.05), 0.004)
            s.box((0, 0.125, 0), (0.11, 0.06, 0.11), 0.005)
            s.of("brass", "#b48a3c")
            for sx in (-1, 1):
                for sz in (-1, 1):
                    s.beam((sx * 0.048, 0.15, sz * 0.048), (sx * 0.06, 0.2, sz * 0.06), 0.014, 0.014, 0.002)
                    s.ball((sx * 0.056, 0.125, sz * 0.056), 0.006, 6, 4)
            s.of("ember", (1.0, 0.42, 0.16))
            for i in range(5):
                s.ball((0.02 * math.cos(i * 1.3), 0.158, 0.02 * math.sin(i * 1.3)), 0.011, 6, 4)
    return s


def chest():
    """The bride's chest: dark wood, brass nails in rows, a lock's plate."""
    s = Shape("home_chest", "wood")
    r = random.Random(7)
    w, h, d = 1.05, 0.5, 0.5
    s.of("wood", "#4a2a18")
    for x in (-w / 2 + 0.07, w / 2 - 0.07):
        for z in (0.07, d - 0.07):
            s.box((x, 0.05, z), (0.09, 0.1, 0.09), 0.006)
    s.box((0, 0.1 + h / 2, d / 2), (w, h, d), 0.008)
    s.of("wood", "#5a341e")
    s.box((0, 0.1 + h + 0.035, d / 2), (w + 0.03, 0.07, d + 0.03), 0.01)
    s.of("brass", "#b8903e")
    z = d + 0.001
    for x0, x1 in ((-0.49, -0.19), (-0.15, 0.15), (0.19, 0.49)):
        for i in range(9):
            t = x0 + (x1 - x0) * i / 8
            for y in (0.16, 0.53):
                s.ball((t, y, z), 0.0105, 7, 4, squash=1.0)
        for i in range(1, 9):
            y = 0.16 + 0.37 * i / 9
            for x in (x0, x1):
                s.ball((x, y, z), 0.0105, 7, 4)
        cx, cy = (x0 + x1) / 2, 0.345
        for ring, n in ((0.105, 14), (0.06, 8), (0.0, 1)):
            for i in range(n):
                a = TAU * i / n
                s.ball((cx + ring * math.cos(a), cy + ring * math.sin(a), z), 0.012, 7, 4)
    s.box((0, 0.575, d + 0.018), (0.12, 0.13, 0.006), 0.002)
    s.of("metal", "#3a342c")
    s.box((0, 0.545, d + 0.03), (0.05, 0.06, 0.022), 0.006)
    s.of("brass", "#a07c34")
    for x in (-w / 2 - 0.004, w / 2 + 0.004):
        s.tube([(x, 0.4, d / 2 - 0.09), (x + math.copysign(0.02, x), 0.34, d / 2 - 0.07), (x + math.copysign(0.02, x), 0.34, d / 2 + 0.07), (x, 0.4, d / 2 + 0.09)], 0.008, 6)
    # Folded blankets on it.
    y = 0.67
    for i, col in enumerate(("#a8322a", "#d8c49a", "#2c5a5a")):
        hh = r.uniform(0.05, 0.075)
        s.of("carpet_plain", col)
        s.box((r.uniform(-0.03, 0.03), y + hh / 2, d / 2), (0.6 - i * 0.03, hh, 0.38 - i * 0.02), 0.022)
        y += hh
    s.stop((0, 0.33, d / 2), (w, 0.66, d))
    return s


def shelf(k):
    """Open shelves against the wall."""
    s = Shape("home_shelf_%d" % k, "wood")
    r = random.Random(20 + k)
    w, h, d = 0.96, 1.7, 0.3
    s.of("wood", "#5c3c24" if k else "#6e4a2c")
    for x in (-w / 2, w / 2):
        s.box((x, h / 2, d / 2), (0.03, h, d), 0.004)
    s.box((0, h, d / 2), (w + 0.08, 0.035, d + 0.03), 0.005)
    s.box((0, h / 2, 0.012), (w, h, 0.014), 0.0)
    if k:
        shelves(s, r, "jars", 0.0, -w / 2 + 0.02, w / 2 - 0.02, 5, 1.42)
    else:
        for j in range(4):
            y = 0.18 + 0.4 * j
            s.of("wood", "#6e4a2c")
            s.box((0, y - 0.012, d / 2), (w - 0.03, 0.024, d - 0.02), 0.003)
            x = -w / 2 + 0.06
            if j == 1:
                dallah(s, (-0.3, y, 0.15), 1.0, yaw=-30)
                dallah(s, (-0.06, y, 0.15), 0.8, "#a86a3a", yaw=-60)
                bowl(s, (0.26, y, 0.15), 0.12, 0.07, "#b8b4aa", "metal")
                continue
            while x < w / 2 - 0.1:
                # Books standing, some leaning; a gap now and then.
                bw, bh = r.uniform(0.022, 0.05), r.uniform(0.19, 0.27)
                if r.random() < 0.12:
                    x += r.uniform(0.05, 0.14)
                s.of("leather", shade(rgb(r.choice(("#5a1c14", "#1c3a2a", "#20304e", "#6a4a1c", "#2a2420", "#7a6a4a"))), r.uniform(0.8, 1.2)))
                with s.go(at(x + bw / 2, y, 0.13, roll=r.choice((0, 0, 0, -4)))):
                    s.box((0, bh / 2, 0), (bw, bh, 0.17), 0.003)
                    s.of("brass", "#c09a4a")
                    s.box((0, bh * 0.78, 0.0855), (bw * 0.8, 0.012, 0.001), 0.0, skip="xXyYz")
                x += bw + 0.002
    s.stop((0, h / 2, d / 2), (w, h, d))
    return s


def hanging(k):
    """A carpet on the wall, on its rod."""
    s = Shape("home_hanging_%d" % k, "cloth")
    r = random.Random(120 + k)
    s.of("wood", "#4a2e1c")
    s.pole((-0.7, 0.0, 0.05), (0.7, 0.0, 0.05), 0.013, 8)
    for x in (-0.7, 0.7):
        s.of("brass", "#b48a3c")
        s.ball((x, 0.0, 0.05), 0.022, 8, 6)
    hung(s, 0.0, 0.0, 0.055, 1.2, 1.62, CARPETS[RUGS[(3 * k + 1) % len(RUGS)]], r, back=0.05)
    return s


def lamp(k):
    """A lantern on its chain; its top is the ceiling."""
    s = Shape("home_lamp_%d" % k, "metal")
    r = random.Random(130 + k)
    s.of("brass", "#8a6a30")
    s.lathe([(0.0, -0.05), (0.03, -0.045), (0.055, -0.012), (0.06, 0.0)], 14, 30)
    drop = 0.62
    n = int((drop - 0.05) / 0.028)
    for i in range(n):
        y = -0.05 - 0.028 * (i + 0.5)
        with s.go(at(0, y, 0, yaw=90 * (i % 2))):
            s.tube([(0.008 * math.cos(TAU * j / 8), 0.018 * math.sin(TAU * j / 8), 0) for j in range(8)], 0.0024, 4, close=True)
    lantern(s, (0, -drop - 0.42, 0), 0.42, ("#c8641e", "#2a7a5a", "#a8322a")[k], r, sides=8, pane="roomglass")
    s.bulb((0, -drop - 0.28, 0), (1.0, 0.7, 0.4))
    return s


def fan():
    """A ceiling fan with its lamp, off as often as the power is; its top is the ceiling. (Baghdad's rooms.)"""
    s = Shape("home_fan", "metal")
    s.of("enamel", "#d9d2bf")
    s.lathe([(0.0, -0.075), (0.02, -0.075), (0.045, -0.06), (0.075, -0.02), (0.08, 0.0)], 20, 30)
    s.pole((0, -0.06, 0), (0, -0.31, 0), 0.0125, 10)
    s.lathe([(0.0, -0.455), (0.07, -0.455), (0.115, -0.44), (0.135, -0.405), (0.138, -0.375), (0.125, -0.345), (0.08, -0.325), (0.035, -0.315), (0.03, -0.29), (0.0, -0.29)], 28, 30)
    s.of("brass", "#a58446")
    s.lathe([(0.1385, -0.396), (0.1415, -0.392), (0.1415, -0.386), (0.1385, -0.382)], 28, 20)
    for i in range(4):
        with s.go(at(0, 0, 0, yaw=90 * i + 20)):
            # The arm out of the motor, the blade pitched on it, its end rounded.
            s.of("brass", "#a58446")
            s.beam((0.12, -0.435, 0), (0.27, -0.425, 0), 0.032, 0.006, 0.001)
            s.of("enamel", "#cfc6b0")

            def blade(u, v):
                x = 0.22 + 0.46 * u
                w = (0.052 + 0.022 * u) * math.sqrt(max(1.0 - max(0.0, (u - 0.86) / 0.14) ** 2 * 0.9, 0.0))
                z = (v - 0.5) * 2 * w
                return (x, -0.418 - z * 0.2 - 0.012 * u, z)
            s.sheet(blade, 14, 4, thick=0.005)
    # The lamp under it: a collar and a globe of opal glass.
    s.of("brass", "#a58446")
    s.lathe([(0.0, -0.5), (0.05, -0.5), (0.058, -0.49), (0.05, -0.455), (0.0, -0.455)], 20, 25)
    s.of("roomglass", "#ffe2b0")
    s.lathe([(0.0, -0.625), (0.035, -0.62), (0.066, -0.6), (0.083, -0.57), (0.083, -0.54), (0.066, -0.51), (0.046, -0.497)], 20, 60)
    s.bulb((0, -0.56, 0), (1.0, 0.8, 0.58))
    return s


def beam(k):
    """A ceiling's beam: a tamarisk trunk barked and set in place, a metre of it along z (its instance's length)."""
    s = Shape("home_beam_%d" % k, "wood")
    r = random.Random(140 + k)
    s.of("bark", shade(rgb("#6b4a2e"), r.uniform(0.85, 1.1)))
    p = [r.uniform(0, 6) for _ in range(5)]

    def f(u, v):
        a = -TAU * u
        q = 0.082 * (1 + 0.05 * math.sin(2 * a + p[0]) + 0.05 * math.sin(6 * v + p[1]) + 0.03 * math.sin(3 * a + 9 * v + p[2]))
        return (q * math.cos(a) + 0.012 * math.sin(4 * v + p[3]), q * math.sin(a) + 0.008 * math.sin(5 * v + p[4]), v - 0.5)
    s.sheet(f, 12, 10, uv=lambda u, v: (v * 4.0, u * 0.5))
    return s


def low_table():
    """A low table for the tea: carved edge, a pot, glasses, a paper."""
    s = Shape("home_table", "wood")
    r = random.Random(9)
    w, d, h = 1.0, 0.52, 0.36
    s.of("wood", "#5e3a20")
    s.box((0, h - 0.018, 0), (w, 0.036, d), 0.008)
    s.box((0, h - 0.07, 0), (w - 0.1, 0.07, d - 0.1), 0.004)
    for x in (-w / 2 + 0.07, w / 2 - 0.07):
        for z in (-d / 2 + 0.07, d / 2 - 0.07):
            with s.go(at(x, 0, z)):
                s.lathe([(0, 0), (0.022, 0), (0.026, 0.02), (0.018, 0.05), (0.03, 0.12), (0.034, 0.2), (0.02, 0.26), (0.034, 0.3), (0.034, h - 0.04)], 12, 30)
    with s.go(at(-0.12, h, 0)):
        tray(s, 0.2, 0.0, "#c4c2bc")
        s.of("metal", "#c8c8c4")
        with s.go(at(-0.05, 0.007, -0.02)):
            s.lathe([(0, 0), (0.055, 0), (0.066, 0.03), (0.064, 0.07), (0.045, 0.1), (0.03, 0.112), (0.03, 0.118), (0.012, 0.128), (0.008, 0.14), (0, 0.146)], 18, 35)
            s.tube([(0.055, 0.045, 0), (0.085, 0.06, 0), (0.105, 0.1, 0)], [0.012, 0.009, 0.005], 7)
            s.tube([(-0.05, 0.095, 0), (-0.09, 0.09, 0), (-0.092, 0.05, 0), (-0.062, 0.035, 0)], 0.006, 6)
        for i in range(4):
            a = -0.7 + 0.55 * i
            with s.go(at(0.12 * math.cos(a) + 0.02, 0.007, 0.12 * math.sin(a))):
                s.of("glass", "#8a3a14")
                s.lathe([(0, 0.002), (0.016, 0.002), (0.017, 0.03), (0.021, 0.055), (0, 0.055)], 10, 50)
                s.of("glass", "#e8f0ee")
                s.lathe([(0.0175, 0.0), (0.0185, 0.03), (0.0235, 0.07)], 10)
    s.of("paper", "#e2ddd0")
    s.box((0.32, h + 0.006, 0.02), (0.22, 0.012, 0.3), 0.002)
    s.stop((0, h / 2, 0), (w, h, d))
    return s


def window(k):
    """A window from the room's side: its frame on the wall, two leaves of wood shut on it, curtains drawn to the sides.
    Over the back of a street window 1.32 wide and 1.7 high that comes through the wall there."""
    s = Shape("home_window_%d" % k, "wood")
    r = random.Random(150 + k)
    paint, cloth, band = (("#5d7f72", "#b9a77c", "#7c2a20"), ("#7a5433", "#9c3a2c", "#d9c18a"), ("#59788c", "#cbb893", "#2f4d68"))[k]
    w, lo, hi = 1.36, -0.08, 1.68
    s.of("wood", paint)
    for x in (-w / 2, w / 2):
        s.box((x, (lo + hi) / 2, 0.02), (0.085, hi - lo + 0.085, 0.045), 0.006)
    for y in (lo, hi):
        s.box((0, y, 0.021), (w - 0.085, 0.085, 0.045), 0.006)
    s.box((0, lo - 0.055, 0.045), (w + 0.16, 0.035, 0.1), 0.006)
    for side in (-1, 1):
        # A leaf: its rails and stiles, and three sunk panels.
        x0, x1 = side * 0.004, side * (w / 2 - 0.045)
        mid, lw = (x0 + x1) / 2, abs(x1 - x0)
        s.box((mid, (lo + hi) / 2, 0.006), (lw, hi - lo - 0.09, 0.012), 0.002)
        for x in (x0 + side * 0.04, x1 - side * 0.04):
            s.box((x, (lo + hi) / 2, 0.02), (0.078, hi - lo - 0.095, 0.026), 0.004)
        ys = (lo + 0.085, lo + 0.62, lo + 1.15, hi - 0.085)
        for y in ys:
            s.box((mid, y, 0.02), (lw - 0.15, 0.078, 0.026), 0.004)
        for a, b in zip(ys, ys[1:]):
            s.box((mid, (a + b) / 2, 0.012), (lw - 0.25, b - a - 0.17, 0.018), 0.009)
        s.of("metal", "#4a4640")
        for y in (lo + 0.35, hi - 0.35):
            s.box((x1 + side * 0.02, y, 0.036), (0.1, 0.03, 0.006), 0.002)
        s.of("wood", paint)
    s.of("metal", "#57504a")
    s.pole((0.035, lo + 0.06, 0.042), (0.035, hi - 0.06, 0.042), 0.007, 7)
    s.box((0.035, lo + 0.8, 0.05), (0.03, 0.12, 0.016), 0.004)
    # The rod, its rings, and a curtain drawn to either side of it.
    top = hi + 0.13
    s.of("wood", "#4a2e1c")
    s.pole((-w / 2 - 0.2, top, 0.1), (w / 2 + 0.2, top, 0.1), 0.014, 9)
    for x in (-w / 2 - 0.2, w / 2 + 0.2):
        s.of("brass", "#b48a3c")
        s.ball((x, top, 0.1), 0.026, 9, 6)
        s.box((x * 0.94, top, 0.05), (0.02, 0.03, 0.1), 0.004)
    for side in (-1, 1):
        p = [r.uniform(0, 6) for _ in range(3)]
        out_, tied, foot = side * (w / 2 + 0.16), 0.52, lo - 0.3

        def f(u, v, side=side, p=p, out_=out_, foot=foot):
            y = top - 0.012 + (foot - top) * v
            # Gathered at the tie, wider above and below it.
            pull = math.exp(-((v - tied) / 0.2) ** 2)
            wide = 0.43 * (1 - 0.56 * pull) * (1 - 0.1 * v)
            deep = 0.026 * (1 - 0.35 * pull)
            return (out_ - side * wide * u, y - 0.02 * pull * u, 0.1 + deep * math.sin(u * 27 + p[0] + 0.5 * math.sin(v * 3 + p[1])) + 0.012 * math.sin(v * 5 + p[2]))
        s.of("cloth", cloth)
        s.sheet(f, 40, 16, True, uv=lambda u, v: (u * 0.9, v * 2.0))
        s.of("cloth", band)
        s.sheet(lambda u, v, f=f: tuple(a + b for a, b in zip(f(u, tied - 0.018 + 0.036 * v), (0, 0, 0.014))), 40, 1, True)
        s.sheet(lambda u, v, f=f: tuple(a + b for a, b in zip(f(u, 0.93 + 0.045 * v), (0, 0, 0.012))), 40, 1, True)
    return s


def shopback():
    """A shop's wide door from the room's side, 2.72 wide and 3.3 high: leaves of planks, shut, a bar across them in its irons."""
    s = Shape("home_shopback", "wood")
    r = random.Random(170)
    w, h = 2.76, 3.42
    s.of("wood", "#4f3421")
    for x in (-w / 2, w / 2):
        s.box((x, h / 2, 0.03), (0.13, h, 0.07), 0.008)
    s.box((0, h, 0.03), (w + 0.13, 0.13, 0.07), 0.008)
    s.box((0, 2.42, 0.03), (w - 0.13, 0.1, 0.06), 0.008)
    leaf = (w - 0.13) / 4
    for i in range(4):
        x0 = -w / 2 + 0.065 + leaf * i
        for lo, hi, n in ((0.012, 2.37, 5), (2.47, h - 0.065, 5)):
            for j in range(n):
                s.of("wood", shade(rgb("#76502f"), r.uniform(0.8, 1.12)))
                s.box((x0 + leaf * (j + 0.5) / n, (lo + hi) / 2, 0.012 + r.uniform(-0.002, 0.002)), (leaf / n - 0.004, hi - lo - 0.01, 0.022), 0.003)
        s.of("wood", "#5e3e26")
        for y in (0.3, 1.2, 2.1):
            s.box((x0 + leaf / 2, y, 0.034), (leaf - 0.03, 0.105, 0.024), 0.005)
        s.beam((x0 + 0.06, 0.36, 0.034), (x0 + leaf - 0.06, 1.14, 0.034), 0.09, 0.022, 0.004, up=(0, 0, 1))
        s.of("metal", "#3e3933")
        for y in (0.3, 1.2, 2.1):
            for q in (0.07, leaf - 0.07):
                s.ball((x0 + q, y, 0.047), 0.011, 7, 4)
    s.of("wood", "#6b4629")
    s.box((0, 1.52, 0.085), (w - 0.5, 0.1, 0.07), 0.01)
    s.of("metal", "#38332e")
    for x in (-0.95, -0.32, 0.32, 0.95):
        s.box((x, 1.455, 0.075), (0.05, 0.014, 0.11), 0.003)
        s.box((x, 1.5, 0.127), (0.05, 0.1, 0.012), 0.003)
        s.box((x, 1.5, 0.026), (0.05, 0.2, 0.012), 0.003)
    return s


def make():
    return [seat(k) for k in range(5)] + [rest(k) for k in range(5)] + [rug(k) for k in range(10)] + [coffee(0), coffee(1), chest(), shelf(0), shelf(1), low_table()] \
        + [hanging(k) for k in range(5)] + [lamp(k) for k in range(3)] + [fan()] + [beam(k) for k in range(3)] + [window(k) for k in range(3)] + [shopback()]
