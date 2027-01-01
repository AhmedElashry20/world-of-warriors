"""Makes the combat operation's transport and the desert strip it leaves from, as glTF under
unreal/Import/Op (Tools/import_plane.py brings them into the project).

The repository's transport (assets/vehicles/transport_plane, Dave Love, CC BY 4.0: docs/ASSETS.md) gave
the measures: its lengths, its lines along the body, where the wings, engines and wheels are. Its own
surface is coarse close by, so the shape is lofted anew through those stations here, with the parts a
player walks into or stands beside built whole: the hold with its ribs, quilts, web seats, rollers,
cables and lamps, the ramp, the cargo door. No mark of any air force is on it.

    python3 unreal/Tools/make_plane.py          (plain Python, no packages; about a minute)

The frame is the hold's (Wow::Drop::Hold in Rules/WowDrop.h: metres; x right, y up, z to the tail, the
origin on the hold's floor under the wing). A corner's colour says what the paint is like there:
red dirt, green soot, blue a painted band, alpha the light that reaches it."""

import math
import os
import random

from op_mesh import Mesh, add, along, lerp, noise, smooth, sub, turned, unit

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Import", "Op")
PI = math.pi

# The hold's numbers (Rules/WowDrop.h).
FRONT, HINGE, RAMP, HALF, TALL, SILL, SHUT = -6.4, 5.4, 3.4, 1.55, 2.6, 1.12, 0.44
SEAT_X, SEAT_FIRST, SEAT_GAP, SEATS = 1.32, -5.7, 0.66, 15
HUBS = ((-4.95, 3.45, -4.65), (4.95, 3.45, -4.65), (-10.0, 3.72, -4.35), (10.0, 3.72, -4.35))
# Where the squad gets ready: the hall behind the plane (Rules/WowDrop.h: HallFront, HallBack, HallHalf, DoorHalf).
HALL_FRONT, HALL_BACK, HALL_HALF, DOOR_HALF, DOOR_TALL = 27.0, 40.0, 4.6, 1.4, 2.55
SKIN_END = (11.5, 2.62)          # (z, y) where the cargo door's far end hangs

# z: the middle's height, up to the top, down to the belly, the half width, how square (1: round)
BODY = (
    (-14.30, 0.52, 0.02, 0.02, 0.02, 1.0),
    (-14.22, 0.52, 0.17, 0.17, 0.18, 1.0),
    (-13.95, 0.53, 0.42, 0.40, 0.44, 1.0),
    (-13.40, 0.56, 0.80, 0.70, 0.84, 0.98),
    (-12.80, 0.62, 1.12, 0.86, 1.20, 0.96),
    (-12.20, 0.72, 1.62, 1.02, 1.52, 0.94),
    (-11.60, 0.86, 2.08, 1.22, 1.78, 0.94),
    (-10.90, 1.04, 2.24, 1.50, 1.97, 0.95),
    (-10.00, 1.20, 2.18, 1.82, 2.08, 0.97),
    (-8.60, 1.28, 2.12, 2.08, 2.12, 1.0),
    (4.40, 1.28, 2.12, 2.08, 2.12, 1.0),
    (5.60, 1.32, 2.08, 2.02, 2.11, 0.98),
    (7.20, 1.55, 1.87, 1.70, 2.06, 0.94),
    (9.00, 1.94, 1.50, 1.32, 1.94, 0.90),
    (11.00, 2.36, 1.08, 0.86, 1.72, 0.86),
    (13.00, 2.72, 0.66, 0.40, 1.36, 0.82),
    (14.60, 2.90, 0.34, 0.17, 0.98, 0.80),
    (15.30, 2.96, 0.05, 0.05, 0.70, 0.80),
)


def skin(z, a, out=0.0):
    """The body's skin at `z`, `a` radians round from the top towards the left."""
    cy, up, down, wide, e = along(BODY, z)
    s, c = math.sin(a), math.cos(a)
    x = -(wide + out) * math.copysign(abs(s) ** e, s)
    y = cy + ((up if c > 0 else down) + out) * math.copysign(abs(c) ** e, c)
    return (x, y, z)


def sill_line(z):
    """The lower edge of the sides beside the ramp and the cargo door."""
    if z <= HINGE:
        return -9.0
    end = HINGE + RAMP * math.cos(SHUT)
    if z < end:
        return -0.12 + (z - HINGE) * math.tan(SHUT)
    top = RAMP * math.sin(SHUT) - 0.12
    return lerp(top, SKIN_END[1], min(1.0, (z - end) / (SKIN_END[0] - end)))


def grime(p, n):
    """What years of sand and engines leave on it."""
    x, y, z = p
    low = smooth(0.8, -0.9, y)
    dirt = 0.18 + 0.55 * low + 0.22 * max(0.0, noise(x * 0.9, y * 0.9, z * 0.45)) + 0.2 * smooth(4.0, 9.0, z) * smooth(2.2, 0.2, y)
    return (min(1.0, dirt), 0.0, 0.0, 1.0)


def fuselage(m):
    # The angle's steps are closer where the skin bends most.
    cols = 96
    zs = [-14.30, -14.27, -14.22, -14.12, -13.95, -13.7]
    z = -13.4
    while z < 15.3:
        zs.append(z)
        z += 0.2 if z < -9 else (0.4 if z < 4.4 else 0.2)
    zs += [15.3]
    cut = [z for z in zs if z < HINGE] + [HINGE]
    rows = [[skin(z, 2 * PI * j / cols) for j in range(cols)] for z in cut]

    def place(i, j, p):
        return (j / cols * 13.2, p[2] + 20.0)
    m.patch(rows, "paint", place, grime, True)
    # Behind the hinge the belly is open: each side comes down to the ramp's own line.
    back = [HINGE] + [z for z in zs if HINGE < z < SKIN_END[0]] + [SKIN_END[0]]
    for side in (-1, 1):
        rows, inner = [], []
        for z in back:
            low = sill_line(z)
            lo, hi = 0.0, PI
            for _ in range(26):        # the angle at which the skin comes down to the line
                mid = (lo + hi) / 2
                if skin(z, mid)[1] > low:
                    lo = mid
                else:
                    hi = mid
            a1 = lo
            n = 48
            rows.append([(p[0] * -side, p[1], p[2]) for p in (skin(z, a1 * k / n) for k in range(n + 1))])
            inner.append([(p[0] * -side, p[1], p[2]) for p in (skin(z, a1 * k / n, -0.13) for k in range(n + 1))])
        m.patch(rows, "paint", lambda i, j, p, s=side: ((0.5 + s * math.atan2(abs(p[0]), p[1] - 1.3) / (2 * PI)) * 13.2, p[2] + 20.0), grime, False, side > 0)
        m.patch(inner, "frame", None, lambda p, n: (0.35 + 0.4 * smooth(1.6, 0.2, p[1]), 0, 0, 1), False, side < 0)
        # Its ribs, bare here behind the hold, with a stringer or two along them.
        ribs = [r for r, z in zip(inner, back) if z > HINGE + 0.3]
        for r in ribs[::4]:
            m.patch([[(p[0] * f, 1.2 + (p[1] - 1.2) * f, p[2] + w) for p in r] for w, f in ((-0.03, 1.0), (-0.03, 0.955), (0.03, 0.955), (0.03, 1.0))], "frame", None, lambda p, n: (0.3, 0, 0, 1), False, side < 0)
        for k in (12, 22, 31):
            m.tube([(r[k][0] * 0.97, 1.2 + (r[k][1] - 1.2) * 0.97, r[k][2]) for r in inner], 0.022, "frame", 6)
        # The sill between the skins, and a rubber seal along it.
        edge = [[r[-1], q[-1]] for r, q in zip(rows, inner)]
        m.patch(edge, "metal", None, None, False, side > 0)
        m.tube([add(q[-1], (side * 0.0, 0.02, 0.0)) for q in inner], 0.025, "rubber", 6)
    # The tail's last part, whole again.
    rows = [[skin(z, 2 * PI * j / cols) for j in range(cols)] for z in [SKIN_END[0]] + [z for z in zs if z > SKIN_END[0]]]
    m.patch(rows, "paint", place, grime, True)
    # ... with the wall that closes it off from the opening.
    ring = [skin(SKIN_END[0], 2 * PI * j / cols, -0.01) for j in range(cols)]
    mid = [(p[0] * 0.02, 2.45 + (p[1] - 2.45) * 0.02, SKIN_END[0]) for p in ring]
    m.patch([ring, mid], "dark", None, None, True)


def window(m, z0, z1, a0, a1, frame=0.05, out=0.012):
    """A pane on the skin between two stations and two angles, in its frame."""
    n = 6

    def at(u, w, o):
        return skin(lerp(z0, z1, u), lerp(a0, a1, w), o)
    m.patch([[at(i / n, j / n, out) for j in range(n + 1)] for i in range(n + 1)], "glass", None, None, False, a1 < a0)
    ring = [(i / n, 0) for i in range(n)] + [(1, j / n) for j in range(n)] + [(1 - i / n, 1) for i in range(n)] + [(0, 1 - j / n) for j in range(n)]
    path = [at(u, w, out) for u, w in ring]
    m.tube(path + [path[0]], frame * 0.5, "dark", 6, caps=False)


def outline(m, z0, z1, a0, a1, wide, slot, round_by=0.12, out=0.006):
    """A painted or cut line round a door in the skin, its corners rounded."""
    ring, n = [], 8
    za, aa = round_by / (z1 - z0), round_by / (abs(a1 - a0) * 2.1)
    for cu, cw, a in ((1 - za, 1 - aa, 0.0), (za, 1 - aa, 0.5 * PI), (za, aa, PI), (1 - za, aa, 1.5 * PI)):
        for k in range(n + 1):
            t = a + 0.5 * PI * k / n
            ring.append((cu + za * math.cos(t), cw + aa * math.sin(t)))
    # (The straights go round the body's curve too.)
    path = []
    for i, (u, w) in enumerate(ring):
        nu, nw = ring[(i + 1) % len(ring)]
        steps = 8 if abs(nu - u) + abs(nw - w) > 0.15 else 1
        path += [(lerp(u, nu, q / steps), lerp(w, nw, q / steps)) for q in range(steps)]
    rows = []
    for u, w in path + [path[0]]:
        du, dw = u - 0.5, w - 0.5
        g = wide / (z1 - z0), wide / (abs(a1 - a0) * 2.1)
        inner = (0.5 + du * (1 - 2 * g[0]), 0.5 + dw * (1 - 2 * g[1]))
        rows.append([skin(lerp(z0, z1, q[0]), lerp(a0, a1, q[1]), out) for q in ((u, w), inner)])
    m.patch(rows, slot, None, lambda p, nn: (0.35, 0, 0, 1), False, a1 > a0)


def stripe(m, z, wide, a0, a1, slot, out=0.005):
    """A band painted round the body between two angles."""
    n = 26
    m.patch([[skin(z + s * wide / 2, lerp(a0, a1, k / n), out) for k in range(n + 1)] for s in (-1, 1)], slot, None, lambda p, nn: (0.45, 0, 0, 1), False, a1 < a0)


def port(m, z, a, r=0.2):
    n, c = 20, skin(z, a, 0.02)
    e = unit(sub(skin(z, a + 0.02), skin(z, a - 0.02)))
    rim = []
    for k in range(n):
        t = 2 * PI * k / n
        rim.append(add(add(c, e, math.cos(t) * r), (0, 0, 1), math.sin(t) * r))
    m.patch([rim, [add(c, sub(p, c), 0.02) for p in rim]], "glass", None, None, True)
    m.tube(rim + [rim[0]], 0.022, "metal", 6, caps=False)


def foil(t, thick):
    """A wing's outline at `t` (0 trailing edge, over the top to the nose at 0.5, back under to 1):
    (chord share from the nose, up)."""
    x = (1 + math.cos(2 * PI * t)) / 2
    y = 5 * thick * (0.2969 * math.sqrt(max(x, 0)) - 0.126 * x - 0.3516 * x * x + 0.2843 * x ** 3 - 0.1036 * x ** 4)
    camber = 0.02 * (1 - (2 * x - 0.8) ** 2) if x < 0.9 else 0.0
    return x, (y if t < 0.5 else -y) + camber


# x: nose z, tail z, middle's height, thickness
WING = ((0.0, -3.15, 1.80, 3.10, 0.18), (2.1, -3.15, 1.80, 3.16, 0.18), (5.0, -3.05, 1.72, 3.30, 0.175), (10.2, -2.90, 1.42, 3.54, 0.16),
        (15.0, -2.50, 0.95, 3.76, 0.14), (19.4, -2.10, 0.42, 3.96, 0.12), (20.05, -1.95, 0.30, 3.99, 0.09), (20.2, -1.55, 0.05, 4.0, 0.03))


def soot_behind(p):
    """The engines' smoke over the wing and the nacelles behind each pipe."""
    x, y, z = p
    s = 0.0
    for hx, hy, hz in HUBS:
        s = max(s, math.exp(-((x - hx) / 0.55) ** 2) * smooth(hz + 2.6, hz + 5.6, z) * (0.85 if y < hy else 0.55))
    return s


def wing(m, side):
    xs = [0.4, 1.2, 2.1] + [2.1 + 0.5 * k for k in range(1, 35)] + [19.4, 19.7, 19.95, 20.1, 20.2]
    n = 48
    rows = []
    for x in xs:
        nose, tail, mid, thick = along(WING, x)
        c = tail - nose
        rows.append([(side * x, mid + foil(k / n, thick)[1] * c, nose + foil(k / n, thick)[0] * c) for k in range(n + 1)])

    def colour(p, nn):
        d = 0.22 + 0.25 * max(0.0, noise(p[0] * 0.5, p[2] * 1.5, 3.1)) + 0.15 * smooth(-1.0, 1.6, p[2])
        return (min(1.0, d), soot_behind(p), 0.0, 1.0)
    m.patch(rows, "paint", lambda i, j, p: (abs(p[0]) * 1.0 + 40.0, p[2] + (0.0 if j <= n / 2 else 30.0)), colour, False, side < 0)
    # The tip closed, its lamp.
    tip = rows[-1]
    mid = (side * 20.2, 4.0, -0.75)
    m.patch([[p, mid] for p in tip], "paint", None, colour, False, side > 0)
    m.lathe([(0.0, 0.001), (0.03, 0.05), (0.12, 0.075), (0.22, 0.05), (0.26, 0.001)], (side * 20.12, 4.0, -1.86), "z", "nav_red" if side < 0 else "nav_green", 12)
    m.lathe([(0.0, 0.001), (0.03, 0.045), (0.09, 0.045), (0.12, 0.001)], (side * 20.1, 4.0, 0.16), "z", "strobe", 10)
    # The housings of the flaps' tracks.
    for x in (3.2, 6.6, 8.6, 12.4):
        nose, tail, h, _ = along(WING, x)
        m.lathe([(0, 0.002), (0.15, 0.07), (0.5, 0.11), (1.3, 0.10), (1.9, 0.05), (2.1, 0.002)], (side * x, h - 0.28, tail - 1.2), "z", "paint", 12, lambda p, nn: (0.45, 0.2, 0, 1))
    # The outer tanks on their pylons.
    m.lathe([(-4.6, 0.004), (-4.5, 0.12), (-4.2, 0.27), (-3.6, 0.44), (-2.8, 0.55), (-1.6, 0.59), (1.4, 0.59), (2.6, 0.50), (3.7, 0.30), (4.4, 0.11), (4.6, 0.004)],
            (side * 7.45, 2.36, -0.4), "z", "paint", 28, lambda p, nn: (0.25 + 0.4 * smooth(2.3, 1.8, p[1]), 0.0, 0.0, 1.0))
    m.box((side * 7.45, 3.05, -0.5), (0.16, 0.7, 2.6), "paint", None, (0.4, 0.1, 0, 1), 0.05)


def flap(m, side):
    """The wing's inner trailing edge, its hinge at (1.75, 3.30) behind the wing (WowPlane.cpp turns it)."""
    n = 14
    rows = []
    for k in range(29):
        x = 2.3 + k * 0.29
        _, tail, h, _ = along(WING, x)
        row = []
        for j in range(n * 2 + 1):
            t = j / (2 * n)
            u = abs(1 - 2 * t)                 # 1 at the far edge
            thick = 0.231 * (1 - u) ** 0.5 * (0.35 + 0.65 * u) * (0.7 + 0.3 * u)
            row.append((side * x, (h - 3.30) - 0.03 + (thick if t < 0.5 else -thick) * 0.5, (tail - 1.75) + 0.02 + u * 0.95))
        rows.append(row)
    m.patch(rows, "paint", lambda i, j, p: (abs(p[0]) + 40.0, p[2] + 60.0), lambda p, nn: (0.35, min(1.0, soot_behind((p[0], 3.2, 2.0))), 0.0, 1.0), False, side < 0)


def nacelle(m, hub):
    hx, hy, hz = hub
    # Along: (z from the hub, up, down, half width)
    line = ((0.02, 0.33, 0.33, 0.33), (0.10, 0.40, 0.42, 0.40), (0.35, 0.47, 0.56, 0.46), (0.9, 0.52, 0.66, 0.52), (1.7, 0.53, 0.68, 0.54), (2.8, 0.50, 0.66, 0.53),
            (3.8, 0.44, 0.60, 0.49), (4.8, 0.36, 0.48, 0.40), (5.6, 0.22, 0.30, 0.27), (6.2, 0.06, 0.08, 0.10))
    n = 32
    rows = []
    for k in range(40):
        z = 0.02 + 6.18 * (k / 39) ** 1.15
        up, down, wide = along(line, z)
        rows.append([(hx - math.sin(2 * PI * j / n) * wide, hy - 0.02 * z + math.cos(2 * PI * j / n) * (up if math.cos(2 * PI * j / n) > 0 else down), hz + z) for j in range(n)])

    def colour(p, nn):
        z = p[2] - hz
        return (0.3 + 0.2 * noise(p[0] * 3, p[1] * 3, p[2] * 2), min(1.0, 0.75 * smooth(2.6, 4.2, z) * smooth(hy + 0.1, hy - 0.3, p[1])), 0.0, 1.0)
    m.patch(rows, "paint", lambda i, j, p: (j / n * 3.3 + 80, p[2] + 20), colour, True)
    m.patch([rows[0], [add((hx, hy, hz + 0.02), sub(p, (hx, hy, hz + 0.02)), 0.02) for p in rows[0]]], "dark", None, None, True, True)
    # The intake's mouth under the spinner, dark within; the pipe behind.
    mouth = [(hx + math.cos(2 * PI * k / 24) * 0.29, hy - 0.42 + math.sin(2 * PI * k / 24) * 0.13, hz + 0.03) for k in range(24)]
    lip = [(p[0], p[1], hz - 0.10) for p in mouth]
    m.patch([mouth, lip], "paint", None, None, True, False)
    m.tube(lip + [lip[0]], 0.035, "metal", 8, caps=False)
    deep = [add((hx, hy - 0.42, hz + 0.02), sub(p, (hx, hy - 0.42, hz + 0.03)), 0.55) for p in mouth]
    m.patch([lip, deep], "dark", None, None, True, True)
    m.face(deep, "dark")
    pipe = [(hx, hy - 0.42, hz + 3.7), (hx, hy - 0.60, hz + 4.15), (hx, hy - 0.68, hz + 4.55)]
    m.tube(pipe, [0.24, 0.25, 0.235], "metal", 20, lambda p, nn: (0.2, 0.9, 0, 1), caps=False)
    m.lathe([(0, 0.2), (0.01, 0.001)], (hx, hy - 0.67, hz + 4.35), "z", "dark", 16, flip=True)


def tail(m):
    n = 32
    # The fin: (y: nose z, tail z, thickness)
    table = ((3.2, 7.9, 14.55, 0.11), (3.4, 8.3, 14.55, 0.12), (4.2, 9.35, 14.6, 0.125), (6.0, 10.35, 14.62, 0.12), (8.6, 11.55, 14.62, 0.11), (10.15, 12.3, 14.6, 0.10), (10.45, 12.75, 14.45, 0.07), (10.56, 13.2, 14.2, 0.03))
    rows = []
    for k in range(34):
        y = 3.2 + 7.36 * (k / 33)
        nose, end, thick = along(table, y)
        c = end - nose
        rows.append([(foil(j / n, thick)[1] * c - 0.02 * c * (1 - (2 * foil(j / n, thick)[0] - 0.8) ** 2) * (foil(j / n, thick)[0] < 0.9), y, nose + foil(j / n, thick)[0] * c) for j in range(n + 1)])

    def fin(p, nn):
        return (0.2 + 0.2 * max(0.0, noise(p[1], p[2], 5.0)), 0.0, 0.0, 1.0)
    m.patch(rows, "paint", lambda i, j, p: (p[1] + 100, p[2] + (0 if j <= n / 2 else 30)), fin, False, False)
    top = rows[-1]
    m.patch([[p, (0, 10.58, 13.7)] for p in top], "paint", None, fin, False, True)
    m.lathe([(0, 0.13), (0.06, 0.13), (0.14, 0.10), (0.2, 0.04), (0.22, 0.002)], (0, 10.5, 13.6), "y", "beacon", 16)
    for side in (-1, 1):
        table = ((0.0, 11.2, 15.0, 0.12), (1.0, 11.35, 15.02, 0.12), (7.2, 12.75, 14.9, 0.10), (7.9, 13.1, 14.8, 0.07), (8.05, 13.5, 14.5, 0.03))
        rows = []
        for k in range(30):
            x = 0.5 + 7.55 * k / 29
            nose, end, thick = along(table, x)
            c = end - nose
            rows.append([(side * x, 3.02 + foil(j / n, thick)[1] * c * 0.95 - 0.02 * c, nose + foil(j / n, thick)[0] * c) for j in range(n + 1)])
        m.patch(rows, "paint", lambda i, j, p: (abs(p[0]) + 120, p[2] + (0 if j <= n / 2 else 30)), grime, False, side < 0)
        m.patch([[p, (side * 8.06, 2.98, 14.0)] for p in rows[-1]], "paint", None, grime, False, side > 0)
    m.lathe([(0, 0.05), (0.08, 0.06), (0.14, 0.03), (0.16, 0.002)], (0, 2.96, 15.28), "z", "nav_white", 10)


def pods(m):
    """The wheels' housings along the body's foot."""
    for side in (-1, 1):
        line = ((-4.1, 0.02, 0.02), (-3.9, 0.28, 0.32), (-3.3, 0.55, 0.62), (-2.4, 0.74, 0.82), (-0.8, 0.80, 0.88), (1.6, 0.80, 0.88), (2.9, 0.70, 0.76), (3.9, 0.40, 0.44), (4.6, 0.02, 0.02))
        n, rows = 28, []
        for k in range(40):
            z = -4.1 + 8.7 * k / 39
            w, h = along(line, z)
            rows.append([(side * (1.66 + max(0.0, 0.12 + 0.88 * math.sin(2 * PI * j / n)) * w), -0.12 + math.cos(2 * PI * j / n) * h * (1.0 if math.cos(2 * PI * j / n) > 0 else 0.72), z) for j in range(n)])
        m.patch(rows, "paint", lambda i, j, p: (j / n * 4.4 + 140, p[2] + 20), lambda p, nn: (min(1.0, 0.45 + 0.5 * smooth(0.2, -0.7, p[1])), 0.0, 0.0, 1.0), True, side < 0)


def small_things(m):
    # Blade aerials, the long wire's masts, a dome on the back, the probes by the nose.
    for x, y, z, h, s in ((0.0, 3.38, -7.6, 0.34, 1), (0.0, 3.40, -2.2 - 2.4, 0.30, 1), (0.5, -0.76, -7.0, 0.28, -1), (-0.4, -0.78, -4.9, 0.25, -1), (0.0, 3.40, 4.0, 0.42, 1)):
        rows = [[(x + math.sin(2 * PI * j / 12) * 0.018 * (1 - 0.5 * t), y + s * h * t, z + 0.22 * t + (math.cos(2 * PI * j / 12)) * 0.17 * (1 - 0.45 * t)) for j in range(12)] for t in (0, 0.5, 1)]
        m.patch(rows, "dark", None, None, True, s < 0)
        m.face(rows[-1] if s < 0 else rows[-1][::-1], "dark")
    m.lathe([(0, 0.62), (0.10, 0.60), (0.22, 0.48), (0.32, 0.27), (0.36, 0.002)], (0, 3.36, 2.4), "y", "paint", 28, lambda p, nn: (0.1, 0, 0, 1))
    for side in (-1, 1):
        m.tube([skin(-12.6, side * 1.75, 0.0), add(skin(-12.6, side * 1.75, 0.14), (0, 0, 0)), add(skin(-12.6, side * 1.75, 0.15), (0, 0, -0.32))], 0.014, "metal", 6)
    # Drain masts, and steps by the crew's door on the left.
    for k in range(3):
        m.box((-2.02, -0.1 - 0.27 * k, -9.0), (0.10, 0.035, 0.5), "metal", None, (0.4, 0, 0, 1), 0.01)


def hull():
    m = Mesh()
    fuselage(m)
    for side in (-1, 1):
        wing(m, side)
    for hub in HUBS:
        nacelle(m, hub)
    tail(m)
    pods(m)
    small_things(m)
    # The cockpit's glass: the windscreens, the side panes, the lower ones by the pilots' feet.
    for side in (-1, 1):
        window(m, -12.52, -11.72, side * 0.06, side * 0.44)
        window(m, -12.50, -11.68, side * 0.50, side * 0.84)
        window(m, -12.40, -11.62, side * 0.90, side * 1.16)
        window(m, -11.52, -10.95, side * 0.92, side * 1.18)
        window(m, -11.60, -11.12, side * 0.36, side * 0.66)
        window(m, -12.75, -12.30, side * 1.36, side * 1.62, 0.04)
        for z in (-7.6, -4.6, 3.55):
            port(m, z, side * 1.30)
        # Cut and painted into the skin: the crew's door, the troops' doors, the ways out in yellow, the
        # red band that says where the propellers turn.
        if side > 0:
            outline(m, -9.75, -8.85, side * 1.42, side * 2.12, 0.016, "dark")
        outline(m, 3.15, 4.15, side * 1.14, side * 2.0, 0.016, "dark")
        outline(m, -5.02, -4.18, side * 1.10, side * 1.50, 0.035, "yellow", 0.10)
        outline(m, -7.98, -7.22, side * 1.10, side * 1.50, 0.012, "dark", 0.10)
        for z in (-5.56, -4.06):
            stripe(m, z, 0.055, side * 0.62, side * 2.05, "warning")
    m.write(OUT, "hull")
    for side, name in ((-1, "flap_l"), (1, "flap_r")):
        f = Mesh()
        flap(f, side)
        f.write(OUT, name)


# ---- The propellers

def props():
    """Six broad blades swept at the tip, round a pointed spinner. Its axis ahead (-z)."""
    m = Mesh()
    m.lathe([(-0.62, 0.002), (-0.58, 0.07), (-0.45, 0.17), (-0.25, 0.26), (0.0, 0.31), (0.12, 0.325), (0.2, 0.325)], (0, 0, -0.2), "z", "dark", 28)
    for b in range(6):
        rows, n, steps = [], 14, 26
        for k in range(steps + 1):
            t = k / steps
            r = 0.27 + 1.78 * t
            c = 0.315 * (0.50 + 0.50 * smooth(0.0, 0.35, t)) * (1 - 0.42 * smooth(0.70, 1.0, t) ** 2)
            twist = lerp(1.05, 0.38, t ** 0.7)
            sweep = 0.13 * smooth(0.50, 1.0, t) ** 2
            thick = lerp(0.22, 0.045, t ** 0.5)
            row = []
            for j in range(n):
                x, y = foil((j + 0.5) / n if j else 0.0, thick)
                u, w = (x - 0.38) * c + sweep, y * c
                cs, sn = math.cos(twist), math.sin(twist)
                row.append((u * cs + w * sn, r, -0.32 + 0.0 - (u * sn - w * cs) * -1.0 * 0.0 + (-u * sn + w * cs) * -1.0))
            rows.append(row)
        turn = 2 * PI * b / 6

        def spin(p, a=turn):
            return (p[0] * math.cos(a) - p[1] * math.sin(a), p[0] * math.sin(a) + p[1] * math.cos(a), p[2])
        part = Mesh()
        tip = steps - 2
        part.patch(rows[:tip + 1], "blade", lambda i, j, p: (p[0], p[1]), None, True, True)
        part.patch(rows[tip:], "yellow", lambda i, j, p: (p[0], p[1]), None, True, True)
        part.face(rows[-1], "yellow")
        m.add_mesh(part, spin, spin)
    m.write(OUT, "prop")
    # Their blur: a shallow dish, its place in the turn and out from the hub.
    d = Mesh()
    rows = [[(math.cos(2 * PI * j / 48) * r, math.sin(2 * PI * j / 48) * r, -0.32 - 0.06 * (r / 2.05) ** 2) for j in range(48)] for r in (0.3, 0.8, 1.3, 1.8, 2.06)]
    d.patch(rows, "blur", lambda i, j, p: ((p[0] / 4.12) + 0.5, (p[1] / 4.12) + 0.5), None, True)
    d.write(OUT, "disc")
    # The hot breath behind each engine.
    h = Mesh()
    rows = [[(math.cos(2 * PI * j / 20) * (0.24 + 0.75 * t), math.sin(2 * PI * j / 20) * (0.22 + 0.5 * t) - 0.1 * t, 8.5 * t) for j in range(20)] for t in (0, 0.08, 0.2, 0.4, 0.7, 1.0)]
    h.patch(rows, "heat", lambda i, j, p: (j / 20, p[2] / 8.5), None, True)
    h.write(OUT, "heat")


# ---- The wheels

def wheel(m, at, r, w):
    prof = [(-w / 2, r * 0.45), (-w / 2, r * 0.72), (-w / 2 * 0.98, r * 0.86), (-w / 2 * 0.8, r * 0.96), (-w / 4, r), (w / 4, r), (w / 2 * 0.8, r * 0.96), (w / 2 * 0.98, r * 0.86), (w / 2, r * 0.72), (w / 2, r * 0.45)]
    m.lathe(prof, at, "x", "rubber", 36)
    for s in (-1, 1):
        m.lathe([(s * w / 2, r * 0.45), (s * w * 0.40, r * 0.42), (s * w * 0.36, r * 0.25), (s * w * 0.5, r * 0.2), (s * w * 0.52, 0.002)], at, "x", "metal", 24, flip=s > 0)


def gear():
    m = Mesh()
    ground = -SILL
    for side in (-1, 1):
        for z in (-0.95, 0.75):
            wheel(m, (side * 2.12, ground + 0.70, z), 0.70, 0.46)
            m.tube([(side * 1.86, ground + 0.70, z), (side * 1.80, 0.2, z)], 0.085, "metal", 12)
            m.tube([(side * 1.80, ground + 0.95, z), (side * 1.75, 0.3, z + 0.35)], 0.04, "metal", 8)
        m.box((side * 1.95, -0.62, -0.1), (0.72, 0.12, 3.0), "dark", None, (0.6, 0, 0, 1), 0.02)
        wheel(m, (side * 0.2, ground + 0.46, -10.9), 0.46, 0.26)
    m.tube([(0, ground + 0.46, -10.9), (0, 0.1, -10.8)], 0.085, "metal", 14)
    m.tube([(-0.2, ground + 0.46, -10.9), (0.2, ground + 0.46, -10.9)], 0.05, "metal", 10)
    m.tube([(0, ground + 0.95, -10.86), (0, 0.0, -10.1)], 0.045, "metal", 10)
    for side in (-1, 1):
        m.box((side * 0.42, -0.62, -10.7), (0.03, 0.62, 1.7), "paint", turned(0, 0, side * 0.16), (0.5, 0, 0, 1), 0.01)
    m.write(OUT, "gear")


# ---- The hold

def hold():
    m = Mesh()
    pick = random.Random(9)
    length = HINGE - FRONT
    # The floor: ribbed plates, darker where feet and pallets go.
    for k in range(12):
        z0, z1 = lerp(FRONT, HINGE, k / 12), lerp(FRONT, HINGE, (k + 1) / 12)
        for x0, x1 in ((-HALF, -0.52), (-0.52, 0.52), (0.52, HALF)):
            m.face([(x0 + 0.004, 0, z1 - 0.004), (x1 - 0.004, 0, z1 - 0.004), (x1 - 0.004, 0, z0 + 0.004), (x0 + 0.004, 0, z0 + 0.004)], "floor", (0.35 + 0.3 * pick.random(), 0, 0, 1),
                   [(x0, z1), (x1, z1), (x1, z0), (x0, z0)])
    m.face([(-HALF, -0.012, HINGE), (HALF, -0.012, HINGE), (HALF, -0.012, FRONT), (-HALF, -0.012, FRONT)], "dark")
    # The rollers for the pallets, in their trays, and rings to tie to.
    for x in (-0.86, -0.29, 0.29, 0.86):
        m.box((x, 0.012, (FRONT + HINGE) / 2), (0.13, 0.024, length - 0.4), "metal", None, (0.4, 0, 0, 1), 0.006)
        z = FRONT + 0.4
        while z < HINGE - 0.3:
            m.tube([(x - 0.052, 0.022, z), (x + 0.052, 0.022, z)], 0.018, "steel", 8)
            z += 0.165
    for x in (-0.58, 0.58):
        for k in range(12):
            z = FRONT + 0.6 + k * 1.0
            m.lathe([(0, 0.07), (0.006, 0.07), (0.008, 0.055), (0.002, 0.05)], (x, 0.0, z), "y", "metal", 14)
            m.tube([(x + math.cos(2 * PI * j / 12) * 0.035, 0.014, z + math.sin(2 * PI * j / 12) * 0.035) for j in range(13)], 0.006, "steel", 6, caps=False)

    # The walls: straight to the shoulder, then over the roof; quilts between the ribs.
    def wall(z, t):
        """`t` 0 at the right foot, over the roof, 1 at the left foot."""
        s = 1 if t < 0.5 else -1
        u = t if t < 0.5 else 1 - t
        up = u * 2
        if up < 0.5:
            return (s * HALF, up / 0.5 * 1.72, z)
        a = (up - 0.5) / 0.5 * PI / 2
        return (s * HALF * math.cos(a) ** 0.72, 1.72 + (TALL - 1.72) * math.sin(a) ** 0.8, z)

    ribs = [FRONT + 0.02 + (HINGE - FRONT - 0.04) * k / 18 for k in range(19)]
    n = 56
    for a, b in zip(ribs, ribs[1:]):
        rows = []
        for i in range(7):
            u = i / 6
            z = lerp(a + 0.03, b - 0.03, u)
            row = []
            for j in range(n + 1):
                t = j / n
                p = wall(z, t)
                q = wall(z, min(1, max(0, t)))
                # Sewn down along the ribs and in squares: it puffs out between.
                puff = 0.035 * (abs(math.sin(PI * u)) ** 0.6) * (abs(math.sin(PI * t * 14)) ** 0.5) + 0.008 * noise(p[2] * 5, t * 60, 2.0)
                c = (0.0, 1.35, z)
                d = unit((c[0] - p[0], (c[1] - p[1]) * 0.8, 0))
                row.append(add(q, d, puff))
            rows.append(row)
        m.patch(rows, "quilt", lambda i, j, p: (j / n * 6.6, p[2]), lambda p, nn: (0.25 + 0.35 * smooth(0.9, 0.0, p[1]) + 0.2 * max(0.0, noise(p[0] * 2, p[1] * 2, p[2] * 2)), 0, 0, 0.75 + 0.25 * smooth(0.0, 0.8, p[1])), False, True)
    # (A plain sheet behind the quilts: no daylight between their edges.)
    m.patch([[add(wall(z, j / n), unit((wall(z, j / n)[0], wall(z, j / n)[1] - 1.3, 0)), 0.012) for j in range(n + 1)] for z in (FRONT, HINGE)], "dark", None, None, False, True)
    for z in ribs:
        rows = []
        for w, d in ((-0.032, 0.0), (-0.032, 0.05), (0.032, 0.05), (0.032, 0.0)):
            row = []
            for j in range(n + 1):
                p = wall(z, j / n)
                row.append(add((p[0], p[1], z + w), unit((-p[0], (1.3 - p[1]) * 0.8, 0)), d))
            rows.append(row)
        for r0, r1 in zip(rows, rows[1:]):
            m.patch([r0, r1], "frame", None, lambda p, nn: (0.3 + 0.3 * smooth(0.8, 0.0, p[1]), 0, 0, 1), False, True)
    # Stringers along the shoulders; ducts, pipes and cables under the roof.
    for s in (-1, 1):
        m.box((s * (HALF - 0.05), 0.06, (FRONT + HINGE) / 2), (0.10, 0.12, length), "frame", None, (0.6, 0, 0, 1), 0.02)
        m.tube([(s * 1.10, 2.27, FRONT + 0.05), (s * 1.10, 2.27, HINGE - 0.05)], 0.085, "quilt", 14, (0.1, 0, 0, 1))
        for k in range(9):
            z = FRONT + 0.7 + k * 1.3
            m.lathe([(0, 0.092), (0.03, 0.092)], (s * 1.10, 2.27, z), "z", "metal", 16)
        for x, y, r, slot in ((0.92, 2.40, 0.018, "metal"), (0.86, 2.43, 0.012, "wire_red"), (0.82, 2.45, 0.010, "wire"), (0.78, 2.46, 0.014, "wire"), (1.27, 2.05, 0.016, "metal"), (1.31, 1.98, 0.012, "wire")):
            path = [(s * (x + 0.006 * noise(z * 0.9, x * 9)), y - 0.012 * abs(math.sin(PI * (z - FRONT) / 0.65)), z) for z in [FRONT + 0.1 + k * 0.2 for k in range(int((length - 0.2) / 0.2) + 1)]]
            m.tube(path, r, slot, 6)
        # The static line's cable, tight from end to end, with its hooks slid forward.
        m.tube([(s * 0.42, 2.13, FRONT + 0.15), (s * 0.42, 2.13, HINGE - 0.1)], 0.006, "steel", 6)
        for z in (FRONT + 0.15, -2.4, 1.6, HINGE - 0.12):
            m.tube([(s * 0.42, 2.12, z), (s * 0.42, 2.52, z)], 0.014, "frame", 6)
    # A long duct of cloth down the middle, sagging between its bands.
    rows = []
    for k in range(80):
        z = FRONT + 0.3 + (length - 1.5) * k / 79
        sag = 0.014 * abs(math.sin(PI * (z - FRONT) / 0.9))
        rows.append([(math.cos(2 * PI * j / 16) * (0.15 + sag), 2.38 - sag + math.sin(2 * PI * j / 16) * (0.10 + sag * 0.6), z) for j in range(16)])
    m.patch(rows, "duct", None, None, True, True)
    # The lamps: wire cages under the roof.
    for z in (-4.8, -1.3, 2.2):
        for x in (-0.62, 0.62):
            m.box((x, 2.44, z), (0.17, 0.05, 0.30), "metal", None, (0.2, 0, 0, 1), 0.012)
            m.box((x, 2.405, z), (0.12, 0.03, 0.25), "lamp", None, (0, 0, 0, 1), 0.01)
            for k in range(4):
                m.tube([(x - 0.07, 2.42, z - 0.12 + k * 0.08), (x - 0.06, 2.375, z - 0.12 + k * 0.08), (x + 0.06, 2.375, z - 0.12 + k * 0.08), (x + 0.07, 2.42, z - 0.12 + k * 0.08)], 0.004, "steel", 5)

    seats(m, pick)
    bulkhead(m)

    # The jump lights, either side by the ramp, and one over the crew's door ahead.
    for x, y, z, face in ((-1.40, 1.86, HINGE - 0.42, 1), (1.40, 1.86, HINGE - 0.42, -1), (0.62, 2.12, FRONT + 0.12, 0)):
        size = (0.07, 0.30, 0.15) if face else (0.15, 0.30, 0.07)
        m.box((x, y, z), size, "dark", None, (0, 0, 0, 1), 0.012)
        out = (face * 0.036, 0, 0) if face else (0, 0, 0.036)
        for dy, slot in ((0.072, "lamp_red"), (-0.072, "lamp_green")):
            c = add((x, y + dy, z), out)
            if face:
                m.lathe([(0, 0.052), (face * 0.02, 0.045), (face * 0.034, 0.025), (face * 0.038, 0.001)], c, "x", slot, 16, flip=face < 0)
            else:
                m.lathe([(0, 0.052), (0.02, 0.045), (0.034, 0.025), (0.038, 0.001)], c, "z", slot, 16)
    # The liner's end: a wall from it out to the body's skin, so nothing shows between them.
    end = [wall(HINGE, j / n) for j in range(n + 1)]
    out = []
    for p in end:
        q = skin(HINGE, math.atan2(abs(p[0]), p[1] - 1.3), -0.015)
        out.append((math.copysign(abs(q[0]), p[0]), q[1], HINGE + 0.01))
    m.patch([end, out], "frame", None, lambda p, nn: (0.35, 0, 0, 1), False, True)
    # A control box and its cable by the ramp; an extinguisher; a first-aid pouch; a coil of strap.
    m.box((1.44, 1.32, HINGE - 0.55), (0.12, 0.34, 0.24), "frame", None, (0.3, 0, 0, 1), 0.015)
    for k in range(3):
        m.lathe([(0, 0.018), (-0.03, 0.018), (-0.035, 0.001)], (1.38, 1.42 - k * 0.09, HINGE - 0.55), "x", "wire_red" if k == 0 else "steel", 10, flip=True)
    m.lathe([(0, 0.002), (0.01, 0.055), (0.05, 0.065), (0.36, 0.065), (0.42, 0.045), (0.45, 0.02), (0.50, 0.018)], (-1.42, 0.62, HINGE - 0.30), "y", "wire_red", 18)
    # The ramp's rams, each side, bright steel in their housings.
    for s in (-1, 1):
        m.tube([(s * 1.46, 1.95, HINGE - 0.15), (s * 1.44, 1.20, HINGE + 0.42)], 0.045, "frame", 12)
    m.write(OUT, "hold")


def web(m, at, right, up, w, h, bands_w, bands_h, slot, sag=0.0, wide=0.045):
    """A net of flat straps woven over and under, `w` by `h` metres, hanging in a little."""
    out = unit((up[1] * right[2] - up[2] * right[1], up[2] * right[0] - up[0] * right[2], up[0] * right[1] - up[1] * right[0]))

    def P(u, v, lift):
        s = sag * math.sin(PI * min(1, max(0, u))) * math.sin(PI * min(1, max(0, v)))
        return add(add(add(at, right, (u - 0.5) * w), up, v * h), out, lift + s)
    for k in range(bands_w):
        u = (k + 0.5) / bands_w
        d = wide / 2 / w
        rows = [[P(u - d, i / 14, 0.0022 * (1 if (i + k) % 2 else -1)), P(u + d, i / 14, 0.0022 * (1 if (i + k) % 2 else -1))] for i in range(15)]
        m.patch(rows, slot, None, None, False, False, True)
    for k in range(bands_h):
        v = (k + 0.5) / bands_h
        d = wide / 2 / h
        rows = [[P(i / 14, v - d, 0.0022 * (-1 if (i + k) % 2 else 1)), P(i / 14, v + d, 0.0022 * (-1 if (i + k) % 2 else 1))] for i in range(15)]
        m.patch(rows, slot, None, None, False, False, True)


def seats(m, pick):
    """Web seats down both sides: a cloth pan on a tube frame, red straps behind, belts lying on them."""
    z0, z1 = SEAT_FIRST - 0.36, SEAT_FIRST + SEAT_GAP * (SEATS - 1) + 0.36
    for s in (-1, 1):
        front, back = s * 1.02, s * 1.46
        for y, x in ((0.44, front), (0.44, back), (1.42, s * 1.47)):
            m.tube([(x, y, z0), (x, y, z1)], 0.017, "seat_tube", 10)
        k = 0
        z = z0
        while z <= z1 + 0.01:
            m.tube([(front, 0.44, z), (front + s * 0.10, 0.0, z)], 0.014, "seat_tube", 8)
            m.tube([(front, 0.44, z), (back, 0.44, z)], 0.012, "seat_tube", 8)
            m.tube([(back, 0.44, z), (s * 1.47, 1.42, z)], 0.012, "seat_tube", 8)
            z += (z1 - z0) / 8
            k += 1
        for i in range(SEATS):
            z = SEAT_FIRST + SEAT_GAP * i
            half = SEAT_GAP / 2 - 0.02
            rows = []
            for a in range(9):
                u = a / 8
                row = []
                for b in range(9):
                    w = b / 8
                    sag = 0.05 * math.sin(PI * u) * (0.4 + 0.6 * math.sin(PI * w)) + 0.004 * noise(z * 3 + u * 7, w * 7, s)
                    row.append((lerp(front - s * 0.018, back, u), 0.458 - sag, z + lerp(-half, half, w)))
                rows.append(row)
            m.patch(rows, "seat", lambda ii, jj, p: (p[2], p[0]), lambda p, nn: (0.2 + 0.3 * pick.random() * 0.3, 0, 0, 1), False, s < 0, True)
            # Rolled over the front bar.
            m.patch([[(front - s * 0.018 * math.cos(t) - s * 0.004, 0.440 + 0.020 * math.sin(t), z + lerp(-half, half, w)) for w in (0, 0.5, 1)] for t in (PI / 2, 0.8, 0.0, -0.8, -PI / 2, -2.2)],
                    "seat", None, None, False, s > 0, True)
            web(m, (s * 1.445, 0.50, z), (0, 0, -s), (s * 0.02, 1.0, 0), SEAT_GAP - 0.06, 0.92, 4, 5, "seat", 0.03)
            # The belt: two tails and a buckle, lying as it was left.
            for w in (-1, 1):
                path, x = [], back - s * 0.02
                for t in range(9):
                    u = t / 8
                    path.append((lerp(back, front + s * 0.16, u), 0.475 - 0.045 * math.sin(PI * u), z + w * lerp(0.20, 0.05 + 0.05 * pick.random(), u)))
                rows = [[(p[0], p[1], p[2] - 0.022), (p[0], p[1], p[2] + 0.022)] for p in path]
                m.patch(rows, "strap", None, None, False, s > 0, True)
            m.box((front + s * 0.15, 0.462, z), (0.05, 0.012, 0.06), "steel", None, (0, 0, 0, 1), 0.004)
    # Straps to hold by, from the roof on both sides of the aisle.
    for s in (-1, 1):
        for k in range(9):
            z = FRONT + 0.9 + k * 1.25
            top, x = 2.36, s * 0.70
            loop = [(x, top, z - 0.018), (x + s * 0.004, 2.02, z - 0.03), (x + s * 0.01, 1.90, z - 0.055), (x + s * 0.012, 1.845, z), (x + s * 0.01, 1.90, z + 0.055), (x + s * 0.004, 2.02, z + 0.03), (x, top, z + 0.018)]
            rows = [[(p[0] - 0.016, p[1], p[2]), (p[0] + 0.016, p[1], p[2])] for p in loop]
            m.patch(rows, "strap", None, None, False, False, True)


def bulkhead(m):
    """The wall ahead: the crew's door with its wheel, boards of switches, a net full of kit."""
    z = FRONT
    m.face([(-HALF, 0, z), (HALF, 0, z), (HALF, TALL, z), (-HALF, TALL, z)], "frame", (0.3, 0, 0, 1))
    for x in (-1.1, -0.42, 0.42, 1.1):
        m.box((x, 1.25, z + 0.03), (0.06, 2.4, 0.06), "frame", None, (0.35, 0, 0, 1), 0.012)
    m.box((0.0, 0.98, z + 0.035), (0.72, 1.86, 0.05), "quilt", None, (0.35, 0, 0, 1), 0.03)
    m.tube([(0.22 + 0.07 * math.cos(2 * PI * k / 16), 1.05 + 0.07 * math.sin(2 * PI * k / 16), z + 0.10) for k in range(17)], 0.009, "steel", 6, caps=False)
    m.tube([(0.22, 1.05, z + 0.05), (0.22, 1.05, z + 0.10)], 0.012, "steel", 8)
    m.box((-0.78, 1.52, z + 0.07), (0.50, 0.62, 0.13), "dark", None, (0.1, 0, 0, 1), 0.015)
    for a in range(5):
        for b in range(6):
            m.box((-0.96 + a * 0.09, 1.28 + b * 0.09, z + 0.142), (0.035, 0.035, 0.02), "metal" if (a * b) % 3 else "wire_red", None, (0, 0, 0, 1), 0.004)
    m.box((0.80, 1.62, z + 0.06), (0.46, 0.40, 0.10), "frame", None, (0.2, 0, 0, 1), 0.012)
    # Kit lashed to the foot of the wall.
    for x, y, w, h, d, slot in ((-0.98, 0.26, 0.62, 0.46, 0.42, "case"), (-0.94, 0.62, 0.5, 0.24, 0.36, "case"), (0.98, 0.30, 0.6, 0.56, 0.44, "case")):
        m.box((x, y, z + 0.08 + d / 2), (w, h, d), slot, None, (0.5, 0, 0, 1), 0.02)
        for u in (-0.3, 0.3):
            m.box((x + u * w, y, z + 0.08 + d / 2), (0.04, h + 0.012, d + 0.012), "strap", None, (0, 0, 0, 1), 0.004)


def ramp():
    """From its hinge back (z 0 to RAMP): the floor goes on over it, its outside is the belly's skin."""
    m = Mesh()
    half = HALF - 0.03
    m.face([(-half, 0, RAMP), (half, 0, RAMP), (half, 0, 0), (-half, 0, 0)], "floor", (0.5, 0, 0, 1), [(-half, RAMP), (half, RAMP), (half, 0), (-half, 0)])
    for k in range(16):
        z = 0.14 + k * (RAMP - 0.3) / 15
        m.box((0, 0.008, z), (half * 2 - 0.12, 0.016, 0.035), "metal", None, (0.5, 0, 0, 1), 0.005)
    for x in (-half + 0.03, half - 0.03):
        m.box((x, 0.03, RAMP / 2), (0.06, 0.12, RAMP), "frame", None, (0.5, 0, 0, 1), 0.012)
    # A yellow edge at the lip, worn.
    m.box((0, 0.004, RAMP - 0.05), (half * 2 - 0.1, 0.02, 0.09), "yellow", None, (0.5, 0, 0, 1), 0.004)
    # The skin below, bellied, and the ribs inside it.
    rows = [[(half * math.cos(PI * j / 16), -0.10 - 0.16 * math.sin(PI * j / 16) * (1 - 0.45 * i / 8), RAMP * i / 8) for j in range(17)] for i in range(9)]
    m.patch(rows, "paint", lambda i, j, p: (p[0] + 160, p[2] + 25), lambda p, n: (0.75, 0.1, 0, 1), False, True)
    for z, f in ((0.0, True), (RAMP, False)):
        i = 0 if f else 8
        ring = [(half, 0.0, z)] + rows[i] + [(-half, 0.0, z)]
        m.face(ring if not f else ring[::-1], "frame", (0.5, 0, 0, 1))
    for s in (-1, 1):
        m.face([(s * half, 0, 0), (s * half, 0, RAMP), (s * half, -0.10, RAMP), (s * half, -0.10, 0)] if s < 0 else [(s * half, 0, RAMP), (s * half, 0, 0), (s * half, -0.10, 0), (s * half, -0.10, RAMP)], "frame", (0.5, 0, 0, 1))
    # Toes that lie on the ground.
    for x in (-0.95, 0.0, 0.95):
        m.box((x, -0.035, RAMP + 0.10), (0.5, 0.03, 0.26), "metal", turned(0, -0.10), (0.5, 0, 0, 1), 0.008)
    m.write(OUT, "ramp")


def door():
    """The cargo door, hung at its far end: from there forward (z 0 to -3.1)."""
    m = Mesh()
    long, half = 3.12, HALF - 0.02
    rows = [[(half * (1 - 0.05 * i / 8) * math.cos(PI * j / 16), -0.06 - 0.17 * math.sin(PI * j / 16) * (1 - 0.3 * i / 8), -long + long * i / 8) for j in range(17)] for i in range(9)]
    m.patch(rows, "paint", lambda i, j, p: (p[0] + 170, p[2] + 32), lambda p, n: (0.6, 0.05, 0, 1), False, True)
    inner = [[(p[0], 0.0, p[2]) for p in r] for r in rows]
    m.patch(inner, "frame", None, lambda p, n: (0.4, 0, 0, 1))
    for i in (0, 8):
        ring = rows[i] + [(-half, 0, rows[i][0][2]), (half, 0, rows[i][0][2])]
        m.face(ring[::-1] if i == 0 else ring, "frame", (0.4, 0, 0, 1))
    for k in range(7):
        m.box((0, 0.035, -long + 0.1 + k * (long - 0.2) / 6), (half * 2 - 0.1, 0.07, 0.05), "frame", None, (0.35, 0, 0, 1), 0.01)
    for x in (-0.8, 0.0, 0.8):
        m.box((x, 0.05, -long / 2), (0.05, 0.09, long - 0.1), "frame", None, (0.35, 0, 0, 1), 0.01)
    m.write(OUT, "door")


# ---- The strip

def strip():
    """A hard strip on a low plateau: the runway ahead of the plane, the apron it stands on, the plain
    round them falling away at its edge, and what stands about."""
    m = Mesh()
    ahead, behind, wide = 420.0, 120.0, 15.0

    def ground(x, z):
        d = math.hypot(x * 1.15, z * 0.92)
        y = -0.03 + 1.6 * noise(x / 70 + 3, z / 70) * smooth(26, 90, abs(x)) + 0.35 * noise(x / 14, z / 14, 2) * smooth(17, 40, abs(x))
        y = max(y, -0.03 - 0.4 * smooth(20, 60, abs(x)))
        return y - 46.0 * smooth(430, 640, d) ** 1.4
    cols, rings, rows = 144, [], []
    r = 0.0
    while r < 680:
        rings.append(r)
        r += 2.5 if r < 40 else (6 if r < 150 else 14)
    for r in rings[1:]:
        rows.append([(math.cos(2 * PI * j / cols) * r, ground(math.cos(2 * PI * j / cols) * r, math.sin(2 * PI * j / cols) * r), math.sin(2 * PI * j / cols) * r) for j in range(cols)])
    m.patch([[(0.001 * math.cos(2 * PI * j / cols), ground(0, 0), 0.001 * math.sin(2 * PI * j / cols)) for j in range(cols)]] + rows, "sand", lambda i, j, p: (p[0], p[2]), None, True, True)
    # The hard surface: graded gravel rolled flat, its edge worn into the sand.
    steps = 180
    rows = []
    for i in range(steps + 1):
        z = behind - (ahead + behind) * i / steps
        edge = wide + 1.2 * noise(z / 9, 5.0) + 0.5 * noise(z / 2.3, 1.0)
        apron = 17 * smooth(-34, -20, z) * smooth(44, 30, z)
        rows.append([(lerp(-edge - apron * 0.3, edge + apron, j / 24), 0.004 + 0.012 * noise(z / 6, j * 0.4), z) for j in range(25)])
    m.patch(rows, "hard", lambda i, j, p: (p[0], p[2]), lambda p, n: (smooth(wide - 2.5, wide + 0.4, abs(p[0])), 0, 0, 1), False, False)
    # Painted: the middle line, the edge lights in their housings.
    for k in range(16):
        z = 20 - k * 26
        m.face([(-0.18, 0.024, z), (0.18, 0.024, z), (0.18, 0.024, z - 13), (-0.18, 0.024, z - 13)], "white", (0.5, 0, 0, 1))
    for k in range(19):
        for s in (-1, 1):
            at = (s * 16.6, 0.0, 40 - k * 24)
            m.lathe([(0, 0.10), (0.03, 0.10), (0.05, 0.05), (0.26, 0.045)], at, "y", "yellow", 10)
            m.lathe([(0.26, 0.045), (0.30, 0.06), (0.35, 0.05), (0.38, 0.002)], at, "y", "lamp", 10)
    pick = random.Random(5)
    # Two hangars, a hut and a water tank, off to the side; drums, crates and a generator by the plane.
    for k, z in enumerate((-46.0, 6.0)):
        cx, w, long = 52.0, 11.0, 34.0
        rows = [[(cx + dz, 0.0 + math.sin(PI * j / 28) * 8.2, z + math.cos(PI * j / 28) * w) for j in range(29)] for dz in [long * i / 10 for i in range(11)]]
        m.patch(rows, "tin", lambda i, j, p: (p[0], j * 1.25), lambda p, n: (0.4 + 0.5 * smooth(2.5, 0, p[1]), 0, 0, 1), False, False, True)
        end = [(cx + long, p[1], p[2]) for p in rows[0]]
        m.face(end[::-1], "tin", (0.5, 0, 0, 1))
        m.face([(cx + 0.6, 0, z - w + 0.5), (cx + 0.6, 0, z + w - 0.5), (cx + 0.6, 7.0, z + 3.6), (cx + 0.6, 7.0, z - 3.6)][::-1], "dark")
    m.box((44, 1.5, 34), (6, 3.0, 4.6), "tin", None, (0.6, 0, 0, 1), 0.05)
    m.box((40.99, 1.05, 34.6), (0.04, 2.1, 0.95), "dark", None, (0, 0, 0, 1))
    for s in (-1, 1):
        for q in (-1, 1):
            m.tube([(50 + s * 1.3, 0, 26 + q * 1.3), (50 + s * 0.9, 5.2, 26 + q * 0.9)], 0.07, "metal", 8)
    m.lathe([(0, 0.002), (0.02, 1.5), (2.2, 1.5), (2.7, 0.5), (2.75, 0.002)], (50, 5.2, 26), "y", "tin", 24, lambda p, n: (0.6, 0, 0, 1))
    for k in range(9):
        x, z = 7.6 + (k % 3) * 0.66 + pick.uniform(-0.05, 0.05), 12.5 + (k // 3) * 0.66
        m.lathe([(0, 0.002), (0.0, 0.29), (0.02, 0.30), (0.28, 0.29), (0.30, 0.305), (0.32, 0.29), (0.57, 0.29), (0.59, 0.305), (0.61, 0.29), (0.87, 0.30), (0.885, 0.28), (0.86, 0.27), (0.86, 0.002)], (x, 0.0, z), "y", "drum", 20, lambda p, n: (0.5, 0, 0, 1))
    for x, y, z, w, h, d, a in ((-7.8, 0.45, 15.2, 1.2, 0.9, 1.0, 0.2), (-7.7, 1.25, 15.2, 1.0, 0.7, 0.9, 0.5), (-9.4, 0.5, 14.4, 1.3, 1.0, 1.1, -0.1), (-8.9, 0.4, 17.0, 1.1, 0.8, 0.8, 0.9)):
        m.box((x, y, z), (w, h, d), "case", turned(a), (0.6, 0, 0, 1), 0.02)
        for u in (-0.36, 0.36):
            m.box(add((x, y, z), turned(a)((u * w, 0, 0))), (0.09, h + 0.02, d + 0.02), "case", turned(a), (0.8, 0, 0, 1), 0.01)
    # Chocks by the wheels, and the marshaller's two cones.
    for s in (-1, 1):
        for z in (-1.75, 1.55):
            m.box((s * 2.12, 0.09, z), (0.5, 0.18, 0.2), "yellow", None, (0.6, 0, 0, 1), 0.05)
        m.lathe([(0, 0.21), (0.03, 0.21), (0.03, 0.15), (0.62, 0.03), (0.63, 0.002)], (s * 3.4, 0.0, 12.0), "y", "cone", 16)
    # A windsock on its mast.
    m.tube([(-24, 0, -18), (-24, 6.4, -18)], [0.07, 0.04], "metal", 10)
    m.lathe([(0, 0.44), (0.8, 0.40), (1.6, 0.33), (2.4, 0.24), (3.0, 0.17)], (-24, 6.2, -18), "z", "cone", 16, lambda p, n: (0, 0, 1.0 if int((p[2] + 18) / 0.6) % 2 else 0.0, 1))
    m.write(OUT, "strip")


# ---- The hall the squad comes out of

def hall():
    """A steel hall on the strip's edge, its double door towards the plane: ribs, a lined roof, windows down both sides,
    lockers and benches along the walls, lamps. In the strip's own space (the ground at nought)."""
    m = Mesh()
    pick = random.Random(11)
    z0, z1, w, eave, ridge, t = HALL_FRONT, HALL_BACK, HALL_HALF, 3.1, 4.25, 0.10
    mid, long = (z0 + z1) / 2, z1 - z0
    m.box((0, 0.015, mid), (2 * w, 0.05, long), "floor", None, (0.45, 0, 0, 1))
    m.box((0, 0.01, z0 - 0.9), (4.2, 0.04, 1.8), "floor", None, (0.8, 0, 0, 1), 0.01)
    # The front: a bay each side of the door, and over it; the gable above.
    for s in (-1, 1):
        a, b = DOOR_HALF + 0.08, w
        m.box((s * (a + b) / 2, eave / 2, z0), (b - a, eave, t), "tin", None, (0.45, 0, 0, 1), 0.01)
        m.box((s * (DOOR_HALF + 0.04), DOOR_TALL / 2, z0), (0.10, DOOR_TALL, 0.20), "frame", None, (0.4, 0, 0, 1), 0.012)
        m.box((s * w, eave / 2, z0), (0.16, eave, 0.16), "frame", None, (0.5, 0, 0, 1), 0.015)
        m.box((s * w, eave / 2, z1), (0.16, eave, 0.16), "frame", None, (0.5, 0, 0, 1), 0.015)
    m.box((0, (DOOR_TALL + eave) / 2 + 0.05, z0), (2 * DOOR_HALF + 0.2, eave - DOOR_TALL - 0.1, t), "tin", None, (0.35, 0, 0, 1), 0.01)
    m.box((0, DOOR_TALL + 0.05, z0), (2 * DOOR_HALF + 0.18, 0.10, 0.20), "frame", None, (0.4, 0, 0, 1), 0.012)
    m.box((0, eave / 2, z1), (2 * w, eave, t), "tin", None, (0.45, 0, 0, 1), 0.01)
    for z, out in ((z0 - t / 2, -1), (z0 + t / 2, 1), (z1 - t / 2, -1), (z1 + t / 2, 1)):
        tri = [(-w, eave, z), (w, eave, z), (0, ridge, z)]
        m.face(tri if out > 0 else tri[::-1], "tin", (0.3, 0, 0, 1))
    # The sides: a wall to the sill, windows between posts, a wall over them.
    bays, sill, top = 5, 1.25, 2.35
    for s in (-1, 1):
        m.box((s * w, sill / 2, mid), (t, sill, long), "tin", None, (0.6, 0, 0, 1), 0.01)
        m.box((s * w, (top + eave) / 2, mid), (t, eave - top, long), "tin", None, (0.3, 0, 0, 1), 0.01)
        for k in range(bays + 1):
            m.box((s * w, (sill + top) / 2, lerp(z0 + 0.3, z1 - 0.3, k / bays)), (0.12, top - sill, 0.62), "tin", None, (0.4, 0, 0, 1), 0.01)
        for k in range(bays):
            a, b = lerp(z0 + 0.3, z1 - 0.3, k / bays) + 0.31, lerp(z0 + 0.3, z1 - 0.3, (k + 1) / bays) - 0.31
            m.box((s * w, sill + 0.32, (a + b) / 2), (0.04, 0.04, b - a), "frame", None, (0.3, 0, 0, 1))
            m.box((s * w, (sill + top) / 2, (a + b) / 2), (0.05, top - sill, 0.05), "frame", None, (0.3, 0, 0, 1))
            for y in (sill, top):
                m.box((s * w, y, (a + b) / 2), (0.16, 0.05, b - a), "frame", None, (0.4, 0, 0, 1), 0.01)
    # The roof: two slopes with an overhang, ribs under them, a ridge cap and gutters.
    rise = math.atan2(ridge - eave, w)
    slope = math.hypot(ridge - eave, w) + 0.35
    for s in (-1, 1):
        def lean(q, s=s):
            c, d = math.cos(rise), -s * math.sin(rise)
            return (q[0] * c - q[1] * d, q[0] * d + q[1] * c, q[2])
        at = (s * slope / 2 * math.cos(rise), ridge - slope / 2 * math.sin(rise) + 0.05, mid)
        m.box(at, (slope, 0.06, long + 0.9), "tin", lean, (0.5, 0, 0, 1), 0.01)
        for k in range(8):
            z = lerp(z0 + 0.25, z1 - 0.25, k / 7)
            m.box((at[0], at[1] - 0.10, z), (slope - 0.4, 0.14, 0.07), "frame", lean, (0.2, 0, 0, 1), 0.01)
        m.tube([(s * (w + 0.33), eave - 0.03, z0 - 0.45), (s * (w + 0.33), eave - 0.03, z1 + 0.45)], 0.055, "tin", 8)
        m.tube([(s * (w + 0.33), eave - 0.05, z0 - 0.4), (s * (w + 0.12), eave - 0.4, z0 - 0.12), (s * (w + 0.12), 0.05, z0 - 0.12)], 0.04, "tin", 8)
    m.box((0, ridge + 0.07, mid), (0.36, 0.05, long + 0.9), "metal", None, (0.4, 0, 0, 1), 0.015)
    for k in range(8):
        z = lerp(z0 + 0.25, z1 - 0.25, k / 7)
        m.tube([(-w + 0.1, eave - 0.08, z), (w - 0.1, eave - 0.08, z)], 0.025, "frame", 6)
    # Lamps: two rows of tubes in their trays; one over the door outside, in a cage.
    for x in (-1.9, 1.9):
        for k in range(3):
            z = lerp(z0 + 2.2, z1 - 2.2, k / 2)
            m.box((x, eave - 0.18, z), (0.24, 0.06, 1.5), "white", None, (0.2, 0, 0, 1), 0.01)
            m.box((x, eave - 0.225, z), (0.13, 0.03, 1.4), "lamp")
            for q in (-0.6, 0.6):
                m.tube([(x, eave - 0.15, z + q), (x, eave + 0.35, z + q)], 0.006, "wire", 5)
    m.box((0, DOOR_TALL + 0.36, z0 - 0.16), (0.42, 0.14, 0.18), "dark", None, (0, 0, 0, 1), 0.02)
    m.box((0, DOOR_TALL + 0.28, z0 - 0.17), (0.34, 0.03, 0.13), "lamp")
    for s in (-1, 1):
        m.box((s * (w - 0.35), eave - 0.1, z0 - 0.22), (0.34, 0.26, 0.12), "dark", None, (0, 0, 0, 1), 0.02)
        m.box((s * (w - 0.35), eave - 0.1, z0 - 0.285), (0.28, 0.20, 0.02), "lamp")
    # Along the walls inside: lockers, a bench before them, kit on top.
    for s in (-1, 1):
        for k in range(16):
            z = z0 + 2.4 + k * 0.52
            x = s * (w - 0.34)
            m.box((x, 0.98, z), (0.46, 1.86, 0.50), "tin_green" if s < 0 else "tin_grey", None, (0.4, 0, 0, 1), 0.012)
            m.box((x - s * 0.236, 0.98, z), (0.012, 1.74, 0.44), "tin_green" if s < 0 else "tin_grey", None, (0.15, 0, 0, 1), 0.004)
            m.box((x - s * 0.25, 1.02, z + 0.16), (0.03, 0.13, 0.025), "steel")
            for y in (1.62, 1.66, 1.70):
                m.box((x - s * 0.244, y, z), (0.004, 0.012, 0.22), "dark")
            if pick.random() < 0.45:
                m.box((x + pick.uniform(-0.05, 0.05), 1.91 + 0.13, z), (0.36, 0.26, 0.40), "case", turned(pick.uniform(-0.2, 0.2)), (0.6, 0, 0, 1), 0.02)
        for y, d in ((0.44, 0.0), (0.44, 0.16)):
            m.box((s * (w - 1.02 + d * 1.0), y, mid + 0.6), (0.13, 0.035, 8.2), "case", None, (0.7, 0, 0, 1), 0.01)
        for k in range(5):
            m.box((s * (w - 0.94), 0.22, z0 + 3.0 + k * 1.95), (0.30, 0.42, 0.05), "frame", None, (0.6, 0, 0, 1), 0.01)
    # On the end wall a board with the ground on it, and a clock.
    m.box((0, 1.65, z1 - 0.09), (3.0, 1.5, 0.05), "white", None, (0.2, 0, 0, 1), 0.01)
    for k in range(9):
        a, b = (pick.uniform(-1.4, 1.4), pick.uniform(1.0, 2.3)), (pick.uniform(-1.4, 1.4), pick.uniform(1.0, 2.3))
        m.tube([(a[0], a[1], z1 - 0.118), (b[0], b[1], z1 - 0.118)], 0.006, "wire" if k % 3 else "wire_red", 4)
    # Outside: a mast with its stays, a cooler on the wall, sandbag-high cases by the door.
    m.tube([(w - 0.5, ridge - 0.9, z1 - 1.2), (w - 0.5, ridge + 4.6, z1 - 1.2)], [0.05, 0.02], "metal", 8)
    for k in range(4):
        m.tube([(w - 0.5 - 0.5 + 0.11 * k, ridge + 2.4 + 0.5 * k, z1 - 1.2), (w - 0.5 + 0.5 - 0.11 * k, ridge + 2.4 + 0.5 * k, z1 - 1.2)], 0.012, "metal", 6)
    m.box((-w - 0.32, 2.55, mid), (0.5, 0.62, 0.9), "white", None, (0.6, 0, 0, 1), 0.03)
    m.lathe([(0, 0.24), (0.02, 0.24)], (-w - 0.58, 2.55, mid), "x", "dark", 20)
    for x, y, z, a in ((3.3, 0.42, z0 - 0.75, 0.1), (3.35, 1.12, z0 - 0.72, -0.12), (-3.5, 0.42, z0 - 0.8, -0.08)):
        m.box((x, y, z), (1.1, 0.70, 0.75), "case", turned(a), (0.7, 0, 0, 1), 0.02)
    m.write(OUT, "hall")
    # One leaf of its door, about its hinge.
    m = Mesh()
    wide = DOOR_HALF - 0.02
    # (Round its little window, which has no pane.)
    for x0, x1, y0, y1 in ((0, wide, 0.02, 1.42), (0, wide, 2.02, DOOR_TALL - 0.02), (0, wide / 2 - 0.26, 1.42, 2.02), (wide / 2 + 0.26, wide, 1.42, 2.02)):
        m.box(((x0 + x1) / 2, (y0 + y1) / 2, 0), (x1 - x0, y1 - y0, 0.045), "tin_green", None, (0.35, 0, 0, 1))
    for y in (0.14, 1.05, DOOR_TALL - 0.14):
        m.box((wide / 2, y, 0), (wide - 0.04, 0.11, 0.065), "frame", None, (0.35, 0, 0, 1), 0.008)
    m.box((wide / 2, 1.72, 0), (0.025, 0.60, 0.025), "frame")
    for s in (-1, 1):
        m.tube([(wide - 0.12, 0.92, s * 0.03), (wide - 0.12, 0.92, s * 0.08), (wide - 0.12, 1.20, s * 0.08), (wide - 0.12, 1.20, s * 0.03)], 0.011, "steel", 8)
    m.write(OUT, "hall_leaf")


# ---- The air

def sky():
    """A cloud (a ball seen by its far side, so the eye may be inside it: what is between is the material's),
    the desert as far as the eye reaches from up there, and the wind's streaks past the eye."""
    m = Mesh()
    rows = [[(math.sin(PI * i / 14) * math.cos(2 * PI * j / 28), math.cos(PI * i / 14), math.sin(PI * i / 14) * math.sin(2 * PI * j / 28)) for j in range(28)] for i in range(15)]
    m.patch(rows, "cloud", None, None, True, False)
    m.write(OUT, "cloud")
    m = Mesh()
    rows, r = [], 0.0
    while r < 90000.0:
        r = r * 1.35 + 400.0
        # (It falls away as the earth does, and a little more than the flat ground it meets.)
        rows.append([(math.cos(2 * PI * j / 72) * r, -r * r / 1.27e7, math.sin(2 * PI * j / 72) * r) for j in range(72)])
    m.patch([[(math.cos(2 * PI * j / 72) * 0.01, 0.0, math.sin(2 * PI * j / 72) * 0.01) for j in range(72)]] + rows, "far", lambda i, j, p: (p[0] / 1000.0, p[2] / 1000.0), None, True, False)
    m.write(OUT, "far")
    m = Mesh()
    pick = random.Random(3)
    # Long thin threads round a tube 0.9 to 5 m out, along y (turned to the wind's way each frame).
    for k in range(150):
        a, r = pick.uniform(0, 2 * PI), 0.9 + 4.5 * pick.random() ** 1.3
        w, long, y = 0.0022 * (0.6 + r * 0.5), pick.uniform(0.9, 2.6), pick.uniform(-9, 9)
        c, s = math.cos(a), math.sin(a)
        e = (-s * w, 0, c * w)
        p = (c * r, y, s * r)
        first = pick.random()
        for f in (1, -1):
            m.face([add(p, e, -f), add(p, e, f), add(add(p, e, f), (0, long, 0)), add(add(p, e, -f), (0, long, 0))], "streak", (first, pick.random(), 0, 1), [(0, 0), (1, 0), (1, 1), (0, 1)])
    m.write(OUT, "streaks")


if __name__ == "__main__":
    hull()
    props()
    gear()
    hold()
    ramp()
    door()
    strip()
    hall()
    sky()
