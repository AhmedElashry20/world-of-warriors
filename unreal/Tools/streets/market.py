"""What a market is made of: frames under cloth, tables, crates of fruit, sacks of spice, copper, lanterns,
bread, books, clothes, handcarts. Each `make` returns the finished shapes (kit.py)."""

import math
import random

from kit import TAU, Shape, add, at, curve, mix, mul, rgb, shade, unit

WOODS = ("#8a6a48", "#7a5a3c", "#94765a", "#6e5136", "#8c7258")
IRON, STEEL, GALV = "#4a4642", "#8f8f8c", "#a4a8a8"
FRUIT = {
    # its colours, its size across, squash, dent
    "orange": (("#e2801a", "#ea8e22", "#d97412"), 0.076, 0.95, 0.12),
    "tomato": (("#c22d1c", "#b8281a", "#cc3d20"), 0.068, 0.82, 0.2),
    "lemon": (("#e6c62e", "#dcbc28", "#ecd040"), 0.055, 1.2, 0.0),
    "apple": (("#a8241e", "#b63a22", "#8c1c1c"), 0.074, 0.9, 0.3),
    "green_apple": (("#8fae3a", "#9cb848", "#84a032"), 0.072, 0.9, 0.3),
    "potato": (("#a8834c", "#9c7842", "#b48e58"), 0.075, 0.78, 0.0),
    "onion": (("#a8522e", "#9c4830", "#b86a3c"), 0.07, 0.9, 0.05),
    "eggplant": (("#2c1a34", "#33203c", "#241428"), 0.085, 1.5, 0.0),
    "pomegranate": (("#a83a34", "#b85040", "#9c302c"), 0.088, 0.95, 0.05),
    "lime": (("#6c9a2a", "#78a434", "#5e8a24"), 0.05, 1.05, 0.0),
    "mango": (("#d8a030", "#c8852a", "#a8a034"), 0.09, 1.25, 0.0),
    "guava": (("#c4c25a", "#b8b84c", "#d0ca68"), 0.065, 1.1, 0.0),
    "date": (("#4a2414", "#5a2c18", "#3c1c10"), 0.034, 1.35, 0.0),
    "pepper": (("#4a8a2a", "#a8301c", "#5a9634"), 0.07, 1.2, 0.2),
}


def wood(r):
    return shade(rgb(r.choice(WOODS)), r.uniform(0.85, 1.12))


def crate(s, c, w, d, h, r, col=None):
    """A slatted box of palm ribs or thin boards, open above: `c` its middle on what it stands on."""
    x, y, z = c
    s.of("wood", col or wood(r))
    t = 0.012
    s.box((x, y + 0.012, z), (w, 0.012, d), 0.0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            s.box((x + sx * (w / 2 - 0.014), y + h / 2, z + sz * (d / 2 - 0.014)), (0.024, h, 0.024), 0.002)
    n = max(2, int(h / 0.075))
    for k in range(n):
        yy = y + 0.035 + (h - 0.05) * k / (n - 1)
        s.of("wood", shade(col or wood(r), r.uniform(0.88, 1.1)))
        for sz in (-1, 1):
            s.box((x, yy, z + sz * (d / 2 - 0.001)), (w, 0.048, t), 0.002)
        for sx in (-1, 1):
            s.box((x + sx * (w / 2 - 0.001), yy, z), (t, 0.048, d), 0.002)
    return s


def heap(s, c, w, d, rise, kind, r, tilt=0.0):
    """Fruit piled over a rectangle, highest in its middle."""
    cols, across, squash, dent = FRUIT[kind]
    nx, nz = max(1, int(w / (across * 0.98))), max(1, int(d / (across * 0.86)))
    fine = across > 0.045
    for j in range(nz):
        for i in range(nx):
            u, v = (i + 0.5 + 0.5 * (j % 2) - 0.25) / nx, (j + 0.5) / nz
            if u > 1:
                continue
            up = rise * (1 - (2 * u - 1) ** 2) * (1 - (2 * v - 1) ** 2)
            col = shade(rgb(r.choice(cols)), r.uniform(0.86, 1.08))
            s.of("skin", col)
            p = (c[0] + (u - 0.5) * w * 0.96 + r.uniform(-1, 1) * across * 0.06, c[1] + up + r.uniform(-0.006, 0.008) - (v - 0.5) * d * tilt, c[2] + (v - 0.5) * d * 0.94)
            with s.go(at(*p, yaw=r.uniform(0, 360), pitch=r.uniform(-50, 50), roll=r.uniform(-50, 50))):
                s.ball((0, 0, 0), across / 2 * r.uniform(0.92, 1.06), 9 if fine else 6, 6 if fine else 4, squash, dent)
    return s


def greens(s, c, w, d, r, col="#4c7a2c", tall=0.12):
    """Bunches of herbs: many thin leaves, standing out of a crate."""
    n = int(w * d * 900)
    for _ in range(n):
        x, z = c[0] + r.uniform(-w, w) / 2, c[2] + r.uniform(-d, d) / 2
        a, lean, h = r.uniform(0, TAU), r.uniform(0.1, 0.7), tall * r.uniform(0.7, 1.4)
        s.of("leaf", shade(rgb(col), r.uniform(0.6, 1.25)))
        with s.go(at(x, c[1], z, yaw=math.degrees(a))):
            wide = r.uniform(0.02, 0.045)
            s.sheet(lambda u, v, L=lean, H=h, W=wide: ((u - 0.5) * W * math.sin(math.pi * min(1, v * 1.02 + 0.03)), H * (v - 0.35 * v * v * L), H * L * v * v), 1, 3)
    return s


def sack(s, c, r0, h, r, fill=None, col="#a88a5e", cone=0.6):
    """An open sack with its neck rolled down, full to the top with `fill` (a colour)."""
    x, y, z = c
    s.of("sack", shade(rgb(col), r.uniform(0.85, 1.1)))
    f = [r.uniform(0.96, 1.05) for _ in range(8)]
    prof = [(0.0, 0.0), (r0 * 0.86, 0.0), (r0 * 1.0 * f[0], h * 0.1), (r0 * 1.06 * f[1], h * 0.35), (r0 * 1.02 * f[2], h * 0.65), (r0 * 0.97, h * 0.86),
            (r0 * 1.04, h * 0.88), (r0 * 1.12, h * 0.93), (r0 * 1.1, h * 1.0), (r0 * 1.0, h * 1.03), (r0 * 0.9, h * 0.98), (r0 * 0.88, h * 0.9)]
    with s.go(at(x, y, z, yaw=r.uniform(0, 360))):
        s.lathe(prof, 18, 80)
        if fill:
            s.of("grain", fill)
            s.lathe([(r0 * 0.9, h * 0.9), (r0 * 0.55, h * (0.9 + 0.19 * cone)), (r0 * 0.2, h * (0.9 + 0.32 * cone)), (0.0, h * (0.9 + 0.37 * cone))], 18, 80)
    return s


def full_sack(s, c, r, length=0.75, wide=0.42, col="#b09468", lying=True, yaw=0.0, mat="sack"):
    """A tied sack of grain, lying or standing."""
    s.of(mat, shade(rgb(col), r.uniform(0.85, 1.12)))
    e1, e2 = r.uniform(0.9, 1.1), r.uniform(0.9, 1.1)

    def f(u, v):
        a = TAU * u
        x = (v - 0.5) * length
        q = abs(2 * v - 1)
        k = (1 - q ** 5) ** 0.5
        ww, hh = wide / 2 * (0.62 + 0.38 * k), 0.13 * k * (e1 if v < 0.5 else e2) + 0.008
        ca, sa = math.cos(a), math.sin(a)
        n = 0.75
        return (x * (1 - 0.05 * abs(ca)), hh * math.copysign(abs(sa) ** n, sa) + 0.14, -ww * math.copysign(abs(ca) ** n, ca))
    turn = at(*c, yaw=yaw) if lying else at(c[0], c[1] + length / 2 - 0.02, c[2], yaw=yaw).then(at(0, 0, 0, roll=90)).then(at(0, -0.14, 0))
    with s.go(turn):
        s.sheet(f, 16, 14, uv=lambda u, v: (u * 1.3, v * length))
    return s


def bowl(s, c, r0, h, col, mat="brass"):
    s.of(mat, col)
    with s.go(at(*c)):
        s.lathe([(0, 0.004), (r0 * 0.5, 0.004), (r0 * 0.82, h * 0.45), (r0, h), (r0 * 0.96, h), (r0 * 0.78, h * 0.5), (r0 * 0.45, 0.014), (0, 0.014)], 18, 40)
    return s


def table(s, w, d, h, r, col=None, trestle=False, cloth=None, x=0.0, z=0.0):
    """A market table: planks on legs or trestles, with a cloth down its front when `cloth` is given (its paint)."""
    n = max(2, int(d / 0.16))
    for k in range(n):
        s.of("wood", shade(col or wood(r), r.uniform(0.85, 1.1)))
        s.box((x + r.uniform(-0.012, 0.012), h - 0.014, z - d / 2 + d * (k + 0.5) / n), (w, 0.026, d / n - 0.006), 0.003)
    s.of("wood", wood(r))
    for sx in (-1, 1):
        if trestle:
            for sz in (-1, 1):
                s.beam((x + sx * (w / 2 - 0.22), h - 0.03, z + sz * 0.05), (x + sx * (w / 2 - 0.22), 0.0, z + sz * (d / 2 - 0.02)), 0.05, 0.04)
            s.beam((x + sx * (w / 2 - 0.22), h * 0.35, z - d * 0.33), (x + sx * (w / 2 - 0.22), h * 0.35, z + d * 0.33), 0.04, 0.03)
        else:
            for sz in (-1, 1):
                s.box((x + sx * (w / 2 - 0.05), (h - 0.03) / 2, z + sz * (d / 2 - 0.05)), (0.06, h - 0.03, 0.06), 0.005)
            s.beam((x + sx * (w / 2 - 0.05), h - 0.08, z - d / 2 + 0.05), (x + sx * (w / 2 - 0.05), h - 0.08, z + d / 2 - 0.05), 0.03, 0.09)
    s.beam((x - w / 2 + 0.05, h - 0.08, z + d / 2 - 0.05), (x + w / 2 - 0.05, h - 0.08, z + d / 2 - 0.05), 0.03, 0.09)
    if cloth:
        p1, p2 = r.uniform(0, 9), r.uniform(0, 9)
        s.of("cloth", cloth if cloth != "paint" else (1, 1, 1), 1.0 if cloth == "paint" else 0.0)

        def front(u, v):
            drop = (h - 0.06) * v
            fold = 0.028 * v ** 0.6 * (math.sin(u * w * 13 + p1) + 0.5 * math.sin(u * w * 29 + p2))
            return (x + (u - 0.5) * (w + 0.02), h + 0.006 - drop, z + d / 2 + 0.014 + fold + 0.01)
        s.sheet(front, int(w * 26), 7, True, uv=lambda u, v: (u * w, v * h), sway=lambda u, v: 0.25 * v * v)
        s.sheet(lambda u, v: (x + (0.5 - u) * (w + 0.02), h + 0.006, z - d / 2 + v * (d + 0.024)), 8, 4, uv=lambda u, v: (u * w, v * d))
        for sx in (-1, 1):
            s.sheet(lambda u, v, sx=sx: (x + sx * (w / 2 + 0.012 + 0.016 * v * math.sin(u * d * 14 + p2)), h + 0.006 - (h - 0.12) * v, z + sx * (0.5 - u) * d), int(d * 20), 6, True,
                    uv=lambda u, v: (u * d, v * h), sway=lambda u, v: 0.2 * v * v)
    return s


def canopy(s, w, d, front, back, r, stripes=None, sag=0.12, valance=0.22, mat="cloth", out=0.35):
    """Cloth over four corners, falling to the front, sagging between them, with a cut edge hanging before
    it. `stripes`: pairs of colours; None: all in the instance's paint."""
    x0, x1, z0, z1 = -w / 2 - 0.08, w / 2 + 0.08, -d / 2 - 0.05, d / 2 + out
    n = max(1, int(round((x1 - x0) / 0.3))) if stripes else 1
    ph = r.uniform(0, 9)

    def top(u, v):
        y = back + (front - back) * v
        y -= sag * 4 * u * (1 - u) * (0.4 + 0.6 * v) * (0.6 + 0.4 * math.sin(math.pi * v)) + 0.012 * math.sin(u * 23 + ph) * math.sin(v * 9 + ph)
        return (x0 + (x1 - x0) * u, y, z0 + (z1 - z0) * v)
    for k in range(n):
        if stripes:
            s.of(mat, stripes[k % len(stripes)])
        else:
            s.of(mat, (1, 1, 1), 1.0)
        a, b = k / n, (k + 1) / n
        cut = max(2, int(24 / n))
        s.sheet(lambda u, v: top(a + (b - a) * u, v), cut, 9, True, uv=lambda u, v: ((a + (b - a) * u) * w, v * (z1 - z0)), sway=lambda u, v: 0.35 * math.sin(math.pi * v) * (4 * (a + (b - a) * u) * (1 - a - (b - a) * u)))
        if valance:
            def hang(u, v):
                q = a + (b - a) * u
                p = top(q, 1.0)
                scallop = 1.0 - 0.28 * abs(math.sin(math.pi * q * n)) if stripes else 1.0 - 0.06 * abs(math.sin(q * 31))
                return (p[0], p[1] - valance * v * (1.18 - scallop * 0.35) - 0.004, p[2] + 0.02 * v * math.sin(q * 37 + ph) + 0.004)
            s.sheet(hang, max(3, cut), 3, True, uv=lambda u, v: ((a + (b - a) * u) * w, v * valance), sway=lambda u, v: 0.2 + 0.9 * v)
    return s


def frame(s, w, d, front, back, r, metal=True):
    """The four posts under a canopy, and the rails between their tops."""
    if metal:
        s.of("metal", shade(rgb(r.choice((STEEL, GALV, "#6b6f70"))), 1.0))
    else:
        s.of("bark", shade(rgb("#8a7050"), r.uniform(0.85, 1.05)))
    q = 0.021 if metal else 0.045
    for sx in (-1, 1):
        for h, z in ((back, -d / 2), (front, d / 2)):
            lean = r.uniform(-0.02, 0.02)
            s.pole((sx * w / 2 + lean, 0.0, z + lean * 0.6), (sx * w / 2, h - 0.02, z), q, 8 if metal else 9, q * (1 if metal else 0.8))
        s.pole((sx * w / 2, back - 0.03, -d / 2 - 0.05), (sx * w / 2, front - 0.03, d / 2 + 0.35), q * 0.8, 7)
    s.pole((-w / 2 - 0.08, back - 0.05, -d / 2), (w / 2 + 0.08, back - 0.05, -d / 2), q * 0.8, 7)
    s.pole((-w / 2 - 0.08, front - 0.05, d / 2), (w / 2 + 0.08, front - 0.05, d / 2), q * 0.8, 7)
    return s


def hanging_bulb(s, x, y, z, drop=0.35):
    """A bare bulb on its flex."""
    s.of("plastic", "#1c1c1c")
    s.tube([(x, y, z), (x + 0.004, y - drop * 0.5, z + 0.003), (x, y - drop, z)], 0.003, 5)
    with s.go(at(x, y - drop - 0.05, z)):
        s.lathe([(0.0, 0.055), (0.014, 0.052), (0.014, 0.0)], 10)
        s.of("glow", "#ffdca8")
        s.ball((0, -0.03, 0), 0.032, 10, 7, 1.12)
    s.bulb((x, y - drop - 0.16, z))
    return s


def label(s, x, y, z, w=0.16, h=0.1, cell=(0, 0), tilt=-12, yaw=0):
    """A price written on card, stuck in the goods (sheet `print`, its row of cards)."""
    from sheets import CARDS
    u0, v0, u1, v1 = CARDS[cell[0] % len(CARDS)]
    s.of("print", (1, 1, 1))
    with s.go(at(x, y, z, yaw=yaw, pitch=tilt)):
        s.quad((-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, h, 0), (-w / 2, h, 0), (0, 0, 1), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
        s.of("print", (0.8, 0.8, 0.78))
        s.quad((w / 2, 0, -0.002), (-w / 2, 0, -0.002), (-w / 2, h, -0.002), (w / 2, h, -0.002), (0, 0, -1), ((u0, v1),) * 4)
    return s


# ---- The stalls

def stall_fruit(k):
    """Fruit and vegetables on a slope of crates under a sheet."""
    s = Shape("stall_fruit_%d" % k, "wood")
    r = random.Random(100 + k)
    w, d = (2.6, 1.5) if k != 1 else (2.2, 1.4)
    frame(s, w, d, 2.15, 2.4, r)
    canopy(s, w, d, 2.15, 2.4, r)
    kinds = r.sample([f for f in FRUIT if f != "date"], 9)
    # Three steps of crates, each leaning to the buyer.
    for row in range(3):
        z, y = 0.52 - row * 0.4, 0.3 + row * 0.24
        s.of("wood", wood(r))
        s.box((0, y - 0.02, z), (w - 0.1, 0.03, 0.38), 0.004)
        for x in (-w / 2 + 0.1, 0, w / 2 - 0.1):
            s.box((x, (y - 0.03) / 2, z), (0.05, y - 0.03, 0.05), 0.004)
        n = int((w - 0.1) / 0.52)
        for i in range(n):
            x = (i + 0.5 - n / 2) * (w - 0.1) / n
            kind = kinds[(row * n + i) % len(kinds)]
            with s.go(at(x, y, z, pitch=14)):
                crate(s, (0, 0, 0), 0.48, 0.35, 0.16, r)
                if (row * n + i) % 7 == 4:
                    greens(s, (0, 0.06, 0), 0.44, 0.3, r)
                else:
                    heap(s, (0, 0.13, 0), 0.46, 0.33, 0.07, kind, r)
                if r.random() < 0.6:
                    label(s, 0.05, 0.19, 0.02, cell=(r.randrange(99), 0), yaw=r.uniform(-15, 15))
    # A scale, and what waits behind.
    s.of("metal", "#b8bab8")
    s.box((w / 2 - 0.3, 0.92, -0.55), (0.3, 0.09, 0.24), 0.01)
    bowl(s, (w / 2 - 0.3, 0.98, -0.55), 0.17, 0.05, "#c8cac8", "metal")
    crate(s, (-w / 2 + 0.35, 0.0, -0.55), 0.52, 0.36, 0.28, r)
    heap(s, (-w / 2 + 0.35, 0.22, -0.55), 0.48, 0.32, 0.08, kinds[0], r)
    for j in range(2):
        crate(s, (0.2, 0.29 * j, -0.6), 0.52, 0.34, 0.27, r)
    hanging_bulb(s, -0.5, 2.18, 0.2)
    hanging_bulb(s, 0.65, 2.17, 0.25, 0.28)
    s.stop((0, 0.42, 0.1), (w, 0.84, 1.3))
    return s


def stall_spice(k):
    """The spice seller: open sacks before a stepped table of bowls, cones of colour."""
    s = Shape("stall_spice_%d" % k, "cloth")
    r = random.Random(200 + k)
    w, d = 2.8, 1.5
    frame(s, w, d, 2.2, 2.45, r, metal=False)
    canopy(s, w, d, 2.2, 2.45, r, ("#b8452e", "#e4d6b4") if k == 0 else ("#2f6a5a", "#e6dabc"))
    hues = ["#b5451a", "#d99a1e", "#7a3b1c", "#c8b06a", "#6b5a2a", "#a32018", "#e0c23c", "#4a5a2a", "#c98a5a", "#8c2030", "#d8c8a0", "#5a3a24", "#cc6a1a", "#92803a"]
    r.shuffle(hues)
    for i in range(6):
        x = (i - 2.5) * 0.44
        sack(s, (x, 0, 0.62 + r.uniform(-0.03, 0.03)), 0.19, 0.5 + 0.03 * (i % 2), r, hues[i], cone=r.uniform(0.7, 1.1))
        label(s, x + 0.02, 0.56, 0.62, 0.15, 0.09, (i + 20 * k, 0), yaw=r.uniform(-15, 15))
    table(s, w - 0.1, 0.62, 0.74, r, cloth="#7a2a22" if k == 0 else "#24443a", z=0.05)
    for row in range(2):
        y = 0.75 + row * 0.13
        if row:
            s.of("wood", wood(r))
            s.box((0, y - 0.06, -0.1), (w - 0.2, 0.12, 0.28), 0.004)
        for i in range(7):
            x = (i - 3) * 0.36
            col = rgb(hues[(i * 3 + row * 5) % len(hues)])
            c = (x, y, 0.2 - row * 0.3)
            bowl(s, c, 0.14, 0.07, "#c49a4a" if (i + row) % 3 else "#b0b2b0", "brass" if (i + row) % 3 else "metal")
            s.of("grain", col)
            with s.go(at(*c)):
                s.lathe([(0.13, 0.06), (0.08, 0.13), (0.03, 0.19), (0, 0.205)], 14, 80)
    # Jars at the back, strings of dried peppers and garlic from the rail.
    for i in range(8):
        x = (i - 3.5) * 0.31
        s.of("glass", mix(rgb(hues[i % len(hues)]), (0.9, 0.9, 0.8), 0.15))
        with s.go(at(x, 1.0, -0.42)):
            s.lathe([(0, 0), (0.075, 0.0), (0.08, 0.02), (0.08, 0.2), (0.055, 0.225), (0.055, 0.24)], 12)
            s.of("metal", "#b03a24" if i % 2 else "#d0d0cc")
            s.lathe([(0.062, 0.235), (0.062, 0.265), (0, 0.268)], 12)
    s.of("wood", wood(r))
    s.box((0, 0.98, -0.42), (w - 0.1, 0.03, 0.24), 0.004)
    s.box((0, 0.49, -0.5), (w - 0.1, 0.96, 0.03), 0.004)
    for i in range(5):
        x = (i - 2) * 0.55 + r.uniform(-0.05, 0.05)
        s.of("sack", "#8a7a58")
        s.tube([(x, 2.12, 0.62), (x, 1.62, 0.62)], 0.004, 5)
        for j in range(16):
            g = r.uniform(0, TAU)
            s.of("skin", shade(rgb("#8c1a14" if i % 2 else "#d8ccb4"), r.uniform(0.7, 1.15)))
            with s.go(at(x + 0.022 * math.cos(g), 1.64 + j * 0.028, 0.62 + 0.022 * math.sin(g), roll=r.uniform(-70, 70), yaw=math.degrees(g))):
                s.ball((0, 0, 0), 0.02 if i % 2 else 0.026, 6, 4, 2.0 if i % 2 else 0.9)
    hanging_bulb(s, -0.8, 2.2, 0.1)
    hanging_bulb(s, 0.8, 2.2, 0.1)
    s.stop((0, 0.45, 0.12), (w, 0.9, 1.35))
    return s


def lantern(s, c, h, col, r, sides=6, lit=True, pane="pane"):
    """A pierced brass lantern with coloured panes (a fanous). `pane`: "roomglass" where it burns by day as well."""
    k = h / 0.5
    with s.go(at(*c)):
        s.of("brass", "#b08a3e")
        rad = 0.09 * k
        def ring(y, a, b, t):
            s.lathe([(a, y), (b, y + t)], sides, 10)
        with s.go(at(0, 0, 0, yaw=r.uniform(0, 60))):
            s.lathe([(0, 0.0), (rad * 0.6, 0.0), (rad * 0.75, 0.02 * k), (rad * 1.15, 0.05 * k), (rad * 1.15, 0.07 * k), (rad, 0.075 * k)], sides, 10)
            s.lathe([(rad * 1.02, 0.27 * k), (rad * 1.25, 0.285 * k), (rad * 1.25, 0.3 * k), (rad * 0.85, 0.36 * k), (rad * 0.5, 0.4 * k), (rad * 0.55, 0.415 * k), (rad * 0.18, 0.46 * k), (rad * 0.12, 0.5 * k), (0, 0.51 * k)], sides, 10)
            for i in range(sides):
                a = TAU * i / sides
                s.beam((rad * math.cos(a), 0.07 * k, rad * math.sin(a)), (rad * 1.02 * math.cos(a), 0.28 * k, rad * 1.02 * math.sin(a)), 0.01 * k, 0.01 * k, 0.0)
                b = TAU * (i + 1) / sides
                am = (a + b) / 2
                hue = shade(rgb(col if i % 2 == 0 else "#e0b050"), 1.0)
                s.of(pane if lit else "glass", hue)
                q = 0.97
                p0, p1 = (rad * q * math.cos(a), 0.0, rad * q * math.sin(a)), (rad * q * math.cos(b), 0.0, rad * q * math.sin(b))
                n = (math.cos(am), 0, math.sin(am))
                s.quad(add(p0, (0, 0.07 * k, 0)), add(p1, (0, 0.07 * k, 0)), add(p1, (0, 0.28 * k, 0)), add(p0, (0, 0.28 * k, 0)), n)
                s.of("brass", "#a88238")
                m = mul(add(p0, p1), 0.5)
                s.beam(add(m, (n[0] * 0.003, 0.08 * k, n[2] * 0.003)), add(m, (n[0] * 0.003, 0.27 * k, n[2] * 0.003)), 0.005 * k, 0.006, 0.0)
                for y in (0.13, 0.2):
                    s.beam(add(p0, (n[0] * 0.003, y * k, n[2] * 0.003)), add(p1, (n[0] * 0.003, y * k, n[2] * 0.003)), 0.006, 0.006 * k, 0.0)
            s.tube([(0.018 * k * math.cos(g), 0.525 * k + 0.018 * k * math.sin(g), 0) for g in [TAU * j / 10 for j in range(11)]], 0.003 * k, 5)
    return s


def stall_lanterns(k):
    """Khan al-Khalili's lantern seller: a rack thick with them, copper trays below."""
    s = Shape("stall_lanterns_%d" % k, "metal")
    r = random.Random(300 + k)
    w = 2.4
    s.of("wood", "#5c4028")
    for x in (-w / 2, w / 2):
        for z in (-0.35, 0.35):
            s.box((x, 1.2, z), (0.07, 2.4, 0.07), 0.006)
        s.beam((x, 2.36, -0.4), (x, 2.36, 0.62), 0.06, 0.07)
    for z in (-0.3, 0.05, 0.4):
        s.beam((-w / 2 - 0.05, 2.34, z), (w / 2 + 0.05, 2.34, z), 0.05, 0.05)
    s.box((0, 1.3, -0.37), (w, 1.9, 0.03), 0.004)
    hues = ("#c23a20", "#2a7a54", "#2858a0", "#d8962a", "#8a2a6a")
    for row, z in enumerate((-0.18, 0.05, 0.4)):
        n = 7 - row
        for i in range(n):
            x = (i + 0.5 - n / 2) * w / n + r.uniform(-0.03, 0.03)
            h = r.choice((0.3, 0.36, 0.46, 0.58))
            y = 2.3 - h - r.uniform(0.06, 0.28)
            s.of("brass", "#8a6a30")
            s.tube([(x, 2.32, z), (x, y + h * 1.06, z)], 0.0025, 4)
            lantern(s, (x, y, z), h, r.choice(hues), r, r.choice((6, 8)))
    table(s, w, 0.7, 0.72, r, col=rgb("#6a4a2e"), z=0.0)
    for i in range(6):
        x = (i - 2.5) * 0.38
        kind = r.random()
        if kind < 0.4:
            # A coffee pot with its long handle or spout.
            s.of("brass", "#b87a42" if i % 2 else "#c0964a")
            with s.go(at(x, 0.725, r.uniform(-0.1, 0.18), yaw=r.uniform(0, 360))):
                s.lathe([(0, 0), (0.07, 0), (0.085, 0.03), (0.07, 0.1), (0.04, 0.16), (0.045, 0.19), (0.05, 0.2), (0.03, 0.23), (0.008, 0.26), (0.012, 0.275), (0, 0.285)], 16, 50)
                s.tube([(0.07, 0.05, 0), (0.12, 0.09, 0), (0.13, 0.16, 0), (0.16, 0.2, 0)], [0.018, 0.013, 0.009, 0.006], 7)
                s.tube([(-0.045, 0.18, 0), (-0.11, 0.17, 0), (-0.12, 0.1, 0), (-0.078, 0.05, 0)], 0.006, 6)
        else:
            lantern(s, (x, 0.725, r.uniform(-0.15, 0.15)), r.choice((0.24, 0.32)), r.choice(hues), r, 6)
    for i in range(5):
        # Chased trays leaning on the front.
        q = r.uniform(0.2, 0.3)
        s.of("brass", "#b98a44" if i % 2 else "#b4713c")
        with s.go(at((i - 2) * 0.47, q * 0.97, 0.47 + 0.04 * (i % 2), pitch=78)):
            s.lathe([(0, 0), (q * 0.3, 0.0), (q * 0.32, 0.006), (q * 0.8, 0.004), (q * 0.86, 0.018), (q, 0.03), (q * 0.99, 0.034), (q * 0.86, 0.024), (0, 0.008)], 28, 30)
    s.bulb((0, 1.7, 0.45), (1.0, 0.66, 0.34))
    s.stop((0, 0.42, 0.05), (w + 0.1, 0.84, 1.0)).stop((0, 1.3, -0.37), (w, 1.9, 0.06))
    return s


def garment(s, x, y, z, r, col, long_=1.25, wide=0.5, yaw=0.0, trim=None, wind=0.4, sleeve=0.5, work=None, stripe=None):
    """A galabeya, a shirt or a dress on its hanger: a hollow thing with a front and a back, that falls from the
    shoulders in folds, open at the neck, the cuffs and the hem. `work`: embroidered in that colour round the neck, down
    the breast, at the cuffs and the hem. `stripe`: woven with stripes of it."""
    p, q, lean = r.uniform(0, 9), r.uniform(0, 9), r.uniform(-0.05, 0.05)
    folds = r.choice((5, 6, 7))
    arm_x, neck, drop_ = wide * 0.44, 0.075, 0.075    # (the shoulder's end, the neck's half width, how far the shoulder falls)
    cut = 0.10 / long_                                # (v at the shoulder's end)
    weave = 2.6                                       # (how much finer than the picture its threads are)

    def ripple(a, v):
        """How far a fold stands out there, -1 to 1: none on the shoulders, deep at the hem; no two alike."""
        run = max(0.0, v - cut) / (1.0 - cut)
        near = folds * a + p + 0.9 * run + 0.7 * math.sin(a + q)
        return (0.6 * math.sin(near) + 0.27 * math.sin((2 * folds + 1) * a + q + 1.7 * run) + 0.13 * math.sin((3 * folds + 1) * a + 2 * p)) * min(1.0, 0.1 + 1.15 * run)

    def body(a, v):
        # (a: 0 at the back's middle, half a turn on at the breast's.)
        a = math.pi - a
        if v < cut:       # From the neck out along the shoulder.
            t = v / cut
            w, d = neck + (arm_x - neck) * t ** 0.8, 0.05 + 0.012 * t
            y0 = -drop_ * t ** 1.3 - 0.028 * (1.0 - t) * max(0.0, math.cos(a))
        else:
            t = (v - cut) / (1.0 - cut)
            w, d = arm_x * (1.0 - 0.07 * math.sin(math.pi * min(1.0, t * 1.6)) + 0.16 * t), 0.06 + 0.026 * t
            y0 = -drop_ - (long_ - drop_) * t - 0.014 * t * math.sin(2 * a + q)
        k = ripple(a, v)
        flat = math.copysign(abs(math.sin(a)) ** 0.8, math.sin(a))      # (wider than round, as cloth over a hanger is)
        # The slack under the arms, drawn towards the shoulders.
        pull = 0.006 * math.exp(-((v - 0.24) / 0.09) ** 2) * math.sin(38 * v + 5 * abs(math.sin(a)) + q)
        return (-flat * (w + 0.012 * k) + lean * max(0.0, v - cut), y0, math.cos(a) * (d + pull) + 0.03 * k * (0.35 + 0.65 * abs(math.cos(a))))

    def on(side, v, out=0.003):
        """A place on the breast: `side` metres from its middle, a little out of the cloth."""
        half = max(0.05, abs(body(math.pi / 2, v)[0] - body(-math.pi / 2, v)[0]) / 2)
        u = max(-0.98, min(0.98, side / half))
        turn = math.asin(math.copysign(abs(u) ** 1.25, u))
        at_ = body(math.pi - turn, v)
        return (at_[0], at_[1], at_[2] + out)

    def sways(v):
        return 0.7 * wind * v * v
    with s.go(at(x, y, z, yaw=yaw)):
        s.of("hung", col)
        lit = lambda u, v: (1.0 + 0.24 * ripple(math.pi + TAU * u, v)) * (0.86 if v > 0.975 else 1.0)  # noqa: E731
        s.wrapped(body, 96 if stripe else 48, 20, uv=lambda u, v: (u * wide * 2.2 * weave, v * long_ * weave), sway=lambda u, v: sways(v),
                  col=lit if stripe else lambda u, v: shade(col, lit(u, v)), bands=(lambda i: stripe if i % 4 == 1 else col) if stripe else None)
        # The collar's band.
        s.of("hung", trim or col)
        s.wrapped(lambda a, v: (math.sin(a) * (neck + 0.002 - 0.008 * v), 0.026 * v - 0.028 * max(0.0, -math.cos(a)), math.cos(a) * -(0.052 - 0.006 * v)), 20, 2,
                  uv=lambda u, v: (u * 0.4 * weave, v * 0.03 * weave), col=lambda u, v: shade(trim or col, 0.92))
        for sx in (-1, 1):
            out, bend = r.uniform(0.10, 0.2), r.uniform(0.0, 0.05)
            # It comes out of the shoulder as the seam there lets it, and falls.
            a0, a1, a2 = (arm_x - 0.085, -drop_ - 0.026), (arm_x + 0.028, -drop_ - 0.012), (arm_x - 0.012 + out * sleeve, -drop_ - sleeve)

            def arm(a, v, sx=sx, bend=bend):
                m = [(1 - v) ** 2 * a0[i] + 2 * v * (1 - v) * a1[i] + v * v * a2[i] for i in (0, 1)]
                t = [2 * (1 - v) * (a1[i] - a0[i]) + 2 * v * (a2[i] - a1[i]) for i in (0, 1)]
                far = math.hypot(*t)
                t = (t[0] / far, t[1] / far)
                k = (0.6 * math.sin(3 * a + 5 * v + p) + 0.4 * math.sin(5 * a - 9 * v + q)) * min(1.0, 0.15 + 1.2 * v)
                crease = 0.0045 * math.exp(-((v - 0.42) / 0.13) ** 2) * math.sin(60 * v + 2 * math.sin(a))      # (at the elbow)
                w, d = 0.052 + 0.03 * v + 0.007 * k + crease, (0.05 - 0.013 * v) + 0.009 * k + crease
                c, e = math.cos(a) * w, math.sin(a) * d
                return (sx * (m[0] - t[1] * c), m[1] + t[0] * c, e * sx + 0.004 + bend * v * v)
            s.of("hung", col)
            if sx > 0:
                s.wrapped(lambda a, v: arm(-a, v), 22, 14, uv=lambda u, v: (u * 0.3 * weave, v * sleeve * weave), sway=lambda u, v: wind * 0.5 * v,
                          col=lambda u, v: shade(col, (0.95 + 0.15 * math.sin(3 * TAU * u + 5 * v + p) * v) * (0.86 if v > 0.95 else 1.0)))
            else:
                s.wrapped(arm, 22, 14, uv=lambda u, v: (u * 0.3 * weave, v * sleeve * weave), sway=lambda u, v: wind * 0.5 * v,
                          col=lambda u, v: shade(col, (0.95 + 0.15 * math.sin(3 * TAU * u + 5 * v + p) * v) * (0.86 if v > 0.95 else 1.0)))
            if work:
                for v0, v1 in ((0.9, 0.915), (0.975, 0.99)):
                    s.of("hung", work)
                    ring = lambda a, v, v0=v0, v1=v1: (lambda c, m: tuple(m[i] + (c[i] - m[i]) * 1.035 for i in range(3)))(arm(a, v0 + (v1 - v0) * v), arm_mid(arm, v0 + (v1 - v0) * v))  # noqa: E731
                    s.wrapped((lambda a, v, f=ring: f(-a, v)) if sx > 0 else ring, 22, 1, uv=lambda u, v: (u * 0.6, v * 0.03), sway=lambda u, v, v0=v0: wind * 0.5 * v0, col=lambda u, v: work)
        # The slit down the chest, bound with braid or only stitched.
        braid = trim or shade(col, 0.72)
        end = cut * 0.35 + min(0.34, 0.42 / long_)
        half = 0.017 if trim else 0.011
        s.of("hung", braid)
        s.sheet(lambda u, v: on((u - 0.5) * 2 * half, cut * 0.35 + v * (end - cut * 0.35), 0.0045), 2, 12, True, uv=lambda u, v: (u * 0.05 * weave, v * 0.4 * weave), sway=lambda u, v: sways(cut * 0.35 + v * (end - cut * 0.35)), col=lambda u, v: braid)
        for k in range(5):
            # (Its buttons, of knotted cord.)
            v = cut * 0.8 + (end - cut) * (k + 0.3) / 5
            s.of("hung", shade(trim or col, 0.6), 0.0, sways(v))
            s.ball(on(0.0, v, 0.0065), 0.0052, 7, 4)
        if work:
            def stitch(side, v, w, h, tilt=0.0, c=work):
                """One lozenge of thread, lying on the cloth."""
                dv = h / long_
                ends = [(side, v - dv), (side + w, v + tilt * dv), (side, v + dv), (side - w, v - tilt * dv)]
                s.of("hung", c)
                k = [s.corner(on(a, b, 0.0042), (0.0, 0.0, 1.0), (a * 3, b * 3), None, sways(b)) for a, b in ends]
                s.face(*k)
            pale = mix(work, (1.0, 0.98, 0.92), 0.35)
            for sx in (-1, 1):
                # Two lines beside the slit that meet under it, and lozenges between them, small and large by turns.
                for off, thick in ((0.034, 0.0022), (0.074, 0.0032)):
                    s.of("hung", work)
                    s.sheet(lambda u, v, off=off, thick=thick: on(sx * (off * (1.0 if v < 0.8 else (1.0 - v) / 0.2) + (u - 0.5) * 2 * thick), cut * 0.62 + v * (end + 0.028 + off * 0.5 - cut * 0.62), 0.004), 1, 24, True,
                            uv=lambda u, v: (u * 0.02, v), sway=lambda u, v: sways(cut * 0.62 + v * (end + 0.03 - cut * 0.62)), col=lambda u, v: work)
                n = 15
                for k in range(n):
                    v = cut * 0.8 + (end - cut * 0.9) * k / n
                    wide_ = 1.0 if k < n * 0.8 else 0.55
                    stitch(sx * 0.054 * (1.0 if k < n * 0.86 else 0.7), v, (0.0125 if k % 2 else 0.007) * wide_, 0.0105 if k % 2 else 0.007, c=work if k % 2 else pale)
            # Round the hem: a line, and lozenges over it.
            n = 40
            for k in range(n):
                a0 = TAU * k / n
                c = body(a0, 0.955)
                m = (body(a0 + 0.05, 0.955), body(a0 - 0.05, 0.955))
                along = (m[0][0] - m[1][0], m[0][2] - m[1][2])
                far = math.hypot(*along) or 1.0
                along = (along[0] / far, along[1] / far)
                face = (-along[1], along[0]) if -along[1] * c[0] + along[0] * c[2] > 0 else (along[1], -along[0])
                w, h = (0.011, 0.016) if k % 2 else (0.006, 0.008)
                s.of("hung", work if k % 2 else pale)
                pts = [(-w, 0), (0, -h), (w, 0), (0, h)]
                way = 1 if along[0] * face[1] - along[1] * face[0] > 0 else -1
                q_ = [s.corner((c[0] + face[0] * 0.004 + along[0] * a, c[1] + b, c[2] + face[1] * 0.004 + along[1] * a), (face[0], 0.0, face[1]), (a * 3, b * 3), None, sways(0.955)) for a, b in pts]
                s.face(*(q_ if way > 0 else q_[::-1]))
            for v0, v1 in ((0.935, 0.9385), (0.972, 0.978)):
                s.of("hung", work)
                s.wrapped(lambda a, v, v0=v0, v1=v1: (lambda c: (c[0] * 1.012, c[1], c[2] * 1.03))(body(a, v0 + (v1 - v0) * v)), 48, 1, uv=lambda u, v: (u, v * 0.02), sway=lambda u, v, v0=v0: sways(v0), col=lambda u, v: work)
    s.of("metal", STEEL)
    with s.go(at(x, y, z, yaw=yaw)):
        # The hanger: its two arms under the shoulders, and the hook.
        s.tube(curve([(-arm_x * 0.7, -drop_ * 0.8, 0), (-0.04, -0.022, 0), (0.0, 0.012, 0), (0.04, -0.022, 0), (arm_x * 0.7, -drop_ * 0.8, 0)], 3), 0.004, 5)
        s.tube(curve([(0, 0.012, 0), (0, 0.055, 0), (0.016, 0.075, 0), (0.017, 0.098, 0), (0.0, 0.11, 0), (-0.017, 0.098, 0)], 4), 0.0022, 5)
    return s


def arm_mid(f, v):
    """The middle of a ring."""
    a, b = f(0.0, v), f(math.pi, v)
    return tuple((p + q) / 2 for p, q in zip(a, b))


GOWNS = ("#e8e4d8", "#dcd6c4", "#3a4a5c", "#6a2a2a", "#4a5a48", "#24282c", "#8c7a5c", "#5a6a7c", "#a8a090", "#7a3a4a", "#1c3a44", "#c8b898")
BRIGHT = ("#b8283a", "#d8602a", "#1a6a7a", "#7a2a7a", "#c89a2a", "#2a5a9a", "#2f6248", "#e0dcd0", "#c04a7a", "#1c1c22")


def stall_clothes(k):
    """Clothes on rails: galabeyas and scarves."""
    s = Shape("stall_clothes_%d" % k, "cloth")
    r = random.Random(400 + k)
    w, d = 2.8, 1.5
    frame(s, w, d, 2.3, 2.5, r)
    canopy(s, w, d, 2.3, 2.5, r)
    s.of("metal", STEEL)
    for z, y in ((0.62, 2.12), (-0.62, 2.2)):
        s.pole((-w / 2, y, z), (w / 2, y, z), 0.014, 7)
    hues = GOWNS if k == 0 else BRIGHT
    for z, y in ((0.62, 2.02), (-0.62, 2.1)):
        x = -w / 2 + 0.25
        while x < w / 2 - 0.2:
            col = shade(rgb(r.choice(hues)), r.uniform(0.85, 1.1))
            garment(s, x, y, z, r, col, r.uniform(1.15, 1.4) if k == 0 else r.uniform(0.7, 1.3), r.uniform(0.42, 0.52), r.uniform(-70, 70) if r.random() < 0.6 else r.uniform(-12, 12),
                    shade(rgb("#c8a450"), 0.9) if r.random() < 0.4 else None)
            x += r.uniform(0.2, 0.36)
    table(s, w - 0.3, 0.75, 0.68, r, cloth="paint")
    for i in range(5):
        for j in range(3):
            n = r.randint(3, 6)
            for q in range(n):
                s.of("cloth", shade(rgb(r.choice(BRIGHT + GOWNS)), r.uniform(0.8, 1.05)))
                with s.go(at((i - 2) * 0.46, 0.7 + q * 0.034, (j - 1) * 0.24, yaw=r.uniform(-5, 5))):
                    s.box((0, 0, 0), (0.3 + r.uniform(-0.02, 0.02), 0.032, 0.2), 0.013)
    hanging_bulb(s, 0, 2.28, 0.1, 0.3)
    s.stop((0, 0.4, 0), (w - 0.2, 0.8, 0.9)).stop((0, 1.4, -0.62), (w, 1.4, 0.12)).stop((0, 1.35, 0.62), (w, 1.3, 0.1))
    return s


def stall_bread(k):
    """Bread: a high rack of palm-rib trays, flat loaves on each."""
    s = Shape("stall_bread_%d" % k, "wood")
    r = random.Random(500 + k)
    w, d, n = 1.5, 0.75, 6
    col = rgb("#a88a5a")
    for x in (-w / 2, w / 2):
        for z in (-d / 2, d / 2):
            s.of("wood", shade(col, r.uniform(0.7, 0.9)))
            s.box((x, 0.95, z), (0.045, 1.9, 0.045), 0.004)
    for j in range(n):
        y = 0.28 + j * 0.3
        s.of("wood", shade(col, r.uniform(0.85, 1.05)))
        for q in range(7):
            s.box((0, y, -d / 2 + 0.05 + (d - 0.1) * q / 6), (w, 0.018, 0.035), 0.003)
        for x in (-w / 2, 0, w / 2):
            s.box((x, y - 0.018, 0), (0.03, 0.02, d), 0.003)
        for a in range(6):
            for b in range(3):
                for c in range(r.choice((1, 2, 2, 3))):
                    s.of("bread", shade(rgb(r.choice(("#c89a5c", "#b8854a", "#d4aa70"))), r.uniform(0.85, 1.1)))
                    with s.go(at((a - 2.5) * 0.235 + r.uniform(-0.02, 0.02), y + 0.012 + c * 0.017, (b - 1) * 0.225 + r.uniform(-0.015, 0.015), yaw=r.uniform(0, 360), pitch=r.uniform(-4, 4))):
                        q = r.uniform(0.098, 0.112)
                        s.lathe([(0, 0.0), (q * 0.9, 0.002), (q, 0.009), (q * 0.93, 0.018), (q * 0.5, 0.028 + r.uniform(0, 0.012)), (0, 0.032)], 14, 80)
    s.stop((0, 1.0, 0), (w, 1.95, d))
    return s


def stall_books(k):
    """Mutanabbi's booksellers: books spread and stacked on a low table, on the ground before it."""
    s = Shape("stall_books_%d" % k, "wood")
    r = random.Random(600 + k)
    w, d = 2.4, 1.1
    table(s, w, d, 0.55, r, trestle=True, cloth="#6a2a20" if k else "#3a4450")
    covers = ("#7a1f1c", "#1f3f5c", "#1f4a34", "#c8a23c", "#e0d8c4", "#5a3a5c", "#28282c", "#b05a28", "#3c7a80", "#8a8478")

    def book(x, y, z, yaw, lay=True, w_=None, h_=None):
        bw, bh, bt = w_ or r.uniform(0.13, 0.19), h_ or r.uniform(0.19, 0.26), r.uniform(0.015, 0.05)
        cover = shade(rgb(r.choice(covers)), r.uniform(0.8, 1.15))
        with s.go(at(x, y, z, yaw=yaw)):
            s.of("paper", "#d8ccae")
            s.box((0.003, bt / 2, 0), (bw - 0.008, bt - 0.004, bh - 0.008), 0.0)
            s.of("paint", cover)
            for yy in (0.001, bt - 0.001):
                s.box((0, yy, 0), (bw, 0.003, bh), 0.0)
            s.box((-bw / 2, bt / 2, 0), (0.003, bt, bh), 0.0)
            s.of("paint", shade(rgb("#d8b860"), 0.9))
            s.box((0, bt + 0.0006, -bh * 0.22), (bw * 0.6, 0.001, bh * 0.09), 0.0)
        return bt
    for i in range(12):
        for j in range(4):
            y = 0.562
            for _ in range(r.choice((1, 1, 2, 3, 4, 7)) if j == 0 else r.choice((1, 1, 1, 2))):
                y += book((i - 5.5) * 0.195 + r.uniform(-0.01, 0.01), y, (j - 1.5) * 0.265, r.uniform(-8, 8), h_=0.23)
    for i in range(16):
        y = 0.0
        for _ in range(r.choice((1, 2, 4, 6))):
            y += book((i % 8 - 3.5) * 0.28 + r.uniform(-0.03, 0.03), y, d / 2 + 0.25 + (i // 8) * 0.3, r.uniform(-14, 14))
    s.stop((0, 0.3, 0), (w, 0.62, d))
    return s


def stall_pottery(k):
    """Clay: jars, bowls, water bottles (qullas) and zeers in rows on the ground and on a rough shelf."""
    s = Shape("stall_pottery_%d" % k, "wood")
    r = random.Random(700 + k)
    clay = ("#a8603a", "#b8734a", "#94502e", "#c08a62", "#8a5a3c")

    def pot(x, y, z, kind, q=1.0):
        s.of("clay", shade(rgb(r.choice(clay)), r.uniform(0.85, 1.1)))
        with s.go(at(x, y, z, yaw=r.uniform(0, 360), scale=q)):
            if kind == 0:     # a water jar with a narrow neck
                s.lathe([(0, 0), (0.07, 0), (0.12, 0.08), (0.135, 0.17), (0.1, 0.27), (0.045, 0.33), (0.04, 0.42), (0.06, 0.45), (0.055, 0.455), (0.035, 0.42), (0.03, 0.33)], 18, 50)
                s.tube([(0.045, 0.4, 0), (0.12, 0.39, 0), (0.13, 0.3, 0), (0.105, 0.24, 0)], 0.012, 6)
            elif kind == 1:   # a big store jar
                s.lathe([(0, 0), (0.1, 0), (0.22, 0.18), (0.27, 0.38), (0.24, 0.56), (0.16, 0.66), (0.15, 0.7), (0.19, 0.73), (0.185, 0.74), (0.13, 0.7), (0.13, 0.62)], 20, 50)
            elif kind == 2:   # a flower pot
                s.lathe([(0, 0), (0.09, 0), (0.13, 0.2), (0.15, 0.2), (0.15, 0.24), (0.13, 0.24), (0.12, 0.19), (0.085, 0.02), (0, 0.02)], 18, 35)
            else:             # bowls inside each other
                for j in range(4):
                    s.lathe([(0.06, 0.0 + j * 0.035), (0.13, 0.05 + j * 0.035), (0.17, 0.1 + j * 0.035), (0.162, 0.1 + j * 0.035), (0.12, 0.055 + j * 0.035), (0, 0.03 + j * 0.035)], 18, 40)
    w = 2.6
    s.of("wood", wood(r))
    for y in (0.5, 0.95):
        for q in range(3):
            s.of("wood", wood(r))
            s.box((0, y, -0.5 + q * 0.13), (w, 0.03, 0.12), 0.004)
    for x in (-w / 2 + 0.05, 0, w / 2 - 0.05):
        for z in (-0.54, -0.2):
            s.box((x, 0.5, z), (0.06, 1.0, 0.06), 0.005)
    for i in range(9):
        pot((i - 4) * 0.28, 0.515, -0.36, r.choice((0, 0, 3)), 0.9)
        pot((i - 4) * 0.28, 0.965, -0.36, r.choice((0, 2, 3)), 0.85)
    for i in range(6):
        pot((i - 2.5) * 0.46, 0, 0.05 + r.uniform(-0.03, 0.03), 1, r.uniform(0.75, 1.05))
    for i in range(9):
        pot((i - 4) * 0.29, 0, 0.45 + r.uniform(-0.04, 0.04), r.choice((2, 0, 3, 2)), r.uniform(0.8, 1.1))
    s.stop((0, 0.5, -0.36), (w, 1.0, 0.45)).stop((0, 0.34, 0.12), (w, 0.68, 0.6))
    return s


def stall_carpets(k):
    """Carpets: rolls standing, a stack laid flat, more over a rail behind."""
    from sheets import CARPETS
    s = Shape("stall_carpets_%d" % k, "cloth")
    r = random.Random(800 + k)
    w = 2.8
    s.of("wood", "#5c4228")
    for x in (-w / 2, w / 2):
        s.box((x, 1.15, -0.5), (0.08, 2.3, 0.08), 0.006)
        s.beam((x, 0.03, -0.75), (x, 0.03, 0.1), 0.08, 0.06)
    s.pole((-w / 2 - 0.1, 2.25, -0.5), (w / 2 + 0.1, 2.25, -0.5), 0.03, 9)
    for i in range(2):
        hung(s, (i - 0.5) * 1.38, 2.285, -0.5, 1.28, 1.95, CARPETS[(i + 2 * k) % len(CARPETS)], r)
    for i in range(7):
        # The pile's edges show each one's own colours.
        u0, v0, u1, v1 = CARPETS[(i * 3 + k) % len(CARPETS)]
        y = 0.02 + i * 0.045
        dx, dz = r.uniform(-0.05, 0.05), r.uniform(-0.04, 0.04)
        s.of("carpet", (0.9, 0.9, 0.9))
        s.sheet(lambda u, v: (-0.55 + dx + (0.5 - u) * 1.5, y + 0.04 + 0.006 * math.sin(u * 14 + i), 0.05 + dz + (v - 0.5) * 0.95), 10, 6, uv=lambda u, v: (u0 + (u1 - u0) * v, v0 + (v1 - v0) * u * 0.6))
        for a, b in (((-0.75, -0.475), (0.75, -0.475)), ((-0.75, 0.475), (0.75, 0.475)), ((-0.75, -0.475), (-0.75, 0.475)), ((0.75, -0.475), (0.75, 0.475))):
            p, q = (-0.55 + dx + a[0], y, 0.05 + dz + a[1]), (-0.55 + dx + b[0], y, 0.05 + dz + b[1])
            n = (0, 0, math.copysign(1, a[1])) if a[1] == b[1] else (math.copysign(1, a[0]), 0, 0)
            s.quad(p, q, add(q, (0, 0.041, 0)), add(p, (0, 0.041, 0)), n, ((u0, v0), (u1, v0), (u1, v0 + 0.004), (u0, v0 + 0.004)))
    for i in range(6):
        roll(s, 0.55 + (i % 3) * 0.24, 0.0, -0.2 + (i // 3) * 0.25, r.uniform(1.0, 1.5), CARPETS[(i * 5 + k) % len(CARPETS)], r)
    s.stop((-0.55, 0.18, 0.05), (1.5, 0.36, 0.95)).stop((0.8, 0.6, -0.08), (0.75, 1.2, 0.55)).stop((0, 1.25, -0.5), (w, 2.0, 0.1))
    return s


def hung(s, x, y, z, w, h, cell, r, back=0.35, mat="carpet"):
    """A carpet over a rail: down its front, a little way down its back."""
    u0, v0, u1, v1 = cell
    p = r.uniform(0, 9)
    s.of(mat, (1, 1, 1))
    whole = h + back

    def f(u, v):
        run = v * whole
        fold = 0.022 * math.sin(u * 7 + p) * min(1.0, abs(run - back) * 1.5)
        if run < back:
            return (x + (u - 0.5) * w, y - (back - run) - 0.03, z - 0.045)
        if run < back + 0.09:
            a = (run - back) / 0.09 * math.pi
            return (x + (u - 0.5) * w, y - 0.03 + 0.04 * math.sin(a), z - 0.045 * math.cos(a))
        return (x + (u - 0.5) * w, y - 0.03 - (run - back - 0.09), z + 0.045 + fold)
    s.sheet(f, 14, 26, True, uv=lambda u, v: (u0 + (u1 - u0) * u, v0 + (v1 - v0) * v), sway=lambda u, v: 0.35 * max(0.0, v - 0.25) ** 2)
    s.of("cloth", "#e0d4b8")
    for i in range(int(w / 0.045)):
        q = x - w / 2 + 0.02 + i * 0.045
        yy = y - 0.03 - (h - 0.09)
        zz = z + 0.045 + 0.022 * math.sin((q - x + w / 2) / w * 7 + p)
        s.sheet(lambda u, v: (q + (u - 0.5) * 0.016 * (1 - 0.5 * v), yy - 0.07 * v, zz + 0.004), 1, 1, True, sway=lambda u, v: 0.35 * 0.56)
    return s


def roll(s, x, y, z, h, cell, r, lying=False, yaw=0.0):
    """A rolled carpet tied with string."""
    u0, v0, u1, v1 = cell
    q = r.uniform(0.075, 0.105)
    turn = at(x, y, z, yaw=r.uniform(0, 360), pitch=r.uniform(-4, 4), roll=r.uniform(-4, 4)) if not lying else at(x, y + q, z, yaw=yaw).then(at(0, 0, 0, roll=90))
    with s.go(turn):
        s.of("carpet", (0.92, 0.92, 0.92))
        s.sheet(lambda u, v: (q * (1 + 0.03 * math.sin(3 * TAU * u)) * math.cos(-TAU * u), h * v, q * math.sin(-TAU * u)), 18, 3, uv=lambda u, v: (u0 + (u1 - u0) * v, v0 + (v1 - v0) * u * 0.4))
        # Its end, wound.
        s.of("cloth", "#a89070")
        for yy, up in ((h, True), (0.0, False)):
            s.disc(q, yy, up, 18)
        s.of("cloth", "#4a3a2c")
        s.tube([(0.7 * q * (1 - j / 22) * math.cos(j * 0.8) * 1.3, h + 0.002, 0.7 * q * (1 - j / 22) * math.sin(j * 0.8) * 1.3) for j in range(20)], 0.004, 4)
        s.of("sack", "#c8b488")
        for yy in (h * 0.22, h * 0.78):
            s.tube([((q + 0.004) * math.cos(TAU * j / 14), yy, (q + 0.004) * math.sin(TAU * j / 14)) for j in range(14)], 0.004, 4, close=True)
    return s


def stall_dates(k):
    """Dates in boxes and baskets, honey and jars: the Gulf's and Baghdad's."""
    s = Shape("stall_dates_%d" % k, "wood")
    r = random.Random(900 + k)
    w, d = 2.4, 1.3
    frame(s, w, d, 2.15, 2.4, r, metal=False)
    reeds(s, w + 0.5, d + 0.6, 2.42, 2.2, r)
    table(s, w, 0.95, 0.76, r, cloth="#5a3a24")
    for i in range(6):
        for j in range(3):
            x, z = (i - 2.5) * 0.385, (j - 1) * 0.3
            if (i + j) % 4 == 3:
                s.of("glass", "#a8641a")
                for q in range(4):
                    with s.go(at(x + (q % 2 - 0.5) * 0.13, 0.775, z + (q // 2 - 0.5) * 0.13)):
                        s.of("glass", shade(rgb("#a8641a"), r.uniform(0.7, 1.2)))
                        s.lathe([(0, 0), (0.045, 0), (0.05, 0.015), (0.05, 0.12), (0.035, 0.14)], 12)
                        s.of("metal", "#c8a850")
                        s.lathe([(0.04, 0.135), (0.04, 0.16), (0, 0.162)], 12)
            else:
                s.of("wood", wood(r))
                s.box((x, 0.79, z), (0.34, 0.035, 0.26), 0.004)
                heap(s, (x, 0.815, z), 0.32, 0.24, 0.06, "date", r)
    hanging_bulb(s, 0, 2.2, 0.1, 0.3)
    s.stop((0, 0.42, 0), (w, 0.86, 1.0))
    return s


def reeds(s, w, d, back, front, r):
    """A roof of palm branches laid across poles (arish, barasti)."""
    n = int(w / 0.05)
    for i in range(n):
        x = -w / 2 + w * (i + 0.5) / n
        s.of("reed", shade(rgb(r.choice(("#a08a5c", "#8c7648", "#b09a6c", "#7c683e"))), r.uniform(0.8, 1.1)))
        a = (x + r.uniform(-0.02, 0.02), back + r.uniform(0.0, 0.045), -d / 2 - r.uniform(0, 0.16))
        b = (x + r.uniform(-0.05, 0.05), front + r.uniform(0.0, 0.045), d / 2 + r.uniform(0, 0.2))
        s.beam(a, b, 0.045 * r.uniform(0.7, 1.3), 0.02, 0.0)
        # The dry leaflets still on it.
        for j in range(3):
            m = mix(a, b, r.uniform(0.05, 0.98))
            side = r.choice((-1, 1))
            s.sheet(lambda u, v: (m[0] + side * (0.02 + 0.2 * v), m[1] + 0.015 + 0.02 * math.sin(v * 3) - 0.07 * v * v, m[2] + 0.12 * v + (u - 0.5) * 0.02 * (1 - v * 0.8)), 1, 3, True)
    return s


def umbrella(k):
    """A market parasol: panels in two colours, its foot in a tyre or a block."""
    s = Shape("umbrella_%d" % k, "metal")
    r = random.Random(1000 + k)
    q, top, n = 1.35 + 0.15 * (k % 2), 2.75, 8
    s.of("metal", GALV)
    s.pole((0, 0.0, 0), (0, top - 0.02, 0), 0.019, 9)
    s.of("concrete", "#9a958c")
    s.lathe([(0, 0), (0.24, 0), (0.25, 0.02), (0.24, 0.1), (0.05, 0.13), (0.03, 0.2)], 18)
    for i in range(n):
        a, b = TAU * i / n, TAU * (i + 1) / n
        light = i % 2 == 0
        s.of("cloth", (1, 1, 1) if light else "#ece6d6", 1.0 if light else 0.0)

        def f(u, v, a=a, b=b):
            g = a + (b - a) * u
            chord = math.cos((b - a) / 2) / math.cos(g - (a + b) / 2)
            rad = q * v * (1 - (1 - chord) * v)
            sag = 0.05 * math.sin(math.pi * u) * v
            return (rad * math.cos(g), top - 0.62 * v ** 1.5 * (q / 1.4) - sag, rad * math.sin(g))
        s.sheet(f, 6, 6, True, uv=lambda u, v: (u * 0.9, v * q), sway=lambda u, v: 0.2 * v * v)
        s.sheet(lambda u, v, f=f: add(f(u, 1.0), (0, -0.15 * v * (0.8 + 0.2 * math.cos(u * TAU * 3)), 0)), 6, 2, True, uv=lambda u, v: (u * 0.9, v * 0.15), sway=lambda u, v: 0.2 + 0.7 * v)
        s.of("metal", GALV)
        s.tube([(0, top - 0.75, 0), mul(add(f(0, 0.55), (0, -0.02, 0)), 1.0)], 0.006, 5)
        s.tube([add(f(0, v), (0, -0.012, 0)) for v in (0.03, 0.35, 0.7, 1.0)], 0.005, 5)
    s.of("metal", GALV)
    s.ball((0, top + 0.02, 0), 0.03, 8, 5)
    s.stop((0, 0.06, 0), (0.46, 0.12, 0.46))
    return s


def wheel(s, c, r0, spokes=12, tyre=0.045, axle=0.18, col="#3a2c20", yaw=0.0, rim="wood", wide=None):
    """A spoked wheel standing across x (its axle along x)."""
    with s.go(at(*c, yaw=yaw).then(at(0, 0, 0, roll=90))):
        s.of("rubber", "#2a2826")
        w2 = (wide or tyre) / 2
        s.lathe([(r0 - tyre * 0.55, -w2), (r0 - tyre * 0.1, -w2), (r0, -w2 * 0.4), (r0, w2 * 0.4), (r0 - tyre * 0.1, w2), (r0 - tyre * 0.55, w2), (r0 - tyre * 0.55, -w2)], 30, 30)
        s.of(rim, col)
        s.lathe([(r0 - tyre * 1.25, -w2 * 0.8), (r0 - tyre * 0.5, -w2 * 0.8), (r0 - tyre * 0.5, w2 * 0.8), (r0 - tyre * 1.25, w2 * 0.8), (r0 - tyre * 1.25, -w2 * 0.8)], 30, 30)
        s.of("metal", IRON)
        s.lathe([(0, -axle / 2), (0.035, -axle / 2), (0.045, -axle * 0.3), (0.045, axle * 0.3), (0.035, axle / 2), (0, axle / 2)], 12)
        for i in range(spokes):
            a = TAU * i / spokes
            s.of(rim, col)
            s.pole((0.03 * math.cos(a), 0, 0.03 * math.sin(a)), ((r0 - tyre) * math.cos(a), 0, (r0 - tyre) * math.sin(a)), 0.013 if rim == "wood" else 0.0035, 5, caps=False)
    return s


def cart(k):
    """A two-wheeled handcart: 0 bare, 1 with oranges, 2 with sacks, 3 with gas bottles, 4 with watermelons."""
    s = Shape("cart_%d" % k, "wood")
    r = random.Random(1100 + k)
    w, L, y = 1.05, 1.75, 0.68
    for i in range(8):
        s.of("wood", wood(r))
        s.box((0, y, -L / 2 + L * (i + 0.5) / 8), (w, 0.028, L / 8 - 0.006), 0.003)
    paint = ("#2a6a8a", "#a8322a", "#2a7a4a", "#b88a2a", "#3a4a8a")[k % 5]
    for x in (-w / 2, w / 2):
        s.of("paint", paint)
        s.box((x, y + 0.08, 0), (0.03, 0.17, L), 0.004)
        s.of("wood", wood(r))
        s.beam((x * 0.8, y - 0.06, -L / 2), (x * 0.8, y - 0.06, L / 2 + 0.75), 0.055, 0.065)
        wheel(s, (x + math.copysign(0.09, x), 0.42, -0.08), 0.42, 12, col=paint)
    s.of("paint", paint)
    s.box((0, y + 0.08, -L / 2), (w, 0.17, 0.03), 0.004)
    s.box((0, y + 0.08, L / 2), (w, 0.17, 0.03), 0.004)
    s.of("paint", "#e0cc7a")
    for x in (-w / 2 - 0.017, w / 2 + 0.017):
        for i in range(5):
            with s.go(at(x, y + 0.08, (i - 2) * 0.33)):
                q = 0.05
                s.box((0, 0, 0), (0.004, q * 1.2, q * 1.2), 0.0)
    s.of("metal", IRON)
    s.pole((-w / 2 - 0.12, 0.42, -0.08), (w / 2 + 0.12, 0.42, -0.08), 0.017, 8)
    s.of("wood", wood(r))
    s.pole((-w * 0.42, y - 0.06, L / 2 + 0.72), (w * 0.42, y - 0.06, L / 2 + 0.72), 0.022, 8)
    for x in (-0.3, 0.3):
        s.box((x, 0.31, L / 2 - 0.12), (0.05, 0.62, 0.05), 0.004)
    if k == 1:
        heap(s, (0, y + 0.07, -0.05), w - 0.12, L - 0.2, 0.22, "orange", r)
        label(s, 0.0, y + 0.33, 0.35, 0.3, 0.2, (5, 0))
        label(s, 0.1, y + 0.31, -0.3, 0.2, 0.14, (9, 0), yaw=70)
    elif k == 2:
        for i in range(3):
            full_sack(s, (0, y + 0.02, (i - 1) * 0.48), r, 0.95, 0.5, yaw=r.uniform(-6, 6))
        for i in range(2):
            full_sack(s, (0.02, y + 0.24, (i - 0.5) * 0.52), r, 0.9, 0.48, yaw=r.uniform(-9, 9))
    elif k == 3:
        for i in range(3):
            for j in range(5):
                gas(s, ((i - 1) * 0.32, y + 0.015, (j - 2) * 0.33), ("#2a6a9a", "#3a7a5a", "#8a8a86")[r.randrange(3)], r)
    elif k == 4:
        for i in range(4):
            for j in range(7):
                q = r.uniform(0.1, 0.13)
                melon(s, ((i - 1.5) * 0.24, y + 0.015 + q * 0.95, (j - 3) * 0.235), q, r)
        for i in range(3):
            for j in range(6):
                q = r.uniform(0.1, 0.125)
                melon(s, ((i - 1) * 0.24, y + 0.18 + q, (j - 2.5) * 0.235), q, r)
    s.stop((0, y + 0.1, 0), (w + 0.1, 0.32 if k == 0 else 0.55, L)).stop((0, 0.4, -0.08), (w + 0.25, 0.75, 0.7))
    return s


def melon(s, c, q, r):
    s.of("skin", (1, 1, 1))
    dark, pale = rgb("#1f3c1a"), rgb("#5c8a3a")
    with s.go(at(*c, yaw=r.uniform(0, 360), pitch=r.uniform(-80, 80), roll=r.uniform(-80, 80))):
        n = 16
        s.sheet(lambda u, v: (q * math.sin(math.pi * v) * math.cos(TAU * u), -q * 1.06 * math.cos(math.pi * v), -q * math.sin(math.pi * v) * math.sin(TAU * u)), n, 8,
                col=lambda u, v: dark if int(round(u * n)) % 2 else pale)
    return s


def gas(s, c, col, r):
    """A cooking-gas bottle."""
    with s.go(at(*c, yaw=r.uniform(0, 360))):
        s.of("paint", shade(rgb(col), r.uniform(0.85, 1.1)))
        s.lathe([(0.115, 0.0), (0.12, 0.035), (0.1, 0.04), (0.13, 0.055), (0.15, 0.09), (0.152, 0.3), (0.152, 0.302), (0.15, 0.44), (0.13, 0.5), (0.09, 0.54), (0.03, 0.555), (0.03, 0.57)], 20, 40)
        s.of("brass", "#a8883e")
        s.lathe([(0.018, 0.565), (0.018, 0.61), (0.024, 0.612), (0.024, 0.628), (0, 0.63)], 8)
        s.pole((0, 0.595, 0), (0.05, 0.595, 0), 0.009, 6)
        s.of("paint", shade(rgb(col), 0.9))
        for a0 in (0.3, 0.3 + math.pi):
            pts = [(0.095 * math.cos(a0 + 1.9 * j / 7), 0.535, 0.095 * math.sin(a0 + 1.9 * j / 7)) for j in range(8)]
            for y in (0.665,):
                s.tube([(p[0], y, p[2]) for p in pts], 0.009, 6)
            for p in (pts[0], pts[3], pts[-1]):
                s.beam(p, (p[0], 0.665, p[2]), 0.022, 0.005, 0.0)
    return s


def foul_cart():
    """Cairo's fuul seller: a painted cart, the copper qidra over its fire, bread, onions, tins."""
    s = Shape("foul_cart", "wood")
    r = random.Random(1200)
    w, d, y = 1.7, 0.78, 0.86
    s.of("paint", "#1f6a62")
    s.box((0, 0.63, 0), (w, 0.46, d), 0.008)
    # Painted panels: a border, lozenges, a red band.
    for z, n in ((d / 2 + 0.004, 1), (-d / 2 - 0.004, -1)):
        s.of("paint", "#c8a23c")
        for yy in (0.43, 0.83):
            s.box((0, yy, z), (w - 0.04, 0.035, 0.008), 0.001)
        for i in range(6):
            x = (i - 2.5) * 0.27
            s.of("paint", "#b8352a" if i % 2 else "#e6dcc0")
            with s.go(at(x, 0.63, z, yaw=0 if n > 0 else 180)):
                s.plate([(0.1, 0), (0, 0.15), (-0.1, 0), (0, -0.15)], 0.0, 0.006)
                s.of("paint", "#1f4a8a" if i % 2 else "#b8352a")
                s.plate([(0.05, 0), (0, 0.075), (-0.05, 0), (0, -0.075)], 0.006, 0.01)
    s.of("metal", "#b0b2ae")
    s.box((0, y + 0.012, 0), (w + 0.12, 0.03, d + 0.12), 0.006)
    for x in (-w / 2 - 0.05, w / 2 + 0.05):
        wheel(s, (x, 0.36, 0.0), 0.36, 14, 0.035, col="#a8322a", rim="metal")
    s.of("metal", IRON)
    for x in (-0.7, 0.7):
        s.box((x, 0.2, -d / 2 + 0.1), (0.04, 0.4, 0.04), 0.004)
    s.pole((-w / 2 - 0.55, 0.8, -0.28), (-w / 2, 0.8, -0.28), 0.016, 8)
    s.pole((-w / 2 - 0.55, 0.8, 0.28), (-w / 2, 0.8, 0.28), 0.016, 8)
    s.pole((-w / 2 - 0.55, 0.8, -0.28), (-w / 2 - 0.55, 0.8, 0.28), 0.019, 8)
    # The qidra, tilted a little to the ladle.
    s.of("brass", "#b0703a")
    with s.go(at(0.38, y - 0.08, -0.02, roll=9)):
        s.lathe([(0, 0), (0.16, 0.0), (0.27, 0.12), (0.3, 0.26), (0.25, 0.4), (0.13, 0.5), (0.095, 0.56), (0.1, 0.62), (0.13, 0.66), (0.12, 0.665), (0.085, 0.62), (0.08, 0.55)], 26, 50)
        s.of("wood", "#8a6a42")
        s.pole((0.02, 0.4, 0), (0.12, 0.98, 0.03), 0.013, 7)
        s.steam((0.0, 0.72, 0.0))
    s.of("ember", "#c8501c")
    with s.go(at(0.38, y + 0.015, -0.02)):
        s.lathe([(0.24, 0), (0.24, 0.02)], 18)
    for i in range(3):
        bowl(s, (-0.62 + i * 0.27, y + 0.03, 0.2), 0.11, 0.06, "#c8cac6", "metal")
        s.of("grain", ("#7a4a2a", "#4a7a34", "#d8d0b8")[i])
        with s.go(at(-0.62 + i * 0.27, y + 0.03, 0.2)):
            s.lathe([(0.1, 0.05), (0.05, 0.068), (0, 0.072)], 14, 80)
    for i in range(12):
        s.of("bread", shade(rgb("#c89a5c"), r.uniform(0.85, 1.1)))
        with s.go(at(-0.5 + r.uniform(-0.02, 0.02), y + 0.03 + i * 0.016, -0.17, yaw=r.uniform(0, 360))):
            s.lathe([(0, 0), (0.1, 0.002), (0.108, 0.008), (0.1, 0.016), (0, 0.022)], 14, 80)
    for i in range(4):
        s.of("glass", ("#c8a020", "#8a1a14", "#c8b878", "#d0b030")[i])
        with s.go(at(-0.08 + (i % 2) * 0.1, y + 0.03, -0.25 + (i // 2) * 0.1)):
            s.lathe([(0, 0), (0.035, 0), (0.037, 0.16), (0.014, 0.21), (0.014, 0.25), (0, 0.252)], 10)
    # The glass cabinet with its painted board.
    s.of("paint", "#b8352a")
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        s.box((x, y + 0.62, -d / 2 + 0.05), (0.04, 1.22, 0.04), 0.004)
    s.box((0, y + 1.22, -d / 2 + 0.05), (w - 0.05, 0.26, 0.04), 0.006)
    from sheets import BOARDS
    board(s, (0, y + 1.22, -d / 2 + 0.075), w - 0.15, 0.22, BOARDS[0])
    canopy_y = y + 1.3
    s.of("cloth", (1, 1, 1), 1.0)
    s.sheet(lambda u, v: ((u - 0.5) * (w + 0.3), canopy_y - 0.16 * v - 0.04 * math.sin(math.pi * u), -d / 2 - 0.05 + v * (d + 0.45)), 10, 5, True, uv=lambda u, v: (u * w, v * d), sway=lambda u, v: 0.4 * v)
    s.of("paint", "#b8352a")
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        s.pole((x, y + 0.02, d / 2 - 0.05), (x, canopy_y - 0.12, d / 2 - 0.05), 0.014, 7)
    hanging_bulb(s, -0.3, canopy_y - 0.08, 0.05, 0.22)
    s.stop((0, 0.5, 0), (w + 0.2, 1.0, d))
    return s


def board(s, c, w, h, cell, yaw=0.0, mat="print", tint=(1, 1, 1)):
    """A painted board or poster: a piece of the printed sheet, looking along +z."""
    u0, v0, u1, v1 = cell
    s.of(mat, tint)
    with s.go(at(*c, yaw=yaw)):
        s.quad((-w / 2, -h / 2, 0), (w / 2, -h / 2, 0), (w / 2, h / 2, 0), (-w / 2, h / 2, 0), (0, 0, 1), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
    return s


def corn_cart():
    """A grill on wheels: corn over charcoal, its smoke."""
    s = Shape("corn_cart", "metal")
    r = random.Random(1300)
    s.of("metal", "#77736c")
    for z in (-0.292, 0.292):
        s.box((0, 0.72, z), (1.1, 0.24, 0.016), 0.003)
    for x in (-0.542, 0.542):
        s.box((x, 0.72, 0), (0.016, 0.24, 0.57), 0.003)
    s.box((0, 0.66, 0), (1.04, 0.02, 0.54), 0.0)
    s.of("paint", "#a8322a")
    s.box((0, 0.5, 0), (1.12, 0.2, 0.62), 0.006)
    for x in (-0.5, 0.5):
        for z in (-0.24, 0.24):
            s.of("metal", IRON)
            s.box((x, 0.27, z), (0.035, 0.46, 0.035), 0.003)
        wheel(s, (x * 1.18, 0.2, -0.18), 0.2, 8, 0.035, col="#5a5a56", rim="metal")
    for i in range(70):
        if r.random() < 0.3:
            s.of("ember", "#c83a10")
        else:
            s.of("rubber", "#1c1a18")
        with s.go(at(r.uniform(-0.48, 0.48), 0.72 + r.uniform(0, 0.05), r.uniform(-0.23, 0.23), yaw=r.uniform(0, 360), pitch=r.uniform(0, 90))):
            s.box((0, 0, 0), (0.05, 0.035, 0.04), 0.008)
    s.of("metal", IRON)
    for i in range(14):
        s.pole((-0.5 + i / 13, 0.84, -0.29), (-0.5 + i / 13, 0.84, 0.29), 0.004, 5)
    for i in range(6):
        with s.go(at((i - 2.5) * 0.17, 0.87, r.uniform(-0.04, 0.04), yaw=r.uniform(-12, 12), pitch=90)):
            s.of("skin", shade(rgb("#d8a83a" if i % 3 else "#8a5a1c"), 1.0))
            s.lathe([(0, -0.11), (0.018, -0.1), (0.026, -0.03), (0.024, 0.05), (0.012, 0.11), (0, 0.12)], 10, 60)
            s.of("leaf", "#a8b060")
            s.lathe([(0.01, -0.2), (0.03, -0.12), (0.02, -0.1)], 7)
    s.steam((0.0, 0.92, 0.0), "smoke")
    s.stop((0, 0.45, 0), (1.15, 0.9, 0.62))
    return s


def juice_cart():
    """Prickly pears on ice: a green barrow heaped with them, a bucket, tongs."""
    s = Shape("pear_cart", "wood")
    r = random.Random(1350)
    s.of("paint", "#2a7a3c")
    s.box((0, 0.66, 0), (1.5, 0.26, 0.82), 0.008)
    s.of("paint", "#e8dcb8")
    for z in (0.415, -0.415):
        s.box((0, 0.66, z), (1.4, 0.05, 0.006), 0.0)
    for x in (-0.8, 0.8):
        wheel(s, (x, 0.34, -0.1), 0.34, 12, 0.035, col="#a8322a", rim="metal")
    s.of("metal", IRON)
    for x in (-0.6, 0.6):
        s.box((x, 0.27, 0.32), (0.04, 0.54, 0.04), 0.003)
    FRUIT["pear"] = (("#b8682a", "#9a9a3a", "#c4803a"), 0.068, 1.3, 0.08)
    heap(s, (0, 0.8, 0), 1.4, 0.74, 0.2, "pear", r)
    del FRUIT["pear"]
    s.of("plastic", "#2a62a8")
    with s.go(at(0.95, 0.0, 0.38)):
        s.lathe([(0, 0), (0.12, 0), (0.15, 0.26), (0.16, 0.265), (0.142, 0.25), (0.11, 0.02), (0, 0.02)], 18)
    s.stop((0, 0.55, 0), (1.55, 0.9, 0.85))
    return s


def crates(k):
    """Crates: 0 a stack of palm-rib ones, 1 of empty ones thrown together, 2 full of tomatoes, 3 of onions and lemons."""
    s = Shape("crates_%d" % k, "wood")
    r = random.Random(1400 + k)
    if k == 0:
        for i in range(3):
            for j in range(4 - i % 2):
                crate(s, ((i - 1) * 0.56 + r.uniform(-0.02, 0.02), j * 0.3, r.uniform(-0.03, 0.03)), 0.52, 0.38, 0.29, r)
        s.stop((0, 0.58, 0), (1.66, 1.16, 0.4))
    elif k == 1:
        for x, y, z, yaw, roll_ in ((-0.4, 0, 0, 8, 0), (0.2, 0, 0.06, -14, 0), (-0.1, 0.3, 0.02, 25, 0), (0.75, 0.2, 0.0, 10, 90), (-0.42, 0.29, 0.0, -5, 0)):
            with s.go(at(x, y, z, yaw=yaw, roll=roll_)):
                crate(s, (0, 0, 0), 0.52, 0.38, 0.28, r)
        s.stop((0, 0.3, 0), (1.5, 0.6, 0.45))
    else:
        kinds = ("tomato", "tomato", "eggplant") if k == 2 else ("onion", "lemon", "potato")
        for i in range(3):
            for j in range(2 if i < 2 else 1):
                crate(s, ((i - 1) * 0.56, j * 0.25, 0), 0.52, 0.38, 0.24, r)
            heap(s, ((i - 1) * 0.56, (0.45 if i < 2 else 0.2), 0), 0.48, 0.34, 0.07, kinds[i], r)
        s.stop((0, 0.27, 0), (1.66, 0.54, 0.4))
    return s


def sacks(k):
    """Sacks: 0 three open ones of grain, 1 a pile lying, 2 cement and sand for a building."""
    s = Shape("sacks_%d" % k, "cloth")
    r = random.Random(1500 + k)
    if k == 0:
        for i, col in enumerate(("#d8c89a", "#7a4a26", "#c8a05a")):
            sack(s, ((i - 1) * 0.5, 0, r.uniform(-0.04, 0.04)), 0.23, 0.58, r, col)
        s.stop((0, 0.3, 0), (1.45, 0.6, 0.5))
    else:
        n = 0
        for layer, count in enumerate((4, 3, 2)):
            for i in range(count):
                full_sack(s, ((i - (count - 1) / 2) * 0.46, layer * 0.215, r.uniform(-0.05, 0.05)), r, 0.8, 0.46, yaw=90 + r.uniform(-7, 7), col="#b09468" if k == 1 else "#b8b4a8", mat="sack" if k == 1 else "paper")
                n += 1
        s.stop((0, 0.24, 0), (1.85, 0.46, 0.8)).stop((0, 0.55, 0), (0.95, 0.2, 0.75))
    return s


def make():
    out = [stall_fruit(k) for k in range(3)] + [stall_spice(0), stall_spice(1), stall_lanterns(0), stall_clothes(0), stall_clothes(1), stall_bread(0),
           stall_books(0), stall_books(1), stall_pottery(0), stall_carpets(0), stall_carpets(1), stall_dates(0)]
    out += [umbrella(k) for k in range(2)] + [cart(k) for k in range(5)] + [foul_cart(), corn_cart(), juice_cart()]
    out += [crates(k) for k in range(4)] + [sacks(k) for k in range(3)]
    return out
