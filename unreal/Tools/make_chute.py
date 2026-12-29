"""Makes the parachute, as glTF under unreal/Import/Op (Tools/import_plane.py brings it in): a square
canopy of nine cells with its stabilisers, slider and pilot chute, its lines and risers, and the pack on
the back. Sizes as the test bed's (scenes/range/chute_model.gd): 7.4 m across, 2.7 along, 5.6 up.

    python3 unreal/Tools/make_chute.py          (plain Python, no packages)

The frame is the rules' (metres; x right, y up, z back), the origin where the risers leave the
shoulders. The cloth's places run 0 to 1 across the span and along the chord (the underside's 2 higher);
a corner's colour: red how far the brake pulls it, green how loose it is, blue the stripe, alpha the
shade in its seams."""

import math
import os

from op_mesh import Mesh, add, lerp, noise, smooth, unit

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Import", "Op")
PI = math.pi
CELLS, SPAN, CHORD, ARC, HIGH = 9, 7.4, 2.7, 6.0, 5.6
FAN = SPAN / 2 / ARC
NOSE = -1.05


def rib(v):
    """The canopy's section: (over, under) of the chord line at `v` along it."""
    over = 0.40 * (1.35 * math.sqrt(v) * (1 - v) ** 0.9 + 0.05 * (1 - v)) if v < 1 else 0.0
    under = -0.05 * math.sin(PI * min(1, v * 1.3)) * (1 - v)
    return over + 0.02 * (1 - v), under


def at(u, v, up):
    """A place on the canopy: `u` across (-1 .. 1), `v` along (0 the nose), `up` over the chord line."""
    a = u * FAN
    r = ARC + up
    z = NOSE + v * CHORD
    # It flies nose down a little, and the tail's corners droop.
    drop = -0.10 * (v - 0.3) * CHORD - 0.05 * v * v * abs(u) ** 3
    return (math.sin(a) * r, HIGH - ARC + math.cos(a) * r + drop, z + 0.12 * abs(u) ** 3)


def canopy():
    m = Mesh()
    across, chord = CELLS * 12, 30
    for top in (True, False):
        rows = []
        for i in range(chord + 1):
            v = (i / chord) ** 1.25
            row = []
            for j in range(across + 1):
                s = j / across * CELLS
                cell = s - math.floor(s)
                half = abs(math.sin(PI * cell * 2)) ** 0.7      # (each cell has a rib of its own down the middle)
                full = abs(math.sin(PI * cell)) ** 0.7
                over, under = rib(v)
                puff = (0.075 * full + 0.03 * half) * (1 - 0.65 * v) if top else -(0.05 * full + 0.02 * half) * (1 - 0.6 * v)
                row.append(at(2 * j / across - 1, v, (over if top else under) + puff * (0.35 + 0.65 * smooth(0, 0.08, v))))
            rows.append(row)

        def colour(p, n, t=top):
            u = p[0] / (SPAN / 2)
            v = (p[2] - NOSE) / CHORD
            s = (u + 1) / 2 * CELLS
            cell = s - math.floor(s)
            seam = 1 - 0.4 * (1 - smooth(0.0, 0.10, min(cell, 1 - cell)))
            return (smooth(0.5, 1.0, v), 0.25 + 0.75 * smooth(0.25, 1.0, v), 1.0 if 1.0 <= s < 2.0 or CELLS - 2 <= s < CELLS - 1 else 0.0, seam)
        m.patch(rows, "cloth", lambda i, j, p, t=top: (j / across, (i / chord) ** 1.25 + (0 if t else 2)), colour, False, top)
        m.patch(rows, "cloth", lambda i, j, p, t=top: (j / across, (i / chord) ** 1.25 + (2 if t else 0)), colour, False, not top)
    # The ribs, seen through the open noses.
    for k in range(CELLS * 2 + 1):
        u = k / CELLS - 1
        rows = [[at(u, (i / 12) ** 1.4 * 0.98, lerp(rib((i / 12) ** 1.4 * 0.98)[1], rib((i / 12) ** 1.4 * 0.98)[0], w)) for w in (0, 0.5, 1)] for i in range(13)]
        m.patch(rows, "cloth", lambda i, j, p: (k / CELLS / 2, 0.4), lambda p, n: (0, 0.1, 0, 0.55), False, False, True)
    # The stabilisers: the cloth goes on down at both ends.
    for s in (-1, 1):
        rows = []
        for i in range(13):
            v = i / 12
            deep = 0.62 * (1 - 0.55 * v) * smooth(-0.1, 0.12, v)
            foot = at(s, v, rib(v)[1])
            rows.append([add(foot, unit((s * 0.35, -1, 0)), deep * w / 5) for w in range(6)])
        m.patch(rows, "cloth", lambda i, j, p: (0.0 if s < 0 else 1.0, i / 12), lambda p, n: (0.3, 0.9, 0, 0.9), False, False, True)
    # The slider, come down to over the head, and the little chute that drew it all out, trailing.
    rows = [[(lerp(-0.26, 0.26, j / 8), 0.98 + 0.05 * math.sin(PI * j / 8) * math.sin(PI * i / 8), lerp(-0.2, 0.2, i / 8)) for j in range(9)] for i in range(9)]
    m.patch(rows, "cloth", lambda i, j, p: (0.5, 0.5), lambda p, n: (0, 0.6, 0, 0.8), False, False, True)
    top = at(0, 0.45, rib(0.45)[0] + 0.05)
    tail = (0.06, top[1] + 0.75, top[2] + 1.5)
    m.tube([top, ((top[0] + tail[0]) / 2, (top[1] + tail[1]) / 2 - 0.12, (top[2] + tail[2]) / 2), tail], 0.008, "line", 5)
    rows = [[(tail[0] + math.cos(2 * PI * j / 24) * 0.30 * math.sin(PI / 2 * i / 7), tail[1] + 0.30 * math.cos(PI / 2 * i / 7) * 0.8, tail[2] + 0.2 + math.sin(2 * PI * j / 24) * 0.30 * math.sin(PI / 2 * i / 7)) for j in range(24)] for i in range(8)]
    m.patch(rows, "cloth", lambda i, j, p: (0.5, 0.2), lambda p, n: (0, 0.4, 1, 0.9), True, True)
    m.patch(rows, "cloth", lambda i, j, p: (0.5, 0.2), lambda p, n: (0, 0.4, 1, 0.6), True, False)
    m.write(OUT, "canopy")


def lines():
    m = Mesh()
    for s in (-1, 1):
        # The risers: broad webbing from the shoulder, front and back.
        for z in (-0.05, 0.05):
            for off in (0.0,):
                rows = [[(s * lerp(0.17, 0.21, t) - 0.021, lerp(-0.12, 0.50, t), lerp(z * 0.4, z, t)), (s * lerp(0.17, 0.21, t) + 0.021, lerp(-0.12, 0.50, t), lerp(z * 0.4, z, t))] for t in (0, 0.5, 1)]
                m.patch(rows, "webbing", None, None, False, False, True)
            m.lathe([(0, 0.012), (0.03, 0.012)], (s * 0.21 - 0.015, 0.505, z), "x", "steel", 8)
        ribs = [k for k in range(CELLS + 1) if (2 * k / CELLS - 1) * s > 0 or (k == CELLS / 2)]
        for group, v in ((0, 0.07), (0, 0.34), (1, 0.62), (1, 0.88)):
            z = -0.05 if group == 0 else 0.05
            foot = (s * 0.21, 0.52, z)
            for a in range(0, len(ribs), 2):
                pair = ribs[a:a + 2]
                ends = [at(2 * k / CELLS - 1, v, rib(v)[1]) for k in pair]
                mid = tuple(sum(e[c] for e in ends) / len(ends) for c in range(3))
                # Two lines meet in one a way below the cloth; all of them go through the slider.
                fork = tuple(lerp(foot[c], mid[c], 0.62) for c in range(3))
                m.tube([foot, fork], 0.0034, "line", 4, caps=False)
                for e in ends:
                    m.tube([fork, e], 0.0026, "line", 4, caps=False)
        # The brakes: a fan from the tail to the toggle by the hand.
        hand = (s * 0.27, 0.42, -0.02)
        fork = (s * 1.05, 3.1, 0.85)
        m.tube([hand, fork], 0.0034, "line", 4, caps=False)
        for k in range(4):
            m.tube([fork, at(s * (0.35 + 0.19 * k), 1.0, 0.0)], 0.0026, "line", 4, caps=False)
        m.tube([(hand[0], hand[1], hand[2]), (hand[0] + s * 0.01, hand[1] - 0.10, hand[2])], 0.012, "webbing", 6)
    m.write(OUT, "lines")


def pack():
    """On the back: x ahead of it is away from the body's back... the pack's own middle at (0, 1.22, 0.17)."""
    m = Mesh()

    def pillow(c, size, slot, e=0.55, seam=0.0, col=(0.25, 0, 0, 1)):
        n, k = 14, 28
        rows = []
        for i in range(n + 1):
            a = PI * i / n
            row = []
            for j in range(k):
                b = 2 * PI * j / k
                f = lambda t, p: math.copysign(abs(t) ** p, t)
                x = f(math.sin(a), e) * f(math.cos(b), e) * size[0] / 2
                y = f(math.cos(a), e) * size[1] / 2
                z = f(math.sin(a), e) * f(math.sin(b), e) * size[2] / 2
                w = 0.006 * noise((c[0] + x) * 14, (c[1] + y) * 14, (c[2] + z) * 14)
                row.append((c[0] + x * (1 + w * 2), c[1] + y, c[2] + z * (1 + w * 3)))
            rows.append(row)
        m.patch(rows, slot, None, lambda p, nn: col, True, True)
    pillow((0, 1.30, 0.20), (0.33, 0.34, 0.17), "webcloth", 0.5)
    pillow((0, 1.07, 0.21), (0.34, 0.20, 0.19), "webcloth", 0.5)
    m.box((0, 1.19, 0.285), (0.30, 0.016, 0.012), "webbing", None, (0.2, 0, 0, 1), 0.003)
    for x in (-0.10, 0.10):
        m.box((x, 1.24, 0.292), (0.035, 0.40, 0.006), "webbing", None, (0.2, 0, 0, 1), 0.002)
    m.tube([(0.13, 1.40, 0.24), (0.15, 1.42, 0.20), (0.16, 1.40, 0.14)], 0.010, "steel", 6)
    # The harness over the shoulders, across the chest and round the thighs.
    for s in (-1, 1):
        path = [(s * 0.11, 1.42, 0.12), (s * 0.125, 1.475, 0.05), (s * 0.13, 1.475, -0.03), (s * 0.13, 1.41, -0.115), (s * 0.125, 1.28, -0.155), (s * 0.135, 1.10, -0.145), (s * 0.16, 0.98, -0.10)]
        m.patch([[(p[0] - 0.022, p[1], p[2]), (p[0] + 0.022, p[1], p[2])] for p in path], "webbing", None, None, False, False, True)
    m.patch([[(x, 1.265, -0.163 - 0.006 * math.cos(x * 9)), (x, 1.300, -0.163 - 0.006 * math.cos(x * 9))] for x in (-0.13, -0.05, 0.05, 0.13)], "webbing", None, None, False, False, True)
    m.box((0, 1.282, -0.172), (0.05, 0.04, 0.012), "steel", None, (0, 0, 0, 1), 0.003)
    m.write(OUT, "pack")


if __name__ == "__main__":
    canopy()
    lines()
    pack()
