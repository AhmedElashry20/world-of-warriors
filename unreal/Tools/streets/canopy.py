"""What one sees overhead under a roof that stands open over a lane (a market's, a passage's), as such roofs are built today:
steel beams, purlins across them, ribbed sheet on those, and a line of LED tubes. The first version drew such roofs from above
only, and from below one saw the sky. Each is cut to its own roof's outline: its middle is the roof's, its foot the street's
level. import_canopies.py sets them down."""

import json
import math
import os
import random

from kit import Shape, rgb, shade

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
STEEL, SHEET = rgb("#3b4046"), ("#a9adb0", "#b4b8ba", "#9fa4a8", "#aeb1b0")
SLAB = 0.3          # how thick the roof is
BOARD = 0.46        # how far under its top the sheet lies


def roofs(city):
    """The district's open roofs: [name, middle, outline about it, height]. None on hills: those lie where they were lifted to."""
    own = os.path.join(REPO, "unreal", "Import", "Cities", city, "map.json")
    path = own if os.path.exists(own) else os.path.join(REPO, "data", "maps", city + ".json")
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = []
    for b in data.get("buildings", []):
        if b.get("kind") != "roof":
            continue
        p = [(q[0], q[1]) for q in b["poly"]]
        m = (sum(q[0] for q in p) / len(p), sum(q[1] for q in p) / len(p))
        out.append(("canopy_%s_%d" % (city, len(out)), m, [(x - m[0], z - m[1]) for x, z in p], float(b["height"])))
    return out


def crossed(poly, o, d):
    """Where the line from `o` along `d` lies in `poly`: [(from, to)] along it."""
    hits = []
    for k, a in enumerate(poly):
        b = poly[(k + 1) % len(poly)]
        sa, sb = [(p[0] - o[0]) * d[1] - (p[1] - o[1]) * d[0] for p in (a, b)]
        if (sa > 0) != (sb > 0):
            t = sa / (sa - sb)
            x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            hits.append((x - o[0]) * d[0] + (z - o[1]) * d[1])
    hits.sort()
    return [(hits[k], hits[k + 1]) for k in range(0, len(hits) - 1, 2) if hits[k + 1] - hits[k] > 0.3]


def canopy(name, poly, high):
    s = Shape(name, "metal")
    r = random.Random(name)
    edges = [(a, poly[(k + 1) % len(poly)]) for k, a in enumerate(poly)]
    a, b = max(edges, key=lambda e: math.dist(*e))
    u = ((b[0] - a[0]) / math.dist(a, b), (b[1] - a[1]) / math.dist(a, b))
    # (Beams and ribs go the short way, purlins the long.)
    low = lambda w: min(p[0] * w[0] + p[1] * w[1] for p in poly)  # noqa: E731
    spread = lambda w: max(p[0] * w[0] + p[1] * w[1] for p in poly) - low(w)  # noqa: E731
    v = (-u[1], u[0])
    if spread(v) > spread(u):
        u, v = v, u
    on = lambda p, q, y: (u[0] * p + v[0] * q, y, u[1] * p + v[1] * q)  # noqa: E731
    u0, v0, long_, wide = low(u), low(v), spread(u), spread(v)

    # The sheet, seen from below: a rib every quarter of a metre, sheets a metre wide, each a little its own shade.
    n = max(1, round(long_ / 0.25))
    step = long_ / n
    y0, y1 = high - BOARD, high - BOARD + 0.035
    for k in range(n):
        p = u0 + k * step
        s.of("metal", shade(rgb(SHEET[(k // 4 * 7) % 4]), 0.9 + 0.12 * random.Random("%s %d" % (name, k // 4)).random()))
        for q0, q1 in crossed(poly, (u[0] * (p + step / 2), u[1] * (p + step / 2)), v):
            for (a0, ya), (a1, yb) in zip(((0.0, y0), (0.5, y0), (0.58, y1), (0.92, y1)), ((0.5, y0), (0.58, y1), (0.92, y1), (1.0, y0))):
                rise = (yb - ya) / ((a1 - a0) * step)
                m = math.hypot(rise, 1.0)
                s.quad(on(p + a0 * step, q0, ya), on(p + a1 * step, q0, yb), on(p + a1 * step, q1, yb), on(p + a0 * step, q1, ya), (u[0] * rise / m, -1 / m, u[1] * rise / m))
    # Purlins.
    n = max(2, round(wide / 1.15))
    for k in range(n):
        q = v0 + (k + 0.5) * wide / n
        for p0, p1 in crossed(poly, (v[0] * q, v[1] * q), u):
            s.of("metal", shade(STEEL, 1.25))
            s.beam(on(p0 + 0.04, q, y0 - 0.055), on(p1 - 0.04, q, y0 - 0.055), 0.06, 0.1, 0.004)
    # Beams: two flanges and a web.
    y = y0 - 0.115
    n = max(2, round(long_ / 4.2) + 1)
    for k in range(n):
        p = u0 + min(max(k * long_ / (n - 1), 0.25), long_ - 0.25)
        for q0, q1 in crossed(poly, (u[0] * p, u[1] * p), v):
            s.of("metal", STEEL)
            for up, w, t_ in ((0.0, 0.14, 0.012), (-0.2, 0.14, 0.012), (-0.1, 0.012, 0.19)):
                s.beam(on(p, q0 + 0.05, y + up), on(p, q1 - 0.05, y + up), w, t_, 0.002)
    # A deep edge all round, folded of the same steel.
    s.of("metal", shade(STEEL, 0.9))
    round_ = 1.0 if sum(p[0] * q[1] - q[0] * p[1] for p, q in edges) > 0 else -1.0
    for a, b in edges:
        e = math.dist(a, b)
        if e > 0.6:
            d = ((b[0] - a[0]) / e, (b[1] - a[1]) / e)
            into = (-d[1] * round_ * 0.045, d[0] * round_ * 0.045)
            top, foot = high - SLAB - 0.004, y - 0.24
            s.beam((a[0] + into[0], (top + foot) / 2, a[1] + into[1]), (b[0] + into[0], (top + foot) / 2, b[1] + into[1]), 0.07, top - foot, 0.006)
    # LED tubes in a line down the middle (two where it is wide), on a tray hung from the beams.
    for q in ([v0 + wide * 0.5] if wide < 9.0 else [v0 + wide * 0.3, v0 + wide * 0.7]):
        for p0, p1 in crossed(poly, (v[0] * q, v[1] * q), u):
            many = max(1, round((p1 - p0) / 4.2))
            for j in range(many):
                p = p0 + (p1 - p0) * (j + 0.5) / many
                h = y - 0.27
                s.of("metal", "#d8dadb")
                s.beam(on(p - 0.62, q, h), on(p + 0.62, q, h), 0.075, 0.045, 0.004)
                s.of("glow", "#eef4ff")
                s.beam(on(p - 0.59, q, h - 0.032), on(p + 0.59, q, h - 0.032), 0.05, 0.022, 0.004)
                s.of("cable", "#1c1c1c")
                for side in (-0.5, 0.5):
                    s.pole(on(p + side, q, h), on(p + side, q, y0 - 0.1), 0.003, 5, caps=False)
                if j % 2 == 0:
                    s.bulb(on(p, q, h - 0.2), (0.86, 0.93, 1.0))
    return s


def make():
    folder = os.path.join(REPO, "data", "maps")
    cities = sorted(f[:-5] for f in os.listdir(folder) if f.endswith(".json"))
    return [canopy(name, poly, high) for c in cities for name, _, poly, high in roofs(c)]
