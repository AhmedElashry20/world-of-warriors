"""The sixteen shops seen behind the city's glass and in its open fronts, each a room W wide, D deep and H high with its
goods (wares.py). Tools/make_indoors.py writes them out; Tools/import_indoors.py has Unreal light them and take their
picture from EYE metres before the glass, which Shaders/WowCity.ush, WowShop, unfolds as a room again as one walks past.
Their order is the one the maps know them by (tools/assets/blender/own/make_shops.py, the first version's)."""

import math

import wares
from kit import TAU, shade
from wares import BOWL, CLOTH, POT, R, Shop, label

W, D, H = 5.6, 4.0, 2.85
WHITE = (1.0, 1.0, 1.0)


def goods(kind, k=None, lit=False):
    return ("goodslit" if lit else "goods", WHITE, label(kind, k))


def room(g, wall=(0.86, 0.82, 0.74), floor=(0.62, 0.55, 0.46), ceil=(0.9, 0.89, 0.86), light=(1.0, 0.95, 0.86), power=1.0, tiles=True, wainscot=None):
    t = 0.05
    g.box((0, D + t / 2, 0), (W + 0.2, t, H), ("cable", wall))
    for q in (-1, 1):
        g.box((q * (W / 2 + t / 2), D / 2, 0), (t, D, H), ("cable", wall))
        if wainscot:
            n = 8
            for i in range(n):
                g.box((q * (W / 2 - 0.012), D * (i + 0.5) / n, 0.08), (0.02, D / n - 0.012, 0.84), ("wood", shade(wainscot, R.uniform(0.92, 1.06))))
            g.box((q * (W / 2 - 0.018), D / 2, 0.92), (0.036, D, 0.05), ("wood", wainscot))
        g.box((q * (W / 2 - 0.01), D / 2, 0), (0.02, D, 0.08), ("wood", shade(floor, 0.6)))
    if wainscot:
        n = 11
        for i in range(n):
            g.box((-W / 2 + W * (i + 0.5) / n, D - 0.012, 0.08), (W / n - 0.012, 0.02, 0.84), ("wood", shade(wainscot, R.uniform(0.92, 1.06))))
        g.box((0, D - 0.018, 0.92), (W, 0.036, 0.05), ("wood", wainscot))
    if tiles:
        nx, ny = 14, 10
        for i in range(nx):
            for j in range(ny):
                c = shade(floor, (1.0 if (i + j) % 2 else 0.8) * R.uniform(0.95, 1.04))
                g.box((-W / 2 + (i + 0.5) * W / nx, (j + 0.5) * D / ny, -t), (W / nx - 0.004, D / ny - 0.004, t), ("marble", c), bevel=0.002)
    else:
        n = 26
        for i in range(n):
            g.box((-W / 2 + (i + 0.5) * W / n, D / 2, -t), (W / n - 0.004, D, t), ("wood", shade(floor, R.uniform(0.82, 1.12))), bevel=0.002)
    g.box((0, D / 2, -t - 0.01), (W, D, t), ("concrete", (0.3, 0.27, 0.23)))
    g.box((0, D / 2, H), (W + 0.2, D, t), ("cable", ceil))
    g.box((0, D - 0.03, H - 0.06), (W, 0.06, 0.06), ("plastic", ceil))
    # The street behind who looks in, for what shines in here to show.
    g.box((0, -9.0, -0.2), (16, 0.1, 7.0), ("lit1", (0.42, 0.5, 0.58)))
    g.box((0, -4.5, -0.08), (16, 8.8, 0.05), ("concrete", (0.5, 0.48, 0.45)))
    for y in (1.0, 2.7):
        g.box((0, y, H - 0.055), (2.6, 0.07, 0.035), ("lit3", light))
        g.box((0, y, H - 0.018), (2.7, 0.16, 0.018), ("enamel", (0.86, 0.86, 0.86)))
        g.lamps.append(((0, y, H - 0.07), 3.6, 0.4, light, power))
        # The pipe its wire comes in, along the ceiling to the wall.
        g.box((-(1.3 + W / 2) / 2, y, H - 0.022), (W / 2 - 1.3, 0.022, 0.018), ("plastic", (0.82, 0.82, 0.8)))
    x = -W / 2 + 0.012
    g.box((x, 1.85, H - 0.03), (0.022, 1.72, 0.018), ("plastic", (0.82, 0.82, 0.8)))
    g.box((x, 0.32, 1.45), (0.022, 0.022, H - 1.45), ("plastic", (0.82, 0.82, 0.8)))
    g.box((x + 0.02, 0.32, 1.2), (0.06, 0.26, 0.34), ("enamel", (0.78, 0.79, 0.78)))
    for i in range(4):
        g.box((x + 0.052, 0.24 + i * 0.052, 1.34), (0.012, 0.03, 0.06), ("plastic", (0.12, 0.12, 0.13)))


def cooler(g, q, y, z=2.28):
    """The cold air's box on a side wall, with its two pipes going out to the street."""
    x = q * (W / 2 - 0.105)
    g.box((x, y, z), (0.21, 0.92, 0.3), ("plastic", (0.93, 0.93, 0.91)), bevel=0.03)
    g.box((x - q * 0.075, y, z + 0.012), (0.07, 0.8, 0.045), ("plastic", (0.12, 0.13, 0.14)))
    g.box((x - q * 0.107, y, z + 0.075), (0.004, 0.86, 0.004), ("plastic", (0.6, 0.6, 0.6)))
    g.box((x - q * 0.107, y - 0.34, z + 0.2), (0.003, 0.07, 0.02), ("lit1", (0.2, 0.9, 0.4)))
    for k in range(2):
        g.box((q * (W / 2 - 0.022 - k * 0.03), (y - 0.46) / 2, z + 0.06 + k * 0.05), (0.032, y - 0.46, 0.032), ("plastic", (0.8, 0.8, 0.77)))


def side(g, q, y0, y1, z0, z1, rows, depth, col, what, stuff="wood"):
    """Shelves down a side wall (-1 the left, 1 the right), filled along it. `what(place, height)` gives how far along it went."""
    gap = (z1 - z0) / rows
    x = q * (W / 2 - depth / 2)
    for k in range(rows + 1):
        g.box((x, (y0 + y1) / 2, z0 + gap * k), (depth, y1 - y0, 0.024), (stuff, col), bevel=0.003)
        if k < rows:
            y = y0 + 0.05
            while y < y1 - 0.08:
                y += what((x - q * depth * 0.05, y + 0.05, z0 + gap * k + 0.024), gap - 0.03)
    for k in range(4):
        g.box((x, y0 + (y1 - y0) * k / 3, z0), (depth, 0.024, z1 - z0), (stuff, col), bevel=0.003)


def counter(g, x0, x1, y, h=0.95, d=0.55, top=(0.35, 0.22, 0.12), front=(0.55, 0.36, 0.2), glass=False, inside=None, stuff="wood"):
    m, w = (x0 + x1) / 2, x1 - x0
    if glass:
        g.box((m, y, 0), (w, d, 0.3), (stuff, front))
        for z in (0.3, 0.62):
            g.box((m, y, z), (w - 0.02, d - 0.02, 0.012), ("enamel", (0.85, 0.9, 0.9)))
        for x in (x0, x1):
            for yy in (y - d / 2, y + d / 2):
                g.box((x, yy, 0.3), (0.025, 0.025, h - 0.3), ("metal", (0.78, 0.79, 0.8)))
        for yy in (y - d / 2, y + d / 2):
            g.box((m, yy, h - 0.03), (w, 0.03, 0.03), ("metal", (0.78, 0.79, 0.8)))
        g.box((m, y - d / 2 + 0.05, h - 0.05), (w - 0.1, 0.02, 0.012), ("lit3", (1.0, 0.95, 0.85)))
        if inside:
            for z in (0.314, 0.634):
                x = x0 + 0.06
                while x < x1 - 0.1:
                    x += inside((x, y - 0.08, z), 0.28)
        g.box((m, y + 0.1, h), (w, d * 0.6, 0.02), ("enamel", (0.72, 0.77, 0.78)))
        return
    g.box((m, y, 0), (w, d, h - 0.04), (stuff, front))
    n = max(1, int(w / 0.6))
    for k in range(n):
        q = w / n
        x = x0 + (k + 0.5) * q
        g.box((x, y - d / 2 - 0.004, 0.14), (q - 0.08, 0.014, h - 0.32), (stuff, shade(front, 0.82)))
        g.box((x, y - d / 2 - 0.012, 0.2), (q - 0.2, 0.012, h - 0.44), (stuff, shade(front, 0.95)))
    g.box((m, y, h - 0.04), (w + 0.06, d + 0.06, 0.04), (stuff, top))


def till(g, at):
    x, y, z = at
    g.box(at, (0.34, 0.3, 0.1), ("plastic", (0.2, 0.2, 0.21)))
    g.box((x, y + 0.05, z + 0.1), (0.26, 0.05, 0.2), ("plastic", (0.12, 0.13, 0.15)), (-0.2, 0, 0))
    g.box((x, y + 0.02, z + 0.13), (0.21, 0.012, 0.14), ("lit1", (0.3, 0.6, 0.75)), (-0.2, 0, 0))
    for i in range(4):
        for j in range(3):
            g.box((x - 0.12 + i * 0.05, y - 0.12 + j * 0.05, z + 0.1), (0.035, 0.035, 0.012), ("plastic", (0.85, 0.85, 0.82) if i < 3 else (0.7, 0.2, 0.15)))
    # The scales beside it.
    g.box((x - 0.5, y, z), (0.3, 0.3, 0.07), ("enamel", (0.88, 0.88, 0.86)))
    g.box((x - 0.5, y, z + 0.09), (0.32, 0.3, 0.012), ("metal", (0.85, 0.85, 0.87)))


# ---- What goes on a board: each sets one thing down, or a stack, and gives the width it took

def makers(g):
    """The things of the shop `g`, as shelves want them."""
    class T:
        pass
    last = [None, 0, None]

    def run(kind, least=2, most=5):
        """The same goods side by side, as a shopkeeper sets them."""
        if last[1] <= 0 or last[2] != kind:
            last[0], last[1], last[2] = R.randrange(64), R.randint(least, most), kind
        last[1] -= 1
        return last[0]
    size = {}

    def packs(at, h_):
        k = run("box")
        r = size.setdefault(k, (R.uniform(0.1, 0.19), R.uniform(0.6, 0.92)))
        w, h = r[0], min(h_ * r[1], 0.3)
        for j in range(2):
            g.box((at[0] + w / 2, at[1] + j * 0.09 - 0.05, at[2]), (w * 0.96, 0.08, h), goods("box", k))
        return w

    def packs_y(at, h_):
        # (Down a side wall: turned to face the shop's middle.)
        k = run("boxy")
        r = size.setdefault(k, (R.uniform(0.1, 0.19), R.uniform(0.6, 0.92)))
        w, h = r[0], min(h_ * r[1], 0.3)
        g.box((at[0], at[1] + w / 2, at[2]), (w * 0.96, 0.1, h), goods("box", k), (0, 0, -math.pi / 2 if at[0] > 0 else math.pi / 2))
        return w

    def tins(at, h_):
        k = run("tin", 3, 6)
        for z in range(max(1, min(2, int(h_ / 0.115)))):
            g.tin((at[0] + 0.042, at[1], at[2] + z * 0.116), k=k)
        return 0.088

    def tins_y(at, h_):
        k = run("tin", 3, 6)
        for z in range(max(1, min(2, int(h_ / 0.115)))):
            g.tin((at[0], at[1] + 0.042, at[2] + z * 0.116), k=k)
        return 0.088
    hues = [(0.55, 0.12, 0.05), (0.85, 0.5, 0.05), (0.15, 0.4, 0.15), (0.78, 0.8, 0.82), (0.92, 0.75, 0.2)]

    def bottles(at, h_, down=False):
        k = run("bottle", 3, 7)
        p = (at[0], at[1] + 0.04, at[2]) if down else (at[0] + 0.04, at[1], at[2])
        g.bottle(p, 0.038, min(h_ * 0.9, 0.29), hues[k % 5], k)
        return 0.082
    T.packs, T.packs_y, T.tins, T.tins_y, T.bottles = packs, packs_y, tins, tins_y, bottles
    pick = [None, 0]

    def mixed(of):
        def one(at, h_):
            if pick[1] <= 0:
                pick[0], pick[1] = R.choice(of), R.randint(3, 8)
            pick[1] -= 1
            return pick[0](at, h_)
        return one
    T.mixed = mixed([packs, packs, tins, tins, bottles])
    T.mixed_y = mixed([packs_y, packs_y, tins_y, lambda a, h_: bottles(a, h_, True)])

    def jars(at, h_):
        r = min(0.075, h_ * 0.24)
        g.jar((at[0] + r, at[1], at[2]), r, min(h_ * 0.86, 0.26), R.choice(SPICE), R.choice([(0.75, 0.6, 0.25), (0.6, 0.12, 0.1), (0.7, 0.7, 0.72)]))
        return r * 2.15
    T.jars = jars

    def cloths(at, h_):
        h = 0.045
        for k in range(int(h_ * R.uniform(0.6, 0.92) / h)):
            g.folded((at[0] + 0.16, at[1], at[2] + k * h), 0.3, 0.3, h)
        return 0.325

    def cloths_y(at, h_):
        h = 0.05
        for k in range(int(h_ * R.uniform(0.6, 0.92) / h)):
            g.folded((at[0], at[1] + 0.14, at[2] + k * h), 0.27, 0.32, h, yaw=-math.pi / 2 if at[0] > 0 else math.pi / 2)
        return 0.3
    T.cloths, T.cloths_y = cloths, cloths_y

    def perfume(at, h_, down=False):
        c = R.choice([(0.8, 0.52, 0.12), (0.6, 0.22, 0.08), (0.75, 0.7, 0.55), (0.35, 0.12, 0.25), (0.2, 0.35, 0.45), (0.85, 0.6, 0.6)])
        w, h, k = R.uniform(0.05, 0.075), R.uniform(0.09, 0.15), R.randrange(3)
        x, y, z = (at[0], at[1] + w / 2, at[2]) if down else (at[0] + w / 2, at[1], at[2])
        if k == 0:
            g.lathe([(0, 0), (0.9, 0), (1, 0.06), (1, 0.62), (0.75, 0.74), (0.3, 0.78), (0.3, 0.84)], (x, y, z), ("glass", c), (w / 2, h), 14)
        else:
            g.box((x, y, z), (w, 0.036, h * 0.8), ("glass", c), bevel=0.006)
            g.box((x, y - 0.019, z + h * 0.22), (w * 0.66, 0.002, h * 0.3), ("paper", (0.93, 0.88, 0.72)))
        g.box((x, y, z + h * 0.8), (w * 0.3, 0.018, 0.014), ("brass", (0.85, 0.66, 0.28)))
        if k == 2:
            g.egg((x, y, z + h * 0.8 + 0.034), (0.02, 0.02, 0.024), ("brass", (0.85, 0.66, 0.28)), (0, 0, 0), 10, 7)
        else:
            g.box((x, y, z + h * 0.8 + 0.014), (w * 0.42, 0.024, 0.036), ("brass", (0.85, 0.66, 0.28)))
        return w + 0.03
    T.perfume, T.perfume_y = perfume, lambda a, h_: perfume(a, h_, True)

    def books(at, h_, down=False):
        # (A spine is drawn lying: set up on its end it is turned a quarter round.)
        w, h = R.uniform(0.026, 0.055), min(h_ * R.uniform(0.7, 0.95), R.uniform(0.2, 0.27))
        lean = 0.12 if R.random() < 0.06 else 0.0
        x, y, z = (at[0], at[1] + w / 2, at[2]) if down else (at[0] + w / 2, at[1], at[2])
        yaw = 0.0 if not down else (-math.pi / 2 if at[0] > 0 else math.pi / 2)
        g.box((x, y, z + 0.003), (w * 0.8, 0.158, h - 0.006), ("paper", (0.93, 0.89, 0.78)), (0, lean, yaw))
        s, cell = g.s, label("spine")
        s.of("goods", WHITE)
        u0, v0, u1, v1 = cell
        with s.go(Shop.turn((x, y, z + h / 2), (0, lean, yaw))):
            a, b, c = w * 0.48, h / 2, 0.085
            s.quad((-a, -b, c), (a, -b, c), (a, b, c), (-a, b, c), uv=((u1, v0), (u1, v1), (u0, v1), (u0, v0)))
            for q in (-1, 1):
                p = [(q * a, -b, c), (q * a, -b, -c), (q * a, b, -c), (q * a, b, c)]
                e = (u1 - u0) * 0.1
                s.quad(*(p if q > 0 else (p[1], p[0], p[3], p[2])), uv=((u0 + e, v0 + e * 4), (u0 + e, v0 + e * 5), (u0 + e * 1.5, v0 + e * 5), (u0 + e * 1.5, v0 + e * 4)))
        return w * (1.0 if not lean else 1.6)
    T.books, T.books_y = books, lambda a, h_: books(a, h_, True)

    def cases(at, h_):
        g.box((at[0] + 0.05, at[1], at[2] + 0.012), (0.095, 0.02, 0.185), ("plastic", (0.95, 0.95, 0.95)))
        g.box((at[0] + 0.05, at[1] - 0.012, at[2] + 0.02), (0.075, 0.012, 0.15), goods("case"))
        return 0.108

    def phone(at, h_):
        g.box((at[0] + 0.05, at[1], at[2]), (0.075, 0.06, 0.02), ("enamel", (0.92, 0.92, 0.92)))
        g.box((at[0] + 0.05, at[1], at[2] + 0.02), (0.074, 0.01, 0.15), ("glass", (0.05, 0.05, 0.06)), (-0.35, 0, 0))
        g.box((at[0] + 0.05, at[1] - 0.0065, at[2] + 0.027), (0.068, 0.004, 0.138), goods("screen", lit=True), (-0.35, 0, 0))
        g.box((at[0] + 0.05, at[1] - 0.045, at[2]), (0.06, 0.004, 0.03), ("paper", (0.98, 0.86, 0.3)), (-0.3, 0, 0))
        return 0.13
    T.cases, T.phone = cases, phone

    def sweets(at, h_):
        c = R.choice([(0.86, 0.58, 0.2), (0.7, 0.4, 0.14), (0.9, 0.76, 0.42), (0.52, 0.6, 0.24), (0.94, 0.88, 0.76)])
        x, y, z = at[0] + 0.16, at[1], at[2]
        g.lathe([(0, 0), (0.96, 0), (1.0, 0.6), (1.03, 1.0), (0.99, 1.0), (0.95, 0.3), (0, 0.3)], (x, y, z), ("metal", (0.82, 0.83, 0.85)), (0.155, 0.02), 26)
        kind = R.randrange(3)
        for k in range(3 if kind else 4):
            n = 5 - k
            for i in range(n):
                for j in range(n):
                    p = (x + (i - (n - 1) / 2) * 0.05, y + (j - (n - 1) / 2) * 0.05, z + 0.01 + k * 0.032)
                    q = shade(c, R.uniform(0.86, 1.1))
                    if math.hypot(p[0] - x, p[1] - y) > 0.14:
                        continue
                    if kind == 0:
                        g.egg((p[0], p[1], p[2] + 0.018), (0.024, 0.024, 0.019), ("bread", q), (0, 0, 0), 9, 6)
                    else:
                        g.box(p, (0.044, 0.044, 0.03), ("bread", q), (0, 0, 0.785 if kind == 2 else 0.0), bevel=0.005)
                        g.box((p[0], p[1], p[2] + 0.03), (0.018, 0.018, 0.005), ("grain", (0.42, 0.55, 0.2)))
        return 0.335
    T.sweets = sweets

    def brass(at, h_):
        r = min(R.uniform(0.07, 0.12), h_ * 0.36)
        c = R.choice([(0.8, 0.58, 0.22), (0.72, 0.4, 0.2), (0.76, 0.76, 0.78)])
        what = ("metal" if c[2] > 0.7 else "brass", c)
        k = R.randrange(4)
        p = (at[0] + r, at[1], at[2])
        if k == 0:
            g.lathe(POT, p, what, (r, r * 2.1), 24)
        elif k == 1:
            g.lathe(BOWL, p, what, (r * 1.1, r * 0.9), 24)
        elif k == 2:
            # A coffee pot, its beak and handle.
            g.lathe([(0, 0), (0.75, 0), (0.8, 0.03), (0.95, 0.22), (0.6, 0.5), (0.4, 0.66), (0.62, 0.78), (0.6, 0.8), (0.2, 0.9), (0.1, 0.95), (0.12, 1.0), (0, 1.02)], p, what, (r * 0.85, r * 2.6), 22)
            s = g.s
            s.of(*what)
            with s.go(Shop.turn(p)):
                s.tube([(r * 0.4, r * 1.2, 0), (r * 0.95, r * 1.7, 0), (r * 1.15, r * 2.1, 0)], [r * 0.13, r * 0.09, r * 0.035], 8)
                s.tube([(-r * 0.4, r * 1.9, 0), (-r * 1.05, r * 1.8, 0), (-r * 1.1, r * 1.1, 0), (-r * 0.75, r * 0.7, 0)], r * 0.06, 7)
            return r * 2.7
        else:
            g.lathe([(0, 0), (0.55, 0.0), (0.58, 0.02), (0.85, 0.0), (1, 0.05), (1, 0.09), (0.84, 0.04), (0.6, 0.03), (0.57, 0.05), (0.3, 0.03), (0.26, 0.055), (0, 0.06)], (p[0] + r * 0.2, at[1] + 0.05, at[2] + r * 1.2), what, (r * 1.2, r), 30, (math.pi / 2 - 0.15, 0, 0))
            return r * 2.6
        return r * 2.4
    T.brass = brass

    def plastics(at, h_):
        c, r = R.choice(PLASTIC), R.uniform(0.1, 0.15)
        for k in range(R.randint(3, 6)):
            z = at[2] + k * 0.03
            if z + r * 0.9 > at[2] + h_:
                break
            g.lathe(BOWL, (at[0] + r, at[1], z), ("plastic", c), (r, r * 0.85), 24)
        return r * 2.05
    T.plastics = plastics

    def meds(at, h_, down=False):
        k = run("cure", 2, 4)
        r = size.setdefault(("m", k), (R.uniform(0.06, 0.11), R.uniform(0.05, 0.1)))
        w, h = r
        x, y = (at[0], at[1] + w / 2) if down else (at[0] + w / 2, at[1])
        yaw = 0.0 if not down else (-math.pi / 2 if at[0] > 0 else math.pi / 2)
        for j in range(min(R.randint(2, 4), max(1, int(h_ / h)))):
            g.box((x, y, at[2] + j * h), (w * 0.96, 0.09, h * 0.97), goods("cure", k), (0, 0, yaw))
        return w
    T.meds, T.meds_y = meds, lambda a, h_: meds(a, h_, True)
    return T


SPICE = [(0.72, 0.2, 0.06), (0.86, 0.6, 0.1), (0.48, 0.3, 0.14), (0.4, 0.44, 0.18), (0.3, 0.16, 0.08), (0.8, 0.68, 0.42), (0.6, 0.1, 0.08), (0.88, 0.8, 0.56), (0.22, 0.17, 0.13), (0.55, 0.22, 0.3)]
PLASTIC = [(0.85, 0.15, 0.12), (0.1, 0.4, 0.75), (0.95, 0.75, 0.1), (0.15, 0.62, 0.35), (0.9, 0.45, 0.65), (0.95, 0.95, 0.93), (0.45, 0.75, 0.85)]


def back(g, rows, what, z0=0.35, z1=2.45, depth=0.34, x0=-W / 2 + 0.1, x1=W / 2 - 0.1, **k):
    for z, h_ in g.shelf(x0, x1, D, z0, z1, rows, depth, **k):
        g.fill(x0, x1, D, z, h_, what, depth)


# ---- The shops

def grocer(g, t):
    room(g, (0.88, 0.85, 0.76), (0.72, 0.68, 0.6))
    white = dict(col=(0.86, 0.86, 0.84), stuff="enamel")
    back(g, 6, t.mixed, 0.12, 2.5, x1=1.1, **white)
    side(g, -1, 0.4, 3.6, 0.1, 2.3, 5, 0.36, (0.86, 0.86, 0.84), t.mixed_y, "enamel")
    # Two drinks fridges, lit, by the back wall.
    for k in range(2):
        x = 1.55 + k * 0.82
        g.box((x, 3.68, 0), (0.78, 0.6, 2.1), ("enamel", (0.75, 0.12, 0.1) if k else (0.12, 0.3, 0.62)))
        g.box((x, 3.375, 0.2), (0.68, 0.006, 1.6), ("lit1", (0.85, 0.92, 0.95)))
        g.box((x, 3.33, 1.84), (0.74, 0.1, 0.22), goods("bottle", 5 + k * 3, True))
        for q in (-1, 1):
            g.box((x + q * 0.36, 3.24, 0.2), (0.05, 0.26, 1.62), ("enamel", (0.2, 0.2, 0.22)))
        for r_ in range(5):
            g.box((x, 3.28, 0.215 + r_ * 0.32), (0.68, 0.18, 0.012), ("metal", (0.85, 0.85, 0.85)))
            for i in range(7):
                g.bottle((x - 0.29 + i * 0.097, 3.22, 0.23 + r_ * 0.32), 0.04, 0.26, [(0.7, 0.1, 0.05), (0.9, 0.55, 0.05), (0.15, 0.45, 0.2), (0.8, 0.85, 0.9)][(r_ + k + i // 4) % 4], r_ * 2 + k + i // 4)
    counter(g, -1.7, 0.5, 2.35, top=(0.78, 0.76, 0.72), front=(0.3, 0.48, 0.42))
    till(g, (-0.1, 2.35, 0.95))
    for i in range(5):
        g.jar((-1.5 + i * 0.17, 2.25, 0.95), 0.075, 0.2, R.choice([(0.85, 0.2, 0.3), (0.95, 0.75, 0.2), (0.3, 0.6, 0.3), (0.9, 0.5, 0.2)]), (0.8, 0.15, 0.12), "enamel")
    for i in range(3):
        with g.free():
            g.sack((0.9 + i * 0.5, 1.5 + 0.2 * i, 0), 0.23, 0.42, [(0.8, 0.74, 0.6), (0.7, 0.56, 0.36), (0.76, 0.66, 0.48)][i], [(0.93, 0.9, 0.82), (0.75, 0.45, 0.2), (0.6, 0.5, 0.3)][i])
    with g.free():
        for i in range(4):
            g.box((-0.9 + (i % 2) * 0.42, 1.4, (i // 2) * 0.3), (0.4, 0.3, 0.29), ("carton", (0.72, 0.56, 0.38)))
            g.box((-0.9 + (i % 2) * 0.42, 1.247, (i // 2) * 0.3 + 0.05), (0.2, 0.003, 0.18), goods("box", 9 + i * 3))
    # Along the bare wall: water by the pack, and what was stuck on it.
    cooler(g, 1, 1.7)
    for i in range(3):
        for k in range(3 - i % 2):
            for a in range(3):
                for b in range(4):
                    g.bottle((W / 2 - 0.12 - a * 0.082, 0.42 + i * 0.4 + b * 0.082, k * 0.3), 0.038, 0.28, (0.72, 0.84, 0.92), 3)
            g.box((W / 2 - 0.2, 0.543 + i * 0.4, k * 0.3 + 0.285), (0.27, 0.35, 0.008), ("plastic", (0.8, 0.88, 0.94)))
    for i in range(3):
        g.box((W / 2 - 0.012, 0.75 + i * 0.72, 1.25), (0.5, 0.008, 0.6), ("print", WHITE, poster(i + 3)), (0, 0, -math.pi / 2))


def spices(g, t):
    room(g, (0.78, 0.64, 0.45), (0.5, 0.4, 0.3), light=(1.0, 0.8, 0.55), power=0.9)
    dark = (0.42, 0.26, 0.15)
    back(g, 6, t.jars, 0.85, 2.5, col=dark)
    for q in (-1, 1):
        side(g, q, 0.5, 3.6, 0.9, 2.4, 4, 0.3, dark, t.jars)
    k = 0
    for j, (y, z) in enumerate(((0.65, 0), (1.25, 0.18), (1.85, 0.36))):
        if z:
            g.box((0, y, 0), (W - 1.0, 0.6, z), ("wood", dark))
        for i in range(8):
            with g.free():
                g.sack((-2.1 + i * 0.6 + 0.02 * j, y, z), 0.255, 0.42, R.choice([(0.74, 0.62, 0.44), (0.8, 0.7, 0.54)]), SPICE[(k * 3 + j) % len(SPICE)])
            k += 1
    # Bundles of herbs and strings of dried peppers from the ceiling.
    for i in range(9):
        x = -2.3 + i * 0.57
        c = R.choice([(0.45, 0.45, 0.22), (0.66, 0.16, 0.08), (0.7, 0.62, 0.4)])
        with g.free():
            g.box((x, 2.4, 2.5), (0.006, 0.006, 0.35), ("sack", (0.7, 0.6, 0.4)))
            for n in range(16):
                a = n * 2.4
                g.egg((x + 0.045 * math.cos(a), 2.4 + 0.045 * math.sin(a), 2.5 - n * 0.024), (0.014, 0.014, 0.05), ("leather", shade(c, R.uniform(0.75, 1.2))), (R.uniform(-0.5, 0.5), R.uniform(-0.5, 0.5), 0), 7, 5)


def cloth(g, t):
    room(g, (0.9, 0.86, 0.78), (0.58, 0.4, 0.27), tiles=False, light=(1.0, 0.93, 0.82))
    wood = (0.55, 0.36, 0.2)
    back(g, 5, t.cloths, 0.3, 2.5, 0.38, col=wood)
    side(g, -1, 0.5, 3.6, 0.3, 2.4, 4, 0.36, wood, t.cloths_y)
    for i in range(20):
        g.bolt((W / 2 - 0.14 - 0.09 * (i % 2), 0.35 + i * 0.165, 0), R.uniform(1.3, 1.6), 0.075)
    counter(g, -1.6, 1.6, 2.0, 0.85, 0.8, (0.6, 0.4, 0.22), (0.5, 0.32, 0.18))
    for i in range(6):
        g.bolt((-1.45 + (i % 2) * 0.06, 1.75 + (i % 3) * 0.16, 0.92 + 0.12 * (i // 3)), 1.1, 0.06, upright=False)
    for k in range(5):
        g.folded((0.35 + 0.02 * k, 1.95, 0.85 + 0.03 * k), 0.5, 0.45, 0.03)
    # A length laid open over the counter and down its front.
    s = g.s
    s.of("carpet_plain", (0.6, 0.09, 0.12))
    with s.go(Shop.turn((1.05, 1.95, 0.0))):
        def lie(u, v):
            run = v * 1.35
            x = (u - 0.5) * 0.62
            if run < 0.42:
                return (x, 0.862 + 0.006 * math.sin(u * 20), -0.05 + run)
            return (x, 0.862 - (run - 0.42) * 0.9, 0.455 + 0.02 * math.sin(u * 17 + 1) * min(1, (run - 0.42) * 3))
        s.sheet(lambda u, v: lie(u, v), 24, 16, uv=lambda u, v: (u * 0.62, v * 1.35))
    for x in (-2.0, 1.85):
        for i in range(4):
            with g.free():
                g.bolt((x + 0.17 * i - 0.2, 0.9 + 0.03 * i, 0), R.uniform(0.9, 1.25), 0.08)


def greens(g, t):
    room(g, (0.8, 0.84, 0.74), (0.62, 0.6, 0.54), light=(1.0, 0.97, 0.88))
    kinds = ["orange", "tomato", "cucumber", "apple", "lemon", "aubergine", "pomegranate", "pepper", "potato", "onion", "mango", "guava"]
    k = 0
    for j, (y, z) in enumerate(((1.0, 0.35), (1.42, 0.66), (1.84, 0.97), (2.26, 1.28))):
        g.box((0, y + 0.03, 0), (5.0, 0.42, z - 0.05), ("wood", (0.32, 0.46, 0.28)))
        for i in range(9):
            g.crate((-2.2 + i * 0.55, y, z), 0.52, 0.4, 0.16, kinds[(k * 5 + j) % 12], 2, 0.42, R.choice([(0.72, 0.54, 0.34), (0.64, 0.48, 0.3)]))
            k += 1
    for i in range(5):
        with g.free():
            for q, (x, z) in enumerate(((-0.13, 0.0), (0.13, 0.0), (0.0, 0.215)) if i % 2 else ((-0.12, 0.0), (0.13, 0.0))):
                g.melon((-2.2 + i * 0.54 + x, 0.45 + R.uniform(-0.03, 0.03), z), R.uniform(0.115, 0.135))
    for i in range(4):
        x = 0.8 + i * 0.55
        with g.free():
            g.box((x, 2.7, 2.0), (0.02, 0.02, 0.85), ("wood", (0.5, 0.42, 0.2)))
            for q in range(26):
                a, z = q * 1.05, 2.42 - q * 0.02
                g.egg((x + 0.07 * math.cos(a), 2.7 + 0.07 * math.sin(a), z), (0.02, 0.02, 0.085), ("leather", shade((0.95, 0.8, 0.2), R.uniform(0.88, 1.05))), (-0.55 * math.sin(a), 0.55 * math.cos(a), 0), 8, 7)
    for i in range(11):
        g.box((-2.5 + i * 0.5, D - 0.1, 1.45), (0.48, 0.05, 1.05), ("wood", shade((0.5, 0.68, 0.46), R.uniform(0.92, 1.05))))


def bakery(g, t):
    room(g, (0.93, 0.88, 0.78), (0.74, 0.66, 0.56), light=(1.0, 0.86, 0.66), wainscot=(0.82, 0.7, 0.54))
    for z, h_ in g.shelf(-2.6, 1.6, D, 1.0, 2.5, 4, 0.42, (0.68, 0.48, 0.28)):
        x, kind, left = -2.45, "flat", 0
        while x < 1.45:
            if left <= 0:
                kind, left = R.choice(["flat", "round", "long"]), R.randint(3, 7)
            left -= 1
            for y in (3.68, 3.86):
                if kind == "flat":
                    for q in range(6):
                        g.loaf((x + 0.06, y - 0.02, z + q * 0.024), 0.13, "flat")
                elif kind == "round":
                    g.loaf((x, y - 0.02, z), 0.13, "round")
                else:
                    g.loaf((x, y - 0.02, z), 0.075, "long")
            x += {"flat": 0.29, "round": 0.16, "long": 0.085}[kind]
    counter(g, -2.4, 1.4, 1.9, 1.0, 0.6, front=(0.76, 0.56, 0.36), glass=True, inside=t.sweets)
    till(g, (1.05, 2.0, 1.02))
    for i in range(3):
        for q in range(14):
            g.loaf((-1.9 + i * 0.5, 1.95, 1.02 + q * 0.024), 0.17, "flat")
    # The oven of brick, its fire, the peel leaning by it.
    for z in range(20):
        for i in range(5):
            x = 1.72 + (i + 0.5 * (z % 2)) * 0.24
            if x < 2.75 and not (z in range(8, 13) and 1.8 < x < 2.5):
                g.box((x, 2.62, z * 0.112), (0.232, 1.2, 0.104), ("clay", shade((0.66, 0.36, 0.24), R.uniform(0.82, 1.14))), bevel=0.004)
    g.box((2.2, 2.75, 0.9), (0.7, 1.0, 0.56), ("clay", (0.12, 0.08, 0.06)))
    g.box((2.18, 2.2, 0.92), (0.6, 0.06, 0.06), ("lit3", (1.0, 0.4, 0.08)))
    g.box((2.18, 2.24, 0.94), (0.52, 0.03, 0.34), ("lit1", (1.0, 0.36, 0.07)))
    g.box((2.18, 1.99, 0.86), (0.75, 0.14, 0.05), ("metal", (0.4, 0.4, 0.4)))
    with g.free():
        g.box((1.6, 1.7, 0), (0.03, 0.03, 1.7), ("wood", (0.7, 0.54, 0.34)), (0.06, 0.05, 0))
    g.lamps.append(((2.18, 1.9, 1.1), 0.5, 0.3, (1.0, 0.5, 0.15), 0.12))


def phones(g, t):
    room(g, (0.94, 0.95, 0.96), (0.84, 0.85, 0.87), light=(0.93, 0.97, 1.0), power=1.1)
    g.box((0, D - 0.03, 0.85), (W - 0.2, 0.04, 1.62), ("enamel", (0.86, 0.88, 0.92)))
    for r_ in range(7):
        x = -2.62
        while x < 2.55:
            x += t.cases((x, D - 0.08, 0.88 + r_ * 0.22), 0.2)
    for q in (-1, 1):
        g.box((q * (W / 2 - 0.02), 2.0, 0.85), (0.03, 3.4, 1.5), ("enamel", (0.86, 0.88, 0.92)))
        for r_ in range(6):
            for i in range(27):
                yaw = -math.pi / 2 if q > 0 else math.pi / 2
                g.box((q * (W / 2 - 0.05), 0.42 + i * 0.12, 0.9 + r_ * 0.24), (0.095, 0.02, 0.185), ("plastic", (0.95, 0.95, 0.95)), (0, 0, yaw))
                g.box((q * (W / 2 - 0.064), 0.42 + i * 0.12, 0.915 + r_ * 0.24), (0.075, 0.012, 0.15), goods("case"), (0, 0, yaw))
    counter(g, -2.3, 2.3, 2.3, 0.95, 0.6, front=(0.92, 0.93, 0.95), glass=True, inside=t.phone, stuff="enamel")
    till(g, (1.75, 2.4, 0.97))
    for i in range(8):
        t.phone((-2.1 + i * 0.36, 2.35, 0.98), 1)
    g.box((0, D - 0.06, 2.53), (4.6, 0.05, 0.16), ("lit2", (0.2, 0.55, 0.95)))
    # Lit pictures over the counter, and a seat for who waits.
    for i, k in enumerate((1, 6, 11)):
        with g.free():
            g.box((-1.7 + i * 1.7, 2.3, 1.94), (0.52, 0.02, 0.62), ("print", WHITE, poster(k)))
            for q in (-1, 1):
                g.box((-1.7 + i * 1.7 + q * 0.22, 2.3, 2.56), (0.006, 0.006, H - 2.56), ("metal", (0.8, 0.8, 0.8)))
    with g.free():
        g.lathe([(0, 0), (0.9, 0), (1, 0.05), (0.2, 0.1), (0.18, 0.9), (0.95, 0.92), (1, 1), (0, 1.02)], (-1.2, 1.2, 0), ("enamel", (0.2, 0.5, 0.9)), (0.2, 0.6), 24)
    with g.free():
        g.lathe([(0, 0), (0.9, 0), (1, 0.05), (0.2, 0.1), (0.18, 0.9), (0.95, 0.92), (1, 1), (0, 1.02)], (0.9, 1.3, 0), ("enamel", (0.2, 0.5, 0.9)), (0.2, 0.6), 24)


def pharmacy(g, t):
    room(g, (0.95, 0.97, 0.96), (0.88, 0.9, 0.89), light=(0.95, 1.0, 0.99), power=1.05)
    white = (0.94, 0.95, 0.95)
    back(g, 9, t.meds, 0.25, 2.4, 0.26, col=white, stuff="enamel")
    for q in (-1, 1):
        side(g, q, 0.5, 3.6, 0.2, 2.4, 8, 0.26, white, t.meds_y, "enamel")
    counter(g, -1.9, 1.9, 2.3, 1.0, 0.6, (0.92, 0.94, 0.94), (0.16, 0.55, 0.45), stuff="enamel")
    till(g, (1.35, 2.3, 1.0))
    # The crescent, as chemists hang here.
    for i in range(22):
        a = math.radians(50 + 260 * i / 21)
        wide = 0.02 + 0.05 * math.sin(math.pi * i / 21)
        g.box((0.17 * math.cos(a), D - 0.3, 2.62 + 0.17 * math.sin(a) - wide / 2), (0.045, 0.04, wide), ("lit2", (0.1, 0.75, 0.42)), (0, -a, 0))
    for i in range(5):
        g.bottle((-1.6 + i * 0.12, 2.2, 1.0), 0.03, 0.18, (0.85, 0.9, 0.95), 4)
    for i in range(6):
        t.meds((-0.7 + i * 0.13, 2.2, 1.0), 0.3)
    # A stand of small things before the counter.
    with g.free():
        for r_ in range(4):
            g.box((-1.1, 1.3, 0.35 + r_ * 0.33), (0.62, 0.36, 0.016), ("metal", (0.85, 0.86, 0.87)))
            g.fill(-1.4, -0.8, 1.5, 0.366 + r_ * 0.33, 0.28, t.meds, 0.36)
        for x in (-1.4, -0.8):
            g.box((x, 1.46, 0), (0.025, 0.025, 1.75), ("metal", (0.8, 0.81, 0.82)))


def sweetshop(g, t):
    room(g, (0.92, 0.83, 0.7), (0.68, 0.55, 0.44), light=(1.0, 0.88, 0.7), wainscot=(0.56, 0.16, 0.13))
    back(g, 4, t.sweets, 1.05, 2.5, 0.42, col=(0.76, 0.6, 0.34), stuff="brass")
    counter(g, -2.5, 2.5, 1.9, 1.05, 0.7, front=(0.56, 0.16, 0.13), glass=True, inside=t.sweets)
    for i in range(9):
        for q in range(R.randint(3, 6)):
            g.box((-2.1 + i * 0.32, 2.0, 1.07 + q * 0.05), (0.24, 0.2, 0.047), goods("box", i * 5 + 4))
    till(g, (1.75, 2.0, 1.07))
    for x in (-1.6, 0, 1.6):
        with g.free():
            g.lantern((x, 1.4, 2.2), 0.12, 0.38, chain=0.3)


def brassware(g, t):
    room(g, (0.72, 0.6, 0.45), (0.46, 0.36, 0.27), light=(1.0, 0.78, 0.5), power=0.8)
    dark = (0.36, 0.22, 0.13)
    back(g, 5, t.brass, 0.4, 2.5, 0.42, col=dark)
    for q in (-1, 1):
        side(g, q, 0.5, 3.6, 0.4, 2.3, 4, 0.4, dark, lambda a, h_: t.brass((a[0] - 0.1, a[1] + 0.09, a[2]), h_))
    for i in range(13):
        z = 1.98 + 0.12 * (i % 3)
        h = R.uniform(0.32, 0.46)
        with g.free():
            g.lantern((-2.3 + i * 0.38, 0.9 + (i * 7 % 5) * 0.42, z), R.uniform(0.09, 0.15), h, R.choice([(0.75, 0.53, 0.2), (0.62, 0.36, 0.18)]),
                      R.choice([(1.0, 0.7, 0.35), (1.0, 0.45, 0.2), (0.4, 0.8, 0.6), (0.45, 0.6, 1.0)]), max(0.05, H - z - h))
    # On the floor by the glass, a tray on its edge and a pot by turns: none hides another from who looks in.
    x = -2.45
    for i in range(9):
        if i % 2:
            r = R.uniform(0.17, 0.22)
            with g.free():
                g.lathe(POT, (x + r, 0.85, 0), ("brass", R.choice([(0.72, 0.48, 0.15), (0.6, 0.29, 0.13)])), (r, r * 2.2), 32)
        else:
            r = R.uniform(0.24, 0.31)
            # (Beaten into rings, with a rim turned up.)
            rings = [(0, 0), (0.88, 0.0), (1.0, 0.05), (1.0, 0.075), (0.975, 0.08), (0.88, 0.03)]
            for k in range(7):
                q = 0.82 - k * 0.11
                rings += [(q + 0.03, 0.03), (q, 0.042), (q - 0.03, 0.03)]
            rings += [(0.1, 0.05), (0.0, 0.06)]
            with g.free():
                g.lathe(rings, (x + r, 0.72, r + 0.01), ("brass", R.choice([(0.6, 0.38, 0.11), (0.52, 0.25, 0.11), (0.56, 0.37, 0.13)])), (r, r), 48, (math.pi / 2 - 0.3, 0, 0), crease=15.0)
        x += 2 * r + 0.05


def household(g, t):
    room(g, (0.86, 0.88, 0.86), (0.7, 0.7, 0.68))
    grey = (0.84, 0.84, 0.84)
    back(g, 5, t.plastics, 0.2, 2.5, 0.42, col=grey, stuff="enamel")
    for q in (-1, 1):
        side(g, q, 0.5, 3.6, 0.2, 2.3, 4, 0.4, grey, lambda a, h_: t.plastics((a[0] - 0.13, a[1] + 0.1, a[2]), h_), "enamel")
    for i in range(7):
        c, r = R.choice(PLASTIC), R.uniform(0.2, 0.28)
        with g.free():
            for k in range(R.randint(3, 8)):
                g.lathe(BOWL, (-2.0 + i * 0.66, 1.3 + 0.3 * (i % 2), k * 0.05), ("plastic", c), (r, r * 0.8), 28)
    # Brooms in a barrel, buckets on a line, mats rolled up.
    for i in range(12):
        x = -2.4 + i * 0.42
        with g.free():
            g.box((x, 1.6, 2.6), (0.006, 0.006, 0.25), ("metal", (0.7, 0.7, 0.7)))
            g.lathe(BOWL, (x, 1.6, 2.32), ("plastic", R.choice(PLASTIC)), (0.13, 0.2), 22, (0.35, 0, 0))
    with g.free():
        for i in range(7):
            a = i * 0.9
            g.box((-2.0 + 0.08 * math.cos(a), 0.8 + 0.08 * math.sin(a), 0.1), (0.022, 0.022, 1.35), ("wood", R.choice([(0.75, 0.55, 0.32), (0.8, 0.2, 0.15), (0.2, 0.45, 0.7)])), (0.09 * math.sin(a), 0.09 * math.cos(a), 0))
            g.box((-2.0 + 0.2 * math.cos(a), 0.8 + 0.2 * math.sin(a), 1.42), (0.26, 0.06, 0.12), ("reed", R.choice([(0.8, 0.66, 0.38), (0.2, 0.55, 0.35), (0.85, 0.3, 0.2)])), (0, 0, a))
        g.lathe([(0, 0), (0.85, 0), (1, 1), (0.96, 1), (0.82, 0.05)], (-2.0, 0.8, 0), ("plastic", (0.12, 0.35, 0.6)), (0.22, 0.5), 26)
    for i in range(5):
        with g.free():
            g.bolt((1.5 + i * 0.17, 0.7 + 0.04 * (i % 2), 0), R.uniform(0.9, 1.2), 0.075, R.choice([(0.7, 0.3, 0.2), (0.25, 0.45, 0.6), (0.8, 0.7, 0.45)]))


def bookshop(g, t):
    room(g, (0.84, 0.76, 0.62), (0.5, 0.35, 0.24), tiles=False, light=(1.0, 0.88, 0.68), power=0.95)
    dark = (0.4, 0.25, 0.14)
    back(g, 7, t.books, 0.15, 2.55, 0.28, col=dark)
    for q in (-1, 1):
        side(g, q, 0.4, 3.7, 0.15, 2.5, 7, 0.28, dark, t.books_y)
    counter(g, -1.7, 1.7, 1.9, 0.78, 1.0, (0.46, 0.28, 0.16), (0.42, 0.25, 0.14))
    for i in range(14):
        x, y, turn = -1.5 + (i % 7) * 0.5, 1.62 + (i // 7) * 0.4, R.uniform(-0.15, 0.15)
        n = R.randint(1, 7)
        for k in range(n):
            g.box((x, y, 0.78 + k * 0.032), (0.2, 0.27, 0.03), ("leather", R.choice([(0.4, 0.12, 0.1), (0.12, 0.2, 0.36), (0.14, 0.3, 0.2), (0.35, 0.24, 0.12)])), (0, 0, turn))
        # The top one's cover, up; and one stood against the heap.
        s = g.s
        s.of("goods", WHITE)
        u0, v0, u1, v1 = label("book")
        with s.go(Shop.turn((x, y, 0.78 + n * 0.032 + 0.001), (0, 0, turn))):
            s.quad((-0.1, 0, 0.135), (0.1, 0, 0.135), (0.1, 0, -0.135), (-0.1, 0, -0.135), (0, 1, 0), ((u0, v1), (u1, v1), (u1, v0), (u0, v0)))
        if i < 7 and R.random() < 0.7:
            g.box((x + 0.02, y - 0.2, 0.78), (0.19, 0.022, 0.26), goods("book"), (-0.25, 0, 0))


def perfumes(g, t):
    room(g, (0.4, 0.28, 0.22), (0.36, 0.27, 0.21), (0.66, 0.6, 0.52), (1.0, 0.84, 0.6), 1.15, tiles=False)
    for z, h_ in g.shelf(-2.6, 2.6, D, 0.8, 2.45, 6, 0.26, (0.78, 0.6, 0.3), "brass"):
        g.fill(-2.6, 2.6, D, z, h_, t.perfume, 0.26)
        g.box((0, D - 0.02, z), (5.1, 0.01, 0.02), ("lit2", (1.0, 0.85, 0.6)))
    for q in (-1, 1):
        side(g, q, 0.5, 3.6, 0.8, 2.4, 5, 0.24, (0.5, 0.32, 0.18), t.perfume_y)
    counter(g, -2.0, 2.0, 2.2, 0.95, 0.6, front=(0.38, 0.23, 0.15), glass=True, inside=t.perfume)
    for i in range(4):
        x = -1.5 + i * 1.0
        g.lathe([(0, 0), (0.7, 0), (0.4, 0.2), (0.3, 0.4), (0.8, 0.6), (1, 1), (0.8, 1), (0.6, 0.7), (0, 0.65)], (x, 2.25, 0.97), ("brass", (0.82, 0.62, 0.26)), (0.09, 0.2), 4, (0, 0, 0.78), 10.0)
        g.egg((x, 2.25, 1.115), (0.04, 0.04, 0.015), ("lit1", (1.0, 0.4, 0.1)))
    for i in range(6):
        g.box((-1.9 + i * 0.16, 2.12, 0.97), (0.13, 0.09, 0.16), ("carton", R.choice([(0.5, 0.1, 0.14), (0.85, 0.72, 0.4), (0.12, 0.14, 0.24)])))


def clothes(g, t):
    room(g, (0.92, 0.9, 0.86), (0.64, 0.5, 0.38), tiles=False)
    steel = ("metal", (0.8, 0.81, 0.83))
    for z in (1.05, 2.35):
        g.box((0, D - 0.25, z), (5.2, 0.03, 0.03), steel)
        for i in range(34):
            g.garment((-2.5 + i * 0.152, D - 0.25, z), 0.44, 0.95 if z > 2 else 0.75, turn=1.25 + R.uniform(-0.12, 0.12), trim=R.choice([None, (0.85, 0.68, 0.3)]))
    for q in (-1, 1):
        g.box((q * (W / 2 - 0.25), 2.0, 2.2), (0.03, 3.0, 0.03), steel)
        for i in range(14):
            g.garment((q * (W / 2 - 0.25), 0.6 + i * 0.21, 2.2), 0.42, 1.25, turn=0.25 * q + R.uniform(-0.1, 0.1), trim=R.choice([None, (0.85, 0.68, 0.3), (0.9, 0.9, 0.88)]))
    # Two forms in the window in long robes, without heads, as the old shops have them.
    for x, c, tr in ((-1.5, (0.94, 0.93, 0.9), (0.8, 0.64, 0.3)), (1.5, (0.2, 0.24, 0.34), (0.82, 0.66, 0.32))):
        with g.free():
            g.lathe([(0, 0), (0.95, 0), (1, 0.4), (0.9, 1.0), (0, 1.0)], (x, 0.8, 0), ("enamel", (0.2, 0.2, 0.2)), (0.22, 0.04), 24)
            g.box((x, 0.8, 0.04), (0.03, 0.03, 0.5), steel)
            g.garment((x, 0.8, 1.72), 0.56, 1.42, c, trim=tr)
            g.lathe([(0.9, 0), (0.6, 0.35), (0.52, 0.8), (0.56, 0.9), (0.3, 1.0), (0, 1.02)], (x, 0.8, 1.58), ("cable", (0.82, 0.74, 0.62)), (0.09, 0.2), 18)
    with g.free():
        counter(g, -0.8, 0.8, 2.3, 0.9, 0.55)
        for k in range(6):
            g.folded((-0.4, 2.25, 0.9 + 0.045 * k), 0.34, 0.3, 0.045)
            g.folded((0.1, 2.25, 0.9 + 0.045 * k), 0.34, 0.3, 0.045)


def barber(g, t):
    room(g, (0.88, 0.91, 0.93), (0.82, 0.82, 0.82), light=(0.97, 0.99, 1.0), wainscot=(0.2, 0.38, 0.52))
    steel = ("metal", (0.82, 0.83, 0.84))
    for i in range(3):
        x = -1.7 + i * 1.7
        g.box((x, D - 0.05, 1.0), (1.2, 0.05, 1.2), ("brass", (0.78, 0.62, 0.32)))
        # (A glass that shows the shop's own light back: nothing stands behind the picture's eye.)
        g.box((x, D - 0.08, 1.05), (1.1, 0.02, 1.1), ("enamel", (0.66, 0.73, 0.77)))
        g.box((x, D - 0.1, 2.24), (1.0, 0.05, 0.06), ("lit3", (1, 0.97, 0.9)))
        g.box((x, D - 0.22, 0.85), (1.3, 0.4, 0.05), ("marble", (0.93, 0.93, 0.91)))
        for k in range(8):
            g.bottle((x - 0.5 + k * 0.14, D - 0.2, 0.9), 0.028, R.uniform(0.13, 0.22), R.choice([(0.2, 0.5, 0.8), (0.8, 0.3, 0.2), (0.3, 0.7, 0.5), (0.9, 0.85, 0.7)]))
        y, red = 2.4, ("leather", (0.6, 0.09, 0.09))
        with g.free():
            g.lathe([(0, 0), (1, 0), (1, 0.06), (0.3, 0.14), (0.22, 1), (0, 1)], (x, y, 0), steel, (0.32, 0.45), 28)
            g.box((x, y, 0.45), (0.56, 0.56, 0.14), red, bevel=0.03)
            g.box((x, y - 0.27, 0.55), (0.52, 0.12, 0.65), red, (0.15, 0, 0), 0.03)
            g.box((x, y - 0.38, 1.2), (0.26, 0.09, 0.18), red, (0.15, 0, 0), 0.03)
            for q in (-1, 1):
                g.box((x + q * 0.32, y + 0.02, 0.68), (0.08, 0.46, 0.06), red, bevel=0.02)
                g.box((x + q * 0.32, y + 0.02, 0.5), (0.03, 0.05, 0.2), steel)
            g.box((x, y + 0.4, 0.2), (0.4, 0.16, 0.03), steel, (0.3, 0, 0))
    for i in range(4):
        y = 0.6 + i * 0.6
        with g.free():
            g.box((-W / 2 + 0.3, y, 0.36), (0.45, 0.52, 0.1), ("leather", (0.2, 0.25, 0.32)), bevel=0.03)
            g.box((-W / 2 + 0.1, y, 0.44), (0.09, 0.52, 0.46), ("leather", (0.2, 0.25, 0.32)), bevel=0.03)
            for q in (-1, 1):
                g.box((-W / 2 + 0.3, y + q * 0.22, 0), (0.4, 0.025, 0.36), steel)
    # The styles to choose from, on the wall; towels on their rail.
    for i in range(3):
        g.box((W / 2 - 0.02, 0.8 + i * 0.75, 1.25), (0.5, 0.02, 0.6), ("print", WHITE, poster(i)), (0, 0, -math.pi / 2))
    for i in range(5):
        g.folded((W / 2 - 0.25, 3.0 + 0.0 * i, 0.95 + 0.05 * i), 0.3, 0.3, 0.05, (0.93, 0.93, 0.9), -math.pi / 2)
    g.box((W / 2 - 0.22, 3.0, 0), (0.4, 0.5, 0.95), ("enamel", (0.9, 0.9, 0.9)))


def poster(k):
    from sheets import POSTERS
    return POSTERS[(k * 5 + 2) % len(POSTERS)]


def electrics(g, t):
    room(g, (0.8, 0.82, 0.84), (0.6, 0.61, 0.63), light=(0.95, 0.98, 1.0))
    for z, h_ in g.shelf(-2.6, 2.6, D, 0.3, 2.4, 3, 0.45, (0.74, 0.76, 0.78), "enamel"):
        x = -2.5
        while x < 1.9:
            w = R.uniform(0.62, 0.95)
            if x + w > 2.55:
                break
            g.box((x + w / 2, D - 0.2, z + 0.05), (w * 0.95, 0.05, w * 0.56), ("plastic", (0.06, 0.06, 0.07)))
            g.box((x + w / 2, D - 0.23, z + 0.07), (w * 0.9, 0.012, w * 0.51), goods("screen", lit=True))
            g.box((x + w / 2, D - 0.2, z), (w * 0.4, 0.18, 0.02), ("plastic", (0.06, 0.06, 0.07)))
            g.box((x + w * 0.85, D - 0.24, z), (0.1, 0.004, 0.06), ("paper", (0.98, 0.86, 0.3)))
            x += w + 0.05
    for q in (-1, 1):
        for i in range(5):
            y = 0.7 + i * 0.62
            yaw = -math.pi / 2 if q > 0 else math.pi / 2
            g.box((q * (W / 2 - 0.36), y, 0), (0.58, 0.6, 0.85), ("enamel", (0.94, 0.94, 0.93)), (0, 0, yaw), 0.012)
            g.lathe([(0.7, 0), (0.78, 0.3), (1, 0.5), (1, 1), (0.8, 1), (0.75, 0.6)], (q * (W / 2 - 0.655), y, 0.42), ("metal", (0.7, 0.72, 0.75)), (0.2, 0.05), 28, (0, -q * math.pi / 2, 0))
            g.egg((q * (W / 2 - 0.665), y, 0.42), (0.02, 0.15, 0.15), ("glass", (0.1, 0.12, 0.15)))
            for k in range(3):
                g.box((q * (W / 2 - 0.664), y - 0.18 + k * 0.08, 0.72), (0.05, 0.01, 0.05), ("plastic", (0.3, 0.32, 0.36)), (0, 0, yaw))
            g.box((q * (W / 2 - 0.36), y, 0.86), (0.42, 0.5, 0.3), ("enamel", R.choice([(0.15, 0.15, 0.16), (0.7, 0.71, 0.73), (0.75, 0.15, 0.12)])), (0, 0, yaw), 0.012)
            g.box((q * (W / 2 - 0.62), y - 0.05, 0.91), (0.26, 0.012, 0.2), ("glass", (0.06, 0.07, 0.08)), (0, 0, yaw))
    for i in range(6):
        x = -2.1 + i * 0.84
        with g.free():
            g.box((x, 1.7, 2.4), (0.012, 0.012, 0.45), ("metal", (0.8, 0.8, 0.8)))
            for k in range(3):
                a = k * 2.094 + i
                g.box((x + 0.24 * math.cos(a), 1.7 + 0.24 * math.sin(a), 2.36), (0.42, 0.11, 0.01), ("enamel", (0.92, 0.9, 0.82)), (0.12, 0, a))
            g.egg((x, 1.7, 2.37), (0.07, 0.07, 0.05), ("brass", (0.75, 0.6, 0.3)))
    with g.free():
        for i in range(5):
            g.box((-1.0 + (i % 3) * 0.55, 1.35, (i // 3) * 0.42), (0.5, 0.4, 0.41), ("carton", (0.76, 0.6, 0.42)))
            g.box((-1.0 + (i % 3) * 0.55, 1.147, (i // 3) * 0.42 + 0.06), (0.36, 0.004, 0.26), goods("screen", i * 3))


def cafe(g, t):
    room(g, (0.62, 0.46, 0.32), (0.54, 0.43, 0.34), light=(1.0, 0.78, 0.5), power=1.0, wainscot=(0.36, 0.22, 0.13))
    for z, h_ in g.shelf(-1.6, 1.6, D, 1.3, 2.4, 3, 0.26, (0.42, 0.26, 0.15)):
        g.fill(-1.6, 1.6, D, z, h_, lambda a, h: R.choice([t.jars, t.tins, t.brass])(a, h), 0.26)
    counter(g, -1.9, 1.9, 3.05, 1.05, 0.55, (0.34, 0.21, 0.12), (0.48, 0.3, 0.18))
    glass = [(0, 0), (0.7, 0), (0.75, 0.05), (0.6, 0.45), (0.85, 1)]
    for x in (-1.1, -0.6):
        g.lathe([(0, 0), (0.7, 0), (0.6, 0.1), (0.5, 0.18), (1, 0.32), (1, 0.62), (0.6, 0.76), (0.4, 0.8), (0.45, 0.9), (0.2, 1), (0, 1)], (x, 3.0, 1.05), ("brass", (0.84, 0.64, 0.3)), (0.16, 0.55), 28)
    for i in range(12):
        g.lathe(glass, (0.1 + (i % 6) * 0.1, 2.95 + 0.1 * (i // 6), 1.05), ("glass", (0.6, 0.18, 0.05)), (0.032, 0.09), 14)
    for tx, ty in ((-1.8, 1.3), (0.0, 1.0), (1.8, 1.4), (-0.9, 2.05), (1.0, 2.1)):
        with g.free():
            g.lathe([(0, 0), (0.6, 0), (0.62, 0.03), (0.1, 0.08), (0.08, 0.93), (1, 0.95), (1, 1), (0, 1)], (tx, ty, 0), ("brass", (0.8, 0.6, 0.27)), (0.32, 0.7), 30)
            for k in range(3):
                q = (tx + 0.14 * math.cos(k * 2.1), ty + 0.14 * math.sin(k * 2.1), 0.7)
                g.lathe([(0, 0), (0.9, 0), (1, 1), (0, 0.4)], q, ("enamel", (0.95, 0.95, 0.92)), (0.055, 0.01), 18)
                g.lathe(glass, (q[0], q[1], 0.708), ("glass", (0.6, 0.18, 0.05)), (0.032, 0.09), 14)
        for k in range(2):
            a = 0.4 + k * math.pi + tx
            cx, cy = tx + 0.62 * math.cos(a), ty + 0.5 * math.sin(a)
            w = ("wood", (0.44, 0.26, 0.14))
            with g.free():
                g.box((cx, cy, 0.42), (0.38, 0.38, 0.03), ("reed", (0.78, 0.63, 0.4)), (0, 0, a))
                for sx in (-1, 1):
                    for sy in (-1, 1):
                        g.box((cx + 0.17 * (sx * math.cos(a) - sy * math.sin(a)), cy + 0.17 * (sx * math.sin(a) + sy * math.cos(a)), 0), (0.03, 0.03, 0.42 if sx < 0 else 0.88), w, (0, 0, a))
                for z in (0.55, 0.68, 0.8):
                    g.box((cx + 0.17 * math.cos(a), cy + 0.17 * math.sin(a), z), (0.02, 0.36, 0.06), w, (0, 0, a))
    for x in (-1.8, 0.0, 1.8):
        with g.free():
            g.lantern((x, 1.3, 2.05), 0.14, 0.42, chain=0.4)
    # Water pipes for who asks, and pictures of the old city.
    for x in (-2.4, 2.45):
        with g.free():
            g.lathe([(0, 0), (0.8, 0), (1.0, 0.1), (0.9, 0.22), (0.3, 0.32), (0.22, 0.5), (0.35, 0.55), (0.2, 0.62), (0.18, 0.88), (0.5, 0.92), (0.5, 0.97), (0.3, 1.0), (0, 1.0)], (x, 2.5, 0), ("brass", (0.8, 0.6, 0.28)), (0.11, 0.85), 22)
    for q in (-1, 1):
        for i in range(3):
            g.box((q * (W / 2 - 0.03), 0.9 + i * 0.95, 1.3), (0.6, 0.03, 0.46), ("wood", (0.3, 0.18, 0.1)), (0, 0, -q * math.pi / 2))
            g.box((q * (W / 2 - 0.05), 0.9 + i * 0.95, 1.34), (0.52, 0.012, 0.38), goods("book", [1, 4, 8, 10, 13, 2][i + (q > 0) * 3]), (0, 0, -q * math.pi / 2))


SHOPS = [grocer, spices, cloth, greens, bakery, phones, pharmacy, sweetshop, brassware, household, bookshop, perfumes, clothes, barber, electrics, cafe]


def make(only=None):
    """[(shop, its number)]"""
    out = []
    for k, build in enumerate(SHOPS):
        if only and k not in only:
            continue
        wares.R.seed(100 + k)
        g = Shop("indoors_%02d" % k)
        build(g, makers(g))
        out.append(g)
    return out
