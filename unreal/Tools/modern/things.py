"""What stands in the streets, on the roofs and in the halls of a modern district: steel, granite, glass and LED, as
they are made today. Each shape stands on nought with its face to +z; `SOLID` is what stops a body or a bullet in it
(middle x, y, z, width, height, depth)."""

import math
import random

import numpy

from shapes import (CLOTH, CONCRETE, DECK, EARTH, GLASS, GRANITE, LEAF, LED, MARBLE, PACK, PAINT, PLASTER, RUBBER, SCREEN, STEEL, WOOD, Skin, bar, box, tube)

DARK, GREY, PALE, WHITE, BLACK = (52, 55, 60), (118, 122, 126), (196, 197, 195), (236, 236, 232), (22, 23, 25)
STONE, SAND, OAK, TEAK, GREEN = (168, 163, 154), (201, 187, 164), (164, 124, 84), (120, 80, 50), (62, 88, 44)
WARM, COOL, RED, AMBER, GO = (255, 206, 150), (226, 238, 255), (255, 36, 24), (255, 160, 20), (40, 255, 130)
PANE = (120, 150, 160)
SHAPES, SOLID = {}, {}


def shape(*solid):
    def made(f):
        s = Skin()
        f(s, random.Random(f.__name__))
        SHAPES[f.__name__] = s
        SOLID[f.__name__] = list(solid)
        return f
    return made


# ---- What grows.

def limb(s, rings, sides, colour, roots=0):
    """A trunk, a bough or a cane: round, through `rings` ((x, y, z), how thick there), in its bark. `roots`: how many ridges run down into its foot.
    Its u is in whole eighths and the like of its way round (bark has no seam), its v in metres along it."""
    at, thick = numpy.array([p for p, _ in rings], float), [k for _, k in rings]
    round_, along = max(1, round(6.283 * max(thick[1:]) / 0.42)), 0.0
    first, side = s.count(), None
    for k in range(len(rings)):
        d = at[min(k + 1, len(at) - 1)] - at[max(k - 1, 0)]
        d = d / (numpy.linalg.norm(d) or 1.0)
        side = numpy.cross(d, (0, 0, 1)) if side is None else side - d * numpy.dot(side, d)
        side = side / numpy.linalg.norm(side)
        up = numpy.cross(d, side)
        along += float(numpy.linalg.norm(at[k] - at[k - 1])) if k else 0.0
        flare = max(0.0, thick[k] / (min(thick[1:-1] or thick) or 1.0) - 1.15) if roots else 0.0
        slope = (thick[max(k - 1, 0)] - thick[min(k + 1, len(at) - 1)]) / max(0.02, float(numpy.linalg.norm(at[min(k + 1, len(at) - 1)] - at[max(k - 1, 0)])))
        for i in range(sides + 1):
            t = 2 * math.pi * i / sides
            n = side * math.cos(t) + up * math.sin(t)
            own = thick[k] * (1.0 + min(0.16, 0.20 * flare) * math.cos(roots * t + 0.7) + 0.022 * math.sin(3 * t + k * 0.9))
            m = n + d * max(-1.0, min(1.0, slope))
            s.corner(at[k] + n * own, m / numpy.linalg.norm(m), (i / sides * round_, along), (float(WOOD), 1.0), tuple(colour) + (255,))
    for k in range(len(rings) - 1):
        for i in range(sides):
            a, b = first + k * (sides + 1) + i, first + (k + 1) * (sides + 1) + i
            s.i.extend((a, b + 1, b, a, a + 1, b + 1))


def bed(s, r, wide, colour):
    """The round of turned earth a tree stands in: a low mound, its rim uneven and under the ground."""
    first, n = s.count(), 22
    s.corner((0, 0.055, 0), (0, 1, 0), (0, 0), (float(EARTH), 0.0), tuple(colour) + (255,))
    rim = [wide * r.uniform(0.90, 1.08) for _ in range(n)]
    for part, y in ((0.55, 0.045), (0.88, 0.018), (1.0, -0.03)):
        for i in range(n):
            a = 2 * math.pi * i / n
            x, z = math.cos(a) * rim[i] * part, math.sin(a) * rim[i] * part
            m = numpy.array((math.cos(a) * 0.25 * part, 1.0, math.sin(a) * 0.25 * part))
            s.corner((x, y + r.uniform(-0.006, 0.006), z), m / numpy.linalg.norm(m), (x, z), (float(EARTH), 0.0), tuple(colour) + (255,))
    for i in range(n):
        j = (i + 1) % n
        s.i.extend((first, first + 1 + j, first + 1 + i))
        for k in (0, 1):
            a, b = first + 1 + k * n, first + 1 + (k + 1) * n
            s.i.extend((a + i, a + j, b + j, a + i, b + j, b + i))


def blade(s, r, root, turn, lean, long_, half, colour):
    """A long leaf from `root`, bowing over by its own weight: narrow, widest at a third, run out to a point; folded along its middle."""
    c, e, g, last, n = math.cos(turn), math.sin(turn), r.uniform(0.78, 1.2), None, 6
    x, y, a = 0.0, 0.0, 1.45 - lean * 0.55
    for k in range(n + 1):
        t = k / n
        w = half * min(1.0, 0.45 + 1.8 * t) * (1.0 - max(0.0, (t - 0.45) / 0.55) ** 1.6)
        mid = (root[0] + c * x, root[1] + y, root[2] + e * x)
        up = (-c * math.sin(a), math.cos(a), -e * math.sin(a))
        row = [tuple(mid[i] + side * w * (-e, 0.0, c)[i] + up[i] * w * 0.35 for i in range(3)) for side in (-1, 1)]
        if last:
            col = tuple(int(min(255, v * g * (0.72 + 0.34 * t))) for v in colour) + (255,)
            for (p0, q0), (p1, q1), tilt in (((last[1][0], last[0]), (row[0], mid), 1), ((last[0], last[1][1]), (mid, row[1]), -1)):
                m = tuple(up[i] + tilt * 0.35 * (-e, 0.0, c)[i] for i in range(3))
                for way in (1, -1):
                    q = (p0, q0, q1, p1)
                    s.quad(*(q if way > 0 else q[::-1]), tuple(v * way for v in m), ((0, 0), (1, 0), (1, 1), (0, 1)), (float(LEAF), 0.0), col)
        last = (mid, row)
        x, y, a = x + math.cos(a) * long_ / n, y + math.sin(a) * long_ / n, a - lean * (0.18 + 0.50 * t)


# ---- The street.

@shape((0, 4.4, 0, 0.24, 8.8, 0.24))
def lamp_tall(s, r):
    box(s, -0.26, 0.26, 0, 0.12, -0.26, 0.26, CONCRETE, STONE)
    tube(s, (0, 0.12, 0), (0, 1.2, 0), 0.115, 0.105, PAINT, DARK, 12)
    tube(s, (0, 1.2, 0), (0, 9.2, 0), 0.085, 0.05, PAINT, DARK, 12)
    for side, long_, high in ((1, 1.9, 8.75), (-1, 0.95, 5.2)):     # over the carriageway, and a lower one over the pavement
        bar(s, (0, high, 0), (0, high + 0.12, side * long_), 0.06, 0.09, PAINT, DARK)
        z0, z1 = sorted((side * (long_ - 0.25), side * (long_ + 0.5)))
        box(s, -0.15, 0.15, high + 0.08, high + 0.16, z0, z1, PAINT, DARK)
        box(s, -0.12, 0.12, high + 0.07, high + 0.082, z0 + 0.05, z1 - 0.05, LED, COOL if side > 0 else WARM, 1.0, "y")


@shape((0, 1.9, 0, 0.22, 3.8, 0.22))
def lamp_low(s, r):
    box(s, -0.09, 0.09, 0, 3.7, -0.09, 0.09, PAINT, DARK)
    box(s, -0.075, 0.075, 2.7, 3.55, 0.09, 0.098, LED, WARM, 1.0)
    box(s, -0.075, 0.075, 2.7, 3.55, -0.098, -0.09, LED, WARM, 1.0)
    box(s, -0.12, 0.12, 3.7, 3.76, -0.12, 0.12, STEEL, GREY)


@shape((0, 0.25, 0, 2.2, 0.5, 0.6))
def bench(s, r):
    for x in (-0.8, 0.8):
        box(s, x - 0.22, x + 0.22, 0, 0.40, -0.26, 0.26, GRANITE, STONE)
    for k in range(6):
        box(s, -1.1, 1.1, 0.40, 0.445, -0.28 + k * 0.095, -0.28 + k * 0.095 + 0.08, WOOD, TEAK)
    for k in range(3):
        box(s, -1.1, 1.1, 0.58 + k * 0.11, 0.66 + k * 0.11, -0.31, -0.275, WOOD, TEAK)
    for x in (-0.8, 0.8):
        bar(s, (x, 0.42, -0.29), (x, 0.90, -0.33), 0.05, 0.02, STEEL, GREY)
    box(s, -1.02, 1.02, 0.385, 0.398, 0.20, 0.215, LED, WARM, 0.8, "Zy")


@shape((0, 0.24, 0, 2.4, 0.48, 0.7))
def bench_stone(s, r):
    box(s, -1.2, 1.2, 0.07, 0.46, -0.35, 0.35, GRANITE, PALE)
    box(s, -1.1, 1.1, 0, 0.07, -0.27, 0.27, GRANITE, DARK)
    box(s, -1.1, 1.1, 0.045, 0.06, 0.27, 0.28, LED, WARM, 0.9, "ZxX")
    box(s, -1.1, 1.1, 0.045, 0.06, -0.28, -0.27, LED, WARM, 0.9, "zxX")


@shape((0, 0.5, 0, 0.9, 1.0, 0.5))
def bin(s, r):  # noqa: A001 (what it is)
    box(s, -0.45, 0.45, 0.05, 1.0, -0.22, 0.22, STEEL, PALE)
    box(s, -0.40, 0.40, 0, 0.05, -0.18, 0.18, RUBBER, BLACK)
    for x, c in ((-0.22, (38, 92, 150)), (0.22, (60, 120, 66))):
        box(s, x - 0.15, x + 0.15, 0.74, 0.86, 0.22, 0.225, RUBBER, BLACK, 0, "Z")
        box(s, x - 0.18, x + 0.18, 0.60, 0.66, 0.22, 0.224, PAINT, c, 0, "Z")


@shape((0, 0.45, 0, 0.2, 0.9, 0.2))
def bollard(s, r):
    tube(s, (0, 0, 0), (0, 0.80, 0), 0.075, 0.075, STEEL, PALE, 14, ends=False)
    tube(s, (0, 0.80, 0), (0, 0.84, 0), 0.070, 0.070, LED, WARM, 14, 0.9, ends=False)
    tube(s, (0, 0.84, 0), (0, 0.90, 0), 0.075, 0.072, STEEL, PALE, 14)


def goods(r):
    """A packet's colour: most are white, brown or dark, a few loud, none a neon tube's."""
    return r.choice(((226, 222, 212), (238, 236, 230), (196, 168, 122), (120, 78, 48), (40, 42, 46), (158, 30, 30), (28, 74, 128), (36, 98, 62), (206, 150, 38), (186, 92, 40), (94, 124, 138), (150, 36, 72)))


def cloths(r):
    return r.choice(((214, 206, 190), (236, 234, 228), (58, 66, 82), (34, 36, 40), (128, 112, 92), (92, 104, 84), (140, 62, 54), (170, 142, 108), (74, 92, 118)))


def screen(s, x0, x1, y0, y1, z0, z1, faces, kind):
    """A lit picture, its corners nought and one. `kind`: 1 an upright advertisement, 2 a wide one, below that a small display."""
    first = s.count()
    box(s, x0, x1, y0, y1, z0, z1, SCREEN, WHITE, kind, faces)
    for k in range(first, s.count()):
        for q in (0, 1):
            s.u[2 * k + q] = 1.0 if s.u[2 * k + q] > 1e-6 else 0.0


def packet(s, x0, x1, y0, y1, z0, z1, colour, own, faces):
    """A printed packet: every face nought to one, the shader draws its label (`own`: which, nought to one)."""
    first = s.count()
    box(s, x0, x1, y0, y1, z0, z1, PACK, colour, own, faces)
    for k in range(first, s.count()):
        for q in (0, 1):
            s.u[2 * k + q] = 1.0 if s.u[2 * k + q] > 1e-6 else 0.0


def hedge(s, r, x0, x1, y0, y1, z0, z1, step=0.042, bloom=0.0):
    """A clipped hedge: small leaves, two deep, over a dark heart; `bloom`: how much of it is in flower."""
    box(s, x0 + 0.06, x1 - 0.06, y0, y1 - 0.06, z0 + 0.06, z1 - 0.06, LEAF, (24, 36, 17))
    faces = [((x0, x1), (y0, y1), z1, 2, 1), ((x0, x1), (y0, y1), z0, 2, -1), ((z0, z1), (y0, y1), x1, 0, 1), ((z0, z1), (y0, y1), x0, 0, -1), ((x0, x1), (z0, z1), y1, 1, 1)]
    for (a0, a1), (b0, b1), at, axis, way in faces:
        for i in range(max(1, int((a1 - a0) / step))):
            for j in range(max(1, int((b1 - b0) / step))):
                a, b = a0 + (i + r.uniform(0.2, 0.8)) * step, b0 + (j + r.uniform(0.2, 0.8)) * step
                p = {2: (a, b, at), 0: (at, b, a), 1: (a, at, b)}[axis]
                n = [r.uniform(-0.5, 0.5) for _ in range(3)]
                n[axis] = way
                k = math.sqrt(sum(v * v for v in n))
                n = [v / k for v in n]
                t = (n[2], 0.0, -n[0]) if axis != 1 else (1.0, -n[0], 0.0)
                k = math.sqrt(sum(v * v for v in t)) or 1.0
                t = [v / k for v in t]
                u = (n[1] * t[2] - n[2] * t[1], n[2] * t[0] - n[0] * t[2], n[0] * t[1] - n[1] * t[0])
                w, g, deep = r.uniform(0.028, 0.046), r.uniform(0.80, 1.12), r.uniform(-0.055, 0.03)
                own = (GREEN if r.random() < 0.93 else (84, 106, 48)) if r.random() >= bloom else r.choice(((164, 34, 86), (184, 58, 112), (146, 28, 78)))
                c = [min(255, int(v * g * (0.72 + 6.0 * (deep + 0.055)))) for v in own] + [255]
                spin = r.uniform(0, math.pi)
                t, u = [t[m] * math.cos(spin) + u[m] * math.sin(spin) for m in range(3)], [u[m] * math.cos(spin) - t[m] * math.sin(spin) for m in range(3)]
                q = [[p[m] + n[m] * deep + (t[m] * ca + u[m] * sa) * w for m in range(3)] for ca, sa in ((-1, 0), (0, -0.52), (1, 0), (0, 0.52))]
                s.quad(*q, n, ((0, 0), (1, 0), (1, 1), (0, 1)), (float(LEAF), 0.0), c)


@shape((0, 0.5, 0, 2.4, 1.0, 0.8))
def planter(s, r):
    for x0, x1, z0, z1 in ((-1.2, 1.2, 0.33, 0.4), (-1.2, 1.2, -0.4, -0.33), (-1.2, -1.13, -0.33, 0.33), (1.13, 1.2, -0.33, 0.33)):
        box(s, x0, x1, 0.04, 0.56, z0, z1, CONCRETE, WHITE)
    box(s, -1.13, 1.13, 0, 0.5, -0.33, 0.33, EARTH, (72, 54, 40))
    hedge(s, r, -1.1, 1.1, 0.48, 1.0, -0.31, 0.31)


@shape((0, 0.5, 0, 2.4, 1.0, 0.8))
def planter_bloom(s, r):
    """The same with bougainvillea in it."""
    for x0, x1, z0, z1 in ((-1.2, 1.2, 0.33, 0.4), (-1.2, 1.2, -0.4, -0.33), (-1.2, -1.13, -0.33, 0.33), (1.13, 1.2, -0.33, 0.33)):
        box(s, x0, x1, 0.04, 0.56, z0, z1, CONCRETE, WHITE)
    box(s, -1.13, 1.13, 0, 0.5, -0.33, 0.33, EARTH, (72, 54, 40))
    hedge(s, r, -1.12, 1.12, 0.46, 0.98, -0.34, 0.34, bloom=0.55)


@shape((0, 0.5, 0, 3.0, 1.0, 0.8))
def hedge_long(s, r):
    hedge(s, r, -1.5, 1.5, 0, 0.95, -0.4, 0.4)


@shape((0, 2.9, 0, 0.22, 5.8, 0.22))
def signal(s, r):
    """Traffic lights: a post with an arm over the lanes, and the walkers' own below."""
    tube(s, (0, 0, 0), (0, 6.0, 0), 0.10, 0.08, PAINT, DARK, 12)
    bar(s, (0, 5.7, 0), (4.6, 5.9, 0), 0.09, 0.12, PAINT, DARK)
    for x, y in ((0.0, 3.0), (2.4, 5.35), (4.4, 5.45)):
        box(s, x - 0.18, x + 0.18, y, y + 1.02, 0.10, 0.24, PAINT, BLACK)
        for k, c in enumerate((GO, AMBER, RED)):
            tube(s, (x, y + 0.18 + k * 0.33, 0.24), (x, y + 0.18 + k * 0.33, 0.25), 0.115, 0.115, LED, c if k == 2 else tuple(v // 6 for v in c), 14, 1.3 if k == 2 else 0.05)
            box(s, x - 0.13, x + 0.13, y + 0.30 + k * 0.33, y + 0.315 + k * 0.33, 0.24, 0.38, PAINT, BLACK)
    box(s, -0.14, 0.14, 2.2, 2.75, -0.24, -0.10, PAINT, BLACK)
    box(s, -0.09, 0.09, 2.27, 2.46, -0.25, -0.24, LED, GO, 1.1, "z")


@shape((0, 1.4, -0.95, 5.2, 2.8, 0.12), (-2.55, 1.4, 0, 0.12, 2.8, 2.0), (2.55, 1.4, 0, 0.12, 2.8, 2.0), (0, 2.85, 0, 5.4, 0.25, 2.4), (0.6, 0.25, -0.6, 2.6, 0.5, 0.45))
def shelter(s, r):
    """A bus stop, glazed and cooled, as Dubai's are."""
    box(s, -2.7, 2.7, 2.72, 2.95, -1.2, 1.2, PAINT, WHITE)
    box(s, -2.5, 2.5, 2.70, 2.72, -1.0, 1.0, LED, COOL, 0.7, "y")
    box(s, -2.7, 2.7, 2.78, 2.90, 1.2, 1.21, LED, (60, 200, 190), 0.5, "Z")
    for x in (-2.6, -0.85, 0.9, 2.6):
        box(s, x - 0.04, x + 0.04, 0, 2.72, -1.0, -0.92, PAINT, DARK)
    for x in (-2.6, 2.6):
        box(s, x - 0.04, x + 0.04, 0, 2.72, 0.92, 1.0, PAINT, DARK)
    for x0, x1 in ((-2.56, -0.89), (-0.81, 0.86), (0.94, 2.56)):
        box(s, x0, x1, 0.12, 2.66, -0.97, -0.95, GLASS, PANE, 0, "zZ")
    box(s, -2.61, -2.59, 0.12, 2.66, -0.9, 0.9, GLASS, PANE, 0, "xX")
    box(s, 2.52, 2.68, 0.2, 2.3, -0.75, 0.75, PAINT, DARK)
    screen(s, 2.68, 2.69, 0.3, 2.2, -0.66, 0.66, "X", 1.0)
    screen(s, 2.51, 2.52, 0.3, 2.2, -0.66, 0.66, "x", 1.0)
    for k in range(4):
        box(s, -0.7, 1.9, 0.44, 0.48, -0.80 + k * 0.11, -0.72 + k * 0.11, WOOD, OAK)
    for x in (-0.4, 1.6):
        box(s, x - 0.04, x + 0.04, 0, 0.44, -0.75, -0.45, STEEL, GREY)


@shape((0, 1.3, 0, 1.3, 2.6, 0.32))
def totem(s, r):
    """A lit advertisement by the pavement: a screen on both its sides."""
    box(s, -0.65, 0.65, 0, 2.6, -0.14, 0.14, PAINT, BLACK)
    screen(s, -0.58, 0.58, 0.40, 2.5, 0.14, 0.15, "Z", 1.0)
    screen(s, -0.58, 0.58, 0.40, 2.5, -0.15, -0.14, "z", 1.0)


@shape((0, 0.55, 0, 1.5, 1.1, 0.08))
def rail(s, r):
    box(s, -0.73, 0.73, 0.10, 1.02, -0.008, 0.008, GLASS, PANE)
    box(s, -0.75, 0.75, 1.04, 1.09, -0.03, 0.03, STEEL, PALE)
    box(s, -0.75, 0.75, 0, 0.10, -0.05, 0.05, STEEL, GREY)
    box(s, -0.75, 0.75, 1.028, 1.04, -0.015, 0.015, LED, WARM, 0.6, "yzZ")
    box(s, -0.765, -0.735, 0, 1.06, -0.025, 0.025, STEEL, GREY)


@shape((0, 1.35, -0.2, 3.4, 2.7, 2.2), (0, 0.55, 1.05, 3.4, 1.1, 0.3))
def kiosk(s, r):
    """Coffee by the water: a dark box with a lit counter."""
    box(s, -1.7, 1.7, 0, 0.12, -1.3, 1.2, GRANITE, DARK)
    box(s, -1.7, 1.7, 0.12, 2.7, -1.3, -1.2, PAINT, BLACK)
    for x in (-1.7, 1.6):
        box(s, x, x + 0.1, 0.12, 2.7, -1.2, 1.2, PAINT, BLACK)
    box(s, -1.9, 1.9, 2.7, 2.9, -1.4, 1.9, PAINT, BLACK)
    box(s, -1.8, 1.8, 2.69, 2.70, 1.2, 1.8, LED, WARM, 0.8, "y")
    box(s, -1.5, 1.5, 2.67, 2.70, -1.0, 1.0, LED, WARM, 1.0, "y")
    box(s, -1.6, 1.6, 0.12, 1.05, 0.95, 1.2, WOOD, OAK)
    box(s, -1.7, 1.7, 1.05, 1.10, 0.85, 1.35, MARBLE, WHITE)
    box(s, -0.75, 0.05, 1.10, 1.50, 0.9, 1.2, STEEL, PALE)
    for k in range(3):
        box(s, -1.5, 1.5, 1.2 + k * 0.42, 1.23 + k * 0.42, -1.2, -0.92, WOOD, OAK)
        for i in range(16):
            h = r.uniform(0.12, 0.30)
            box(s, -1.45 + i * 0.18, -1.34 + i * 0.18, 1.23 + k * 0.42, 1.23 + k * 0.42 + h, -1.12, -1.0, PAINT, [r.randint(60, 220) for _ in range(3)])
    screen(s, -0.6, 0.6, 2.32, 2.62, -1.19, -1.18, "Z", 3.0)
    # Its back and sides: slats, and an advertisement to the walk behind.
    for k in range(17):
        box(s, -1.68 + k * 0.205, -1.60 + k * 0.205, 0.14, 2.68, -1.34, -1.30, WOOD, OAK)
    for x0, x1 in ((-1.74, -1.70), (1.70, 1.74)):
        for k in range(12):
            box(s, x0, x1, 0.14, 2.68, -1.28 + k * 0.205, -1.20 + k * 0.205, WOOD, OAK)
    box(s, -1.36, 1.36, 0.86, 2.50, -1.38, -1.30, PAINT, BLACK)
    screen(s, -1.30, 1.30, 0.92, 2.44, -1.39, -1.385, "z", 2.0)


def chair(s, x, z, turn, colour):
    c = Skin()
    box(c, -0.23, 0.23, 0.43, 0.48, -0.23, 0.23, CLOTH, colour)
    for k in range(5):
        a = math.radians(-60 + 30 * k)
        bar(c, (math.sin(a) * 0.26, 0.46, -math.cos(a) * 0.26 + 0.02), (math.sin(a) * 0.29, 0.80, -math.cos(a) * 0.29 + 0.02), 0.11, 0.02, CLOTH, colour)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        bar(c, (i * 0.19, 0, j * 0.19), (i * 0.17, 0.43, j * 0.17), 0.025, 0.025, STEEL, DARK)
    s.add(c, (x, 0, z), turn)


@shape((0, 0.37, 0, 0.8, 0.74, 0.8))
def cafe_set(s, r):
    tube(s, (0, 0.71, 0), (0, 0.74, 0), 0.42, 0.42, MARBLE, WHITE, 20)
    tube(s, (0, 0.03, 0), (0, 0.71, 0), 0.035, 0.035, STEEL, DARK, 8, ends=False)
    tube(s, (0, 0, 0), (0, 0.03, 0), 0.26, 0.24, STEEL, DARK, 16)
    for k in range(3):
        a = k * 2.094 + r.uniform(-0.3, 0.3)
        chair(s, math.sin(a) * 0.85, math.cos(a) * 0.85, math.degrees(a) + 180, (206, 190, 160))


@shape((0, 1.3, 0, 0.12, 2.6, 0.12))
def parasol(s, r):
    tube(s, (0, 0, 0), (0, 2.65, 0), 0.03, 0.03, STEEL, PALE, 8)
    box(s, -0.35, 0.35, 0, 0.10, -0.35, 0.35, GRANITE, DARK)
    k, w = 1.6, (float(CLOTH), 0.0)
    c = (228, 220, 202, 255)
    top = (0, 2.95, 0)
    for a, b, n in (((-k, 2.45, k), (k, 2.45, k), (0, 0.95, 0.3)), ((k, 2.45, k), (k, 2.45, -k), (0.3, 0.95, 0)), ((k, 2.45, -k), (-k, 2.45, -k), (0, 0.95, -0.3)), ((-k, 2.45, -k), (-k, 2.45, k), (-0.3, 0.95, 0))):
        s.quad(a, b, top, top, n, ((0, 0), (3, 0), (1.5, 2), (1.5, 2)), w, c)
        under = [-v for v in n]
        s.quad(b, a, top, top, under, ((0, 0), (3, 0), (1.5, 2), (1.5, 2)), w, c)
        s.quad((a[0], 2.27, a[2]), (b[0], 2.27, b[2]), b, a, (n[0] * 3, 0, n[2] * 3), ((0, 0), (3, 0), (3, 0.2), (0, 0.2)), w, c)


@shape((0, 0.75, 0, 0.5, 1.5, 0.35))
def charger(s, r):
    box(s, -0.25, 0.25, 0, 1.55, -0.15, 0.15, PAINT, WHITE)
    screen(s, -0.18, 0.18, 1.0, 1.35, 0.15, 0.156, "Z", 0.6)
    box(s, -0.25, 0.25, 1.45, 1.49, 0.15, 0.155, LED, GO, 1.0, "Z")
    tube(s, (0.26, 0.9, 0.05), (0.33, 0.45, 0.12), 0.02, 0.02, RUBBER, BLACK, 6)


@shape((0, 0.6, 0, 2.6, 1.2, 1.1))
def scooters(s, r):
    """Hired scooters in their stand."""
    box(s, -1.3, 1.3, 0, 0.05, -0.5, 0.5, PAINT, DARK)
    for k in range(4):
        x = -0.95 + k * 0.62
        own = (34, 142, 126) if k % 2 else (226, 150, 34)
        for z0, z1, y0, y1, half, stuff, col in ((-0.30, 0.24, 0.125, 0.175, 0.075, PAINT, DARK), (-0.28, 0.22, 0.175, 0.182, 0.062, RUBBER, BLACK), (-0.29, 0.23, 0.140, 0.160, 0.078, PAINT, own)):
            box(s, x - half, x + half, y0, y1, z0, z1, stuff, col)
        bar(s, (x, 0.150, 0.22), (x, 0.275, 0.335), 0.060, 0.045, PAINT, DARK)          # the neck, and the stem it carries
        tube(s, (x, 0.235, 0.345), (x, 0.50, 0.318), 0.027, 0.024, PAINT, DARK, 12)
        tube(s, (x, 0.50, 0.318), (x, 1.06, 0.262), 0.022, 0.022, PAINT, own, 12)
        tube(s, (x, 1.06, 0.262), (x, 1.13, 0.255), 0.027, 0.030, RUBBER, BLACK, 12)
        tube(s, (x - 0.25, 1.125, 0.243), (x + 0.25, 1.125, 0.243), 0.011, 0.011, STEEL, DARK, 8)
        for side in (-1, 1):
            tube(s, (x + side * 0.145, 1.125, 0.243), (x + side * 0.255, 1.125, 0.243), 0.017, 0.016, RUBBER, BLACK, 10)
            bar(s, (x + side * 0.12, 1.118, 0.262), (x + side * 0.21, 1.112, 0.292), 0.010, 0.006, STEEL, GREY)
            bar(s, (x + side * 0.038, 0.11, 0.392), (x + side * 0.026, 0.262, 0.345), 0.012, 0.026, PAINT, DARK)
        box(s, x - 0.022, x + 0.022, 0.93, 0.965, 0.288, 0.306, LED, COOL, 0.35)
        for z, r0 in ((-0.385, 0.105), (0.395, 0.110)):
            tube(s, (x - 0.021, r0, z), (x + 0.021, r0, z), r0, r0, RUBBER, BLACK, 20)
            tube(s, (x - 0.026, r0, z), (x + 0.026, r0, z), 0.052, 0.052, STEEL, PALE, 14)
            for j in range(5):       # its mudguard
                a0, a1 = math.radians(35 + j * 24), math.radians(59 + j * 24)
                p, q = ((x, r0 + math.sin(a) * (r0 + 0.018), z - math.cos(a) * (r0 + 0.018)) for a in (a0, a1))
                bar(s, p, q, 0.056, 0.006, PAINT, DARK)
        bar(s, (x - 0.045, 0.13, 0.0), (x - 0.145, 0.055, 0.03), 0.012, 0.012, STEEL, GREY)


@shape((0, 2.55, 0, 6.4, 0.3, 3.4), (-3.0, 1.2, -1.5, 0.2, 2.4, 0.2), (3.0, 1.2, -1.5, 0.2, 2.4, 0.2), (-3.0, 1.2, 1.5, 0.2, 2.4, 0.2), (3.0, 1.2, 1.5, 0.2, 2.4, 0.2), (0, 0.24, -1.1, 5.0, 0.48, 0.6))
def pergola(s, r):
    for x in (-3.0, 3.0):
        for z in (-1.5, 1.5):
            box(s, x - 0.08, x + 0.08, 0, 2.5, z - 0.08, z + 0.08, PAINT, WHITE)
        box(s, x - 0.08, x + 0.08, 2.4, 2.6, -1.7, 1.7, PAINT, WHITE)
    for z in (-1.5, 1.5):
        box(s, -3.2, 3.2, 2.4, 2.6, z - 0.06, z + 0.06, PAINT, WHITE)
    for k in range(26):
        box(s, -3.1 + k * 0.245, -3.05 + k * 0.245, 2.6, 2.74, -1.7, 1.7, WOOD, TEAK)
    box(s, -2.5, 2.5, 0.08, 0.46, -1.4, -0.8, GRANITE, PALE)
    box(s, -2.4, 2.4, 0, 0.08, -1.32, -0.88, GRANITE, DARK)
    box(s, -2.9, 2.9, 2.38, 2.40, -1.52, -1.48, LED, WARM, 1.0, "yzZ")


# ---- The houses' own.

def _slab(s, deep):
    box(s, -0.5, 0.5, -0.20, 0, 0, deep, PLASTER, WHITE, 0, "xXyYZ")


@shape()
def balcony_glass(s, r):
    """One metre of balcony (stretched to its bay): a slab, a pane, a rail."""
    _slab(s, 1.5)
    box(s, -0.5, 0.5, 0.06, 0.98, 1.42, 1.436, GLASS, PANE, 0, "zZ")
    box(s, -0.5, 0.5, 1.00, 1.05, 1.40, 1.455, STEEL, PALE)
    box(s, -0.5, 0.5, 0, 0.06, 1.41, 1.45, STEEL, GREY, 0, "zZY")
    for x in (-0.5, 0.49):
        box(s, x, x + 0.01, 0.0, 0.98, 0, 1.42, GLASS, PANE, 0, "xX")


@shape()
def balcony_bars(s, r):
    _slab(s, 1.4)
    box(s, -0.5, 0.5, 1.00, 1.05, 1.31, 1.36, PAINT, DARK)
    for y in (0.12, 0.27, 0.42, 0.57, 0.72, 0.87):
        box(s, -0.5, 0.5, y, y + 0.02, 1.325, 1.345, PAINT, DARK, 0, "zZY")
    for x in (-0.5, 0.485):
        box(s, x, x + 0.015, 0, 1.05, 0.0, 1.35, PAINT, DARK)


@shape()
def balcony_wall(s, r):
    """Its front half a wall, half glass: the white towers'."""
    _slab(s, 1.6)
    box(s, -0.5, 0.0, 0, 1.05, 1.48, 1.6, PLASTER, WHITE)
    box(s, 0.0, 0.5, 0.06, 0.98, 1.52, 1.536, GLASS, PANE, 0, "zZ")
    box(s, 0.0, 0.5, 1.00, 1.05, 1.50, 1.56, STEEL, PALE)
    box(s, -0.5, -0.47, 0, 2.95, 0, 1.6, PLASTER, WHITE)


@shape((0, 1.4, 0, 4.4, 2.8, 2.2))
def chiller(s, r):
    box(s, -2.1, 2.1, 0.3, 2.4, -1.0, 1.0, PAINT, PALE)
    for k in range(-8, 9):
        box(s, k * 0.24 - 0.02, k * 0.24 + 0.02, 0.5, 2.2, 1.0, 1.04, STEEL, GREY, 0, "xXZ")
        box(s, k * 0.24 - 0.02, k * 0.24 + 0.02, 0.5, 2.2, -1.04, -1.0, STEEL, GREY, 0, "xXz")
    for x in (-1.35, 0, 1.35):
        tube(s, (x, 2.4, 0), (x, 2.75, 0), 0.58, 0.58, PAINT, GREY, 18)
        tube(s, (x, 2.75, 0), (x, 2.76, 0), 0.50, 0.50, RUBBER, BLACK, 18)
        for a in range(3):
            bar(s, (x - 0.5 * math.cos(a * 1.05), 2.77, -0.5 * math.sin(a * 1.05)), (x + 0.5 * math.cos(a * 1.05), 2.77, 0.5 * math.sin(a * 1.05)), 0.05, 0.02, STEEL, GREY)
    for x in (-1.8, 1.8):
        box(s, x - 0.1, x + 0.1, 0, 0.3, -0.9, 0.9, STEEL, GREY)


@shape((0, 1.0, 0, 1.2, 2.0, 1.2))
def vent(s, r):
    box(s, -0.5, 0.5, 0, 1.5, -0.5, 0.5, STEEL, PALE)
    box(s, -0.65, 0.65, 1.6, 1.72, -0.65, 0.65, STEEL, PALE)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        box(s, i * 0.45 - 0.03, i * 0.45 + 0.03, 1.5, 1.6, j * 0.45 - 0.03, j * 0.45 + 0.03, STEEL, GREY)
    tube(s, (0.4, 0.35, 0.5), (0.4, 0.35, 2.2), 0.16, 0.16, STEEL, GREY, 10)


@shape((0, 1.5, 0, 2.0, 3.0, 2.0))
def cradle(s, r):
    """The crane that hangs the window cleaners over the edge."""
    box(s, -1.0, 1.0, 0.2, 1.6, -1.2, 1.2, PAINT, WHITE)
    box(s, -0.35, 0.35, 1.6, 3.6, -0.35, 0.35, PAINT, WHITE)
    bar(s, (0, 3.4, -2.0), (0, 4.3, 7.0), 0.5, 0.6, PAINT, WHITE)
    box(s, -0.6, 0.6, 2.9, 3.9, -2.8, -1.6, CONCRETE, GREY)
    bar(s, (-1.4, 4.25, 6.9), (1.4, 4.25, 6.9), 0.2, 0.2, PAINT, WHITE)


@shape()
def beacon(s, r):
    tube(s, (0, 0, 0), (0, 2.2, 0), 0.03, 0.02, STEEL, GREY, 6)
    tube(s, (0, 2.2, 0), (0, 2.5, 0), 0.14, 0.12, LED, RED, 10, 3.0)


@shape((0, 2.6, 0, 0.9, 5.2, 0.9))
def column(s, r):
    box(s, -0.42, 0.42, 0.14, 5.2, -0.42, 0.42, GRANITE, WHITE)
    box(s, -0.46, 0.46, 0, 0.14, -0.46, 0.46, STEEL, GREY)
    for y in (1.35, 2.7, 4.05):
        for z in (-0.424, 0.42):
            box(s, -0.42, 0.42, y, y + 0.012, z, z + 0.004, RUBBER, DARK, 0, "zZ")
        for x in (-0.424, 0.42):
            box(s, x, x + 0.004, y, y + 0.012, -0.42, 0.42, RUBBER, DARK, 0, "xX")
    box(s, -0.5, 0.5, 5.0, 5.03, -0.5, 0.5, LED, WARM, 0.7, "xXzZy")


@shape((-1.42, 1.5, 0, 0.16, 3.0, 0.3), (1.42, 1.5, 0, 0.16, 3.0, 0.3), (0, 3.15, 0, 3.0, 0.3, 0.3))
def doorway(s, r):
    """A way in: a steel frame, its two glass leaves drawn aside, a light over it."""
    for x in (-1.5, 1.34):
        box(s, x, x + 0.16, 0, 3.0, -0.15, 0.15, STEEL, DARK)
    box(s, -1.5, 1.5, 3.0, 3.3, -0.18, 0.18, STEEL, DARK)
    box(s, -1.3, 1.3, 2.985, 3.0, -0.05, 0.05, LED, WARM, 1.0, "y")
    box(s, -0.18, 0.18, 3.08, 3.2, 0.18, 0.2, LED, GO, 0.5, "Z")
    for x0, x1 in ((-2.25, -1.34), (1.34, 2.25)):
        box(s, x0, x1, 0.02, 2.96, -0.10, -0.085, GLASS, PANE, 0, "zZ")
        box(s, x0, x1, 0.02, 0.12, -0.115, -0.07, STEEL, GREY)


# ---- In the halls.

@shape((0, 0.55, 0, 4.2, 1.1, 0.9))
def reception(s, r):
    box(s, -2.1, 2.1, 0.08, 1.08, 0.1, 0.45, MARBLE, WHITE)
    box(s, -2.0, 2.0, 0, 0.08, 0.14, 0.42, RUBBER, BLACK)
    box(s, -2.1, 2.1, 1.08, 1.13, 0.0, 0.5, WOOD, TEAK)
    box(s, -2.1, 2.1, 0.72, 0.76, -0.45, 0.1, WOOD, TEAK)
    box(s, -2.05, 2.05, 0.10, 0.115, 0.45, 0.46, LED, WARM, 1.0, "Zy")
    for x in (-1.2, 0.9):
        box(s, x - 0.28, x + 0.28, 0.95, 1.28, -0.24, -0.22, RUBBER, BLACK)
        screen(s, x - 0.26, x + 0.26, 0.97, 1.26, -0.245, -0.24, "z", 0.6)
        box(s, x - 0.04, x + 0.04, 0.76, 0.95, -0.25, -0.21, STEEL, GREY)


@shape((0, 0.38, 0, 2.3, 0.76, 0.95))
def sofa(s, r):
    c = (120, 116, 108)
    box(s, -1.15, 1.15, 0.12, 0.30, -0.46, 0.46, CLOTH, c)
    for x in (-0.95, 0.0):
        box(s, x + 0.01, x + 0.94, 0.30, 0.45, -0.28, 0.46, CLOTH, c)
        box(s, x + 0.02, x + 0.93, 0.45, 0.78, -0.34, -0.14, CLOTH, c)
    box(s, -1.15, 1.15, 0.30, 0.72, -0.48, -0.34, CLOTH, c)
    for x in (-1.15, 0.97):
        box(s, x, x + 0.18, 0.30, 0.58, -0.46, 0.46, CLOTH, c)
    box(s, -1.05, 1.05, 0, 0.12, -0.38, 0.38, STEEL, DARK)


@shape((0, 0.2, 0, 1.2, 0.4, 0.7))
def low_table(s, r):
    box(s, -0.6, 0.6, 0.36, 0.40, -0.35, 0.35, MARBLE, WHITE)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        box(s, i * 0.55 - 0.015, i * 0.55 + 0.015, 0, 0.36, j * 0.3 - 0.015, j * 0.3 + 0.015, STEEL, DARK)
    box(s, -0.2, 0.1, 0.40, 0.43, -0.12, 0.10, PAINT, (160, 60, 46))


@shape((0, 0.95, 0, 3.6, 1.9, 1.0))
def gondola(s, r):
    """A supermarket's shelves, filled on both sides."""
    box(s, -1.8, 1.8, 0, 0.14, -0.48, 0.48, PAINT, GREY)
    box(s, -1.8, 1.8, 0.14, 1.85, -0.02, 0.02, PAINT, WHITE)
    for x in (-1.8, 1.76):
        box(s, x, x + 0.04, 0.14, 1.85, -0.40, 0.40, PAINT, WHITE)
    for y in (0.14, 0.58, 1.0, 1.42):
        for z0, z1, way in ((0.02, 0.44, 1), (-0.44, -0.02, -1)):
            box(s, -1.76, 1.76, y - 0.025, y, z0, z1, PAINT, WHITE)
            x = -1.72
            while x < 1.6:
                w, h = r.uniform(0.09, 0.2), r.uniform(0.16, 0.36)
                c, own = goods(r), r.random()
                for _ in range(r.randint(2, 5)):
                    if x + w > 1.74:
                        break
                    front = 0.42 * way
                    a, b = sorted((front, front - 0.24 * way))
                    box(s, x, x + w - 0.012, y, y + h, a, b, PAINT, c, 0, "xXY")
                    packet(s, x, x + w - 0.012, y, y + h, a, b, c, own, "Z" if way > 0 else "z")
                    x += w


@shape((0, 0.75, 0, 1.8, 1.5, 0.5))
def rack(s, r):
    """Clothes on a rail."""
    for x in (-0.88, 0.88):
        box(s, x - 0.015, x + 0.015, 0, 1.5, -0.015, 0.015, STEEL, DARK)
        box(s, x - 0.02, x + 0.02, 0, 0.03, -0.25, 0.25, STEEL, DARK)
    box(s, -0.88, 0.88, 1.47, 1.5, -0.015, 0.015, STEEL, DARK)
    x = -0.8
    while x < 0.78:
        c = r.choice([(28, 30, 36), (222, 214, 200), (120, 98, 76), (60, 74, 96), (150, 60, 52), (200, 196, 190), (74, 84, 66)])
        long_ = r.uniform(0.75, 1.1)
        for _ in range(r.randint(2, 4)):
            if x > 0.8:
                break
            box(s, x, x + 0.03, 1.40 - long_, 1.40, -0.22, 0.22, CLOTH, c)
            x += 0.06


@shape((0, 0.45, 0, 1.8, 0.9, 1.0))
def table_goods(s, r):
    """A shop's low table with folded things on it."""
    box(s, -0.9, 0.9, 0.80, 0.86, -0.5, 0.5, WOOD, OAK)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        box(s, i * 0.82 - 0.03, i * 0.82 + 0.03, 0, 0.80, j * 0.42 - 0.03, j * 0.42 + 0.03, STEEL, DARK)
    for i in range(4):
        for j in range(2):
            c = cloths(r)
            for k in range(r.randint(2, 6)):
                box(s, -0.78 + i * 0.42, -0.46 + i * 0.42, 0.86 + k * 0.035, 0.892 + k * 0.035, -0.40 + j * 0.44, -0.05 + j * 0.44, CLOTH, c)


@shape((0, 0.6, 0, 3.4, 1.2, 0.8))
def counter(s, r):
    """A café's counter: cakes under glass, the machine, the till."""
    box(s, -1.7, 1.7, 0.08, 0.95, -0.35, 0.35, WOOD, OAK)
    box(s, -1.65, 1.65, 0, 0.08, -0.3, 0.3, RUBBER, BLACK)
    box(s, -1.75, 1.75, 0.95, 1.0, -0.42, 0.42, MARBLE, WHITE)
    box(s, -1.6, 0.0, 1.0, 1.32, 0.0, 0.36, GLASS, PANE)
    box(s, -1.55, -0.05, 1.30, 1.31, 0.05, 0.3, LED, WARM, 0.8, "y")
    box(s, 0.35, 1.05, 1.0, 1.42, -0.2, 0.25, STEEL, PALE)
    screen(s, 1.25, 1.55, 1.05, 1.28, 0.0, 0.03, "zZ", 0.6)


@shape((0, 1.05, 0, 2.5, 2.1, 0.75))
def fridge(s, r):
    box(s, -1.25, 1.25, 0, 2.1, -0.36, -0.30, PAINT, WHITE)
    for x in (-1.25, 1.19):
        box(s, x, x + 0.06, 0, 2.1, -0.30, 0.36, PAINT, DARK)
    box(s, -1.25, 1.25, 2.0, 2.15, -0.36, 0.36, PAINT, DARK)
    box(s, -1.25, 1.25, 0, 0.14, -0.30, 0.36, PAINT, DARK)
    box(s, -1.19, 1.19, 1.98, 2.0, -0.25, 0.30, LED, COOL, 1.0, "y")
    for k in range(5):
        y = 0.16 + k * 0.36
        box(s, -1.19, 1.19, y - 0.02, y, -0.30, 0.28, STEEL, PALE)
        x = -1.15
        while x < 1.1:
            c = [r.randint(30, 245) for _ in range(3)]
            for _ in range(r.randint(2, 6)):
                if x > 1.1:
                    break
                tube(s, (x + 0.035, y, 0.2), (x + 0.035, y + 0.22, 0.2), 0.032, 0.03, PAINT, c, 7)
                x += 0.075


@shape((0, 0.9, 0, 0.7, 1.8, 0.7))
def pot(s, r):
    """A tall plant in a tall pot."""
    tube(s, (0, 0, 0), (0, 0.6, 0), 0.22, 0.30, CONCRETE, PALE, 16)
    tube(s, (0, 0.55, 0), (0, 0.56, 0), 0.28, 0.28, EARTH, (70, 52, 38), 16)
    for k in range(3):       # three canes, a head of long leaves on each
        a, high = k * 2.1 + r.uniform(-0.4, 0.4), (0.95, 0.62, 0.34)[k]
        foot, top = (0.07 * math.sin(a), 0.54, 0.07 * math.cos(a)), (0.13 * math.sin(a), 0.56 + high, 0.13 * math.cos(a))
        limb(s, [(foot, 0.020), (tuple((foot[i] + top[i]) / 2 + (0.012 if i == 0 else 0) for i in range(3)), 0.017), (top, 0.015)], 7, (134, 118, 92))
        for _ in range(26):
            blade(s, r, top, r.uniform(0, 6.283), r.uniform(0.15, 1.25), r.uniform(0.42, 0.66), r.uniform(0.014, 0.021), r.choice(((54, 84, 40), (66, 96, 46), (44, 70, 34))))


@shape((0, 1.4, 0, 3.0, 2.8, 0.2))
def wall_screen(s, r):
    box(s, -1.5, 1.5, 0.6, 2.4, -0.05, 0.05, RUBBER, BLACK)
    screen(s, -1.46, 1.46, 0.64, 2.36, 0.05, 0.055, "Z", 2.0)


@shape()
def ceiling_light(s, r):
    """A line of light, hung just under a ceiling (its top is nought)."""
    box(s, -1.2, 1.2, -0.06, 0, -0.06, 0.06, PAINT, WHITE)
    box(s, -1.18, 1.18, -0.065, -0.06, -0.045, 0.045, LED, (255, 236, 208), 1.6, "y")


@shape()
def downlight(s, r):
    tube(s, (0, -0.02, 0), (0, 0, 0), 0.09, 0.09, STEEL, WHITE, 14, ends=False)
    tube(s, (0, -0.021, 0), (0, -0.02, 0), 0.075, 0.075, LED, WARM, 14, 1.6)


@shape((0, 20.0, 0, 2.2, 40.0, 2.2))
def tower_crane(s, r):
    """A tower crane, for what is still being built: forty metres of mast (stretched to its height), its jib set apart."""
    y = (250, 196, 40)
    for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        box(s, i * 0.9 - 0.08, i * 0.9 + 0.08, 0, 40, j * 0.9 - 0.08, j * 0.9 + 0.08, PAINT, y)
    for k in range(20):
        a, b = k * 2.0, k * 2.0 + 2.0
        w = 1 if k % 2 else -1
        for p, q in (((-0.9 * w, a, 0.9), (0.9 * w, b, 0.9)), ((-0.9 * w, a, -0.9), (0.9 * w, b, -0.9)), ((0.9, a, -0.9 * w), (0.9, b, 0.9 * w)), ((-0.9, a, -0.9 * w), (-0.9, b, 0.9 * w))):
            bar(s, p, q, 0.07, 0.07, PAINT, y)


@shape()
def crane_jib(s, r):
    y = (250, 196, 40)
    box(s, -1.1, 1.1, 0, 2.4, -1.1, 1.1, PAINT, WHITE)
    bar(s, (0, 2.4, 0), (0, 9.0, 0), 0.5, 0.5, PAINT, y)
    for z0, z1 in ((0, 48), (-16, 0)):
        for x in (-0.7, 0.7):
            bar(s, (x, 2.4, z0), (x, 2.4, z1), 0.12, 0.12, PAINT, y)
        bar(s, (0, 3.6, z0), (0, 3.6, z1), 0.12, 0.12, PAINT, y)
        for k in range(int((z1 - z0) / 2)):
            z = z0 + k * 2.0
            for x in (-0.7, 0.7):
                bar(s, (x, 2.4, z), (0, 3.6, z + 1.0), 0.05, 0.05, PAINT, y)
                bar(s, (0, 3.6, z + 1.0), (x, 2.4, z + 2.0), 0.05, 0.05, PAINT, y)
    bar(s, (0, 9.0, 0), (0, 3.7, 34), 0.05, 0.05, STEEL, GREY)
    bar(s, (0, 9.0, 0), (0, 3.7, -15), 0.05, 0.05, STEEL, GREY)
    box(s, -1.0, 1.0, 0.6, 2.4, -16, -12.5, CONCRETE, GREY)
    bar(s, (0, 2.4, 30), (0, -14, 30), 0.03, 0.03, STEEL, GREY)


@shape()
def deck_boards(s, r):
    box(s, -1.0, 1.0, 0, 0.04, -1.0, 1.0, DECK, OAK, 0, "Y")


def jet():
    """One jet of a fountain, a metre high and wide: its heart and the spray round it (Shaders/WowJets.ush)."""
    s = Skin()
    for skin, rings in ((0.0, ((0.0, 0.10), (0.1, 0.12), (0.25, 0.16), (0.45, 0.22), (0.65, 0.29), (0.82, 0.33), (0.93, 0.27), (1.0, 0.10))),
                        (1.0, ((0.0, 0.42), (0.2, 0.46), (0.45, 0.50), (0.7, 0.50), (0.88, 0.42), (1.0, 0.16)))):
        first, sides = s.count(), 10
        for y, wide in rings:
            for i in range(sides + 1):
                a = 2 * math.pi * i / sides
                s.corner((wide * math.cos(a), y, wide * math.sin(a)), (math.cos(a), 0.0, math.sin(a)), (i / sides, y), (0.0, skin), (255, 255, 255, 255))
        for j in range(len(rings) - 1):
            for i in range(sides):
                k = first + j * (sides + 1) + i
                s.i.extend((k, k + 1, k + sides + 2, k, k + sides + 2, k + sides + 1))
    return s




def leafy(s, r, middle, wide, high, count, long_, colours, low=-0.55):
    """A cloud of leaves round `middle`: `count` small ones over an egg `wide` and `high` (its halves), thick outside, dark within."""
    for _ in range(count):
        # (Even over the egg, none much under it.)
        y = r.uniform(low, 1.0)
        t, k = r.uniform(0, 2 * math.pi), math.sqrt(max(0.0, 1 - y * y))
        d = (k * math.cos(t), y, k * math.sin(t))
        deep = r.random() ** 2.2 * 0.42
        bump = 1.0 + 0.10 * math.sin(3 * t + 5 * y) + 0.07 * math.sin(7 * t - 4 * y)
        at = [middle[i] + d[i] * (wide, high, wide)[i] * (1 - deep) * bump for i in range(3)]
        n = [d[i] + r.uniform(-0.75, 0.75) + (0.35 if i == 1 else 0) for i in range(3)]
        q = math.sqrt(sum(v * v for v in n)) or 1.0
        n = [v / q for v in n]
        u = (n[2], 0.0, -n[0])
        q = math.sqrt(sum(v * v for v in u)) or 1.0
        u = [v / q for v in u]
        v = (n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0])
        turn = r.uniform(0, math.pi)
        c, e = math.cos(turn), math.sin(turn)
        a = [u[i] * c + v[i] * e for i in range(3)]
        b = [v[i] * c - u[i] * e for i in range(3)]
        w, h = long_ * r.uniform(0.7, 1.2), long_ * r.uniform(0.34, 0.5)
        own = r.choice(colours)
        g = r.uniform(0.80, 1.16) * (1.0 - 1.35 * deep) * (0.74 + 0.26 * (y - low) / (1 - low))
        corner = lambda i, j: tuple(at[m] + a[m] * i * w / 2 + b[m] * j * h / 2 for m in range(3))      # noqa: E731
        for way in (1, -1):
            pts = (corner(-1, 0), corner(0, -1), corner(1, 0), corner(0, 1))
            s.quad(*(pts if way > 0 else pts[::-1]), tuple(x * way for x in n), ((0, 0), (w, 0), (w, h), (0, h)), (float(LEAF), 0.0), tuple(int(min(255, x * g)) for x in own) + (255,))


def tree(s, r, high, trunk, crown, long_, colours):
    """A shade tree: a trunk that leans a little and forks, and a cloud of leaves about each limb. `crown`: (middle, half its breadth, half its height, leaves)."""
    bark, thick = r.choice(((128, 116, 100), (112, 97, 80))), 0.085 + 0.016 * high
    bed(s, r, 0.72, (92, 72, 52))
    top = (r.uniform(-0.12, 0.12), trunk, r.uniform(-0.12, 0.12))
    sway = (r.uniform(-0.05, 0.05), r.uniform(-0.05, 0.05))
    way = lambda t: (top[0] * t + sway[0] * math.sin(3.14 * t), trunk * t, top[2] * t + sway[1] * math.sin(3.14 * t))      # noqa: E731
    # (Wide at the foot, where its roots go in, and again where it forks.)
    limb(s, [((0, -0.06, 0), thick * 1.95)] + [(way(t), thick * (1.0 + 0.80 * math.exp(-t * trunk / 0.13) - 0.22 * t + 0.16 * max(0.0, t - 0.82) / 0.18)) for t in (0.0, 0.035, 0.08, 0.15, 0.28, 0.45, 0.63, 0.82, 0.92, 1.0)]
         + [((top[0], top[1] + thick * 0.5, top[2]), thick * 0.45)], 16, bark, roots=5)
    for middle, wide, tall, count in crown:
        bend = tuple(top[i] + (middle[i] - top[i]) * 0.55 + (0.18 if i == 1 else 0.0) for i in range(3))
        low = (top[0], top[1] - thick * 0.6, top[2])
        rings = []
        for t in (0.0, 0.17, 0.34, 0.5, 0.67, 0.84, 1.0):      # (a bow from the fork over the bend into the leaves)
            rings.append((tuple((1 - t) ** 2 * low[i] + 2 * t * (1 - t) * bend[i] + t * t * middle[i] for i in range(3)), thick * (0.62 - 0.50 * t)))
        limb(s, rings, 10, bark)
        leafy(s, r, middle, wide, tall, count, long_, colours)


def facet(s, a, b, c, d, stuff, colour, glow=0.0, out=None):
    """Four corners anywhere; it faces away from `out`."""
    n = numpy.cross(numpy.subtract(b, a), numpy.subtract(d, a)) + numpy.cross(numpy.subtract(d, c), numpy.subtract(b, c))
    long_ = float(numpy.linalg.norm(n))
    if long_ < 1e-7:
        return
    n = n / long_
    if out is not None and float(numpy.dot(n, numpy.subtract(numpy.mean((a, b, c, d), axis=0), out))) < 0:
        n = -n
    w, h = math.dist(a, b), math.dist(a, d)
    s.quad(a, b, c, d, tuple(n), ((0, 0), (w, 0), (w, h), (0, h)), (float(stuff), glow), tuple(colour) + (255,))


def tapered(s, low, high, y0, y1, stuff, colour, glow=0.0, top=True, bottom=False):
    """A solid from one level oblong (x0, x1, half its breadth at x0, at x1) to another over it."""
    at = lambda q, y: [(q[0], y, q[2]), (q[1], y, q[3]), (q[1], y, -q[3]), (q[0], y, -q[2])]      # noqa: E731
    p, q = at(low, y0), at(high, y1)
    mid = tuple(numpy.mean(p + q, axis=0))
    for k in range(4):
        m = (k + 1) % 4
        facet(s, p[k], p[m], q[m], q[k], stuff, colour, glow, mid)
    if top:
        facet(s, *q, stuff, colour, glow, mid)
    if bottom:
        facet(s, *p, stuff, colour, glow, mid)


def motor_yacht(s, long_, wide, high, decks):
    """A motor yacht with its bow to +x, afloat: nought is the water. A hull drawn from ribs, houses of dark glass on it."""
    ribs, half = [], long_ / 2
    n = 16
    for k in range(n + 1):
        t = k / n
        full = (1.0 - max(0.0, (t - 0.42) / 0.58) ** 2.3) * (0.90 + 0.10 * min(1.0, t * 5))
        w, rail = wide / 2 * full, high * (1.0 + 0.42 * t * t)
        x = -half + long_ * t
        ribs.append(((x - 0.10 * high * t, -0.55, 0.12 * w), (x - 0.05 * high * t, 0.16, w * (0.86 - 0.42 * t ** 3)), (x + 0.16 * high * t ** 4, rail, w)))
    hull, line = (240, 240, 237), (34, 44, 60)
    for a, b in zip(ribs, ribs[1:]):
        for side in (1, -1):
            f = lambda p: (p[0], p[1], p[2] * side)      # noqa: E731
            mid = ((a[0][0] + b[0][0]) / 2, 0.4, 0.0)
            facet(s, f(a[0]), f(b[0]), f(b[1]), f(a[1]), PAINT, (30, 36, 48), 0, mid)
            facet(s, f(a[1]), f(b[1]), f(b[2]), f(a[2]), PAINT, hull, 0, mid)
            # (The hull's long dark windows, and the line under its rail.)
            for lo, hi, k0, k1, stuff in ((0.42, 0.66, 0.30, 0.74, GLASS), (0.90, 0.955, 0.0, 1.0, PAINT)):
                t = (a[0][0] + b[0][0]) / 2 / long_ + 0.5
                if k0 < t < k1:
                    on = lambda r, u: (r[1][0] + (r[2][0] - r[1][0]) * u, r[1][1] + (r[2][1] - r[1][1]) * u, (r[1][2] + (r[2][2] - r[1][2]) * u + 0.012) * side)      # noqa: E731
                    facet(s, on(a, lo), on(b, lo), on(b, hi), on(a, hi), stuff, PANE if stuff == GLASS else line, 0, mid)
        # The deck, a hand below its rail: boards aft, white before.
        deck = lambda r: ((r[2][0], r[2][1] - 0.16, r[2][2] * 0.97), (r[2][0], r[2][1] - 0.16, -r[2][2] * 0.97))      # noqa: E731
        (p, q), (u, v) = deck(a), deck(b)
        facet(s, p, u, v, q, WOOD if (a[0][0] + half) / long_ < 0.40 else PAINT, TEAK if (a[0][0] + half) / long_ < 0.40 else hull, 0, (p[0], -5.0, 0.0))
        for side in (1, -1):
            if (a[0][0] + half) / long_ > 0.55:
                bar(s, (a[2][0], a[2][1] + 0.55, a[2][2] * 0.96 * side), (b[2][0], b[2][1] + 0.55, b[2][2] * 0.96 * side), 0.035, 0.035, STEEL, PALE)
                bar(s, (a[2][0], a[2][1], a[2][2] * 0.96 * side), (a[2][0], a[2][1] + 0.55, a[2][2] * 0.96 * side), 0.03, 0.03, STEEL, PALE)
    r = ribs[0]
    facet(s, (r[0][0], -0.55, r[0][2]), (r[2][0], r[2][1], r[2][2]), (r[2][0], r[2][1], -r[2][2]), (r[0][0], -0.55, -r[0][2]), PAINT, hull, 0, (0, 0, 0))
    box(s, -half - 0.07 * long_, -half, 0.22, 0.36, -wide * 0.40, wide * 0.40, WOOD, TEAK)
    # Its houses, each shorter than the one under it.
    y, x0, x1, w = high * 1.02, -0.26 * long_, 0.24 * long_, wide * 0.37
    for k in range(decks):
        tall = 0.55 if k else 0.45
        glass = 1.05 if k == 0 else 0.80
        tapered(s, (x0, x1 + 0.10 * long_, w, w * 0.55), (x0, x1 + 0.055 * long_, w, w * 0.62), y, y + tall, PAINT, hull)
        tapered(s, (x0 + 0.05, x1 + 0.050 * long_, w * 0.985, w * 0.61), (x0 + 0.25, x1 - 0.02 * long_, w * 0.93, w * 0.68), y + tall, y + tall + glass, GLASS, PANE)
        for t in (0.22, 0.48, 0.72):
            x = x0 + (x1 - x0) * t
            tapered(s, (x, x + 0.16, w * 0.995, w * 0.995), (x + 0.2, x + 0.36, w * 0.945, w * 0.945), y + tall, y + tall + glass, PAINT, hull, top=False)
        y += tall + glass
        tapered(s, (x0 - 0.10 * long_, x1 + 0.005 * long_, w * 1.04, w * 0.74), (x0 - 0.10 * long_, x1 - 0.005 * long_, w * 1.02, w * 0.72), y, y + 0.13, PAINT, hull, bottom=True)
        box(s, x0 - 0.08 * long_, x0 - 0.01 * long_, y - 0.012, y - 0.002, -w * 0.7, w * 0.7, LED, WARM, 0.7, "y")
        for side in (1, -1):
            bar(s, (x0 - 0.09 * long_, high * 1.02, side * w * 0.96), (x0 - 0.075 * long_, y, side * w * 0.98), 0.09, 0.09, STEEL, PALE)
        y += 0.13
        x0, x1, w = x0 + 0.05 * long_, x1 - 0.11 * long_, w * 0.86
    # The bridge in the open: its seats, a screen, the arch with what turns on it.
    box(s, x0, x0 + 0.10 * long_, y, y + 0.42, -w * 0.7, w * 0.7, CLOTH, (226, 220, 206))
    tapered(s, (x1 - 0.03 * long_, x1, w * 0.8, w * 0.7), (x1 - 0.05 * long_, x1 - 0.03 * long_, w * 0.75, w * 0.66), y, y + 0.62, GLASS, PANE)
    a = x0 + 0.02 * long_
    for side in (1, -1):
        bar(s, (a, y, side * w * 0.9), (a - 0.05 * long_, y + 1.25, side * w * 0.8), 0.22, 0.10, PAINT, hull)
    box(s, a - 0.07 * long_, a - 0.03 * long_, y + 1.22, y + 1.32, -w * 0.84, w * 0.84, PAINT, hull)
    box(s, a - 0.055 * long_, a - 0.045 * long_, y + 1.42, y + 1.50, -0.5, 0.5, PAINT, WHITE)
    tube(s, (a - 0.05 * long_, y + 1.32, 0), (a - 0.05 * long_, y + 1.44, 0), 0.06, 0.06, PAINT, WHITE, 8)
    tube(s, (a - 0.05 * long_, y + 1.32, w * 0.6), (a - 0.06 * long_, y + 3.0, w * 0.6), 0.015, 0.008, PAINT, WHITE, 5)
    # Fenders over the side.
    for t in (-0.22, 0.0, 0.2):
        for side in (1, -1):
            tube(s, (t * long_, 0.25, side * (wide / 2 + 0.08)), (t * long_, 0.85, side * (wide / 2 + 0.08)), 0.11, 0.11, RUBBER, (30, 40, 66), 8)


def carriage(s, long_, wide, high, nose, band, one_beam=False):
    """A city train's carriage with its nose (if it has one) to +x; nought is the top of its rail. Lit panes, doors, a line of colour."""
    half, y0 = long_ / 2 - 0.22, 0.32 if not one_beam else 0.18
    # Its cut: (how far out, how high), from the sill over the shoulder to the roof's middle.
    cut = [(0.455, y0), (0.50, y0 + 0.42), (0.50, y0 + high * 0.60), (0.470, y0 + high * 0.80), (0.385, y0 + high * 0.94), (0.20, y0 + high), (0.0, y0 + high * 1.005)]
    body, dark = (238, 239, 238), (30, 33, 38)
    # (Along it, its breadth, its height, how far its sill rises, how far its roof lies behind its sill.)
    ribs = [(-half, 1.0, 1.0, 0.0, 0.0)] + ([(half - 3.3, 1.0, 1.0, 0.0, 0.0), (half - 2.3, 0.99, 0.99, 0.01, 0.25), (half - 1.3, 0.94, 0.94, 0.02, 0.60), (half - 0.5, 0.86, 0.85, 0.04, 0.95), (half, 0.74, 0.70, 0.07, 1.15)] if nose else [(half, 1.0, 1.0, 0.0, 0.0)])
    at = lambda r, c, side: (r[0] - (c[1] - y0) / high * r[4], y0 + r[3] * high + (c[1] - y0) * r[2], c[0] * wide * r[1] * side)      # noqa: E731
    for i, (a, b) in enumerate(zip(ribs, ribs[1:])):
        for k, (p, q) in enumerate(zip(cut, cut[1:])):
            for side in (1, -1):
                stuff, colour, glow = PAINT, body, 0.0
                if nose and i >= 3 and k in (2, 3):
                    stuff, colour = GLASS, (40, 50, 58)
                facet(s, at(a, p, side), at(b, p, side), at(b, q, side), at(a, q, side), stuff, colour, glow, ((a[0] + b[0]) / 2 - 0.7, y0 + high * (b[3] + b[2] * 0.40), 0.0))
    for r, e in ((ribs[0], -1), (ribs[-1], 1)):
        for k, (p, q) in enumerate(zip(cut, cut[1:])):
            stuff, colour = (RUBBER, dark) if e < 0 or not nose else (GLASS, (40, 50, 58)) if k in (2, 3) else (PAINT, body)
            facet(s, at(r, p, 1), at(r, q, 1), at(r, q, -1), at(r, p, -1), stuff, colour, 0, (r[0] - e * 3.0, y0 + high * 0.4, 0))
    # Panes and doors down both sides, over the band; what lies between is the body.
    x0, x1 = -half + 0.5, (half - 3.9 if nose else half - 0.5)
    count = 3 if long_ > 14 else 2
    w = wide / 2 + 0.006
    step = (x1 - x0) / count
    for side in (1, -1):
        z = sorted((side * w, side * (w + 0.012)))
        box(s, x0 - 0.3, x1 + (0.6 if nose else 0.3), y0 + 0.50, y0 + 0.74, *z, PAINT, band)
        for k in range(count):
            d = x0 + step * (k + 0.5)
            for e in (-0.36, 0.36):
                box(s, d + e - 0.31, d + e + 0.31, y0 + 0.95, y0 + 1.98, *z, GLASS, (226, 214, 186), 0.75)
            box(s, d - 0.74, d - 0.70, y0 + 0.08, y0 + 2.16, *z, STEEL, GREY)
            box(s, d - 0.015, d + 0.015, y0 + 0.08, y0 + 2.16, *z, RUBBER, dark)
            box(s, d + 0.70, d + 0.74, y0 + 0.08, y0 + 2.16, *z, STEEL, GREY)
            for u, v in ((x0 + step * k + 0.12, d - 0.95), (d + 0.95, x0 + step * (k + 1) - 0.12)):
                box(s, u, v, y0 + 0.92, y0 + 1.90, *z, GLASS, (226, 214, 186), 0.75)
        if nose:
            box(s, half - 0.30, half - 0.12, y0 + 0.80, y0 + 0.92, *sorted((side * wide * 0.24, side * wide * 0.33)), LED, COOL, 1.0)
    # What it stands on, and what cools it.
    if one_beam:
        for side in (1, -1):
            z = sorted((side * 0.62, side * wide * 0.45))
            box(s, -half + 0.3, half - (1.5 if nose else 0.3), -1.05, y0 + 0.02, *z, PAINT, (196, 199, 201))
    else:
        for x in (-long_ * 0.34, long_ * 0.34):
            box(s, x - 1.5, x + 1.5, 0.12, y0 + 0.05, -wide * 0.40, wide * 0.40, STEEL, (60, 61, 64))
            for e in (-1.0, 1.0):
                for side in (1, -1):
                    tube(s, (x + e, 0.36, side * 0.66), (x + e, 0.36, side * 0.78), 0.36, 0.36, STEEL, (92, 88, 84), 12)
        box(s, -long_ * 0.2, long_ * 0.2, 0.14, y0 + 0.02, -wide * 0.42, wide * 0.42, PAINT, (74, 77, 81))
    for x in (-long_ * 0.22, long_ * 0.16):
        box(s, x - 1.3, x + 1.3, y0 + high * 0.985, y0 + high * 1.07, -wide * 0.26, wide * 0.26, PAINT, (206, 208, 208))
    # The bellows to the next one.
    box(s, -half - 0.23, -half, y0 + 0.15, y0 + high * 0.82, -wide * 0.34, wide * 0.34, RUBBER, dark)
    if not nose:
        box(s, half, half + 0.23, y0 + 0.15, y0 + high * 0.82, -wide * 0.34, wide * 0.34, RUBBER, dark)


# Shade trees of these cities' streets: a ficus kept round, a neem left loose, a young one still thin.
@shape((0, 1.2, 0, 0.35, 2.4, 0.35))
def tree_ficus(s, r):
    tree(s, r, 5.4, 2.0, [((0.0, 3.7, 0.0), 1.75, 1.45, 5200), ((0.75, 3.3, 0.5), 1.1, 0.95, 1300), ((-0.7, 3.4, -0.6), 1.15, 0.95, 1300)], 0.155, ((58, 92, 40), (48, 80, 36), (72, 106, 48), (40, 70, 34)))


@shape((0, 1.4, 0, 0.4, 2.8, 0.4))
def tree_neem(s, r):
    tree(s, r, 7.4, 2.5, [((0.3, 5.5, 0.1), 1.7, 1.25, 2900), ((1.5, 4.5, 0.6), 1.45, 1.0, 2100), ((-1.4, 4.7, 0.7), 1.5, 1.05, 2100), ((0.2, 4.6, -1.5), 1.5, 1.05, 2100), ((-0.6, 4.2, 1.5), 1.2, 0.8, 1300)], 0.17,
         ((92, 122, 54), (78, 108, 48), (108, 134, 62), (66, 94, 42)))


@shape((0, 1.1, 0, 0.3, 2.2, 0.3))
def tree_young(s, r):
    tree(s, r, 4.4, 1.9, [((0.1, 3.3, 0.0), 0.95, 0.95, 1500), ((0.55, 2.9, 0.35), 0.65, 0.55, 600), ((-0.5, 3.0, -0.3), 0.7, 0.6, 650)], 0.15, ((84, 116, 52), (70, 102, 46), (100, 128, 60)))
    for x in (-0.42, 0.42):
        tube(s, (x, 0, 0), (x, 1.7, 0), 0.03, 0.03, WOOD, (150, 118, 80), 7)
        bar(s, (x, 1.5, 0), (0, 1.5, 0), 0.03, 0.05, RUBBER, (40, 40, 40))


# (Not set down by the builder: World/WowTrains runs them.) How long each is, coupling and all: TRAINS in build.py.
@shape()
def metro_end(s, r):
    carriage(s, 17.4, 2.75, 3.35, True, (24, 92, 160))


@shape()
def metro_mid(s, r):
    carriage(s, 17.4, 2.75, 3.35, False, (24, 92, 160))


@shape()
def mono_end(s, r):
    carriage(s, 13.0, 3.0, 3.1, True, (20, 120, 128), True)


@shape()
def mono_mid(s, r):
    carriage(s, 13.0, 3.0, 3.1, False, (20, 120, 128), True)


@shape((0, 1.4, 0, 22.0, 3.6, 5.0), (-1.0, 4.2, 0, 13.0, 3.0, 4.0))
def yacht_large(s, r):
    motor_yacht(s, 24.0, 5.8, 1.9, 2)


@shape((0, 1.1, 0, 13.6, 2.8, 3.5), (-0.6, 2.9, 0, 7.0, 1.0, 2.6))
def yacht(s, r):
    motor_yacht(s, 15.0, 4.2, 1.35, 1)


@shape((0, 0.4, 0, 7.6, 1.5, 2.3))
def speedboat(s, r):
    """An open boat: a windscreen, white seats, an engine at its stern."""
    n, hull = 12, r.choice(((238, 238, 234),))
    ribs = []
    for k in range(n + 1):
        t = k / n
        w = 1.22 * (1.0 - max(0.0, (t - 0.45) / 0.55) ** 2.2)
        ribs.append(((-4.0 + 8.0 * t, -0.35, 0.1 * w), (-4.0 + 8.0 * t, 0.12, w * (0.86 - 0.4 * t ** 3)), (-4.0 + 8.0 * t + 0.2 * t ** 4, 0.72 + 0.26 * t * t, w)))
    for a, b in zip(ribs, ribs[1:]):
        for side in (1, -1):
            f = lambda p: (p[0], p[1], p[2] * side)      # noqa: E731
            facet(s, f(a[0]), f(b[0]), f(b[1]), f(a[1]), PAINT, (28, 40, 62), 0, (a[0][0], 0.3, 0))
            facet(s, f(a[1]), f(b[1]), f(b[2]), f(a[2]), PAINT, hull, 0, (a[0][0], 0.3, 0))
        low = 0.30 if a[0][0] < 1.2 else a[2][1] - 0.03
        facet(s, (a[2][0], low, a[2][2] * 0.95), (b[2][0], low, b[2][2] * 0.95), (b[2][0], low, -b[2][2] * 0.95), (a[2][0], low, -a[2][2] * 0.95), WOOD if a[0][0] < 1.2 else PAINT, TEAK if a[0][0] < 1.2 else hull, 0, (a[0][0], -5, 0))
    facet(s, (-4.0, -0.35, 0.1), (-4.0, 0.72, 1.22), (-4.0, 0.72, -1.22), (-4.0, -0.35, -0.1), PAINT, hull, 0, (0, 0, 0))
    tapered(s, (1.0, 1.5, 1.05, 0.9), (0.55, 0.62, 0.95, 0.85), 0.74, 1.35, GLASS, PANE)
    box(s, -0.6, 0.3, 0.30, 0.75, -0.95, 0.95, CLOTH, (230, 226, 216))
    box(s, -2.9, -2.1, 0.30, 0.78, -1.0, 1.0, CLOTH, (230, 226, 216))
    box(s, -4.45, -3.95, 0.15, 1.15, -0.28, 0.28, PAINT, BLACK)
    for z in (0.95, -0.95):
        tube(s, (0.0, 0.74, z), (-0.2, 2.1, z), 0.025, 0.025, STEEL, PALE, 6)
        tube(s, (-1.8, 0.74, z), (-1.7, 2.1, z), 0.025, 0.025, STEEL, PALE, 6)
    box(s, -2.0, 0.2, 2.08, 2.13, -1.05, 1.05, CLOTH, (36, 52, 84))


@shape()
def screen_body(s, r):
    """What a screen of light hangs in, a metre each way: its place says how large it is."""
    box(s, -0.5, 0.5, -0.5, 0.5, -0.5, 0.5, PAINT, BLACK)


def sign():
    """A board a metre square, facing +z: what is on it, and how large it is, its place says (Shaders/WowSigns.ush)."""
    s = Skin()
    s.quad((-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0), (0, 0, 1), ((0, 0), (1, 0), (1, 1), (0, 1)), (0.0, 0.0), (255, 255, 255, 255))
    return s
