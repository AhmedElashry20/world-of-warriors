"""The floors over the small shops: people live above their trade everywhere in these cities. One storey of one
shop's width each, with its back at z = 0 as the shops have, its floor at y = 0, its wall in the instance's paint;
layout.py stacks one to three, and a roof on them. Windows with shutters, balconies with washing, bare brick between
concrete, turned-wood bays (Cairo, Jeddah, Baghdad), arched windows (the Levant, the Maghreb), Najd's small holes."""

import math
import random

from kit import TAU, Shape, at, rgb, shade
from landmarks import curve, merlons
from market import GALV, IRON, garment
from shops import D, W

F = 3.05        # a storey's height
GREENS = ("#3f6a52", "#5a7f8c", "#6a4a30", "#8a8f86", "#7a5a3a", "#4a6a7a")


def body(s, holes, wall="wall", col=(1, 1, 1), paint=1.0, sides="wall"):
    """Walls round, the front cut for `holes` ((x, y, w, h): its middle's x, its foot, its size)."""
    s.of(sides, col if sides == wall else rgb("#a07a58"), paint if sides == wall else 0.0)
    for sx in (-1, 1):
        s.box((sx * (W / 2 - 0.09), F / 2, D / 2), (0.18, F, D), 0.0, uv=(sx, 0), skip="yY")
    s.box((0, F / 2, 0.09), (W, F, 0.18), 0.0, uv=(0, 2), skip="yY")
    s.of(wall, col, paint)
    # The front in columns between the holes' edges.
    xs = sorted({-W / 2, W / 2, *[h[0] - h[2] / 2 for h in holes], *[h[0] + h[2] / 2 for h in holes]})
    for a, b in zip(xs, xs[1:]):
        m = (a + b) / 2
        inn = [(h[1], h[1] + h[3]) for h in holes if h[0] - h[2] / 2 < m < h[0] + h[2] / 2]
        y = 0.0
        for y0, y1 in sorted(inn) + [(F, F)]:
            if y0 - y > 0.01:
                s.quad((a, y, D), (b, y, D), (b, y0, D), (a, y0, D), (0, 0, 1), [(a, y), (b, y), (b, y0), (a, y0)])
            y = y1
    for x, y, w, h in holes:
        # Its reveals, dark glass set in, and a room's dark behind.
        for n, q in (((1, 0, 0), ((x - w / 2, y), (x - w / 2, y + h))), ((-1, 0, 0), ((x + w / 2, y), (x + w / 2, y + h))), ((0, 1, 0), ((x - w / 2, y), (x + w / 2, y))), ((0, -1, 0), ((x - w / 2, y + h), (x + w / 2, y + h)))):
            (ax, ay), (bx, by) = q
            s.quad((ax, ay, D), (bx, by, D), (bx, by, D - 0.2), (ax, ay, D - 0.2), n, [(0, ay + ax), (0, by + bx), (0.2, by + bx), (0.2, ay + ax)])
    # Its back: two small windows of the kitchen and the bath.
    for x in (-0.9, 0.7):
        s.of("plaster", "#1a1814")
        s.box((x, 1.7, -0.005), (0.55, 0.7, 0.02), 0.0)
        s.of("wood", "#6a5a44")
        for sx in (-1, 1):
            s.box((x + sx * 0.3, 1.7, -0.02), (0.06, 0.82, 0.05), 0.0)
        s.box((x, 2.1, -0.02), (0.66, 0.06, 0.05), 0.0)
        s.box((x, 1.3, -0.03), (0.7, 0.05, 0.09), 0.0)
    # The belt at the floor.
    s.of("concrete", "#b0a896")
    s.box((0, 0.03, D / 2), (W + 0.05, 0.14, D + 0.1), 0.01)
    s.stop((0, F / 2, D / 2), (W, F, D))


def sash(s, x, y, w, h, r, col, lit):
    """A window in its hole: glass, a frame, a curtain; now and then a light behind it by night."""
    z = D - 0.17
    s.of("pane" if lit else "glass", "#ffcf8a" if lit else "#14191c")
    s.quad((x - w / 2, y, z), (x + w / 2, y, z), (x + w / 2, y + h, z), (x - w / 2, y + h, z), (0, 0, 1))
    s.of("paint", col)
    for sx in (-1, 0, 1):
        s.box((x + sx * (w / 2 - 0.03), y + h / 2, z + 0.03), (0.06 if sx else 0.05, h, 0.05), 0.0)
    for q in (0.03, h * 0.7, h - 0.03):
        s.box((x, y + q, z + 0.03), (w, 0.05, 0.045), 0.0)


def leaf(s, x, y, w, h, ang, side, col):
    """A louvred shutter on its hinge, `ang` degrees off shut."""
    with s.go(at(x, y, D + 0.02, yaw=-side * ang)):
        c = side * w / 2
        s.of("paint", col)
        for q in (-1, 1):
            s.box((c + q * (w / 2 - 0.035), h / 2, 0), (0.07, h, 0.035), 0.0)
        for q in (0.04, h / 2, h - 0.04):
            s.box((c, q, 0), (w, 0.08, 0.034), 0.0)
        n = int(h / 0.075)
        for i in range(n):
            with s.go(at(c, 0.06 + (h - 0.12) * (i + 0.5) / n, 0, pitch=32)):
                s.box((0, 0, 0), (w - 0.13, 0.062, 0.009), 0.0, skip="xX")


def cooler(s, x, y, r):
    """An air conditioner on its bracket, its pipe down the wall."""
    s.of("enamel", shade(rgb("#dcd8cc"), r.uniform(0.86, 1.0)))
    s.box((x, y, D + 0.24), (0.82, 0.55, 0.32), 0.02)
    s.of("plastic", "#2a2c2c")
    with s.go(at(x - 0.12, y, D + 0.402, pitch=90)):
        s.lathe([(0.2, 0.0), (0.2, 0.012), (0, 0.012)], 18)
    s.of("metal", "#9a9a94")
    for i in range(7):
        s.box((x - 0.12, y - 0.18 + i * 0.06, D + 0.42), (0.44, 0.008, 0.008), 0.0)
    s.of("metal", IRON)
    for sx in (-0.3, 0.3):
        s.box((x + sx, y - 0.3, D + 0.2), (0.04, 0.04, 0.42), 0.0)
        s.beam((x + sx, y - 0.62, D + 0.01), (x + sx, y - 0.31, D + 0.38), 0.03, 0.03, 0.0)
    s.of("cable", "#d8d4c8")
    s.tube([(x + 0.3, y - 0.1, D + 0.2), (x + 0.5, y - 0.15, D + 0.05), (x + 0.52, y - 0.6, D + 0.03), (x + 0.5, 0.0, D + 0.03)], 0.018, 6)


def trim(s, x, y, w, h, col=0.86):
    s.of("wall", (col, col, col), 1.0)
    s.box((x, y - 0.05, D + 0.07), (w + 0.24, 0.09, 0.2), 0.012)
    s.box((x, y + h + 0.09, D + 0.05), (w + 0.3, 0.15, 0.12), 0.012)
    for sx in (-1, 1):
        s.box((x + sx * (w / 2 + 0.06), y + h / 2, D + 0.02), (0.11, h, 0.05), 0.0)


def up_win(k):
    s = Shape("up_win_%d" % k, "plaster")
    r = random.Random(8000 + k)
    holes = [(-0.86, 0.95, 0.95, 1.45), (0.86, 0.95, 0.95, 1.45)]
    body(s, holes)
    col = rgb(GREENS[k * 2 % 6])
    for i, (x, y, w, h) in enumerate(holes):
        sash(s, x, y, w, h, r, shade(col, 1.2), (i + k) % 3 == 0)
        trim(s, x, y, w, h)
        a = r.choice((172, 160, 20, 95, 172))
        leaf(s, x - w / 2, y, w / 2, h, a, 1, shade(col, r.uniform(0.85, 1.05)))
        leaf(s, x + w / 2, y, w / 2, h, r.choice((a, 172, 60)), -1, shade(col, r.uniform(0.85, 1.05)))
    if k:
        cooler(s, 0.0, 0.62, r)
    else:
        s.of("paint", "#b8b0a0")
        s.tube([(1.62, 0.0, D + 0.08), (1.62, F, D + 0.08)], 0.05, 8, caps=False)
        s.of("cable", "#1a1a1a")
        for q in range(3):
            s.tube([(-W / 2, 2.72 + q * 0.06, D + 0.03), (-0.4, 2.68 + q * 0.05, D + 0.04), (W / 2, 2.75 + q * 0.04, D + 0.03)], 0.009, 5)
    return s


def up_balcony(k):
    s = Shape("up_balcony_%d" % k, "plaster")
    r = random.Random(8100 + k)
    holes = [(-0.55, 0.12, 1.15, 2.25), (1.15, 1.0, 0.75, 1.3)]
    body(s, holes)
    col = rgb(GREENS[(k * 2 + 1) % 6])
    for i, (x, y, w, h) in enumerate(holes):
        sash(s, x, y, w, h, r, shade(col, 1.15), i == k)
        trim(s, x, y, w, h)
    leaf(s, -0.55 - 0.575, 0.12, 0.57, 2.25, 168, 1, col)
    leaf(s, -0.55 + 0.575, 0.12, 0.57, 2.25, 110, -1, col)
    out = 0.95
    s.of("concrete", "#b4ac9a")
    s.box((-0.2, 0.0, D + out / 2), (3.0, 0.16, out), 0.015)
    for x in (-1.4, 0.95):
        s.beam((x, -0.42, D + 0.02), (x, -0.06, D + out * 0.8), 0.14, 0.12, 0.01)
    s.of("paint", "#2a3030" if k else "#5a4a3a")
    top = 1.05
    s.box((-0.2, top, D + out - 0.04), (3.0, 0.045, 0.045), 0.005)
    s.box((-0.2, 0.16, D + out - 0.04), (3.0, 0.03, 0.03), 0.0)
    for x in (-1.68, 1.28):
        s.box((x, top, D + out / 2), (0.045, 0.045, out), 0.0)
        s.box((x, 0.16, D + out / 2), (0.03, 0.03, out), 0.0)
        for q in range(7):
            s.box((x, 0.6, D + 0.06 + q * 0.135), (0.016, 0.9, 0.016), 0.0)
    for q in range(24):
        x = -1.68 + 2.96 * q / 23
        s.box((x, 0.6, D + out - 0.04), (0.016, 0.9, 0.016), 0.0)
        if q % 4 == 2 and not k:
            s.tube([(x + 0.09 * math.cos(g), 0.6 + 0.09 * math.sin(g), D + out - 0.04) for g in [TAU * j / 10 for j in range(10)]], 0.007, 4, close=True)
    # The day's washing over the rail.
    x = -1.45
    while x < 1.0:
        w = r.uniform(0.35, 0.7)
        h = r.uniform(0.5, 0.95)
        s.of("hung", shade(rgb(r.choice(("#e4e2dc", "#c8584a", "#8aa8b8", "#d8c8a0", "#6a7a9a", "#e4e2dc", "#a8c0a0"))), r.uniform(0.8, 1.0)))
        p = r.uniform(0, 9)
        s.sheet(lambda u, v, x=x, w=w, h=h, p=p: (x + w * u, top + 0.03 - h * v, D + out + 0.02 + 0.03 * math.sin(u * 8 + p) * (0.3 + v)), 6, 8, True, uv=lambda u, v, w=w, h=h: (u * w, v * h), sway=lambda u, v, h=h: 0.7 * h * v ** 1.2)
        x += w + r.uniform(0.05, 0.4)
    return s


def up_brick(k):
    """Unfinished, as half of a growing city is: a concrete frame, thin brick between, one window in."""
    s = Shape("up_brick_%d" % k, "concrete")
    r = random.Random(8200 + k)
    holes = [(-0.8, 0.95, 1.0, 1.35)] if k else [(-0.85, 0.95, 0.95, 1.35), (0.8, 0.95, 0.95, 1.35)]
    body(s, holes, "brick", rgb("#b06a48"), 0.0, "brick")
    s.of("concrete", "#a29c90")
    for sx in (-1, 1):
        s.box((sx * (W / 2 - 0.12), F / 2, D - 0.1), (0.26, F, 0.26), 0.008)
        s.box((sx * (W / 2 - 0.12), F / 2, 0.1), (0.26, F, 0.26), 0.008)
    s.box((0, F - 0.16, D - 0.09), (W, 0.34, 0.25), 0.008)
    for i, (x, y, w, h) in enumerate(holes):
        s.of("concrete", "#aaa498")
        s.box((x, y + h + 0.08, D - 0.05), (w + 0.4, 0.17, 0.14), 0.006)
        if i == 0:
            sash(s, x, y, w, h, r, "#c0bcb0", k == 0)
            s.of("concrete", "#aaa498")
            s.box((x, y - 0.04, D + 0.04), (w + 0.2, 0.07, 0.2), 0.006)
        else:
            # Not lived in yet: open, a sheet hung over it.
            s.of("plaster", "#15120f")
            s.quad((x - w / 2, y, D - 0.19), (x + w / 2, y, D - 0.19), (x + w / 2, y + h, D - 0.19), (x - w / 2, y + h, D - 0.19), (0, 0, 1))
            s.of("cloth", "#8a94a0")
            s.sheet(lambda u, v, x=x, y=y, w=w, h=h: (x - w / 2 + w * 0.8 * u, y + h - h * 0.8 * v, D - 0.12 + 0.03 * math.sin(u * 11)), 8, 5, True, uv=lambda u, v: (u, v), sway=lambda u, v: 0.3 * v)
    if k:
        cooler(s, 0.75, 1.6, r)
    return s


def up_bay(k):
    """A bay of turned wood (mashrabiya, rawshan, shanasheel): lattice below, small panes above, a carved hood."""
    s = Shape("up_bay_%d" % k, "wood")
    r = random.Random(8300 + k)
    body(s, [(0, 0.45, 1.8, 2.15)])
    s.of("plaster", "#1a140e")
    s.quad((-0.9, 0.45, D - 0.19), (0.9, 0.45, D - 0.19), (0.9, 2.6, D - 0.19), (-0.9, 2.6, D - 0.19), (0, 0, 1))
    wood = rgb(("#5e3f26", "#4f7a78", "#6d4a2c")[k])
    w, out, y0, y1 = 2.2, 0.72, 0.3, 2.72
    z = D + out
    s.of("wood", wood)
    s.box((0, y0, D + out / 2), (w + 0.1, 0.12, out + 0.08), 0.01)
    s.box((0, y1, D + out / 2), (w + 0.16, 0.12, out + 0.12), 0.01)
    for q in (-0.8, 0.0, 0.8):
        s.beam((q, y0 - 0.5, D + 0.02), (q, y0 - 0.06, D + out * 0.85), 0.1, 0.13, 0.01)
    for sx in (-1, 0, 1):
        s.box((sx * (w / 2 - 0.045), (y0 + y1) / 2, z - 0.03), (0.09, y1 - y0, 0.09), 0.006)
    for sx in (-1, 1):
        s.box((sx * (w / 2 - 0.045), (y0 + y1) / 2, D + 0.04), (0.09, y1 - y0, 0.09), 0.006)
    # Behind the lattice it is dark.
    s.of("plaster", "#120e0a")
    s.box((0, (y0 + y1) / 2, D + out / 2 - 0.05), (w - 0.12, y1 - y0 - 0.1, out - 0.12), 0.0, skip="yY")
    bands = ((y0 + 0.08, 0.5, 0), (y0 + 0.66, 0.95, 1), (y0 + 1.69, 0.6, 2))
    faces = [(at(0, 0, z - 0.03), w - 0.18), (at(-w / 2 + 0.03, 0, D + out / 2, yaw=-90), out - 0.12), (at(w / 2 - 0.03, 0, D + out / 2, yaw=90), out - 0.12)]
    for turn, run in faces:
        with s.go(turn):
            for y, h, kind in bands:
                s.of("wood", shade(wood, 1.12))
                s.box((0, y - 0.035, 0), (run, 0.07, 0.07), 0.004)
                if kind == 0:
                    n = max(1, round(run / 0.42))
                    for i in range(n):
                        x = -run / 2 + run * (i + 0.5) / n
                        s.of("wood", shade(wood, 0.92))
                        s.box((x, y + h / 2, -0.01), (run / n - 0.03, h - 0.02, 0.03), 0.0)
                        s.of("wood", shade(wood, 1.2))
                        with s.go(at(x, y + h / 2, 0.012, roll=45)):
                            s.box((0, 0, 0), (0.2, 0.2, 0.025), 0.006)
                elif kind == 1:
                    s.of("wood", wood)
                    step = 0.072
                    for i in range(int(run / step)):
                        x = -run / 2 + (i + 0.5) * step
                        s.box((x, y + h / 2, 0), (0.017, h, 0.017), 0.0)
                    for j in range(int(h / step)):
                        yy = y + (j + 0.5) * step
                        s.box((0, yy, 0), (run, 0.013, 0.014), 0.0)
                        for i in range(int(run / step)):
                            if (i + j) % 2 == 0:
                                s.box((-run / 2 + (i + 0.5) * step, yy, 0.002), (0.036, 0.036, 0.03), 0.0)
                else:
                    n = max(1, round(run / 0.36))
                    for i in range(n):
                        x = -run / 2 + run * (i + 0.5) / n
                        s.of("pane" if (i + k) % 3 == 0 else "glass", ("#e8a040", "#3a8a6a", "#b8402a")[(i + k) % 3] if (i + k) % 3 == 0 else "#20282c")
                        s.quad((x - run / n / 2 + 0.02, y, -0.01), (x + run / n / 2 - 0.02, y, -0.01), (x + run / n / 2 - 0.02, y + h, -0.01), (x - run / n / 2 + 0.02, y + h, -0.01), (0, 0, 1))
                        s.of("wood", wood)
                        s.box((x - run / n / 2, y + h / 2, 0), (0.05, h, 0.05), 0.0)
                        s.box((x, y + h * 0.5, 0), (run / n, 0.03, 0.035), 0.0)
    # The hood, its edge cut in points.
    s.of("wood", shade(wood, 1.05))
    with s.go(at(0, y1 + 0.16, D + out / 2 + 0.06, pitch=9)):
        s.box((0, 0, 0), (w + 0.42, 0.05, out + 0.42), 0.006)
        n = 16
        for i in range(n):
            x = -(w + 0.4) / 2 + (w + 0.4) * (i + 0.5) / n
            s.plate([(x - 0.07, 0.0), (x - 0.06, -0.12), (x, -0.2), (x + 0.06, -0.12), (x + 0.07, 0.0)], (out + 0.42) / 2 - 0.02, (out + 0.42) / 2 + 0.005)
    if k == 2:
        cooler(s, -1.35, 0.6, r)
    return s


def up_arch(k):
    """The Levant's and the Maghreb's: two windows, or the three that belong together, under round heads."""
    s = Shape("up_arch_%d" % k, "plaster")
    r = random.Random(8400 + k)
    xs = (-0.82, 0.82) if k == 0 else (-0.74, 0.0, 0.74)
    w = 0.86 if k == 0 else 0.62
    y, h = 0.75 if k == 0 else 0.2, 1.5 if k == 0 else 1.75
    body(s, [])
    col = rgb(("#5a7f8c", "#4f6f5a")[k])
    for i, x in enumerate(xs):
        c = curve(w, h, "round", 14)
        outline = [(x - w / 2, y), (x + w / 2, y)] + [(x + a, y + b) for a, b in reversed(c)]
        s.of("pane" if (i + k) % 3 == 0 else "glass", "#ffcf8a" if (i + k) % 3 == 0 else "#14191c")
        s.plate(outline, D, D + 0.012)
        s.of("paint", col)
        s.box((x, y + h / 2, D + 0.03), (0.05, h, 0.035), 0.0)
        for q in (0.03, h * 0.5, h):
            s.box((x, y + q, D + 0.03), (w, 0.05, 0.035), 0.0)
        for q in (45, 90, 135):
            a = math.radians(q)
            s.beam((x, y + h, D + 0.03), (x - w / 2 * math.cos(a), y + h + w / 2 * math.sin(a), D + 0.03), 0.03, 0.03, 0.0)
        s.of("stone", "#d8cbb0")
        c = curve(w + 0.14, h, "round", 16)
        for a, b in zip(c, c[1:]):
            s.beam((x + a[0], y + a[1], D + 0.05), (x + b[0], y + b[1], D + 0.05), 0.14, 0.12, 0.0)
        for sx in (-1, 1):
            s.box((x + sx * (w / 2 + 0.07), y + h / 2, D + 0.05), (0.13, h, 0.1), 0.006)
        if k == 0:
            s.box((x, y - 0.05, D + 0.08), (w + 0.4, 0.1, 0.2), 0.012)
            leaf(s, x - w / 2 - 0.12, y, w / 2, h, 172, 1, col)
            leaf(s, x + w / 2 + 0.12, y, w / 2, h, r.choice((172, 172, 130)), -1, col)
    if k:
        s.of("marble", "#d0c8b8")
        s.box((0, 0.02, D + 0.42), (2.7, 0.12, 0.9), 0.012)
        s.of("paint", "#2c3432")
        s.box((0, 0.98, D + 0.82), (2.66, 0.04, 0.04), 0.0)
        for q in range(23):
            s.box((-1.31 + 2.62 * q / 22, 0.52, D + 0.82), (0.015, 0.9, 0.015), 0.0)
        for sx in (-1, 1):
            s.box((sx * 1.31, 0.98, D + 0.42), (0.04, 0.04, 0.82), 0.0)
            for q in range(6):
                s.box((sx * 1.31, 0.52, D + 0.08 + q * 0.14), (0.015, 0.9, 0.015), 0.0)
        for x in (-0.9, 0.9):
            s.of("stone", "#c8bca2")
            s.beam((x, -0.4, D + 0.02), (x, -0.05, D + 0.65), 0.16, 0.14, 0.02)
    return s


def up_plain(k):
    """Mud and plaster with little in it: small square windows high up, a band, a row of small triangles."""
    s = Shape("up_plain_%d" % k, "plaster")
    r = random.Random(8500 + k)
    body(s, [])
    for x in ((-1.0, 0.0, 1.0) if k == 0 else (-0.8, 0.8)):
        w, h, y = (0.4, 0.62, 1.55) if k == 0 else (0.66, 1.0, 1.1)
        s.of("plaster", "#1a140e")
        s.box((x, y + h / 2, D), (w, h, 0.02), 0.0)
        s.of("wood", "#5a3e24")
        for sx in (-1, 1):
            s.box((x + sx * (w / 2 + 0.03), y + h / 2, D + 0.02), (0.07, h + 0.12, 0.07), 0.004)
        for q in (-0.03, h + 0.03):
            s.box((x, y + q, D + 0.02), (w + 0.12, 0.07, 0.07), 0.004)
        for i in range(int(w / 0.11)):
            s.box((x - w / 2 + 0.055 + i * 0.11, y + h / 2, D + 0.02), (0.022, h, 0.022), 0.0)
    if k == 0:
        for i in range(8):
            x = -1.5 + i * 0.43
            s.of("plaster", "#1a140e")
            s.plate([(x - 0.1, 2.52), (x + 0.1, 2.52), (x, 2.72)], D - 0.02, D + 0.008)
    else:
        cooler(s, 0.0, 0.6, r)
        s.of("wall", (0.9, 0.9, 0.9), 1.0)
        s.box((0, 2.5, D + 0.02), (W, 0.1, 0.06), 0.01)
    # Water spouts.
    s.of("wood", "#5a4630")
    for x in (-1.2, 1.25):
        s.box((x, 2.86, D + 0.24), (0.12, 0.09, 0.5), 0.006)
    return s


def roof(k):
    """What stands on the last floor: 0 a parapet and a tank, 1 a dish and washing, 2 iron ends of floors to come,
    3 Najd's teeth, 4 a parapet alone."""
    s = Shape("up_roof_%d" % k, "concrete")
    r = random.Random(8600 + k)
    s.of("concrete", "#a49c8c")
    s.box((0, 0.05, D / 2), (W, 0.14, D), 0.01)
    if k == 2:
        s.of("concrete", "#a29c90")
        for sx in (-1, 1):
            for z in (0.12, D - 0.12):
                h = r.uniform(0.4, 1.1)
                s.box((sx * (W / 2 - 0.13), h / 2, z), (0.26, h, 0.26), 0.01)
                s.of("rust", "#6a4a34")
                for ax in (-0.07, 0.07):
                    for az in (-0.07, 0.07):
                        e = r.uniform(0.5, 0.9)
                        s.tube([(sx * (W / 2 - 0.13) + ax, h - 0.02, z + az), (sx * (W / 2 - 0.13) + ax * 1.2 + r.uniform(-0.05, 0.05), h + e, z + az * 1.2)], 0.009, 5)
                s.of("concrete", "#a29c90")
        s.of("brick", "#b06a48")
        s.box((0, 0.35, D - 0.06), (W - 0.5, 0.5, 0.12), 0.0)
        s.box((0.4, 0.3, 1.2), (0.8, 0.42, 0.5), 0.0)
        s.of("sack", "#a8a090")
        s.box((-0.8, 0.22, 1.0), (0.7, 0.2, 0.45), 0.07)
        return s
    if k == 3:
        s.of("wall", (1, 1, 1), 1.0)
        for z, d in ((D - 0.12, 0.24), (0.12, 0.24)):
            s.box((0, 0.4, z), (W, 0.8, d), 0.01)
        for sx in (-1, 1):
            s.box((sx * (W / 2 - 0.12), 0.4, D / 2), (0.24, 0.8, D), 0.01)
        merlons(s, W, 0.78, D - 0.12, 0.6, "stepped", rgb("#e6dfd0"), "wall", 0.22)
        return s
    s.of("wall", (0.95, 0.95, 0.95), 1.0)
    for z in (D - 0.09, 0.09):
        s.box((0, 0.45, z), (W, 0.8, 0.18), 0.01)
        s.box((0, 0.88, z), (W + 0.06, 0.08, 0.26), 0.012)
    for sx in (-1, 1):
        s.box((sx * (W / 2 - 0.09), 0.45, D / 2), (0.18, 0.8, D - 0.3), 0.0)
    if k == 4:
        # (Little on it: what most roofs are.)
        s.of("concrete", "#98917f")
        s.box((0.7, 0.24, 0.8), (0.9, 0.26, 0.5), 0.02)
        s.of("cable", "#2a2826")
        s.tube([(-1.6, 0.16, 0.5), (-0.4, 0.14, 1.6), (0.3, 0.14, 1.0), (1.6, 0.16, 2.0)], 0.02, 5)
    elif k == 0:
        s.of("metal", IRON)
        for ax in (-0.5, 0.5):
            for az in (-0.4, 0.4):
                s.box((-0.7 + ax, 0.55, 1.2 + az), (0.05, 1.0, 0.05), 0.0)
        s.box((-0.7, 1.05, 1.2), (1.2, 0.05, 1.0), 0.0)
        s.of("plastic", "#3a6a9a")
        with s.go(at(-0.7, 1.08, 1.2)):
            s.lathe([(0.0, 0), (0.55, 0), (0.58, 0.04), (0.56, 0.3), (0.6, 0.34), (0.56, 0.38), (0.56, 0.7), (0.6, 0.74), (0.56, 0.78), (0.54, 1.0), (0.4, 1.12), (0.2, 1.16), (0.2, 1.24), (0, 1.24)], 20)
        s.of("cable", "#c8c4b8")
        s.tube([(-0.2, 1.15, 1.2), (0.1, 1.1, 1.2), (0.15, 0.2, 1.3), (0.6, 0.18, 2.4)], 0.02, 6)
    else:
        for x, z, q, yaw in ((0.9, 1.4, 0.55, 20), (-1.0, 0.9, 0.42, -15)):
            s.of("metal", GALV)
            s.pole((x, 0.1, z), (x, 1.25, z), 0.03, 8)
            with s.go(at(x, 1.35, z + 0.08, yaw=yaw, pitch=52)):
                s.of("enamel", "#c8c6be")
                s.lathe([(0.0, 0.0), (q * 0.5, 0.05), (q, 0.2)], 22)
                s.lathe([(q, 0.205), (q * 0.5, 0.056), (0.0, 0.006)], 22)
                s.of("metal", IRON)
                s.beam((0, 0.12, q * 0.9), (0, 0.6, 0.0), 0.02, 0.02, 0.0)
                s.box((0, 0.6, 0), (0.09, 0.14, 0.09), 0.01)
        s.of("sack", "#a09070")
        s.tube([(-1.5, 1.6, 2.2), (0, 1.5, 2.2), (1.5, 1.6, 2.2)], 0.008, 4)
        s.of("metal", GALV)
        for x in (-1.5, 1.5):
            s.pole((x, 0.1, 2.2), (x, 1.7, 2.2), 0.02, 6)
        for i in range(3):
            garment(s, -0.9 + i * 0.85, 1.52, 2.2, r, rgb(r.choice(("#d8d4cc", "#5a6a8a", "#a84a3a", "#c8b088"))), 0.9, 0.42)
    return s


def make():
    return ([up_win(k) for k in range(3)] + [up_balcony(k) for k in range(2)] + [up_brick(k) for k in range(2)] + [up_bay(k) for k in range(3)]
            + [up_arch(k) for k in range(2)] + [up_plain(k) for k in range(2)] + [roof(k) for k in range(5)])
