"""What the shops set out before their doors, each thing of its own: crates with every fruit in them, sacks of spice,
brass and copper, basins, folded cloth and cloth on its rolls, bread on its trays, cartons, and robes on a rail. They
take the places of the first version's flat ones (Tools/import_sold.py says where), so each is as large as what it
replaces and stands as that did: its foot at 0, its front towards +z; a robe hangs from (0, 0, 0)."""

import math
import random

from kit import TAU, Shape, at, curve, mix, rgb, shade
from market import BRIGHT, GOWNS, STEEL, garment, label, wood

# ---- Fruit, one at a time


def closed(s, f, nu, nv, col=None):
    """A skin shut at both ends: `f(a, v)`, a round it (radians), v 0 at its foot to 1 at its top."""
    s.wrapped(f, nu, nv, uv=lambda u, v: (u * 0.2, v * 0.1), col=(lambda u, v: col(TAU * u, v)) if col else None, shut=True)


def round_(r0, squash=1.0, dent=0.0, foot=0.0, lobes=0, deep=0.0, lump=0.0, p=0.0, nip=0.0):
    """A ball's form: drawn in at the poles, lobed, lumpy or with a nipple at each end."""
    def f(a, v):
        y, w = -math.cos(math.pi * v), math.sin(math.pi * v)
        pull = 1.0 - dent * math.exp(-(1 - y) * 7.0) - foot * math.exp(-(1 + y) * 7.0)
        k = 1.0 + deep * math.cos(lobes * a) * w + lump * (math.sin(3 * a + 5 * y + p) + math.sin(2 * a - 4 * y + 2 * p))
        out = y * squash * pull + nip * (math.exp(-(1 - y) * 14.0) - math.exp(-(1 + y) * 14.0))
        return (w * k * r0 * math.cos(a), out * r0 * (1 + 0.5 * lump * math.sin(a + p)), w * k * r0 * math.sin(a))
    return f


def cap(s, y, r0, n, col, drop=0.25, thick=0.002):
    """The green star a tomato or an aubergine keeps from its stalk."""
    s.of("skin", col)
    for k in range(n):
        a = TAU * k / n
        c, q = math.cos(a), math.sin(a)
        side = (-q * r0 * 0.22, 0, c * r0 * 0.22)
        mid = (c * r0 * 0.5, y - drop * r0 * 0.25 + 0.002, q * r0 * 0.5)
        tip = (c * r0, y - drop * r0, q * r0)
        for way in (1, -1):
            pts = [(0, y + thick, 0), tuple(m + e for m, e in zip(mid, side)), tip, tuple(m - e for m, e in zip(mid, side))]
            if way < 0:
                pts = pts[::-1]
            s.quad(*pts, n=(0, way, 0), uv=((0, 0), (0.02, 0), (0.02, 0.02), (0, 0.02)))


def stalk(s, y, long_, r0, col, lean=0.2):
    s.of("bark", col)
    s.tube([(0, y - 0.004, 0), (lean * long_ * 0.4, y + long_ * 0.6, 0), (lean * long_, y + long_, 0)], [r0, r0 * 0.8, r0 * 1.15], 5)


def fruit(s, kind, r):
    """One of `kind`, its middle at 0, its stalk up (or, a long one, lying along x)."""
    j, p = r.uniform(0.84, 1.1), r.uniform(0, 9)
    size = r.uniform(0.92, 1.06)
    if kind == "orange":
        c = shade(rgb(r.choice(("#e07a14", "#e88a1c", "#d9700f", "#e39422"))), j)
        s.of("skin", c)
        closed(s, round_(0.037 * size, 0.95, 0.1, 0.05), 11, 7, lambda a, v: mix(c, rgb("#b8902a"), 0.35 * max(0.0, v * 6 - 5)))
        s.of("skin", "#55602a")
        s.lathe([(0.004, 0.0315 * size), (0.003, 0.0345 * size), (0.0, 0.0345 * size)], 5)
    elif kind == "tomato":
        c = shade(rgb(r.choice(("#b5210f", "#c02a14", "#a81c10", "#c43c1a"))), j)
        s.of("skin", c)
        closed(s, round_(0.036 * size, 0.8, 0.2, 0.05, 5, 0.025), 12, 7, lambda a, v: mix(c, rgb("#c8702a"), 0.5 * max(0.0, v * 5 - 4)))
        cap(s, 0.0225 * size, 0.02, 5, shade(rgb("#3c5c1e"), j))
        stalk(s, 0.022 * size, 0.008, 0.0022, "#4c6a2a")
    elif kind == "apple":
        red, pale = shade(rgb(r.choice(("#8e1518", "#a3201c", "#7c1216"))), j), rgb("#b89a3c")
        s.of("skin", red)
        closed(s, round_(0.037 * size, 0.9, 0.3, 0.16, 5, 0.015), 12, 7,
               lambda a, v: mix(red, pale, max(0.0, min(0.75, 0.3 * math.sin(a + p) + 0.16 * math.sin(9 * a) * math.sin(3 * a + p) + 0.9 * max(0.0, v - 0.78)))))
        stalk(s, 0.024 * size, 0.014, 0.0016, "#4a3420")
    elif kind == "lemon":
        c = shade(rgb(r.choice(("#dcb91c", "#e6c62a", "#d2b022", "#c9b832"))), j)
        s.of("skin", c)
        with s.go(at(roll=90)):
            closed(s, round_(0.027 * size, 1.16, nip=0.2, lump=0.012, p=p), 10, 8, lambda a, v: mix(c, rgb("#8c9a30"), 0.4 * max(0.0, v * 7 - 6)))
    elif kind == "pomegranate":
        c, d = shade(rgb(r.choice(("#9c2a28", "#a83a30", "#8c2024"))), j), rgb("#c08a4a")
        s.of("skin", c)
        closed(s, round_(0.044 * size, 0.94, 0.04, 0.05, 6, 0.018), 12, 7, lambda a, v: mix(c, d, max(0.0, 0.32 * math.sin(a + p))))
        s.of("skin", mix(c, d, 0.35))
        s.lathe([(0.011, 0.037 * size), (0.0085, 0.045 * size), (0.0125, 0.054 * size), (0.0095, 0.052 * size), (0.006, 0.043 * size)], 6, 80)
    elif kind == "potato":
        c = shade(rgb(r.choice(("#a5804a", "#94703e", "#b08a54", "#8a6a42"))), j)
        s.of("clay", c)
        with s.go(at(roll=90)):
            closed(s, round_(0.029 * size, r.uniform(1.1, 1.45), lump=0.05, p=p), 12, 9, lambda a, v: shade(c, 1.0 + 0.12 * math.sin(5 * a + 9 * v + p)))
    elif kind == "onion":
        c = shade(rgb(r.choice(("#8c3440", "#7c2c3c", "#a05a34", "#98463a"))), j)
        s.of("skin", c)
        closed(s, round_(0.034 * size, 0.86, foot=0.12, nip=0.3), 12, 8, lambda a, v: mix(shade(c, 1.0 + 0.14 * math.sin(6 * a + p)), rgb("#b89a68"), 0.8 * max(0.0, v * 5 - 4.1)))
        s.of("bark", "#a88a5c")
        s.tube([(0, 0.033 * size, 0), (0.002, 0.044 * size, 0.001), (0.006, 0.052 * size, 0.003)], [0.005, 0.003, 0.0015], 5)
    elif kind == "mango":
        g, y, d = rgb("#6c842a"), shade(rgb(r.choice(("#d98a1c", "#cf7c1a", "#d99a30"))), j), rgb("#a83018")
        s.of("skin", y)
        k = r.uniform(0.2, 0.8)
        with s.go(at(roll=90)):
            closed(s, lambda a, v: (lambda q: (q[0] * (1 + 0.16 * v), q[1], q[2] * 0.84))(round_(0.037 * size, 1.32, foot=0.04)(a, v)), 11, 8,
                   lambda a, v: mix(mix(y, g, max(0.0, k + 0.4 * math.sin(a + p)) * 0.7), d, max(0.0, v - 0.35) * 1.3 * max(0.0, math.sin(a + p + 2))))
    elif kind == "date":
        c = shade(rgb(r.choice(("#3a1a0e", "#4c2412", "#2c130a", "#5a3018"))), j)
        s.of("glass" if r.random() < 0.18 else "skin", c)
        with s.go(at(roll=90)):
            closed(s, round_(0.0115 * size, 1.85, lump=0.05, p=p), 7, 6)
    elif kind == "pepper":
        c = shade(rgb(r.choice(("#2f6a1c", "#3a7a22", "#28601a", "#2f6a1c", "#a3241a"))), j)
        s.of("skin", c)
        n, tall, bend = r.choice((3, 3, 4)), r.uniform(0.038, 0.05), r.uniform(-0.008, 0.008)

        def lobed(a, v):
            # Broad shoulders, drawn in round the stalk, narrowing to a blunt lobed foot.
            t = math.sin(math.pi * v) ** 0.42 * (0.62 + 0.42 * v)
            k = 1.0 - 0.13 * (0.5 - 0.5 * math.cos(n * a + p)) ** 2 * 1.6
            y = -math.cos(math.pi * v) * tall * (1.0 - 0.34 * math.exp(-(1 - v) * 9.0)) + 0.005 * math.cos(n * a + p) * max(0.0, 1 - 3 * v)
            w = 0.034 * size * t * k
            return (w * math.cos(a) + bend * v * v, y, w * math.sin(a))
        closed(s, lobed, 16, 9)
        stalk(s, tall * 0.68, 0.024, 0.0036, "#4c7a2c", 0.5)
    elif kind == "cucumber":
        c = shade(rgb(r.choice(("#1f4a1c", "#28561e", "#1c4218"))), j)
        s.of("skin", c)
        long_, bend = r.uniform(0.145, 0.18), r.uniform(-0.012, 0.012)
        n = 7
        pts = [((k / n - 0.5) * long_, 0.0, bend * math.sin(math.pi * k / n)) for k in range(n + 1)]
        s.tube(pts, [0.017 * size * (max(0.02, 1 - abs(2 * k / n - 1) ** 5)) ** 0.5 for k in range(n + 1)], 9)
        s.of("skin", "#a8b45a")
        s.ball((long_ * 0.485, 0, 0), 0.0045, 6, 4)
    elif kind == "aubergine":
        c = shade(rgb(r.choice(("#1c1024", "#24142e", "#170c1e"))), j)
        s.of("enamel", c)
        long_ = r.uniform(0.15, 0.18)
        with s.go(at(-long_ / 2, 0, 0, roll=-90)):
            closed(s, lambda a, v: (lambda w: (w * math.cos(a), long_ * v, w * math.sin(a)))(0.036 * size * math.sin(math.pi * min(1.0, v * 0.86 + 0.0) ** 0.62) ** 0.75 if v < 1 else 0.0), 12, 9)
            with s.go(at(0, long_ * 0.955, 0)):
                cap(s, 0.004, 0.028, 5, "#4a5c2a", 0.9)
                stalk(s, 0.0, 0.026, 0.005, "#5c6a34", 0.3)
    return s


# kind: (how far apart along the crate, and across it, how high one layer over the other, lying along it)
PACK = {"orange": (0.074, 0.066, 0.052, False), "tomato": (0.071, 0.064, 0.045, False), "apple": (0.073, 0.066, 0.05, False), "lemon": (0.068, 0.054, 0.042, True),
        "pomegranate": (0.087, 0.078, 0.062, False), "potato": (0.078, 0.06, 0.044, True), "onion": (0.068, 0.061, 0.05, False), "mango": (0.1, 0.076, 0.056, True),
        "date": (0.042, 0.026, 0.02, True), "pepper": (0.076, 0.07, 0.056, False), "cucumber": (0.156, 0.034, 0.028, True), "aubergine": (0.155, 0.07, 0.056, True)}
UNDER = {"orange": "#7a3c0c", "tomato": "#5c120a", "apple": "#4a0e0e", "lemon": "#7c6414", "pomegranate": "#4c1614", "potato": "#4c3a22", "onion": "#40181c", "mango": "#6a4a16",
         "date": "#1a0a06", "pepper": "#183410", "cucumber": "#10260e", "aubergine": "#0c0610"}


def filled(s, kind, w, d, y, r):
    """A crate's inside, `w` by `d`, filled to about `y` and heaped a little over it."""
    along, across, up, lies = PACK[kind]
    low = y - up * 1.6
    s.of("skin", UNDER[kind])
    s.quad((-w / 2, low, d / 2), (w / 2, low, d / 2), (w / 2, low, -d / 2), (-w / 2, low, -d / 2), (0, 1, 0))
    for layer in range(3):
        inset = 0.0 if layer < 2 else 0.16
        wide, deep = w * (1 - inset), d * (1 - inset)
        nx, nz = max(1, int(wide / along)), max(1, int(deep / across))
        for j in range(nz):
            for i in range(nx + (1 if (j + layer) % 2 == 0 and nx > 3 else 0)):
                if layer == 2 and r.random() < 0.42 or layer == 1 and r.random() < 0.05:
                    continue
                n = nx + (1 if (j + layer) % 2 == 0 and nx > 3 else 0)
                x = (i + 0.5 - n / 2) * min(along * 1.04, (wide - along * 0.1) / n) + r.uniform(-0.05, 0.05) * along
                z = (j + 0.5 - nz / 2) * deep / nz + r.uniform(-0.06, 0.06) * across
                turn = at(x, y - up * (1 - layer) + r.uniform(-0.08, 0.08) * up, z, yaw=r.gauss(0, 9) + (180 if r.random() < 0.5 else 0) if lies and kind != "potato" else r.uniform(0, 360),
                          pitch=r.uniform(0, 360) if lies and kind != "aubergine" else r.gauss(0, 38), roll=r.gauss(0, 5) if lies else r.gauss(0, 38))
                with s.go(turn):
                    fruit(s, kind, r)
    return s


def slats(s, w, d, h, r):
    """A crate of thin sawn boards, stapled to its corner posts, with daylight between them."""
    col = shade(rgb(r.choice(("#a88a60", "#9a7a52", "#b0946c", "#8c7048"))), r.uniform(0.85, 1.05))
    s.of("wood", shade(col, 0.8))
    for k in range(5):
        s.box((0, 0.006, (k - 2) * d / 5.2), (w - 0.01, 0.008, d / 6), 0.001)
    for sx in (-1, 1):
        for sz in (-1, 1):
            s.of("wood", shade(col, r.uniform(0.8, 1.0)))
            s.box((sx * (w / 2 - 0.018), h / 2 + 0.004, sz * (d / 2 - 0.018)), (0.024, h + 0.012, 0.024), 0.002)
    for k in range(3):
        y = 0.036 + (h - 0.062) * k / 2
        for sz in (-1, 1):
            s.of("wood", shade(col, r.uniform(0.86, 1.12)))
            with s.go(at(0, y, sz * (d / 2 - 0.003), roll=r.uniform(-0.5, 0.5))):
                s.box((0, 0, 0), (w + r.uniform(-0.004, 0.006), 0.05, 0.006), 0.001)
                s.of("metal", "#8a8680")
                for sx in (-1, 1):
                    s.box((sx * (w / 2 - 0.018), r.uniform(-0.01, 0.01), sz * 0.0035), (0.011, 0.0016, 0.0014), 0.0)
        for sx in (-1, 1):
            s.of("wood", shade(col, r.uniform(0.86, 1.12)))
            s.box((sx * (w / 2 - 0.003), y, 0), (0.006, 0.05, d - 0.008), 0.001)


def moulded(s, w, d, h, r):
    """A crate of moulded plastic: a thick lip, ribs, and slots between them."""
    col = shade(rgb(r.choice(("#1d5a34", "#1c3f7c", "#2a2c2e", "#8c1e1a", "#b8ae9a"))), r.uniform(0.85, 1.1))
    s.of("plastic", col)
    s.box((0, 0.008, 0), (w - 0.02, 0.012, d - 0.02), 0.003)
    for y, tall, out in ((h - 0.012, 0.026, 0.008), (0.022, 0.034, 0.0), (h * 0.55, 0.014, 0.002)):
        for sz in (-1, 1):
            s.box((0, y, sz * (d / 2 - 0.006)), (w + 2 * out, tall, 0.01 + out), 0.003)
        for sx in (-1, 1):
            s.box((sx * (w / 2 - 0.006), y, 0), (0.01 + out, tall, d), 0.003)
    for sz in (-1, 1):
        for k in range(13):
            s.box(((k - 6) * (w - 0.02) / 12, h / 2, sz * (d / 2 - 0.007)), (0.0115 if k % 6 else 0.03, h - 0.02, 0.006), 0.0015)
    for sx in (-1, 1):
        for k in range(9):
            if k in (3, 4, 5):
                s.box((sx * (w / 2 - 0.007), h * 0.36, (k - 4) * (d - 0.02) / 8), (0.006, h * 0.4, 0.0115), 0.0015)     # (the hand's hole over them)
            else:
                s.box((sx * (w / 2 - 0.007), h / 2, (k - 4) * (d - 0.02) / 8), (0.006, h - 0.02, 0.0115), 0.0015)


KINDS = ("orange", "tomato", "cucumber", "apple", "lemon", "aubergine", "pomegranate", "pepper", "potato", "onion", "mango", "date")


def crate_of(kind, k):
    s = Shape("sold_crate_%s_%d" % (kind, k), "wood")
    r = random.Random("%s %d" % (kind, k))
    w, d, h = 0.5, 0.36, 0.2
    (moulded if (k + KINDS.index(kind)) % 2 else slats)(s, w, d, h, r)
    filled(s, kind, w - 0.03, d - 0.03, h - 0.012, r)
    if k == 1:
        # What a kilo of it costs.
        label(s, 0.1, h + 0.045, d / 2 - 0.045, 0.15, 0.095, (r.randrange(99), 0), -14, r.uniform(-9, 9))
        s.of("reed", "#b89a68")
        s.pole((0.1, h - 0.03, d / 2 - 0.044), (0.1, h + 0.06, d / 2 - 0.047), 0.0028, 5)
    return s


# ---- Sacks

SPICE = ("#a83418", "#cf8a14", "#5c3820", "#4e5a26", "#2c1c14", "#c0a468", "#7a1614", "#d8d0b8")


def sack_of(k):
    """An open sack of jute, its neck rolled down, full of what the shop sells by weight."""
    s = Shape("sold_sack_%d" % k, "cloth")
    r = random.Random(7100 + k)
    h, r0, p, q = 0.5, 0.225, r.uniform(0, 9), r.uniform(0, 9)
    col = shade(rgb(r.choice(("#a98c5e", "#9c8054", "#b3976a", "#c4b698"))), r.uniform(0.9, 1.05))
    s.of("sack", col)

    def body(a, v):
        y = h * 0.93 * v
        w = 0.86 + 0.2 * math.sin(math.pi * min(1.0, v * 0.95 + 0.12)) - 0.03 * v
        w *= 1 - 0.5 * max(0.0, 0.06 - v) / 0.06 * 0.35
        # Creases down from the neck, soft bulges below, and the seam at a side.
        f = 0.018 * v ** 2 * math.sin(11 * a + p + 2 * v) + 0.022 * math.sin(2 * a + q) * math.sin(math.pi * v) + 0.013 * math.sin(3 * a + 7 * v + p) + 0.008 * math.sin(23 * v + 2 * math.sin(a * 2 + q)) * (1 - v)
        return (math.cos(a) * r0 * (w + f), y, math.sin(a) * r0 * (w + f))
    s.wrapped(body, 40, 16, uv=lambda u, v: (u * 1.45, v * h), col=lambda u, v: shade(col, 0.72 + 0.36 * min(1.0, v * 3.0) - 0.08 * max(0.0, math.sin(11 * -TAU * u + p + 2 * v + 1.6)) * v))
    # (Its bottom, seen once it has been knocked over.)
    s.disc(r0 * 0.76, 0.004, False, 28, shade(col, 0.6))

    def roll(a, v):
        g = TAU * v
        n = 1 + 0.2 * math.sin(5 * a + q) + 0.12 * math.sin(13 * a + p)
        wide = r0 * (0.965 + 0.016 * math.sin(3 * a + p)) + 0.021 * n * math.cos(g)
        return (math.cos(a) * wide, h * 0.955 + 0.008 * math.sin(2 * a + q) + 0.03 * n * math.sin(g), math.sin(a) * wide)
    s.wrapped(roll, 40, 8, uv=lambda u, v: (u * 1.45, v * 0.16), col=lambda u, v: shade(col, 0.94 + 0.12 * math.sin(13 * -TAU * u + p)))
    fill = rgb(SPICE[k % len(SPICE)])
    s.of("grain", fill)
    dip = r.uniform(0, TAU)

    def heap(a, v):
        w = max(0.004, 1 - v)
        up = 0.115 * (1 - w ** 1.35) + 0.006 * math.sin(4 * a + p) * math.sin(math.pi * v)
        x, z = math.cos(a) * w * r0 * 0.95, math.sin(a) * w * r0 * 0.95
        # (Where the scoop has been.)
        up -= 0.034 * math.exp(-((x - 0.09 * math.cos(dip)) ** 2 + (z - 0.09 * math.sin(dip)) ** 2) / 0.0024)
        return (x, h * 0.93 + up, z)
    s.wrapped(heap, 28, 10, uv=lambda u, v: (math.cos(TAU * u) * (1 - v) * 0.22, math.sin(TAU * u) * (1 - v) * 0.22), col=lambda u, v: shade(fill, 0.8 + 0.25 * v))
    if k % 2 == 0:
        # The seller's scoop, left in it.
        s.of("metal", "#a8a8a4")
        with s.go(at(0.085 * math.cos(dip), h * 1.045, 0.085 * math.sin(dip), yaw=-math.degrees(dip), pitch=0, roll=20)):
            s.sheet(lambda u, v: ((v - 0.4) * 0.13, -0.03 * math.sin(math.pi * u), -math.cos(math.pi * u) * 0.036 * (1 - 0.25 * v ** 4)), 10, 4, True, uv=lambda u, v: (u * 0.1, v * 0.1))
            s.tube([(0.076, -0.012, 0), (0.11, 0.0, 0), (0.17, 0.012, 0)], [0.006, 0.0075, 0.009], 7)
    label(s, 0.0, h + 0.055, 0.12, 0.16, 0.1, (k * 5 + 3, 0), -10, r.uniform(-14, 14))
    s.of("reed", "#b89a68")
    s.pole((0.0, h - 0.02, 0.118), (0.0, h + 0.08, 0.115), 0.003, 5)
    return s


# ---- Brass and copper

def handle(s, pts, thick):
    """A bent handle, as thick at each point as it says there."""
    p = curve([(*a, t) for a, t in zip(pts, thick)], 5)
    s.tube([q[:3] for q in p], [q[3] for q in p], 10)


def pot(metal, k):
    s = Shape("sold_pot_%s_%d" % (metal, k), "metal")
    r = random.Random("%s %d" % (metal, k))
    col = shade(rgb("#b08a3c" if metal == "brass" else "#a8603a"), r.uniform(0.92, 1.08))
    s.of("brass", col)
    if k == 0:
        # A dallah: the coffee pot, its waist, its beak and its tall lid.
        s.lathe([(0, 0.004), (0.082, 0.0), (0.1, 0.006), (0.128, 0.05), (0.132, 0.08), (0.118, 0.12), (0.08, 0.165), (0.066, 0.19), (0.072, 0.2), (0.066, 0.21), (0.084, 0.245), (0.098, 0.262), (0.094, 0.27)], 32, 40)
        s.lathe([(0.096, 0.264), (0.088, 0.276), (0.06, 0.292), (0.026, 0.302), (0.012, 0.31), (0.02, 0.32), (0.012, 0.33), (0.005, 0.345), (0.0, 0.352)], 28, 40)
        for y, w in ((0.105, 0.1265), (0.055, 0.1315)):
            s.lathe([(w - 0.002, y - 0.006), (w + 0.0035, y), (w - 0.002, y + 0.006)], 32, 80)
        s.sheet(lambda u, v: (0.07 + 0.125 * v, 0.215 + 0.075 * v - 0.03 * math.sin(math.pi * u) * (1 - 0.75 * v), (u - 0.5) * 0.07 * (1 - 0.86 * v)), 8, 8, True, uv=lambda u, v: (u * 0.1, v * 0.1))
        handle(s, [(-0.068, 0.25, 0), (-0.13, 0.252, 0), (-0.168, 0.2, 0), (-0.166, 0.13, 0), (-0.128, 0.08, 0)], [0.008, 0.0095, 0.0105, 0.0095, 0.008])
    elif k == 1:
        # A cooking pot with its lid on and two riveted ears.
        s.lathe([(0, 0.004), (0.12, 0.0), (0.142, 0.012), (0.162, 0.07), (0.164, 0.13), (0.152, 0.185), (0.146, 0.2), (0.166, 0.208), (0.166, 0.214)], 36, 35)
        s.lathe([(0.17, 0.212), (0.17, 0.219), (0.15, 0.226), (0.11, 0.25), (0.06, 0.267), (0.022, 0.274), (0.012, 0.284), (0.012, 0.292), (0.026, 0.302), (0.024, 0.318), (0.0, 0.326)], 36, 35)
        for sx in (-1, 1):
            handle(s, [(sx * 0.158, 0.168, -0.045), (sx * 0.186, 0.176, -0.04), (sx * 0.198, 0.18, 0), (sx * 0.186, 0.176, 0.04), (sx * 0.158, 0.168, 0.045)], [0.0065] * 5)
            for z in (-0.045, 0.045):
                with s.go(at(sx * 0.158, 0.168, z)):
                    s.ball((0, 0, 0), 0.0115, 8, 5)
    else:
        # A tall jug for water, beaten all over.
        n, p = 30, r.uniform(0, 9)
        prof = [(0.06, 0.0), (0.066, 0.01), (0.1, 0.05), (0.122, 0.1), (0.12, 0.15), (0.092, 0.2), (0.058, 0.235), (0.05, 0.262), (0.058, 0.3), (0.076, 0.334)]

        def beaten(a, v):
            t = v * (len(prof) - 1)
            i = min(len(prof) - 2, int(t))
            f = t - i
            f = f * f * (3 - 2 * f) * 0.4 + f * 0.6
            w, y = (prof[i][e] * (1 - f) + prof[i + 1][e] * f for e in (0, 1))
            w += 0.0011 * math.sin(15 * a + p) * math.sin(38 * v + math.sin(4 * a)) * (v < 0.7)
            return (w * math.cos(a), y, w * math.sin(a))
        s.wrapped(beaten, 60, 40, uv=lambda u, v: (u * 0.5, v * 0.35))
        s.of("brass", shade(col, 0.7))
        s.wrapped(lambda a, v: (lambda c: (c[0] * 0.97, c[1], c[2] * 0.97))(beaten(-a, v)), 30, 20, uv=lambda u, v: (u * 0.5, v * 0.35))
        s.of("brass", col)
        handle(s, [(-0.062, 0.31, 0), (-0.115, 0.305, 0), (-0.15, 0.25, 0), (-0.148, 0.18, 0), (-0.115, 0.13, 0)], [0.007, 0.0085, 0.0095, 0.0085, 0.007])
        s.lathe([(0.076, 0.332), (0.0795, 0.336), (0.076, 0.34), (0.072, 0.336)], n, 80)
    return s


# ---- What a house needs

PLASTIC = {"red": "#a81a18", "blue": "#1b4c96", "green": "#1f7a42", "pink": "#c45a8a"}


def basins(name, k):
    """Basins one in another, and beside every second lot a bucket with its bail."""
    s = Shape("sold_basins_%s_%d" % (name, k), "metal")
    r = random.Random("%s %d" % (name, k))
    others = [PLASTIC[n] for n in PLASTIC if n != name]
    y = 0.0
    if k == 0:
        for i, r0 in enumerate((0.225, 0.222, 0.219, 0.21)):
            s.of("plastic", shade(rgb(PLASTIC[name] if i % 2 == 0 else r.choice(others)), r.uniform(0.85, 1.1)))
            with s.go(at(r.uniform(-0.006, 0.006), y, r.uniform(-0.006, 0.006), yaw=r.uniform(0, 90), pitch=r.uniform(-1.6, 1.6), roll=r.uniform(-1.6, 1.6))):
                s.lathe([(0, 0.0), (r0 * 0.66, 0.0), (r0 * 0.7, 0.006), (r0 * 0.93, 0.112), (r0, 0.118), (r0 * 1.012, 0.112), (r0 * 1.02, 0.116), (r0 * 1.005, 0.126), (r0 * 0.92, 0.12), (r0 * 0.68, 0.014), (0, 0.01)], 40, 40)
            y += 0.034
    else:
        for i in range(3):
            c = shade(rgb(PLASTIC[name] if i != 1 else r.choice(others)), r.uniform(0.85, 1.1))
            s.of("plastic", c)
            with s.go(at(r.uniform(-0.004, 0.004), y, 0, yaw=r.uniform(-20, 20))):
                s.lathe([(0, 0.0), (0.098, 0.0), (0.103, 0.006), (0.134, 0.2), (0.144, 0.203), (0.146, 0.212), (0.132, 0.214), (0.1, 0.014), (0, 0.01)], 36, 40)
                for yy in (0.165, 0.178):
                    s.lathe([(0.128, yy - 0.004), (0.1325, yy), (0.129, yy + 0.004)], 36, 80)
                s.of("metal", "#a4a6a4")
                s.tube([(-0.142, 0.19, 0)] + [(-0.142 * math.cos(math.pi * j / 10), 0.19 - 0.05 * math.sin(math.pi * j / 10), 0.145 * math.sin(math.pi * j / 10)) for j in range(1, 10)] + [(0.142, 0.19, 0)], 0.0022, 6)
            y += 0.03
    return s


# ---- Cloth

CLOTHS = ("#7a1c24", "#1f3f66", "#c08a2c", "#22543e", "#d8d0bc", "#5a2450", "#2c2c30", "#b05a3a", "#5c7a8c", "#a83c5c", "#8c7a58", "#e2ded2")


def fold(s, x, y, z, w, d, h, col, r):
    """A length of cloth folded over and over: round where it turns, towards the buyer, its edges shifted a little."""
    s.of("carpet_plain", col)
    turns = 3
    t = h / turns
    with s.go(at(x, y, z, yaw=r.gauss(0, 1.6))):
        for k in range(turns):
            back, out = r.uniform(-0.006, 0.006), r.uniform(-0.007, 0.004)
            yy, half, p = t * (k + 0.5), t * 0.49, r.uniform(0, 9)

            def f(u, v):
                # Over the top from the back, round the front, and back below.
                q = v * 3.0
                sag = 0.0018 * math.sin(u * 9 + p)
                if q < 1:
                    zz, up = -d / 2 + back + (d - half) * q, half
                elif q < 2:
                    g = math.pi * (q - 1)
                    zz, up = d / 2 - half + out + half * math.sin(g), half * math.cos(g)
                else:
                    zz, up = d / 2 - half - (d - half) * (q - 2) + back, -half
                return ((u - 0.5) * w, yy + up + sag, zz)
            s.sheet(f, 6, 12, True, uv=lambda u, v: (u * w * 2.2, v * d * 4.4), col=lambda u, v: shade(col, 1.0 if 0.3 < v < 0.7 else 0.86))
            # Its cut ends: the layers inside, seen from the side.
            for u, n in ((0.0, (-1.0, 0.0, 0.0)), (1.0, (1.0, 0.0, 0.0))):
                edge = shade(col, 0.72)
                for i in range(6):
                    a, b, c, e = (f(u, q) for q in (i / 12, (i + 1) / 12, 1 - (i + 1) / 12, 1 - i / 12))
                    k = [s.corner((p_[0] - n[0] * 0.002, p_[1], p_[2]), n, (p_[2] * 2.2, p_[1] * 2.2), edge) for p_ in (a, b, c, e)]
                    s.face(*(k if u else k[::-1]))


def cloth_pile(k):
    s = Shape("sold_cloth_%d" % k, "cloth")
    r = random.Random(7300 + k)
    # A low bench under it.
    s.of("wood", wood(r))
    for q in (-1, 1):
        s.box((q * 0.28, 0.05, 0), (0.05, 0.1, 0.27), 0.004)
    for q in range(3):
        s.box((0, 0.11, (q - 1) * 0.094), (0.68, 0.02, 0.088), 0.003)
    for sx in (-1, 1):
        y = 0.121
        top = r.uniform(0.5, 0.66)
        while y < top:
            h = r.uniform(0.026, 0.042)
            fold(s, sx * 0.168 + r.gauss(0, 0.004), y, r.gauss(0, 0.004), r.uniform(0.29, 0.315), r.uniform(0.255, 0.275), h, shade(rgb(r.choice(CLOTHS)), r.uniform(0.85, 1.1)), r)
            y += h
    return s


def bolts(k):
    """Cloth on its rolls, leaning side by side against the shop, an end drawn down from some to be felt."""
    s = Shape("sold_bolts_%d" % k, "cloth")
    r = random.Random(7400 + k)
    n = 7
    for i in range(n):
        x, rad, long_ = (i + 0.5 - n / 2) * 0.132, r.uniform(0.05, 0.062), r.uniform(1.05, 1.3)
        col = shade(rgb(CLOTHS[(i * 5 + k * 3) % len(CLOTHS)]), r.uniform(0.85, 1.1))
        with s.go(at(x, 0.0, 0.14 + r.uniform(-0.02, 0.02), pitch=-r.uniform(8.5, 11), roll=r.gauss(0, 1.2))):
            s.of("carpet_plain", col)
            # (A roll is a spiral, a little out of round, its layers seen at the end.)
            s.sheet(lambda u, v: ((rad + 0.004 * u) * math.cos(-TAU * u), 0.02 + (long_ - 0.04) * v + 0.003 * math.sin(7 * u), (rad + 0.004 * u) * math.sin(-TAU * u)), 24, 5, uv=lambda u, v: (u * rad * TAU * 2.4, v * long_ * 2.4),
                    col=lambda u, v: shade(col, 1.0 + 0.05 * math.sin(TAU * u * 3)))
            for y, up in ((long_ - 0.02, True), (0.02, False)):
                for q in range(5):
                    a, b = rad * (1 - q / 6), rad * (1 - (q + 1) / 6)
                    s.of("carpet_plain", shade(col, 0.95 if q % 2 else 0.6))
                    s.lathe([(a, y), (b, y + 0.0015 * (q % 2))] if up else [(b, y), (a, y)], 20)
            s.of("carton", "#8c6c48")
            s.lathe([(0.017, 0.0), (0.017, long_), (0.0135, long_), (0.0135, long_ - 0.05)], 14, 30)
        if i % 3 == k % 3:
            s.of("cloth", col)
            wide, drop, p = r.uniform(0.2, 0.26), r.uniform(0.5, 0.75), r.uniform(0, 9)
            y0 = long_ * 0.93
            s.sheet(lambda u, v: (x + (u - 0.5) * (rad * 1.7 + (wide - rad * 1.7) * v), y0 - drop * v, 0.02 + rad + 0.012 * math.sin(math.pi * u) + (0.02 + 0.09 * v) * 1.0 + 0.018 * v * math.sin(u * 15 + p)), 16, 9, True,
                    uv=lambda u, v: (u * wide * 2.6, v * drop * 2.6), sway=lambda u, v: 0.16 * v * v, col=lambda u, v: shade(col, 1.0 + 0.16 * v * math.sin(u * 15 + p)))
    return s


# ---- Bread and boxes

def bread(k):
    """A tray of palm ribs with flat loaves on it, still warm: some puffed, some fallen, all browned their own way."""
    s = Shape("sold_bread_%d" % k, "wood")
    r = random.Random(7500 + k)
    w, d = 0.6, 0.44
    col = rgb("#a08254")
    for i in range(8):
        s.of("wood", shade(col, r.uniform(0.85, 1.1)))
        s.box((0, 0.01, (i - 3.5) * d / 8), (w, 0.009, 0.026), 0.002)
    for sx in (-1, 0, 1):
        s.box((sx * (w / 2 - 0.02), 0.003, 0), (0.026, 0.008, d), 0.001)
    for sz in (-1, 1):
        s.box((0, 0.027, sz * (d / 2 - 0.008)), (w, 0.024, 0.012), 0.002)
    for sx in (-1, 1):
        s.box((sx * (w / 2 - 0.008), 0.027, 0), (0.012, 0.024, d), 0.002)
    for i in range(4):
        for j in range(3):
            y = 0.016
            for q in range(r.choice((2, 3, 3))):
                r0, puff, p = r.uniform(0.066, 0.076), r.choice((0.006, 0.009, 0.02)), r.uniform(0, 9)
                c = shade(rgb(r.choice(("#c89a5c", "#d0a566", "#bb8a4c"))), r.uniform(0.88, 1.08))
                s.of("bread", c)
                with s.go(at((i - 1.5) * 0.142 + r.uniform(-0.006, 0.006), y, (j - 1) * 0.138 + r.uniform(-0.006, 0.006), yaw=r.uniform(0, 360), pitch=r.uniform(-3, 3), roll=r.uniform(-3, 3))):
                    spots = [(r.uniform(0, TAU), r.uniform(0.62, 0.95), r.uniform(0.05, 0.16)) for _ in range(7)]

                    def loaf(a, v):
                        e = math.pi * v
                        w = r0 * math.sin(e) ** 0.7 * (1 + 0.02 * math.sin(3 * a + p))
                        up = 0.005 if v < 0.5 else puff * (1 + 0.25 * math.sin(2 * a + p))
                        return (math.cos(a) * w, 0.006 - math.cos(e) * up + 0.0012 * math.sin(7 * a + 11 * v + p) * math.sin(e), math.sin(a) * w)

                    def baked(a, v):
                        # Browned where it blistered against the oven, pale and floury between, darker at its rim.
                        hot = sum(math.exp(-((math.cos(a - b_) * (1 - v) - (1 - c_)) ** 2 + (math.sin(a - b_) * (1 - v)) ** 2) / (0.25 * d_ * d_)) for b_, c_, d_ in spots)
                        return mix(mix(c, rgb("#e6cfa0"), 0.25 * (0.5 + 0.5 * math.sin(4 * a + 13 * v + p))), rgb("#6a3a16"), min(0.8, 0.62 * hot + 0.3 * math.exp(-((v - 0.52) / 0.07) ** 2)))
                    closed(s, loaf, 24, 14, baked)
                y += 0.012 + puff * 0.9
    return s


def cartons(k):
    """Cartons as they came off the lorry: taped, dented, one of them open."""
    s = Shape("sold_cartons_%d" % k, "wood")
    r = random.Random(7600 + k)
    lots = (((-0.02, 0.0, 0.0, 0.58, 0.3, 0.34), (0.0, 0.3, 0.0, 0.54, 0.26, 0.32)),
            ((-0.15, 0.0, 0.0, 0.3, 0.28, 0.34), (0.17, 0.0, 0.01, 0.32, 0.28, 0.32), (-0.02, 0.28, 0.0, 0.56, 0.28, 0.33)),
            ((0.0, 0.0, 0.0, 0.6, 0.24, 0.34), (-0.13, 0.24, 0.0, 0.32, 0.32, 0.32), (0.18, 0.24, 0.01, 0.27, 0.22, 0.29)),
            ((0.0, 0.0, 0.0, 0.56, 0.19, 0.34), (0.01, 0.19, 0.0, 0.56, 0.19, 0.34), (-0.01, 0.38, 0.0, 0.56, 0.18, 0.34)))[k % 4]
    for n, (x, y, z, w, h, d) in enumerate(lots):
        col = shade(rgb(r.choice(("#a5814f", "#9a7646", "#b08c5c"))), r.uniform(0.9, 1.08))
        with s.go(at(x, y, z, yaw=r.gauss(0, 2.2))):
            p, q = r.uniform(0, 9), r.uniform(0.002, 0.006)
            s.of("carton", col)
            # Its four sides, each bowed as a full box's are.
            for turn, a, b in ((0, w, d), (90, d, w), (180, w, d), (270, d, w)):
                with s.go(at(yaw=turn)):
                    s.sheet(lambda u, v: ((u - 0.5) * a, h * v, b / 2 - 0.003 + q * math.sin(math.pi * u) * math.sin(math.pi * v) * (1 + 0.5 * math.sin(p + turn))), 6, 5, uv=lambda u, v: (u * a, v * h),
                            col=lambda u, v: shade(col, 0.86 + 0.16 * min(1.0, 4 * v) * min(1.0, 8 * u) * min(1.0, 8 - 8 * u)))
            # Two flaps meet along the top, with the dark line between them, and the tape over it.
            for sz in (-1, 1):
                s.of("carton", shade(col, r.uniform(0.96, 1.08)))
                s.box((0, h - 0.002, sz * (d / 4 + 0.0006)), (w - 0.002, 0.004, d / 2 - 0.0026), 0.001)
            s.of("bag", "#7c5a30")
            s.box((0, h + 0.0004, 0), (w + 0.001, 0.0008, 0.05), 0.0)
            for sx in (-1, 1):
                s.box((sx * (w / 2 - 0.0015), h - 0.035, 0), (0.0008, 0.075, 0.05), 0.0)
            # What is in it, printed on its side; a sticker with its number.
            from sheets import PAPERS
            u0, v0, u1, v1 = PAPERS[(k * 3 + n) % 8]
            s.of("print", (0.92, 0.86, 0.74))
            lw = min(0.2, w * 0.6)
            s.quad((-lw / 2, h * 0.3, d / 2 + q + 0.0012), (lw / 2, h * 0.3, d / 2 + q + 0.0012), (lw / 2, h * 0.3 + lw / 2, d / 2 + q + 0.0012), (-lw / 2, h * 0.3 + lw / 2, d / 2 + q + 0.0012), (0, 0, 1), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
    return s


# ---- Robes

# (cloth, embroidery or None, stripe or None, how long, how wide)
ROBES = (("#dedace", None, None, 1.26, 0.5), ("#24262a", "#b08c44", None, 1.28, 0.52), ("#7c1a22", "#c8a24c", None, 1.24, 0.48), ("#1f426c", "#c9ccd0", None, 1.22, 0.48),
         ("#c9b48c", None, "#8c6c44", 1.26, 0.5), ("#1f5440", "#c8a24c", None, 1.25, 0.49), ("#54234e", "#d0aa54", None, 1.23, 0.48), ("#8a7658", None, None, 1.27, 0.5),
         ("#cfd6da", None, "#5a7896", 1.25, 0.5), ("#1c1c20", "#8c2430", None, 1.28, 0.52), ("#a8602c", "#e0c890", None, 0.92, 0.42), ("#d9d4c6", "#7a5a34", None, 0.92, 0.42),
         ("#2c6a78", "#e2dcc8", None, 0.94, 0.42), ("#a03058", "#d8b870", None, 0.9, 0.4))


def robe(k):
    s = Shape("sold_robe_%d" % k, "cloth")
    r = random.Random(7700 + k)
    col, work, stripe, long_, wide = ROBES[k]
    garment(s, 0.0, -0.11, 0.0, r, shade(rgb(col), r.uniform(0.92, 1.05)), long_, wide, 0.0, rgb(work) if work else None, 0.42, 0.52 if long_ > 1 else 0.4, work=rgb(work) if work else None, stripe=rgb(stripe) if stripe else None)
    # (It is for sale: no sun and no washing took anything of its dye.)
    s.sections["hungnew"] = s.sections.pop("hung")
    return s


def rail():
    """A metre of the pipe they hang from, along x: set down as long as is needed."""
    s = Shape("sold_rail", "metal")
    s.of("metal", STEEL)
    s.pole((-0.5, 0, 0), (0.5, 0, 0), 0.0125, 12)
    return s


def bracket():
    """What holds the pipe out from the wall: `z` 0 at the pipe, the wall behind it."""
    s = Shape("sold_bracket", "metal")
    s.of("metal", "#5c5a56")
    s.box((0, 0.0, -0.17), (0.022, 0.022, 0.34), 0.003)
    s.beam((0, -0.01, -0.06), (0, -0.2, -0.335), 0.016, 0.016, 0.002)
    s.box((0, -0.09, -0.337), (0.05, 0.28, 0.006), 0.002)
    s.tube([(0, -0.012, -0.02), (0, -0.018, 0.0), (0, -0.012, 0.018), (0, 0.004, 0.022)], 0.005, 7)
    return s


def rod():
    """A metre of the rod a pipe hangs from where there is no wall behind it: set down as long as is needed, upwards."""
    s = Shape("sold_rod", "metal")
    s.of("metal", "#5c5a56")
    s.pole((0, -0.012, 0), (0, 1, 0), 0.005, 8)
    return s


def make():
    return [crate_of(n, k) for n in KINDS for k in range(2)] + [sack_of(k) for k in range(8)] + [pot("brass", k) for k in range(3)] + [pot("copper", k) for k in range(3)] \
        + [basins(n, k) for n in PLASTIC for k in range(2)] + [cloth_pile(k) for k in range(3)] + [bolts(k) for k in range(3)] + [bread(k) for k in range(2)] + [cartons(k) for k in range(4)] \
        + [robe(k) for k in range(len(ROBES))] + [rail(), bracket(), rod()]
