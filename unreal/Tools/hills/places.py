"""What makes a place itself, and that the district's builder does not know: Amman's Citadel with its old walls, its
temple, its domed gateway and the foundations between them, and the Roman theatre cut into the hill across from it.
Every row of Tools/data/relief.json names what it wants of these ("make"). Each takes the ground as it is and adds
to a Site (build.py)."""

import math

from .plan import NOBODY

RUIN, COLUMN, STEP, ROOF = "MI_hill_ruin", "MI_hill_column", "MI_hill_step", "MI_hill_lead"
WARM = ((134, 126, 112, 255), (126, 122, 112, 255), (142, 132, 116, 255), (120, 114, 104, 255))


def make(site, dice):
    told = {}
    for name in site.it.spec.get("make", ()):
        told.update(globals()[name](site, dice))
    return told


def level_line(it, level, box, cell=3.0):
    """The longest line where the ground passes through `level` in a box (x0, z0, x1, z1): its points, some 3 m apart."""
    x0, z0, x1, z1 = box
    links = {}

    def over(x, z):
        return it.surface.land(x, z) - level
    nx, nz = int((x1 - x0) / cell), int((z1 - z0) / cell)
    h = [[over(x0 + i * cell, z0 + j * cell) for i in range(nx + 1)] for j in range(nz + 1)]
    for j in range(nz):
        for i in range(nx):
            cut = {}
            for name, (a, b, p, q) in {"n": (h[j][i], h[j][i + 1], (i, j), (i + 1, j)), "s": (h[j + 1][i], h[j + 1][i + 1], (i, j + 1), (i + 1, j + 1)),
                                       "w": (h[j][i], h[j + 1][i], (i, j), (i, j + 1)), "e": (h[j][i + 1], h[j + 1][i + 1], (i + 1, j), (i + 1, j + 1))}.items():
                if (a > 0) != (b > 0):
                    t = a / (a - b)
                    cut[name] = (round(x0 + (p[0] + (q[0] - p[0]) * t) * cell, 3), round(z0 + (p[1] + (q[1] - p[1]) * t) * cell, 3))
            got = list(cut.values())
            for a, b in zip(got[::2], got[1::2]):
                links.setdefault(a, []).append(b)
                links.setdefault(b, []).append(a)
    best, seen = [], set()
    for start in sorted(links, key=lambda p: len(links[p])):
        if start in seen:
            continue
        line, here = [start], start
        seen.add(start)
        while True:
            ahead = [p for p in links[here] if p not in seen]
            if not ahead:
                break
            here = ahead[0]
            seen.add(here)
            line.append(here)
        if len(line) > len(best):
            best = line
    return best


def even(line, gap):
    """The line again in points `gap` apart."""
    out, left = [line[0]], gap
    for a, b in zip(line, line[1:]):
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        at = 0.0
        while d - at >= left:
            at += left
            left = gap
            out.append((a[0] + (b[0] - a[0]) * at / d, a[1] + (b[1] - a[1]) * at / d))
        left -= d - at
    return out


def free(it, x, z, r=0.0, street=1.5):
    """Whether nothing stands or runs there."""
    if any(it.houses.at(x + dx, z + dz) not in (NOBODY,) and it.houses.at(x + dx, z + dz) not in it.gone for dx in (-r, 0, r) for dz in (-r, 0, r)):
        return False
    g = it.surface.grids[0] if it.surface.grids[0].holds(x, z) else it.surface.grids[1]
    off = it.surface.off[0 if g is it.surface.grids[0] else 1]
    k = min(max(int((z - g.z0) / g.cell + 0.5), 0), g.nz) * (g.nx + 1) + min(max(int((x - g.x0) / g.cell + 0.5), 0), g.nx)
    return off[k] > street


def drum_column(site, x, z, y, r, tall, dice, whole=True):
    """A fluted column of drums on its base; `whole`: with its capital (else broken off)."""
    hue = WARM[dice.randrange(len(WARM))]
    site.box(COLUMN, (x, z), (1.0, 0.0), (r * 1.42, r * 1.42), y - 0.3, y + r * 0.42, hue)
    base = y + r * 0.42
    site.round(COLUMN, x, z, [(r * 1.36, base), (r * 1.40, base + r * 0.12), (r * 1.36, base + r * 0.26), (r * 1.14, base + r * 0.36), (r * 1.20, base + r * 0.52), (r * 1.06, base + r * 0.62)], 26, hue, solid=False)
    at, top = base + r * 0.62, y + tall
    while at < top - 0.05:
        high = min(dice.uniform(1.0, 1.7), top - at)
        k = 1.0 - 0.14 * (at - base) / max(tall, 8.0)
        s = dice.uniform(-0.012, 0.012)
        site.round(COLUMN, x + s, z - s, [(r * k * 0.985, at), (r * k, at + 0.03), (r * (k - 0.012), at + high - 0.03), (r * (k - 0.03), at + high)], 14, hue, solid=False, flutes=20, cap=True)
        at += high
    site.round(COLUMN, x, z, [(r, y - 0.2), (r * 0.9, top)], 8, hue, solid=True) if False else None
    ring = [(r * math.cos(k * math.pi / 4), r * math.sin(k * math.pi / 4)) for k in range(8)]
    for k in range(8):
        p, q = ring[k], ring[(k + 1) % 8]
        for t in (((p[0], y, p[1]), (q[0], y, q[1]), (q[0], top, q[1])), ((p[0], y, p[1]), (q[0], top, q[1]), (p[0], top, p[1]))):
            for w in t:
                site.solid.extend((x + w[0], w[1], z + w[2]))
    if whole:
        # The capital: its bell in two rows of leaves, and the slab on it.
        k = r * 0.86
        site.round(COLUMN, x, z, [(k, top), (k * 1.08, top + 0.05), (k * 1.02, top + 0.10), (k * 1.22, top + 0.38), (k * 1.10, top + 0.44), (k * 1.42, top + 0.86), (k * 1.30, top + 0.92), (k * 1.62, top + 1.12)], 16, hue, solid=False, flutes=8)
        site.box(COLUMN, (x, z), (1.0, 0.0), (r * 1.46, r * 1.46), top + 1.10, top + 1.36, hue)
        return top + 1.36
    return top


def lying_drum(site, x, z, r, long, dice):
    """One of a fallen column's drums, half sunk where it lies."""
    y, a = site.it.height(x, z), dice.uniform(0, 2 * math.pi)
    ca, sa = math.cos(a), math.sin(a)
    n = site.it.surface.tilt(x, z)
    up = r * 0.72

    def put(p):
        # (Its own upright line laid level.)
        lx, ly, lz = p[1], p[0], p[2]
        wx, wz = lx * ca - lz * sa, lx * sa + lz * ca
        return (x + wx, y + up + ly - (n[0] * wx + n[2] * wz) / n[1], z + wz)
    hue = WARM[dice.randrange(len(WARM))]
    site.round(COLUMN, x, z, [(r * 0.97, 0.0), (r, 0.04), (r * 0.98, long - 0.04), (r * 0.94, long)], 14, hue, turn=put, flutes=20)


def low_walls(site, x, z, turn, wide, deep, rooms, dice):
    """The foundations of a building long gone: its outline and the walls between its rooms, broken off at any height."""
    d, o = (math.cos(turn), math.sin(turn)), (-math.sin(turn), math.cos(turn))

    def place(u, v):
        return x + d[0] * u + o[0] * v, z + d[1] * u + o[1] * v
    if not all(free(site.it, *place(u, v), r=1.0, street=1.0) for u in (-wide / 2, 0, wide / 2) for v in (-deep / 2, 0, deep / 2)):
        return 0
    runs = [((-wide / 2, -deep / 2), (wide / 2, -deep / 2)), ((wide / 2, -deep / 2), (wide / 2, deep / 2)), ((wide / 2, deep / 2), (-wide / 2, deep / 2)), ((-wide / 2, deep / 2), (-wide / 2, -deep / 2))]
    for k in range(1, rooms):
        u = -wide / 2 + wide * k / rooms
        runs.append(((u, -deep / 2), (u, deep / 2 - dice.choice((0.0, 1.6)))))
    if deep > 9:
        runs.append(((-wide / 2, 0.0), (wide / 2 - 2.0, 0.0)))
    from .build import wall
    for a, b in runs:
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        n = max(1, int(long / 1.9))
        gap = dice.randrange(n) if n > 3 else -1
        high = dice.uniform(0.35, 1.5)
        for k in range(n):
            high = min(max(high + dice.uniform(-0.45, 0.4), 0.22), 1.9)
            if k == gap:
                continue
            p, q = (place(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in (k, k + 1))
            y0, y1 = site.it.height(*p), site.it.height(*q)
            top = (y0 + y1) / 2 + high
            wall(site, RUIN, p, q, dice.uniform(0.30, 0.36), (y0 - 0.4, y1 - 0.4), (top + dice.uniform(-0.06, 0.06), top + dice.uniform(-0.06, 0.06)), colour=WARM[dice.randrange(4)])
    return len(runs)


def ramparts(site, line, dice, thick=0.95):
    """The old walls along the hill's brow, higher and lower as time left them, a square tower every thirty metres."""
    from .build import wall
    it, pts, made = site.it, even(line, 3.2), 0
    high = 2.0
    since = 0.0
    for k in range(len(pts) - 1):
        a, b = pts[k], pts[k + 1]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        if d < 0.5 or not (free(it, *a, street=2.2) and free(it, *b, street=2.2)):
            since = 20.0
            continue
        nx, nz = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if it.height(m[0] + nx * 3, m[1] + nz * 3) > it.height(m[0] - nx * 3, m[1] - nz * 3):
            nx, nz = -nx, -nz                      # (outwards, downhill)
        high = min(max(high + dice.uniform(-0.55, 0.55), 0.5), 3.4)
        ins = [it.height(p[0] - nx * 1.2, p[1] - nz * 1.2) for p in (a, b)]
        outs = [min(it.height(p[0] + nx * e, p[1] + nz * e) for e in (1.0, 2.0)) - 0.9 for p in (a, b)]
        top = (ins[0] + ins[1]) / 2 + high
        wall(site, RUIN, a, b, thick, tuple(outs), (top, top), colour=WARM[(k // 3) % 4])
        # (Its broken top: a few of the inner stones still up.)
        if dice.random() < 0.55:
            t = dice.uniform(0.25, 0.75)
            c = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            site.box(RUIN, c, ((b[0] - a[0]) / d, (b[1] - a[1]) / d), (dice.uniform(0.4, 1.1), thick * 0.8), top - 0.1, top + dice.uniform(0.25, 0.7), WARM[dice.randrange(4)])
        since += d
        made += 1
        if since > 30.0:
            since = 0.0
            c = (m[0] + nx * 1.5, m[1] + nz * 1.5)
            foot = min(it.height(c[0] + nx * e + nz * s, c[1] + nz * e - nx * s) for e in (0, 3.2) for s in (-3, 0, 3)) - 1.0
            site.box(RUIN, c, ((b[0] - a[0]) / d, (b[1] - a[1]) / d), (3.1, 2.7), foot, top + dice.uniform(0.6, 2.4), WARM[dice.randrange(4)], lean=0.02)
    return made


def temple(site, dice):
    """Hercules' temple: its podium, three columns with the beam still on them, stumps, drums in the grass."""
    it = site.it
    a, b, c, d = (-83.0, -255.0), (-43.0, -265.6), (-37.0, -242.2), (-77.0, -231.4)
    long, deep = math.hypot(b[0] - a[0], b[1] - a[1]), math.hypot(d[0] - a[0], d[1] - a[1])
    u, w = ((b[0] - a[0]) / long, (b[1] - a[1]) / long), ((d[0] - a[0]) / deep, (d[1] - a[1]) / deep)
    m = ((a[0] + c[0]) / 2, (a[1] + c[1]) / 2)
    ground = [it.height(a[0] + u[0] * long * i / 4 + w[0] * deep * j / 3, a[1] + u[1] * long * i / 4 + w[1] * deep * j / 3) for i in range(5) for j in range(4)]
    foot, top = min(ground) - 0.8, max(ground) + 1.15
    for k in range(3):
        site.box(RUIN, m, u, (long / 2 + 0.36 * (2 - k), deep / 2 + 0.36 * (2 - k)), foot, top - 0.30 * (2 - k), WARM[k])
    # The stair up to it, at its eastern end.
    e = (m[0] + u[0] * (long / 2 + 0.7), m[1] + u[1] * (long / 2 + 0.7))
    n = max(3, int((top - it.height(e[0] + u[0] * 3, e[1] + u[1] * 3)) / 0.17))
    for k in range(n):
        p = (e[0] + u[0] * (n - k) * 0.33, e[1] + u[1] * (n - k) * 0.33)
        site.box(STEP, p, u, (0.18, 6.2), foot, top - (n - k) * 0.17 + 0.05)
    front = long / 2 - 1.8
    heads = []
    for k in range(6):
        v = -deep / 2 + 2.0 + (deep - 4.0) * k / 5
        p = (m[0] + u[0] * front + w[0] * v, m[1] + u[1] * front + w[1] * v)
        up = k in (1, 2, 3)
        y = drum_column(site, p[0], p[1], top, 0.68, 9.1 if up else dice.uniform(0.7, 3.2), dice, up)
        if up:
            heads.append((p, y))
    for (p, y), (q, _) in zip(heads, heads[1:]):
        mid, half = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2), math.hypot(q[0] - p[0], q[1] - p[1]) / 2
        site.box(COLUMN, mid, w, (half + (0.75 if q is heads[-1][0] or p is heads[0][0] else 0.0), 0.62), y, y + 0.52, WARM[1])
        site.box(COLUMN, mid, w, (half + 0.8, 0.74), y + 0.52, y + 0.68, WARM[2])
        site.box(COLUMN, mid, w, (half + 0.55, 0.60), y + 0.68, y + 1.25, WARM[0])
    for side in (-1, 1):
        for k in range(1, 9):
            if dice.random() < 0.55:
                p = (m[0] + u[0] * (front - k * 4.0) + w[0] * side * (deep / 2 - 2.0), m[1] + u[1] * (front - k * 4.0) + w[1] * side * (deep / 2 - 2.0))
                drum_column(site, p[0], p[1], top, 0.68, dice.uniform(0.5, 2.6), dice, False)
    # The inner room's walls.
    for v in (-5.2, 5.2):
        for k in range(8):
            p = (m[0] + u[0] * (-long / 2 + 3 + k * 3.0) + w[0] * v, m[1] + u[1] * (-long / 2 + 3 + k * 3.0) + w[1] * v)
            site.box(RUIN, p, u, (1.5, 0.55), top - 0.1, top + dice.uniform(0.4, 2.3), WARM[k % 4])
    for k in range(26):
        t, r = dice.uniform(0, 2 * math.pi), dice.uniform(1.25, 1.9)
        p = (m[0] + math.cos(t) * long * 0.5 * r, m[1] + math.sin(t) * deep * 0.62 * r)
        if free(it, *p, r=1.0):
            lying_drum(site, p[0], p[1], dice.uniform(0.52, 0.68), dice.uniform(0.9, 1.7), dice)


def gateway(site, dice):
    """The Umayyad palace's gateway: a square hall of stone with blind arches round it, and its dome."""
    it = site.it
    c, u = (-125.0, -430.0), (0.884, -0.468)
    w = (-u[1], u[0])
    half, y = 11.5, max(it.height(c[0] + i * 11, c[1] + j * 11) for i in (-1, 0, 1) for j in (-1, 0, 1)) + 0.1
    foot = min(it.height(c[0] + i * 12, c[1] + j * 12) for i in (-1, 0, 1) for j in (-1, 0, 1)) - 1.0
    site.box(RUIN, c, u, (half, half), foot, y + 9.4, WARM[0])
    site.box(RUIN, c, u, (half + 0.35, half + 0.35), y + 9.4, y + 9.85, WARM[1])
    site.box(RUIN, c, u, (half + 0.2, half + 0.2), y + 6.1, y + 6.4, WARM[2])
    for side in range(4):
        out = (u, w, (-u[0], -u[1]), (-w[0], -w[1]))[side]
        run = (-out[1], out[0])
        for k in range(-3, 4):
            if k == 0:
                # The way in, deep in shadow, its arch round.
                for q in range(9):
                    t0 = math.pi * q / 9
                    site.box("MI_hill_dark", (c[0] + out[0] * (half + 0.03) + run[0] * 1.75 * math.cos(t0 + math.pi / 18), c[1] + out[1] * (half + 0.03) + run[1] * 1.75 * math.cos(t0 + math.pi / 18)), run, (0.32, 0.05), foot, y + 3.4 + 1.85 * math.sin(t0 + math.pi / 18), (60, 52, 44, 255), solid=False)
                continue
            p = (c[0] + out[0] * (half + 0.12) + run[0] * k * 3.0, c[1] + out[1] * (half + 0.12) + run[1] * k * 3.0)
            site.box(RUIN, (p[0] + run[0] * 1.3, p[1] + run[1] * 1.3), run, (0.22, 0.16), foot, y + 5.0, WARM[1], solid=False)
            site.box("MI_hill_dark", (p[0] - out[0] * 0.06, p[1] - out[1] * 0.06), run, (0.85, 0.06), y + 1.4, y + 4.4, (96, 84, 68, 255), solid=False)
            site.box("MI_hill_dark", (p[0] - out[0] * 0.06, p[1] - out[1] * 0.06), run, (0.55, 0.06), y + 4.4, y + 4.85, (96, 84, 68, 255), solid=False)
    site.round(RUIN, c[0], c[1], [(7.4, y + 9.8), (7.4, y + 11.6), (7.75, y + 11.7), (7.75, y + 12.0)], 24, WARM[1])
    site.round(ROOF, c[0], c[1], [(7.6, y + 12.0)] + [(7.5 * math.cos(t * math.pi / 22), y + 12.0 + 5.6 * math.sin(t * math.pi / 22)) for t in range(1, 11)] + [(0.12, y + 17.7), (0.1, y + 18.6)], 40, PALE)


PALE = (128, 128, 128, 255)


def church(site, dice):
    """The Byzantine church: two rows of short columns between low walls, its round end to the east."""
    it, m, u = site.it, (-31.0, -333.0), (0.84, -0.54)
    w = (-u[1], u[0])
    low_walls(site, m[0], m[1], math.atan2(u[1], u[0]), 24.0, 15.0, 1, dice)
    for side in (-1, 1):
        for k in range(6):
            p = (m[0] + u[0] * (-9 + k * 3.4) + w[0] * side * 3.6, m[1] + u[1] * (-9 + k * 3.4) + w[1] * side * 3.6)
            up = dice.random() < 0.45
            drum_column(site, p[0], p[1], it.height(*p), 0.27, 3.6 if up else dice.uniform(0.4, 1.9), dice, False)
    for k in range(7):
        t = -math.pi / 2 + math.pi * k / 6
        p = (m[0] + u[0] * (12 + 3.4 * math.cos(t)) + w[0] * 3.4 * math.sin(t), m[1] + u[1] * (12 + 3.4 * math.cos(t)) + w[1] * 3.4 * math.sin(t))
        site.box(RUIN, p, (-math.sin(t) * u[0] + math.cos(t) * w[0], -math.sin(t) * u[1] + math.cos(t) * w[1]), (0.95, 0.4), it.height(*p) - 0.4, it.height(*p) + dice.uniform(0.7, 1.4), WARM[k % 4])


def scatter(it, dice, count, inside):
    """Boulders, stones, bushes and dry grass over the wild ground, by the names of the desert's shapes."""
    from .build import wild
    g, w = it.surface.grids[0], wild(it)[0]
    out = {}
    kinds = (("Grass", 3, 0.66, (0.6, 1.15)), ("Bush", 3, 0.10, (0.5, 1.0)), ("Stone", 5, 0.17, (0.5, 1.5)), ("Boulder", 3, 0.07, (0.35, 0.9)))
    left = count
    for _ in range(count * 30):
        if left <= 0:
            break
        x, z = dice.uniform(g.x0, g.x1), dice.uniform(g.z0, g.z1)
        k = int((z - g.z0) / g.cell + 0.5) * (g.nx + 1) + int((x - g.x0) / g.cell + 0.5)
        if dice.random() > w[k] ** 1.5 or not free(it, x, z, street=0.8):
            continue
        left -= 1
        pick = dice.random()
        for name, many, share, size in kinds:
            pick -= share
            if pick <= 0:
                n = it.surface.tilt(x, z, 1.0)
                out.setdefault("%s_%d" % (name, dice.randrange(many)), []).append([round(q, 3) for q in (x, it.height(x, z) - (0.18 if name == "Boulder" else 0.02), z, dice.uniform(0, 360), dice.uniform(*size), n[0], n[1], n[2])])
                break
    return out


def citadel(site, dice):
    it = site.it
    line = level_line(it, 74.0, (-225, -396, 100, -180))
    walls = ramparts(site, line, dice)
    temple(site, dice)
    gateway(site, dice)
    church(site, dice)
    rooms = 0
    for x, z, turn, wide, deep, n in ((-150, -330, 0.1, 18, 10, 3), (-155, -352, 0.1, 14, 8, 2), (-90, -350, -0.2, 22, 12, 4), (-60, -372, -0.2, 16, 10, 3), (-92, -388, 0.0, 20, 9, 4), (-160, -300, 0.3, 12, 9, 2), (-140, -270, 0.5, 15, 9, 3),
                                      (-20, -300, -0.5, 14, 9, 3), (5, -275, -0.3, 13, 8, 2), (-10, -365, 0.2, 16, 9, 3), (-120, -240, 0.2, 14, 7, 2), (25, -300, -0.2, 12, 8, 2), (-75, -300, -0.25, 17, 10, 3), (-150, -385, 0.0, 14, 9, 2)):
        rooms += low_walls(site, x, z, turn, wide, deep, n, dice)
    for k in range(34):         # single drums and stumps between them
        x, z = dice.uniform(-175, 40), dice.uniform(-392, -225)
        if it.surface.land(x, z) > 73 and free(it, x, z, r=1.5):
            if dice.random() < 0.55:
                lying_drum(site, x, z, dice.uniform(0.3, 0.55), dice.uniform(0.7, 1.5), dice)
            else:
                drum_column(site, x, z, it.height(x, z), dice.uniform(0.28, 0.42), dice.uniform(0.6, 3.4), dice, False)
    return {"ramparts": walls, "rooms": rooms, "scatter": scatter(it, dice, 5200, None)}


def theatre(site, dice):
    """Thirty-three rows in three tiers, cut into the hill; two walks between them, eight stairs up, the wall behind
    the top row, the stage before them and the columns along the square."""
    from .build import wall
    it, b = site.it, site.it.spec["bowls"][0]
    (cx, cz), (fx, fz) = b["at"], b["open"]
    s = math.hypot(fx, fz)
    fx, fz = fx / s, fz / s
    face = math.atan2(fz, fx)                    # the way it looks: the seats lie the other way
    y, r, parts = b["h"], b["in"], 60
    sweep = math.pi * 1.04

    def at(radius, k, up):
        a = face + math.pi - sweep / 2 + sweep * k / parts
        return (cx + radius * math.cos(a), up, cz + radius * math.sin(a))

    def ring(r0, r1, y0, y1, hue, solid=True):
        """A riser at r0 from y0 to y1, and the tread behind it."""
        for k in range(parts):
            a0 = face + math.pi - sweep / 2 + sweep * (k + 0.5) / parts
            tone = tuple(min(255, max(0, h + (k * 7 + int(r0 * 13)) % 9 - 4)) for h in hue[:3]) + (255,)
            site.quad(COLUMN, at(r0, k, y0), at(r0, k + 1, y0), at(r0, k + 1, y1), at(r0, k, y1), (-math.cos(a0), 0, -math.sin(a0)), tone, solid)
            site.quad(COLUMN, at(r0, k, y1), at(r0, k + 1, y1), at(r1, k + 1, y1), at(r1, k, y1), (0, 1, 0), tone, solid)
    ring(r, r + 1.1, y - 0.5, y + 1.25, WARM[1])           # the low wall round the floor of the theatre
    r, y = r + 1.1, y + 1.25
    tops = []
    for rows, walk in ((13, 1.7), (11, 1.7), (9, 0.0)):
        for k in range(rows):
            tops.append((r, y))
            ring(r, r + 0.86, y - 0.02, y + 0.42, WARM[(k * 5) % 4])
            r, y = r + 0.86, y + 0.42
        if walk:
            ring(r, r + walk, y - 0.02, y + 0.02, WARM[2])
            r += walk
            ring(r, r + 0.05, y, y + 1.9, WARM[3])
            y += 1.9
    # The stairs up through the rows: half a seat's height each step.
    for n in range(9):
        a = face + math.pi - sweep / 2 + sweep * (n + 0.5) / 9
        ux, uz = math.cos(a), math.sin(a)
        for r0, y0 in tops:
            for q in range(2):
                p = (cx + ux * (r0 - 0.43 + 0.43 * q + 0.215), cz + uz * (r0 - 0.43 + 0.43 * q + 0.215))
                site.box(STEP, p, (ux, uz), (0.225, 0.62), y0 - 0.3, y0 + 0.21 * (q + 1), PALE)
    # The wall round the top, down to the ground outside.
    for k in range(parts):
        p, q = at(r + 0.6, k, 0), at(r + 0.6, k + 1, 0)
        a0 = face + math.pi - sweep / 2 + sweep * (k + 0.5) / parts
        low = min(it.height(p[0] + math.cos(a0) * e, p[2] + math.sin(a0) * e) for e in (1.5, 3.0)) - 1.0
        wall(site, RUIN, (p[0], p[2]), (q[0], q[2]), 0.6, (min(low, y - 1), min(low, y - 1)), (y + 2.2 + 0.3 * math.sin(k * 1.7), y + 2.2 + 0.3 * math.sin(k * 1.7)), colour=WARM[(k // 4) % 4])
    # Its two flanks, stepped down with the seats.
    for k, way in ((0, -1), (parts, 1)):
        for r0, y0 in tops[::3] + [(r - 0.5, y - 0.2)]:
            p, q = at(r0, k, 0), at(r0 + 2.7, k, 0)
            wall(site, RUIN, (p[0], p[2]), (q[0], q[2]), 0.55, (b["h"] - 1.2, b["h"] - 1.2), (y0 + 1.5, y0 + 1.5), colour=WARM[1])
    # The floor, the stage, the wall behind it as high as it still stands, columns before the square.
    run = (-fz, fx)
    m = (cx + fx * 9.0, cz + fz * 9.0)
    site.box(STEP, (cx + fx * 4, cz + fz * 4), run, (13.0, 5.5), b["h"] - 0.8, b["h"] + 0.03)
    site.box(STEP, (m[0] + fx * 3.0, m[1] + fz * 3.0), run, (17.0, 2.8), b["h"] - 0.8, b["h"] + 1.25, WARM[2])
    for k in range(-8, 9):
        high = 2.2 + 2.6 * abs(math.sin(k * 1.3)) if abs(k) not in (0, 4) else 0.0
        if high:
            p = (m[0] + fx * 6.6 + run[0] * k * 2.1, m[1] + fz * 6.6 + run[1] * k * 2.1)
            site.box(RUIN, p, run, (1.05, 0.7), b["h"] - 0.8, b["h"] + 1.2 + high, WARM[k % 4])
    for k in range(-9, 10):
        p = (cx + fx * 27.0 + run[0] * k * 3.4, cz + fz * 27.0 + run[1] * k * 3.4)
        if free(it, *p, r=0.6, street=0.2):
            whole = k % 5 != 0
            top = drum_column(site, p[0], p[1], it.height(*p), 0.36, 5.2 if whole else dice.uniform(1.0, 3.0), dice, whole)
            if whole and (k + 1) % 5 != 0 and k < 9:
                q = (p[0] + run[0] * 1.7, p[1] + run[1] * 1.7)
                if free(it, q[0] + run[0] * 1.7, q[1] + run[1] * 1.7, r=0.6, street=0.2):
                    site.box(COLUMN, q, run, (1.75, 0.36), top, top + 0.55, WARM[1])
    return {"theatre": len(tops)}
