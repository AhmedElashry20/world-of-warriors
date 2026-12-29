"""The places a district is known by, where its map has only a plain block or nothing at all: a sabil of the
Ottomans, the gate of the old khan, clock towers, a Roman arch, columns and a theatre, a gate of Najd. Their
proportions are the buildings' own; what is written on them is left abstract. landmarks.json says where each
stands, and why there."""

import math
import random

from kit import TAU, Shape, Turn, at, mix, rgb, shade
from market import IRON

CREAM, RED, LIME, HONEY = rgb("#cdbb98"), rgb("#9a5f45"), rgb("#c9bda2"), rgb("#b89a6c")
BRICK, MUD, WHITE = rgb("#a9825a"), rgb("#a67f58"), rgb("#e4ddcf")


# ---- Pieces of masonry

def curve(w, spring, kind="round", n=18):
    """An arch from its left springing to its right one: (x, y)."""
    h = w / 2
    if kind == "round":
        return [(-h * math.cos(math.pi * i / n), spring + h * math.sin(math.pi * i / n)) for i in range(n + 1)]
    # Pointed: two circles, each struck from two thirds across.
    r = w * 0.66
    c = r - h
    top = math.sqrt(r * r - c * c)
    a = math.acos(c / r)
    left = [(c - r * math.cos(a * i / (n // 2)), spring + r * math.sin(a * i / (n // 2))) for i in range(n // 2 + 1)]
    left[-1] = (0.0, spring + top)
    return left + [(-x, y) for x, y in reversed(left[:-1])]


def arched(s, x, y0, w, h, aw, spring, z0, z1, kind="round", back=True):
    """A wall `w` wide and `h` high with an arched way through it, from z0 to z1 (its front)."""
    c = curve(aw, spring, kind)
    side = (w - aw) / 2
    with s.go(at(x, y0, 0)):
        for sx in (-1, 1):
            s.box((sx * (aw / 2 + side / 2), h / 2, (z0 + z1) / 2), (side, h, z1 - z0), 0.0, uv=(x, y0))
        for (ax, ay), (bx, by) in zip(c, c[1:]):
            s.quad((ax, ay, z1), (bx, by, z1), (bx, h, z1), (ax, h, z1), (0, 0, 1), [(ax + x, ay), (bx + x, by), (bx + x, h), (ax + x, h)])
            if back:
                s.quad((ax, ay, z0), (bx, by, z0), (bx, h, z0), (ax, h, z0), (0, 0, -1), [(ax + x, ay), (bx + x, by), (bx + x, h), (ax + x, h)])
            m = math.hypot(bx - ax, by - ay) or 1.0
            n = ((by - ay) / m, -(bx - ax) / m, 0)
            s.quad((ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1), n, [(0, ax), (0, bx), (z1 - z0, bx), (z1 - z0, ax)])
        for sx in (-1, 1):
            s.quad((sx * aw / 2, 0, z0), (sx * aw / 2, 0, z1), (sx * aw / 2, spring, z1), (sx * aw / 2, spring, z0), (-sx, 0, 0), [(z0, 0), (z1, 0), (z1, spring), (z0, spring)])
        s.quad((-w / 2, h, z1), (w / 2, h, z1), (w / 2, h, z0), (-w / 2, h, z0), (0, 1, 0), [(0, 0), (w, 0), (w, 1), (0, 1)])
    return c


def voussoirs(s, x, y0, aw, spring, z, kind="round", deep=0.05, wide=0.42, cols=(CREAM, RED), n=17, stuff="stone"):
    """An arch's own stones, one light, one red."""
    c = curve(aw, spring, kind, 4 * n)
    with s.go(at(x, y0, z)):
        for i in range(n):
            a, b = c[int(4 * i)], c[min(len(c) - 1, int(4 * (i + 1)))]
            mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            run = math.hypot(b[0] - a[0], b[1] - a[1])
            roll = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
            s.of(stuff, shade(cols[i % len(cols)], 0.94 + 0.12 * ((i * 7) % 5) / 5))
            with s.go(at(mx, my, 0, roll=roll)):
                s.box((0, wide / 2, deep / 2), (run * 1.0, wide, deep), 0.012)


def merlons(s, w, y, z, step=0.9, kind="stepped", col=CREAM, stuff="stone", d=0.28):
    n = max(2, int(w / step))
    for i in range(n):
        x = -w / 2 + w * (i + 0.5) / n
        s.of(stuff, shade(col, 0.95 + 0.1 * (i * 5 % 4) / 4))
        k = w / n
        if kind == "stepped":
            for j, q in enumerate((0.82, 0.54, 0.26)):
                s.box((x, y + 0.13 + 0.26 * j, z), (k * q, 0.27, d), 0.01)
        else:
            s.plate([(x + a * k, y + b) for a, b in ((-0.3, 0), (-0.42, 0.3), (-0.2, 0.42), (-0.12, 0.62), (0, 0.85), (0.12, 0.62), (0.2, 0.42), (0.42, 0.3), (0.3, 0))], z - d / 2, z + d / 2)


def script(s, w, y, z, h, r, col, ground=None):
    """A band of writing as it looks from the street: strokes and rises, no words."""
    if ground:
        s.of("stone", ground)
        s.box((0, y, z - 0.012), (w, h, 0.03), 0.0)
    s.of("stone", col)
    x = -w / 2 + 0.1
    while x < w / 2 - 0.15:
        k = r.uniform(0.05, 0.22)
        s.box((x + k / 2, y - h * 0.24, z + 0.014), (k, h * 0.12, 0.022), 0.0)
        if r.random() < 0.55:
            s.box((x + k * r.random(), y + h * 0.02, z + 0.014), (0.022, h * r.uniform(0.4, 0.66), 0.022), 0.0)
        if r.random() < 0.3:
            s.box((x + k / 2, y + h * 0.33, z + 0.014), (0.04, 0.03, 0.02), 0.0)
        x += k + 0.035


def column(s, x, z, h, r, col=LIME, y=0.0, base=True, sides=20):
    """A Roman one: its base, a shaft that swells and narrows, a leafed capital."""
    s.of("stone", col)
    with s.go(at(x, y, z)):
        if base:
            s.box((0, r * 0.25, 0), (r * 2.9, r * 0.5, r * 2.9), 0.03)
            s.lathe([(r * 1.36, r * 0.5), (r * 1.42, r * 0.62), (r * 1.36, r * 0.75), (r * 1.16, r * 0.84), (r * 1.2, r * 0.98), (r * 1.06, r * 1.08)], sides)
        cap = r * 2.3
        n = 6
        s.lathe([(r * (1.02 - 0.16 * (i / n) ** 1.6), r * 1.08 + (h - cap - r * 1.08) * i / n) for i in range(n + 1)], sides)
        s.lathe([(r * 0.95, h - cap), (r * 0.98, h - cap + 0.08), (r * 0.86, h - cap + 0.1), (r * 0.9, h - cap * 0.6), (r * 1.1, h - cap * 0.25), (r * 1.2, h - cap * 0.16)], sides)
        for row, (rr, y0, tall) in enumerate(((r * 0.95, h - cap + 0.1, cap * 0.42), (r * 0.98, h - cap * 0.62, cap * 0.42))):
            for i in range(8):
                a = TAU * (i + 0.5 * row) / 8
                with s.go(at(rr * math.sin(a), y0, rr * math.cos(a), yaw=math.degrees(a), pitch=14)):
                    s.box((0, tall / 2, 0.03), (r * 0.52, tall, 0.06), 0.02)
                    s.box((0, tall * 0.96, 0.1), (r * 0.36, tall * 0.16, 0.14), 0.02)
        s.box((0, h - cap * 0.075, 0), (r * 2.7, cap * 0.15, r * 2.7), 0.03)


def dial(s, y, z, r):
    """A clock's face, its hours and hands (ten past ten)."""
    with s.go(at(0, y, z, pitch=90)):
        s.of("enamel", WHITE)
        s.lathe([(0, 0.02), (r, 0.02), (r, 0.0)], 32)
        s.of("metal", "#4a3a26")
        s.lathe([(r * 0.99, 0.0), (r * 1.12, 0.0), (r * 1.12, 0.07), (r * 1.0, 0.07), (r * 0.98, 0.03)], 32)
    s.of("paint", "#18181a")
    for i in range(12):
        a = TAU * i / 12
        with s.go(at(0, y, z + 0.026, roll=-math.degrees(a))):
            s.box((0, r * 0.82, 0), (r * (0.07 if i % 3 else 0.11), r * 0.2, 0.012), 0.0)
    for a, k, w in ((-58, 0.52, 0.09), (62, 0.78, 0.065)):
        with s.go(at(0, y, z + 0.045, roll=-a)):
            s.box((0, r * k / 2 - 0.05, 0), (r * w, r * k, 0.014), 0.0)


def four(s, f):
    for q in range(4):
        with s.go(at(yaw=90 * q)):
            f(q)


# ---- Cairo

def sabil():
    """The sabil and kuttab of Khusraw Pasha on al-Muizz Street: water behind bronze grilles below, the boys'
    school in its open arches above. Built round the block the map has (its corners about their middle)."""
    s = Shape("mark_sabil", "concrete")
    r = random.Random(7001)
    poly = [(-6.138, 3.76), (-2.808, -3.95), (1.332, -1.31), (5.532, 1.38), (2.072, 8.02)]
    mid = (sum(p[0] for p in poly) / 5, sum(p[1] for p in poly) / 5)
    grow = 0.95
    n = len(poly)
    lines = []
    for i in range(n):
        (ax, az), (bx, bz) = poly[i], poly[(i + 1) % n]
        L = math.hypot(bx - ax, bz - az)
        u = ((bx - ax) / L, (bz - az) / L)
        o = (u[1], -u[0])
        if (ax - mid[0]) * o[0] + (az - mid[1]) * o[1] < 0:
            o = (-o[0], -o[1])
        lines.append(((ax + o[0] * grow, az + o[1] * grow), u, o))

    def cross(p, q):
        (x1, z1), (u1, v1), _ = p
        (x2, z2), (u2, v2), _ = q
        k = ((x2 - x1) * v2 - (z2 - z1) * u2) / (u1 * v2 - v1 * u2)
        return (x1 + u1 * k, z1 + v1 * k)
    out = [cross(lines[i - 1], lines[i]) for i in range(n)]
    G, H = 4.6, 8.4       # the grilles' storey, and the whole
    for i in range(n):
        (ax, az), (bx, bz) = out[i], out[(i + 1) % n]
        o = lines[i][2]
        L = math.hypot(bx - ax, bz - az)
        yaw = math.degrees(math.atan2(o[0], o[1]))
        with s.go(at((ax + bx) / 2, 0, (az + bz) / 2, yaw=yaw)):
            # Courses of cream and red.
            k = max(1, int(L / 3.6))
            bay = L / k
            for j in range(k):
                x = -L / 2 + bay * (j + 0.5)
                w = min(2.0, bay - 1.3)
                for c in range(12):
                    y = G * (c + 0.5) / 12
                    s.of("stone", shade(CREAM if c % 2 else mix(RED, CREAM, 0.25), r.uniform(0.94, 1.06)))
                    for sx in (-1, 1):
                        s.box((x + sx * (w / 2 + bay / 2) / 2, y, -0.17), (bay / 2 - w / 2, G / 12, 0.34), 0.006, uv=(x, y))
                    if y > 3.5 or y < 0.9:
                        s.box((x, y, -0.17), (w, G / 12, 0.34), 0.006, uv=(x, y))
                # The grille: bronze bars, a knot at each crossing; dark inside; a marble sill to drink from.
                s.of("plaster", "#17130f")
                s.quad((x - w / 2, 0.76, -0.3), (x + w / 2, 0.76, -0.3), (x + w / 2, 3.65, -0.3), (x - w / 2, 3.65, -0.3), (0, 0, 1))
                s.of("brass", "#7a6030")
                nx, ny = int(w / 0.17), 17
                for q in range(nx + 1):
                    s.box((x - w / 2 + w * q / nx, 2.2, -0.12), (0.022, 2.9, 0.022), 0.0)
                for q in range(ny + 1):
                    s.box((x, 0.8 + 2.75 * q / ny, -0.12), (w, 0.022, 0.026), 0.0)
                    if q % 2 == 0:
                        for v in range(nx + 1):
                            s.box((x - w / 2 + w * v / nx, 0.8 + 2.75 * q / ny, -0.115), (0.05, 0.05, 0.045), 0.012)
                s.of("marble", "#d8d4ca")
                s.box((x, 0.72, 0.08), (w + 0.5, 0.12, 0.5), 0.025)
                for sx in (-1, 1):
                    s.box((x + sx * (w / 2 + 0.1), 2.2, 0.02), (0.18, 2.9, 0.1), 0.02)
                # Its lintel of joggled stones, black and white.
                for q in range(7):
                    s.of("marble", "#e0dccf" if q % 2 else "#5a5048")
                    s.box((x + (q - 3) * (w + 0.4) / 7, 3.86, 0.03), ((w + 0.4) / 7 - 0.01, 0.42, 0.12), 0.01)
                # The school's arches over it: two, on a marble column.
                s.of("stone", shade(CREAM, 1.02))
                aw = (bay - 0.9) / 2
                for sx in (-1, 1):
                    arched(s, x + sx * (aw / 2 + 0.11), G + 0.25, aw + 0.22, 2.75, aw - 0.06, 1.25, -0.3, 0.0, "pointed", back=False)
                    voussoirs(s, x + sx * (aw / 2 + 0.11), G + 0.25, aw - 0.06, 1.25, 0.0, "pointed", 0.03, 0.2, n=11)
                s.box((x - bay / 2 + 0.115, G + 0.25 + 1.375, -0.15), (0.23, 2.75, 0.3), 0.0)
                s.box((x + bay / 2 - 0.115, G + 0.25 + 1.375, -0.15), (0.23, 2.75, 0.3), 0.0)
                s.of("marble", "#d8d4ca")
                with s.go(at(x, G + 0.25, -0.02)):
                    s.lathe([(0.15, 0), (0.15, 0.1), (0.1, 0.14), (0.095, 1.05), (0.12, 1.08), (0.17, 1.25), (0.17, 1.32)], 14)
                s.of("plaster", "#241c14")
                s.quad((x - bay / 2, G + 0.2, -0.29), (x + bay / 2, G + 0.2, -0.29), (x + bay / 2, H - 0.4, -0.29), (x - bay / 2, H - 0.4, -0.29), (0, 0, 1))
                s.of("wood", "#5a3c22")
                for q in range(int(bay / 0.11)):
                    s.box((x - bay / 2 + 0.06 + q * 0.11, G + 0.62, -0.1), (0.035, 0.7, 0.035), 0.0)
                s.box((x, G + 1.0, -0.1), (bay, 0.07, 0.09), 0.008)
            script(s, L - 0.5, G + 0.02, 0.05, 0.36, r, shade(CREAM, 1.12), rgb("#6d5a44"))
            s.of("stone", shade(CREAM, 0.95))
            s.box((0, G + 0.28, 0.05), (L + 0.1, 0.1, 0.2), 0.02)
            # The eaves: a broad painted wooden hood on brackets.
            s.of("wood", "#6a4426")
            with s.go(at(0, H - 0.42, 0.0, pitch=-14)):
                s.box((0, 0.05, 0.62), (L + 1.1, 0.05, 1.3), 0.01)
                s.box((0, 0.02, 1.26), (L + 1.35, 0.17, 0.05), 0.008)
            m = int(L / 0.55)
            for q in range(m + 1):
                x = -L / 2 + L * q / m
                s.beam((x, H - 0.85, 0.0), (x, H - 0.25, 0.85), 0.06, 0.09, 0.0)
            s.of("stone", CREAM)
            s.box((0, H - 0.2, -0.18), (L, 0.5, 0.34), 0.01)
            merlons(s, L, H + 0.05, -0.16, 0.72, "leaf", shade(CREAM, 1.03), d=0.16)
        s.stop(((ax + bx) / 2 - o[0] * 0.2, H / 2, (az + bz) / 2 - o[1] * 0.2), (L, H, 0.4), yaw)
    s.of("plaster", "#8f7f66")
    c = s.corner((mid[0], H - 0.1, mid[1]), (0, 1, 0), (0, 0))
    ring = [s.corner((x, H - 0.1, z), (0, 1, 0), (x, z)) for x, z in out]
    for i in range(n):
        s.face(c, ring[i], ring[(i + 1) % n])
        s.face(c, ring[(i + 1) % n], ring[i])
    return s


def gate_khan():
    """Bab al-Badistan, the Mamluk gate inside Khan al-Khalili: a deep pointed bay, bands of red and cream, rows of
    small niches stepping out under its arch, its great studded doors thrown open."""
    s = Shape("mark_gate_khan", "concrete")
    r = random.Random(7002)
    W, H, D, A = 8.6, 10.6, 2.3, 3.5
    courses = 26
    for side in (-1, 1):
        for c in range(courses):
            y = H * (c + 0.5) / courses
            s.of("stone", shade(CREAM if c % 2 else mix(RED, CREAM, 0.2), r.uniform(0.93, 1.06)))
            s.box((side * (A / 2 + (W - A) / 4), y, 0), ((W - A) / 2, H / courses, D), 0.01, uv=(side, y))
    s.of("stone", CREAM)
    # The great bay over the way.
    top = curve(A, 6.2, "pointed", 20)
    for z, w in ((D / 2 - 0.12, 1), (-D / 2 + 0.12, -1)):
        for (ax, ay), (bx, by) in zip(top, top[1:]):
            s.quad((ax, ay, z), (bx, by, z), (bx, H, z), (ax, H, z), (0, 0, w), [(ax, ay), (bx, by), (bx, H), (ax, H)])
    for z in (D / 2, -D / 2):
        with s.go(at(yaw=0 if z > 0 else 180)):
            voussoirs(s, 0, 0, A, 6.2, D / 2 - 0.12, "pointed", 0.16, 0.5, (CREAM, RED), 19)
    # The way itself: a lower arch, and the wall over it with a window of turned wood.
    s.of("stone", shade(CREAM, 0.97))
    arched(s, 0, 0, A, 5.0, 2.95, 2.9, -0.35, 0.35, "pointed")
    for z in (0.35, -0.35):
        with s.go(at(yaw=0 if z > 0 else 180)):
            voussoirs(s, 0, 0, 2.95, 2.9, 0.35, "pointed", 0.05, 0.34, (WHITE, RED), 15)
            s.of("wood", "#4a3018")
            for i in range(9):
                s.box((-0.56 + i * 0.14, 5.75, 0.3), (0.04, 1.1, 0.05), 0.0)
            for i in range(8):
                s.box((0, 5.25 + i * 0.14, 0.31), (1.2, 0.04, 0.05), 0.0)
            # Rows of small niches, each row further out, up into the point.
            for row in range(5):
                n = 9 - row
                y = 6.55 + row * 0.42
                wide = A * (1 - 0.13 * row) - 0.1
                for i in range(n):
                    x = -wide / 2 + wide * (i + 0.5) / n
                    s.of("stone", shade(CREAM, 0.9 + 0.16 * ((i + row) % 2)))
                    with s.go(at(x, y, 0.3 + row * 0.13)):
                        s.box((0, 0.12, 0.05), (wide / n * 0.96, 0.24, 0.16), 0.03)
                        s.box((0, -0.06, 0.02), (wide / n * 0.5, 0.18, 0.1), 0.03)
            script(s, A - 0.2, 5.02 + 0.0, 0.4, 0.34, r, shade(CREAM, 1.12), rgb("#5a4630"))
            script(s, W - 0.3, 9.3, D / 2 + 0.02, 0.62, r, shade(CREAM, 1.15), rgb("#6d5640"))
            # Tall flat niches on either side, benches at its foot.
            for sx in (-1, 1):
                x = sx * (A / 2 + (W - A) / 4)
                s.of("stone", shade(CREAM, 0.72))
                s.box((x, 5.6, D / 2 + 0.004), (1.2, 4.6, 0.02), 0.0)
                s.of("wood", "#4a3018")
                for q in (4.4, 6.6):
                    s.box((x, q, D / 2 + 0.03), (0.8, 1.1, 0.05), 0.01)
                    s.of("stone", CREAM)
                    s.box((x, q + 0.72, D / 2 + 0.04), (1.1, 0.24, 0.1), 0.02)
                    s.of("wood", "#4a3018")
                s.of("stone", shade(CREAM, 0.95))
                for q in (-0.66, 0.66):
                    s.box((x + q, 5.6, D / 2 + 0.03), (0.12, 4.7, 0.08), 0.01)
                s.box((x, 0.32, D / 2 + 0.32), ((W - A) / 2 - 0.2, 0.64, 0.66), 0.03)
            s.of("stone", shade(CREAM, 0.95))
            s.box((0, 9.72, D / 2 + 0.05), (W + 0.12, 0.16, 0.22), 0.02)
            s.box((0, 8.88, D / 2 + 0.03), (W + 0.06, 0.1, 0.16), 0.02)
    s.of("stone", CREAM)
    s.box((0, H + 0.02, 0), (W, 0.12, D), 0.01)
    for z in (D / 2 - 0.16, -D / 2 + 0.16):
        merlons(s, W, H + 0.08, z, 0.8, "leaf", shade(CREAM, 1.04), d=0.24)
    # The doors, back against the sides of the way: iron plates and studs.
    for sx in (-1, 1):
        s.of("wood", "#3d2817")
        s.box((sx * (A / 2 - 0.09), 1.95, -0.98), (0.1, 3.9, 1.35), 0.01)
        s.of("metal", "#4a4640")
        for j in range(9):
            s.box((sx * (A / 2 - 0.15), 0.3 + j * 0.42, -0.98), (0.02, 0.09, 1.33), 0.0)
            for k in range(6):
                s.box((sx * (A / 2 - 0.165), 0.3 + j * 0.42, -1.55 + k * 0.23), (0.03, 0.05, 0.05), 0.012)
        s.stop((sx * (A / 2 + (W - A) / 4), H / 2, 0), ((W - A) / 2, H, D))
        s.stop((sx * (A / 2 + (W - A) / 4), 0.32, 0), ((W - A) / 2 - 0.2, 0.64, D + 1.3))
        # (Under the lower arch the way narrows to its jambs.)
        s.stop((sx * (A / 2 - 0.14), 1.6, 0), (0.28, 3.2, 0.7))
    s.stop((0, 7.7, 0), (A, 5.6, D - 0.2))
    s.bulb((0, 3.6, 0.9), (1.0, 0.7, 0.4))
    return s


# ---- Najd

def gate_najd():
    """A town gate of Najd, as al-Thumairi's was: mud walls that lean in, two round towers, rows of small triangles
    for light and air, white teeth along the top, a studded palm-wood door standing open."""
    s = Shape("mark_gate_najd", "plaster")
    r = random.Random(7003)
    H, A = 6.4, 3.4
    for sx in (-1, 1):
        s.of("wall", shade(MUD, r.uniform(0.96, 1.04)))
        with s.go(at(sx * 4.3, 0, 0)):
            s.lathe([(1.95, 0.0), (1.88, 0.8), (1.62, 5.0), (1.5, 7.9), (1.34, 7.9), (1.34, 7.2), (0, 7.2)], 28)
            s.of("wall", shade(MUD, 0.86))
            for y in (2.6, 5.6):
                s.lathe([(1.9 - y * 0.055, y), (1.95 - y * 0.055, y + 0.06), (1.9 - y * 0.055, y + 0.13)], 28)
            for k in range(14):
                a = TAU * k / 14
                with s.go(at(1.42 * math.sin(a), 7.88, 1.42 * math.cos(a), yaw=math.degrees(a))):
                    s.of("wall", WHITE)
                    for j, q in enumerate((0.44, 0.28, 0.13)):
                        s.box((0, 0.1 + j * 0.2, 0), (q, 0.21, 0.2), 0.02)
                if k % 2 == 0:
                    with s.go(at(1.63 * math.sin(a), 6.5, 1.63 * math.cos(a), yaw=math.degrees(a), pitch=-3)):
                        s.of("plaster", "#241a12")
                        s.plate([(-0.16, 0), (0.16, 0), (0, 0.3)], -0.05, 0.015)
        s.stop((sx * 4.3, 3.6, 0), (3.1, 7.2, 3.1))
        s.stop((sx * 2.25, H / 2, 0), (1.1, H, 1.5))
    s.of("wall", MUD)
    arch = 3.5
    for sx in (-1, 1):
        s.box((sx * 2.35, H / 2, 0), (1.3, H, 1.5), 0.03)
    s.box((0, (H + arch) / 2, 0), (A, H - arch, 1.5), 0.02)
    # Its lintel: three palm trunks.
    for z in (-0.5, 0.0, 0.5):
        s.of("bark", "#6a5238")
        s.pole((-2.2, arch - 0.1, z), (2.2, arch - 0.06, z), 0.15, 10)
    for zz in (1, -1):
        with s.go(at(yaw=0 if zz > 0 else 180)):
            s.of("plaster", "#241a12")
            for row in range(2):
                for i in range(7 - row):
                    x = (i - (6 - row) / 2) * 0.46
                    s.plate([(x - 0.13, 4.5 + row * 0.42), (x + 0.13, 4.5 + row * 0.42), (x, 4.76 + row * 0.42)], 0.70, 0.765)
            s.of("wall", WHITE)
            s.box((0, 5.55, 0.76), (5.4, 0.1, 0.05), 0.01)
            s.box((0, 4.28, 0.76), (5.4, 0.07, 0.05), 0.01)
    for z in (0.55, -0.55):
        merlons(s, 5.6, H, z, 0.62, "stepped", WHITE, "wall", 0.24)
    for sx in (-1, 1):
        s.of("wood", "#5a3e24")
        with s.go(at(sx * (A / 2 - 0.05), 0, -0.6, yaw=sx * 78)):
            s.box((0, 1.65, -0.0), (0.0 + 1.6, 3.2, 0.09), 0.01)
            for y in (0.5, 1.65, 2.8):
                s.of("wood", "#4a3018")
                s.box((0, y, 0.07), (1.6, 0.16, 0.06), 0.01)
                s.of("metal", IRON)
                for k in range(7):
                    s.box((-0.66 + k * 0.22, y, 0.11), (0.05, 0.05, 0.04), 0.012)
                s.of("wood", "#5a3e24")
    s.stop((0, (H + arch) / 2, 0), (A, H - arch, 1.5))
    return s


# ---- Clock towers

def clock_star():
    """The clock tower of Nejmeh Square in Beirut: honey stone, four faces, on its steps in the middle of the star."""
    s = Shape("mark_clock_star", "concrete")
    s.of("stone", shade(HONEY, 0.95))
    for i, k in enumerate((6.4, 5.6, 4.9)):
        s.box((0, 0.09 + 0.18 * i, 0), (k, 0.18, k), 0.02)
        s.stop((0, 0.09 + 0.18 * i, 0), (k, 0.18, k))
    y0 = 0.54

    def base(q):
        s.of("stone", HONEY)
        arched(s, 0, y0, 3.9, 4.4, 1.5, 2.1, 1.55, 1.95, "round", back=False)
        voussoirs(s, 0, y0, 1.5, 2.1, 1.95, "round", 0.05, 0.3, (HONEY, shade(HONEY, 1.18)), 11)
        s.of("wood", "#4a3320")
        s.box((0, y0 + 1.45, 1.6), (1.6, 2.9, 0.08), 0.01)
        s.of("stone", shade(HONEY, 1.08))
        for sx in (-1, 1):
            s.box((sx * 1.72, y0 + 2.2, 1.98), (0.4, 4.4, 0.14), 0.02)
        s.box((0, y0 + 4.5, 1.86), (4.35, 0.26, 0.55), 0.04)
        s.box((0, y0 + 0.2, 1.92), (4.1, 0.4, 0.3), 0.03)
        # The shaft: a tall sunk panel, a slit, quoins.
        s.of("stone", HONEY)
        s.box((0, y0 + 9.0, 1.3), (3.0, 8.8, 0.3), 0.0, uv=(q, 0))
        s.of("stone", shade(HONEY, 1.1))
        for sx in (-1, 1):
            for k in range(15):
                s.box((sx * (1.36 - 0.06 * (k % 2)), y0 + 4.9 + k * 0.56, 1.4), (0.38 + 0.12 * (k % 2), 0.5, 0.2), 0.02)
        s.of("plaster", "#1c1712")
        for y in (6.8, 9.6):
            s.box((0, y0 + y, 1.452), (0.34, 1.4, 0.02), 0.0)
            s.of("stone", shade(HONEY, 1.14))
            s.box((0, y0 + y - 0.8, 1.5), (0.7, 0.14, 0.16), 0.02)
            s.plate([(-0.4, y0 + y + 0.72), (0.4, y0 + y + 0.72), (0.4, y0 + y + 0.88), (0, y0 + y + 1.12), (-0.4, y0 + y + 0.88)], 1.44, 1.56)
            s.of("plaster", "#1c1712")
        dial(s, y0 + 12.1, 1.46, 0.98)
        s.of("stone", shade(HONEY, 1.08))
        s.box((0, y0 + 13.5, 1.45), (3.7, 0.3, 0.62), 0.05)
        s.box((0, y0 + 13.78, 1.55), (4.0, 0.22, 0.75), 0.04)
        for i in range(8):
            s.box((-1.6 + i * 0.457, y0 + 13.24, 1.62), (0.18, 0.26, 0.26), 0.02)
        # The bell's stage.
        s.of("stone", HONEY)
        arched(s, 0, y0 + 13.9, 2.7, 3.3, 1.2, 1.7, 0.95, 1.35, "round")
        voussoirs(s, 0, y0 + 13.9, 1.2, 1.7, 1.35, "round", 0.04, 0.24, (HONEY, shade(HONEY, 1.18)), 9)
        s.of("stone", shade(HONEY, 1.08))
        s.box((0, y0 + 17.3, 1.25), (3.1, 0.26, 0.5), 0.04)
    four(s, base)
    s.of("tin", "#6f7f78")
    s.lathe([(2.0, y0 + 17.42), (1.65, y0 + 18.1), (1.1, y0 + 18.8), (0.5, y0 + 19.5), (0.16, y0 + 20.0), (0.1, y0 + 20.5), (0.16, y0 + 20.62), (0, y0 + 21.3)], 8, 20)
    s.of("brass", "#8a6a34")
    with s.go(at(0, y0 + 15.0, 0)):
        s.lathe([(0.5, 0), (0.42, 0.12), (0.34, 0.5), (0.2, 0.68), (0, 0.72)], 18)
    s.stop((0, 3, 0), (3.95, 6, 3.95)).stop((0, 12, 0), (3.0, 12, 3.0))
    s.bulb((0, 4.2, 2.6), (1.0, 0.78, 0.5))
    return s


def clock_qishla():
    """The clock tower in the yard of Baghdad's Qishla: yellow brick, narrowing as it goes up, an iron crown."""
    s = Shape("mark_clock_qishla", "concrete")
    H = 17.0
    k = lambda y: 2.35 - 0.62 * y / H        # half its side at a height  # noqa: E731

    def side(q):
        n = 34
        for i in range(n):
            y0, y1 = H * i / n, H * (i + 1) / n
            s.of("brick", shade(BRICK, 0.96 + 0.08 * ((i * 3) % 4) / 4))
            a, b = k(y0), k(y1)
            s.quad((-a, y0, a), (a, y0, a), (b, y1, b), (-b, y1, b), (0, 0.035, 1), [(-a, y0), (a, y0), (b, y1), (-b, y1)])
        for y, t in ((1.0, 0.3), (5.2, 0.24), (9.4, 0.24), (13.0, 0.3), (16.8, 0.4)):
            s.of("brick", shade(BRICK, 0.8))
            s.box((0, y, k(y) - 0.02), (2 * k(y) + 0.24, t, 0.26), 0.03)
        for y, w, h in ((1.4, 1.5, 2.6), (5.6, 1.3, 2.6), (9.8, 1.1, 2.2)):
            z = k(y + h / 2)
            s.of("brick", shade(BRICK, 0.62))
            c = curve(w, h * 0.62, "pointed", 12)
            s.plate([(-w / 2, y), (w / 2, y)] + [(x, y + v) for x, v in reversed(c)], z - 0.3, z + 0.05)
            s.of("brick", shade(BRICK, 1.12))
            c = curve(w + 0.1, h * 0.62, "pointed", 16)
            for a, b in zip(c, c[1:]):
                s.beam((a[0], y + a[1], z + 0.05), (b[0], y + b[1], z + 0.05), 0.16, 0.16, 0.0)
        s.of("plaster", "#17120e")
        for y in (6.4, 10.4):
            s.box((0, y + 0.3, k(y) + 0.045), (0.36, 1.0, 0.03), 0.0)
        with s.go(at(0, 0, 0, pitch=2.0)):
            dial(s, 14.9, k(14.9) + 0.52, 0.95)
        s.of("brick", shade(BRICK, 0.8))
        for i in range(9):
            s.box((-1.6 + i * 0.4, 16.45, k(16.4) + 0.08), (0.18, 0.4, 0.22), 0.02)
    four(s, side)
    s.of("concrete", "#9a8a70")
    s.box((0, H + 0.05, 0), (4.2, 0.18, 4.2), 0.02)
    s.of("metal", "#3a3c3a")
    for sx in (-1, 1):
        for sz in (-1, 1):
            s.beam((sx * 1.4, H + 0.1, sz * 1.4), (sx * 0.95, H + 3.4, sz * 0.95), 0.09, 0.09, 0.0)
    for y, q in ((H + 1.2, 1.25), (H + 2.3, 1.1), (H + 3.4, 0.95)):
        for a in range(4):
            with s.go(at(yaw=90 * a)):
                s.beam((-q, y, q), (q, y, q), 0.06, 0.06, 0.0)
                if y < H + 3:
                    s.beam((-q, y, q), (q * 0.88, y + 1.1, q * 0.88), 0.035, 0.035, 0.0)
    s.lathe([(1.35, H + 3.4), (1.0, H + 3.9), (0.4, H + 4.5), (0.05, H + 5.2), (0.03, H + 6.4), (0, H + 6.42)], 8, 20)
    s.of("brass", "#7a6030")
    with s.go(at(0, H + 1.7, 0)):
        s.lathe([(0.52, 0), (0.44, 0.12), (0.36, 0.55), (0.2, 0.75), (0, 0.8)], 18)
    s.stop((0, 4.2, 0), (4.5, 8.4, 4.5)).stop((0, 12.6, 0), (3.8, 8.6, 3.8))
    return s


# ---- Rome

def arch_marcus():
    """The arch of Marcus Aurelius in Tripoli, by the harbour: four faces of weathered marble, each with its great
    arch; walled up, as it stood for centuries (the map's block is inside it)."""
    s = Shape("mark_arch_marcus", "concrete")
    r = random.Random(7005)
    H = 9.4
    for q, (w, half) in enumerate(((11.6, 6.75), (13.4, 5.85), (11.6, 6.75), (13.4, 5.85))):
        with s.go(at(yaw=90 * q)):
            z = half
            s.of("stone", LIME)
            A = 5.0 if q % 2 else 4.4
            arched(s, 0, 0.5, w, 7.0, A, 3.55, z - 0.75, z, "round", back=False)
            voussoirs(s, 0, 0.5, A, 3.55, z, "round", 0.09, 0.62, (LIME, shade(LIME, 0.9), shade(LIME, 1.08)), 15)
            # Walled up: rough coursed stone, a small iron-bound door.
            s.of("stone", shade(LIME, 0.72))
            for j in range(15):
                y = 0.5 + 0.42 * (j + 0.5)
                m = r.randint(5, 8)
                for i in range(m):
                    bw = A / m
                    s.of("stone", shade(mix(LIME, HONEY, r.random()), r.uniform(0.6, 0.82)))
                    s.box((-A / 2 + bw * (i + 0.5), y, z - 0.72 + r.uniform(-0.03, 0.05)), (bw - 0.02, 0.4, 0.3), 0.03)
            s.of("wood", "#4a3522")
            s.box((0, 1.6, z - 0.5), (1.5, 2.2, 0.1), 0.01)
            s.of("metal", IRON)
            for y in (0.9, 1.6, 2.3):
                s.box((0, y, z - 0.44), (1.5, 0.09, 0.03), 0.0)
            # A stepped base, paired pilasters, the entablature.
            s.of("stone", shade(LIME, 0.93))
            s.box((0, 0.25, z + 0.1), (w + 0.5, 0.5, 0.6), 0.03)
            for sx in (-1, 1):
                x = sx * (w / 2 - (w - A) / 4 + 0.1)
                s.of("stone", shade(LIME, 1.05))
                s.box((x, 4.0, z + 0.1), (0.72, 6.0, 0.26), 0.03)
                s.box((x, 0.85, z + 0.14), (0.95, 0.5, 0.4), 0.04)
                for j in range(3):
                    s.box((x, 6.75 + j * 0.2, z + 0.12 + j * 0.05), (0.74 + j * 0.12, 0.19, 0.3 + j * 0.06), 0.03)
                # Carved figures worn to shapes, one over another.
                x = sx * (A / 2 + 0.75)
                for j in range(4):
                    with s.go(at(x + r.uniform(-0.04, 0.04), 2.0 + j * 1.05, z + 0.03)):
                        s.of("stone", shade(LIME, 0.86))
                        s.ball((0, 0.62, 0.03), 0.11, 8, 5)
                        s.box((0, 0.3, 0.03), (0.3, 0.5, 0.12), 0.05)
                        s.box((0.1, 0.05, 0.03), (0.12, 0.4, 0.1), 0.04)
                        s.box((-0.12, 0.05, 0.03), (0.12, 0.4, 0.1), 0.04)
            s.of("stone", LIME)
            s.box((0, 7.75, z - 0.2), (w + 0.2, 0.55, 0.7), 0.03)
            script(s, w - 1.0, 7.75, z + 0.16, 0.36, r, shade(LIME, 0.8))
            s.of("stone", shade(LIME, 1.03))
            s.box((0, 8.2, z - 0.1), (w + 0.7, 0.32, 1.1), 0.05)
            for i in range(int(w / 0.5)):
                s.box((-w / 2 + 0.25 + i * 0.5, 8.0, z + 0.3), (0.2, 0.18, 0.26), 0.02)
            # What time left of its top.
            for i in range(int(w / 1.1)):
                h = r.choice((0.0, 0.35, 0.6, 0.9))
                if h:
                    s.of("stone", shade(LIME, r.uniform(0.8, 1.0)))
                    s.box((-w / 2 + 0.55 + i * 1.1, 8.36 + h / 2, z - 0.35), (1.06, h, 0.75), 0.05)
            s.stop((0, H / 2, z - 0.4), (w + 0.3, H, 0.9))
    s.of("stone", shade(LIME, 0.85))
    s.lathe([(6.2, 8.3), (5.2, 9.2), (3.4, 10.0), (0, 10.4)], 8, 20)
    return s


def jupiter():
    """What stands of the western gate of Jupiter's temple, where the Hamidiyah souq ends: four great columns,
    half a pediment and its arch, over the way."""
    s = Shape("mark_jupiter", "concrete")
    r = random.Random(7006)
    H = 11.6
    for x in (-5.5, -3.0, 3.0, 5.5):
        s.of("stone", shade(HONEY, 0.9))
        s.box((x, 0.5, 0), (1.9, 1.0, 1.9), 0.05)
        column(s, x, 0, H - 1.0, 0.58, shade(HONEY, r.uniform(0.98, 1.1)), 1.0)
        s.stop((x, 0.5, 0), (1.9, 1.0, 1.9)).stop((x, 6.2, 0), (1.15, 10.4, 1.15))
    for x0, x1 in ((-6.4, -2.3), (2.3, 6.4)):
        for j, (h, d) in enumerate(((0.62, 1.3), (0.5, 1.2), (0.36, 1.75))):
            y = H + (0.31, 0.87, 1.3)[j]
            s.of("stone", shade(HONEY, 1.0 + 0.05 * j))
            s.box(((x0 + x1) / 2, y, 0), (x1 - x0 + 0.24 * j, h, d), 0.05)
        for i in range(int((x1 - x0) / 0.4)):
            for z in (0.72, -0.72):
                s.box((x0 + 0.2 + i * 0.4, H + 1.08, z), (0.17, 0.15, 0.2), 0.02)
        s.stop(((x0 + x1) / 2, H + 0.75, 0), (x1 - x0, 1.5, 1.3))
    # The arch springs from the inner columns; its right shoulder has gone.
    c = curve(4.7, H + 1.45, "round", 26)
    for i, (a, b) in enumerate(zip(c, c[1:])):
        if i > 18:
            break
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        with s.go(at(mx, my, 0, roll=math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])))):
            s.of("stone", shade(HONEY, r.uniform(0.9, 1.1)))
            s.box((0, 0.42, 0), (math.hypot(b[0] - a[0], b[1] - a[1]) * 1.02, 0.84, 1.15), 0.03)
    # The pediment's slope over the left.
    for i in range(9):
        x = -6.6 + i * 0.62
        y = H + 1.5 + (x + 6.6) * 0.62
        s.of("stone", shade(HONEY, r.uniform(0.88, 1.08)))
        with s.go(at(x, y, 0, roll=31.8)):
            s.box((0, 0.24, 0), (0.7, 0.5, 1.6), 0.04)
        if x < -2.6:
            s.box((x, (H + 1.5 + y) / 2, 0), (0.62, max(0.05, y - H - 1.5), 0.9), 0.02)
    return s


def theatre():
    """Philadelphia's theatre in Amman: three flights of seats cut into the hill, the stage's wall with its doors.
    Looks along +z; its orchestra is its middle."""
    s = Shape("mark_theatre", "concrete")
    r = random.Random(7007)
    rows, depth, rise = 33, 0.78, 0.44
    radii, y, q = [], 0.9, 7.2
    for i in range(rows):
        if i in (13, 24):
            q += 1.5
            y += 1.1
        radii.append((q, y))
        q += depth
        y += rise
    span = math.radians(186)
    seg = 60
    ang = lambda i: math.pi - span / 2 + span * i / seg     # from the back round  # noqa: E731
    pt = lambda rr, a, yy: (rr * math.sin(a), yy, rr * math.cos(a))  # noqa: E731
    stairs = {3, 13, 23, 33, 43, 53}
    last = (6.4, 0.0)
    for k, (rad, top) in enumerate(radii + [(q, y)]):
        prev = radii[k - 1][1] if k else 0.0
        for i in range(seg):
            a, b = ang(i), ang(i + 1)
            m = (a + b) / 2
            worn = shade(mix(LIME, HONEY, 0.35 + 0.3 * r.random()), r.uniform(0.86, 1.04))
            s.of("stone", worn)
            low = prev
            s.quad(pt(rad, a, low), pt(rad, b, low), pt(rad, b, top), pt(rad, a, top), (-math.sin(m), 0, -math.cos(m)), [(a * rad, low), (b * rad, low), (b * rad, top), (a * rad, top)])
            nxt = radii[k + 1][0] if k + 1 < len(radii) else rad + (1.6 if k >= len(radii) else depth)
            s.quad(pt(rad, a, top), pt(rad, b, top), pt(nxt, b, top), pt(nxt, a, top), (0, 1, 0), [(a * rad, 0), (b * rad, 0), (b * nxt, nxt - rad), (a * nxt, nxt - rad)])
            if i in stairs and k < len(radii):
                # Two steps to a seat.
                s.of("stone", shade(LIME, 0.8))
                for h, d in ((0.33, 0.52), (0.66, 0.26)):
                    s.quad(pt(rad - d, a + 0.004, low + (top - low) * h), pt(rad - d, b - 0.004, low + (top - low) * h), pt(rad, b - 0.004, low + (top - low) * h), pt(rad, a + 0.004, low + (top - low) * h), (0, 1, 0))
                    s.quad(pt(rad - d, a + 0.004, low), pt(rad - d, b - 0.004, low), pt(rad - d, b - 0.004, low + (top - low) * h), pt(rad - d, a + 0.004, low + (top - low) * h), (-math.sin(m), 0, -math.cos(m)))
        cuts = 14
        if k < len(radii):
            for i in range(cuts):
                m = math.pi - span / 2 + span * (i + 0.5) / cuts
                nxt = radii[k + 1][0] if k + 1 < len(radii) else rad + depth
                mid = (rad + nxt) / 2
                s.stop((mid * math.sin(m), top / 2, mid * math.cos(m)), (2 * nxt * math.sin(span / cuts / 2) + 0.05, top, nxt - rad), math.degrees(m))
    # The hill behind it, and the two ends of the seats.
    R, Y = q + 1.6, y

    def hill(u, v):
        a = math.pi - span / 2 - 0.12 + (span + 0.24) * u
        f = v * v * (3 - 2 * v)
        rr = R + v * 7.5 + 0.7 * math.sin(a * 9 + v * 4)
        return (rr * math.sin(a), Y * (1 - f) + 0.35 * math.sin(a * 23 + v * 9) * v * (1 - v) * 4 - 0.15 * v, rr * math.cos(a))
    s.of("mud", "#a08a68")
    s.sheet(hill, 60, 10, True, uv=lambda u, v: (u * 110, v * 17))
    for e in (0, seg):
        a = ang(e)
        n = (math.cos(a), 0, -math.sin(a)) if e else (-math.cos(a), 0, math.sin(a))
        s.of("stone", shade(HONEY, 0.95))
        for k, (rad, top) in enumerate(radii):
            nxt = radii[k + 1][0] if k + 1 < len(radii) else R
            s.quad(pt(rad, a, 0), pt(nxt, a, 0), pt(nxt, a, top + 0.35), pt(rad, a, top + 0.35), n, [(rad, 0), (nxt, 0), (nxt, top), (rad, top)])
            s.box((rad * math.sin(a) + depth / 2 * math.sin(a), top + 0.2, (rad + depth / 2) * math.cos(a)), (depth * 1.1, 0.4, 0.5), 0.02)
    s.of("concrete", "#b0a488")
    s.lathe([(7.2, 0.03), (0, 0.03)], 40)
    # The stage and the wall behind it: three doors, columns between, broken along the top.
    s.of("stone", shade(LIME, 0.9))
    s.box((0, 0.62, 11.2), (30, 1.24, 5.4), 0.04)
    s.stop((0, 0.62, 11.2), (30, 1.24, 5.4))
    s.stop((-8.0, 0.31, 8.2), (2.0, 0.62, 0.7)).stop((8.0, 0.31, 8.2), (2.0, 0.62, 0.7))
    for x in (-8.0, 8.0):
        s.box((x, 0.31, 8.2), (2.0, 0.62, 0.7), 0.03)
    for i in range(22):
        x = -14.3 + i * 1.36
        if min(abs(x - d) for d in (-8.2, 0.0, 8.2)) < 1.25:
            s.of("stone", LIME)
            s.box((x, 5.2, 14.4), (1.37, 0.7, 1.1), 0.04)
            continue
        h = 4.6 + 1.5 * math.sin(i * 1.7) * math.sin(i * 0.6) + r.uniform(-0.3, 0.3)
        for j in range(int(h / 0.52)):
            s.of("stone", shade(mix(LIME, HONEY, r.random() * 0.6), r.uniform(0.86, 1.05)))
            s.box((x + 0.3 * (j % 2) - 0.15, 0.26 + j * 0.52, 14.4), (1.34, 0.51, 1.1 + r.uniform(-0.04, 0.04)), 0.03)
    for x0, x1 in ((-15, -9.4), (-7.0, -1.2), (1.2, 7.0), (9.4, 15)):
        s.stop(((x0 + x1) / 2, 2.4, 14.4), (x1 - x0, 4.8, 1.1))
    for x in (-11.8, -5.6, -3.0, 3.0, 5.6, 11.8):
        h = r.choice((5.4, 5.4, 3.1, 4.2)) if abs(x) > 3.1 else 5.4
        if h > 5:
            column(s, x, 13.1, 5.4, 0.3, LIME, 1.24, sides=16)
        else:
            s.of("stone", shade(LIME, 0.95))
            with s.go(at(x, 1.24, 13.1)):
                s.lathe([(0.42, 0), (0.42, 0.2), (0.3, 0.3), (0.29, h * 0.6), (0.26, h * 0.62), (0, h * 0.58)], 16)
        s.stop((x, 2.8, 13.1), (0.6, 3.2, 0.6))
    s.of("stone", shade(LIME, 1.04))
    s.box((0, 1.24 + 5.65, 13.1), (6.9, 0.5, 0.8), 0.04)
    return s


def make():
    return [sabil(), gate_khan(), gate_najd(), clock_star(), clock_qishla(), arch_marcus(), jupiter(), theatre()]
