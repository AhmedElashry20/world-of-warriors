"""What flies when a stall or a car is hit (Source/WorldOfWarriors/World/WowStreetHarm.cpp): single fruit, a leaf,
each one metre across so that the game gives it its size, in the paint the game gives it; and a fire's cards."""

import math

from kit import TAU, Shape, at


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


def make():
    return [round_(), long_(), leaf(), flames()]
