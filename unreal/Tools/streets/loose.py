"""What flies when a stall, a shop's goods or a car is hit (Source/WorldOfWarriors/World/WowStreetHarm.cpp): single fruit,
a leaf, a loaf, a heap of spice, each one metre across so that the game gives it its size; single basins, buckets, cartons,
folds and rolls of cloth and a fallen robe, as large as they are; all in the paint the game gives them; and a fire's cards."""

import math
import random

from kit import TAU, Shape, at, rgb, shade
from sheets import PAPERS
from sold import fold

WHITE = (1, 1, 1)


def round_():
    """An orange, a tomato, an onion, a melon: a ball with its two dimples."""
    s = Shape("loose_round", "wood")
    s.of("skin", (1, 1, 1), 1.0)
    s.ball((0, 0, 0), 0.5, 14, 10, 0.92, 0.12)
    s.of("skin", (0.30, 0.34, 0.16))
    with s.go(at(0, 0.42, 0)):
        s.lathe([(0.075, 0.0), (0.05, 0.02), (0.035, 0.09), (0.0, 0.095)], 7, 60)
    return s


def long_():
    """An aubergine, a pepper, a cucumber: twice as long as it is wide, one end fuller, with its green cap."""
    s = Shape("loose_long", "wood")
    s.of("skin", (1, 1, 1), 1.0)
    rings = 12
    prof = []
    for j in range(rings + 1):
        v = j / rings
        prof.append((0.5 * math.sin(math.pi * v) ** 0.62 * (1.0 - 0.32 * v), (v - 0.5) * 2.0))
    with s.go(at(0, 0, 0, roll=90)):
        s.lathe(prof, 12, 180)
        s.of("skin", (0.32, 0.42, 0.18))
        s.lathe([(0.20, 0.86), (0.13, 0.98), (0.05, 1.03), (0.04, 1.2), (0.0, 1.21)], 8, 60)
    return s


def leaf():
    """A few leaves of mint or parsley on one stalk."""
    s = Shape("loose_leaf", "cloth")
    for k in range(5):
        a = TAU * k / 5
        s.of("leaf", (1, 1, 1), 1.0)
        s.sheet(lambda u, v, a=a: (math.cos(a) * 0.5 * v - math.sin(a) * (u - 0.5) * 0.36 * math.sin(math.pi * min(1.0, v + 0.05)), 0.06 + 0.10 * math.sin(math.pi * v),
                                   math.sin(a) * 0.5 * v + math.cos(a) * (u - 0.5) * 0.36 * math.sin(math.pi * min(1.0, v + 0.05))), 2, 4)
    return s


def flames():
    """A fire: ten cards the material stands up and turns to the eye (WowStreets.ush, WowFlameStands)."""
    s = Shape("flames", "cloth", nanite=False)
    n = 10
    for i in range(n):
        s.of("fire", (1, 1, 1), i / n, (i * 0.618034) % 1.0)
        y, q = 1.6 * i / (n - 1), 0.8       # (only so that its bounds hold all of it)
        s.quad((-q, y - q * 0.5, 0), (q, y - q * 0.5, 0), (q, y + q * 0.5, 0), (-q, y + q * 0.5, 0), (0, 0, 1), ((0, 1), (1, 1), (1, 0), (0, 0)))
    return s


def loaf():
    """A flat loaf, browned at its rim."""
    s = Shape("loose_loaf", "wood")
    s.of("bread", WHITE, 1.0)

    def f(a, v):
        e = math.pi * v
        w = 0.5 * math.sin(e) ** 0.7 * (1 + 0.02 * math.sin(3 * a))
        return (math.cos(a) * w, 0.0 - math.cos(e) * (0.035 if v < 0.5 else 0.09 * (1 + 0.25 * math.sin(2 * a))), math.sin(a) * w)
    s.wrapped(f, 20, 10, col=lambda u, v: shade(WHITE, 1.0 - 0.45 * math.exp(-((v - 0.52) / 0.09) ** 2)))
    return s


def heap():
    """What has run out of a sack: a low heap with a ragged foot, steeper on one side."""
    s = Shape("loose_heap", "wood")
    s.of("grain", WHITE, 1.0)

    def f(a, v):
        w = 1 - v
        ragged = 1 + 0.10 * math.sin(3 * a + 0.7) + 0.06 * math.sin(7 * a + 2.1) + 0.035 * math.sin(16 * a)
        up = 0.17 * (1 - w ** 0.8) * (1 + 0.12 * math.sin(2 * a)) + 0.012 * math.sin(5 * a + 9 * v) * math.sin(math.pi * v)
        return (math.cos(a) * 0.46 * w * ragged + 0.05 * v, up - 0.004, math.sin(a) * 0.46 * w * ragged)
    s.wrapped(f, 40, 12, uv=lambda u, v: (math.cos(TAU * u) * (1 - v) * 0.25, math.sin(TAU * u) * (1 - v) * 0.25), col=lambda u, v: shade(WHITE, 0.82 + 0.18 * v))
    return s


def basin():
    s = Shape("loose_basin", "metal")
    s.of("plastic", WHITE, 1.0)
    r = 0.22
    s.lathe([(0, 0.0), (r * 0.66, 0.0), (r * 0.7, 0.006), (r * 0.93, 0.112), (r, 0.118), (r * 1.012, 0.112), (r * 1.02, 0.116), (r * 1.005, 0.126), (r * 0.92, 0.12), (r * 0.68, 0.012), (0, 0.008)], 40, 40)
    return s


def bucket():
    s = Shape("loose_bucket", "metal")
    s.of("plastic", WHITE, 1.0)
    s.lathe([(0, 0.0), (0.098, 0.0), (0.103, 0.006), (0.134, 0.2), (0.144, 0.203), (0.146, 0.212), (0.132, 0.214), (0.1, 0.014), (0, 0.01)], 36, 40)
    # Its bail, fallen to one side.
    s.of("metal", "#a4a6a4")
    s.tube([(-0.142 * math.cos(math.pi * j / 10), 0.19 - 0.05 * math.sin(math.pi * j / 10), 0.145 * math.sin(math.pi * j / 10)) for j in range(11)], 0.0022, 6)
    return s


def carton():
    s = Shape("loose_carton", "wood")
    w, h, d = 0.44, 0.27, 0.33
    col = "#a5814f"
    s.of("carton", col)
    s.box((0, h / 2, 0), (w, h, d), 0.004)
    for sz in (-1, 1):
        s.of("carton", shade(rgb(col), 1.04))
        s.box((0, h, sz * (d / 4 + 0.0006)), (w - 0.002, 0.004, d / 2 - 0.0026), 0.001)
    s.of("bag", "#7c5a30")
    s.box((0, h + 0.0022, 0), (w + 0.002, 0.0008, 0.05), 0.0)
    for sx in (-1, 1):
        s.box((sx * (w / 2 + 0.0006), h - 0.035, 0), (0.0008, 0.075, 0.05), 0.0)
    s.of("print", (0.92, 0.86, 0.74))
    u0, v0, u1, v1 = PAPERS[2]
    for sz in (-1, 1):
        x, z = 0.1 * sz, sz * (d / 2 + 0.0012)
        s.quad((-x, h * 0.3, z), (x, h * 0.3, z), (x, h * 0.3 + 0.1, z), (-x, h * 0.3 + 0.1, z), (0, 0, sz), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
    return s


def folded():
    """One length of cloth off the pile, folded as it lay there."""
    s = Shape("loose_fold", "cloth")
    fold(s, 0, 0, 0, 0.3, 0.265, 0.036, WHITE, random.Random(11))
    for part in s.sections.values():
        part.uv2 = [(1.0, sway) for _, sway in part.uv2]      # (all of it in the game's paint)
    return s


def roll():
    """A roll of cloth, lying along x."""
    s = Shape("loose_roll", "cloth")
    rad, long_ = 0.056, 1.15
    with s.go(at(0, rad, 0, roll=90)):
        s.of("carpet_plain", WHITE, 1.0)
        s.lathe([(rad, -long_ / 2 + 0.02), (rad * 1.02, -long_ * 0.2), (rad, long_ * 0.15), (rad, long_ / 2 - 0.02)], 22, 180)
        for y, up in ((long_ / 2 - 0.02, True), (-long_ / 2 + 0.02, False)):
            for q in range(5):
                a, b = rad * (1 - q / 6), rad * (1 - (q + 1) / 6)
                s.of("carpet_plain", shade(WHITE, 0.95 if q % 2 else 0.6), 1.0)
                s.lathe([(a, y), (b, y + 0.0015 * (q % 2))] if up else [(b, y), (a, y)], 20)
        s.of("carton", "#8c6c48")
        s.lathe([(0.0135, -long_ / 2), (0.017, -long_ / 2), (0.017, long_ / 2), (0.0135, long_ / 2)], 14, 30)
    return s


def bench():
    """The low bench a pile of cloth lay on."""
    s = Shape("loose_bench", "wood")
    s.of("wood", "#8a6c48")
    for q in (-1, 1):
        s.box((q * 0.28, 0.05, 0), (0.05, 0.1, 0.27), 0.004)
    for q in range(3):
        s.of("wood", shade(rgb("#8a6c48"), 0.92 + 0.08 * q))
        s.box((0, 0.11, (q - 1) * 0.094), (0.68, 0.02, 0.088), 0.003)
    return s


def dropped():
    """A robe as it lies when it has come off its hanger: in a heap, an arm of it flung out."""
    s = Shape("loose_robe", "cloth")
    s.of("carpet_plain", WHITE, 1.0)

    def f(u, v):
        x, z = u - 0.5, v - 0.5
        near = max(0.0, 1 - (2.0 * abs(x)) ** 2.4) * max(0.0, 1 - (2.0 * abs(z)) ** 2.4)
        folds = abs(math.sin(9.5 * x + 3.1 * math.sin(4.2 * z + 0.6))) * 0.058 + abs(math.sin(13.0 * z + 2.2 * math.sin(6.0 * x + 1.9))) * 0.04 + 0.018 * math.sin(31 * x + 17 * z)
        arm = 0.17 * math.exp(-((z - 0.2) / 0.13) ** 2) * max(0.0, x * 2)
        return (x * (0.72 + 0.1 * math.sin(7 * z)) + arm + 0.02 * math.sin(19 * z + 5 * x), 0.004 + near ** 0.6 * (0.025 + folds), z * (0.5 + 0.09 * math.sin(6 * x + 1.0)) + 0.02 * math.sin(23 * x))
    s.sheet(f, 44, 34, True, uv=lambda u, v: (u * 1.9, v * 1.4), col=lambda u, v: shade(WHITE, 0.62 + 0.38 * min(1.0, f(u, v)[1] / 0.07)))
    return s


def make():
    return [round_(), long_(), leaf(), loaf(), heap(), basin(), bucket(), carton(), folded(), roll(), bench(), dropped(), flames()]
