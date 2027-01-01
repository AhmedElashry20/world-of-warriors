"""What a mosque's walls carry, in each town's own manner: windows of coloured glass set in gypsum over a grille, the
portal with its doors, the cresting along the top, a carved band and a foot. import_mosques.py puts them where the first
version had drawn them flat. A piece stands with the wall's face at z = 0, looking out along +z; a window's and a portal's
foot is the street's level, a crest's the top of the wall.

    damascene  basalt, cream and ochre in courses, iron grilles, stepped cresting
    maghrebi   white plaster, horseshoe arches, bands of cut tile, carved gypsum
    baghdadi   yellow brick, turquoise and cobalt tile
    gulf       white plaster and gypsum screens, teak
    modern     marble, bronze screens cut in stars, a line of light round the opening"""

import math

from kit import TAU, Shape, at, mix, rgb, shade

STYLES = ("damascene", "maghrebi", "baghdadi", "gulf", "modern")

STONE = {"damascene": rgb("#b9a684"), "maghrebi": rgb("#cfc6b3"), "baghdadi": rgb("#b48d5a"), "gulf": rgb("#cfc4ae"), "modern": rgb("#cbc5b9")}
STUFF = {"damascene": "stone", "maghrebi": "plaster", "baghdadi": "brick", "gulf": "plaster", "modern": "marble"}
COURSES = {"damascene": (rgb("#bfad8a"), rgb("#35302a"), rgb("#bfad8a"), rgb("#a9824c")),
           "baghdadi": (rgb("#b9935f"), rgb("#a8814f")), "modern": (rgb("#cfc9bd"), rgb("#bdb6a8"))}
WOOD = {"damascene": rgb("#5a3820"), "maghrebi": rgb("#5d3c22"), "baghdadi": rgb("#4f3220"), "gulf": rgb("#6f4727"), "modern": rgb("#4b3324")}
IRON, BRONZE, BRASS, GYPSUM = rgb("#26262a"), rgb("#6d5532"), rgb("#a5813f"), rgb("#cdc3ad")
GLASS = {"damascene": ("#b3701f", "#1f5fae", "#a02622", "#2a8a58"),
         "maghrebi": ("#b87a26", "#1f8a5a", "#2058a8", "#b02a24"), "baghdadi": ("#1c7f8c", "#b0761f", "#1c4a9c", "#a5281f"),
         "gulf": ("#b67c34", "#a8681f", "#2a6c96", "#b67c34"), "modern": ("#b98645", "#ad7632", "#c29a5e", "#ad7632")}
GLASS = {k: [rgb(c) for c in v] for k, v in GLASS.items()}
TILE = {"maghrebi": [rgb(c) for c in ("#e8e4d8", "#23588c", "#2d7a58", "#cf9632", "#22272d")], "baghdadi": [rgb(c) for c in ("#2a99a0", "#244c90", "#e6e2d6", "#2a99a0", "#c99a3c")]}

SILL, R, FACE = 1.4, 0.5, {"damascene": 0.06, "maghrebi": 0.07, "baghdadi": 0.1, "gulf": 0.07, "modern": 0.08}
DEEP = 0.26        # how far behind the wall's face the glass stands


# ---- Arches, and what is cut to them

def arch(r, kind="pointed", n=8):
    """From the left springing over the crown to the right one: (x, y), the springing at 0."""
    if kind == "round":
        return [(-r * math.cos(math.pi * k / (2 * n)), r * math.sin(math.pi * k / (2 * n))) for k in range(2 * n + 1)]
    if kind == "horseshoe":
        # Closed in again under its middle, and barely pointed.
        q, low, e = r * 1.07, math.radians(-21), 0.1 * r
        top = math.acos(-e / (q + e)) if e else math.pi / 2
        left = [(e - (q + e) * math.cos(low + (math.pi - top - low) * k / n), (q + e) * (math.sin(low + (math.pi - top - low) * k / n) - math.sin(low))) for k in range(n + 1)]
        wide = -left[0][0]
        left = [(x * r / wide if k == 0 else x, y) for k, (x, y) in enumerate(left)]
        left[-1] = (0.0, left[-1][1])
        return left + [(-x, y) for x, y in reversed(left[:-1])]
    e = {"pointed": 0.3, "lancet": 0.75, "low": 0.12}[kind] * r
    big = r + e
    top = math.acos(-e / big)
    left = [(e + big * math.cos(math.pi + (top - math.pi) * k / n), big * math.sin(math.pi + (top - math.pi) * k / n)) for k in range(n + 1)]
    left[0], left[-1] = (-r, 0.0), (0.0, left[-1][1])
    return left + [(-x, y) for x, y in reversed(left[:-1])]


ARCH = {"damascene": "low", "maghrebi": "horseshoe", "baghdadi": "pointed", "gulf": "pointed", "modern": "lancet"}


def way_round(c, foot, spring):
    """The whole edge of an opening: up its left side, over, and down its right."""
    r = -c[0][0]
    return [(-r, foot)] + [(x, spring + y) for x, y in c] + [(r, foot)]


def swept(s, path, profile, shut=False):
    """A moulding: `profile` ((how far outside the edge, z), from inside out) carried along `path`, mitred at its corners."""
    n, ways = len(path), []
    for k in range(n):
        ds = []
        for i, j in ((k - 1, k), (k, k + 1)):
            if shut or (i >= 0 and j < n):
                a, b = path[i % n], path[j % n]
                m = math.hypot(b[0] - a[0], b[1] - a[1])
                if m > 1e-6:
                    ds.append((-(b[1] - a[1]) / m, (b[0] - a[0]) / m))
        x, y = sum(d[0] for d in ds), sum(d[1] for d in ds)
        m = math.hypot(x, y) or 1.0
        x, y = x / m, y / m
        k_ = max(0.35, x * ds[0][0] + y * ds[0][1])
        ways.append(((x, y), 1.0 / k_))
    run = [0.0]
    for a, b in zip(path, path[1:] + path[:1]):
        run.append(run[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    side = 0.0
    for (o0, z0), (o1, z1) in zip(profile, profile[1:]):
        m = math.hypot(o1 - o0, z1 - z0)
        if m < 1e-6:
            continue
        # (Square to the profile, to the side the eye is on: out of the wall, and into the opening.)
        no, nz = -(z1 - z0) / m, (o1 - o0) / m
        for k in range(n if shut else n - 1):
            j = (k + 1) % n
            c = []
            for i, o, z, u, v in ((k, o0, z0, run[k], side), (j, o0, z0, run[k + 1], side), (j, o1, z1, run[k + 1], side + m), (k, o1, z1, run[k], side + m)):
                (wx, wy), far = ways[i]
                c.append(s.corner((path[i][0] + wx * o * far, path[i][1] + wy * o * far, z), (wx * no, wy * no, nz), (u, v)))
            s.face(*c)
        side += m


def around(s, c, spring, foot, x1, y0, y1, z, shift=(0.0, 0.0)):
    """A wall's face at `z`, from -x1 to x1 and y0 to y1, open where the arch is."""
    r = -c[0][0]
    uv = lambda x, y: (x + shift[0], y + shift[1])  # noqa: E731
    q = lambda a, b: s.quad((a[0], a[1], z), (b[0], a[1], z), (b[0], b[1], z), (a[0], b[1], z), (0, 0, 1), [uv(*a), uv(b[0], a[1]), uv(*b), uv(a[0], b[1])])  # noqa: E731
    if y0 < foot:
        q((-r, y0), (r, foot))
    q((-x1, y0), (-r, spring))
    q((r, y0), (x1, spring))
    q((-x1, spring), (-r, y1))
    q((r, spring), (x1, y1))
    pts = [(x, spring + y) for x, y in c]
    for a, b in zip(pts, pts[1:]):
        if b[0] >= a[0]:
            # (A horseshoe's sides swell past its springing: what lies over them is drawn from there.)
            s.quad((a[0], a[1], z), (b[0], b[1], z), (b[0], y1, z), (a[0], y1, z), (0, 0, 1), [uv(*a), uv(*b), uv(b[0], y1), uv(a[0], y1)])


def slab(s, x0, x1, y0, y1, z0, z1, bevel=0.008, skip="z"):
    s.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), bevel, skip=skip)


def bar(s, a, b, wide, z0, z1):
    """A strip of a screen from a to b, its back left out."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    m = math.hypot(dx, dy)
    nx, ny = -dy / m * wide / 2, dx / m * wide / 2
    p = lambda e, k, z: (e[0] + nx * k, e[1] + ny * k, z)  # noqa: E731
    s.quad(p(a, -1, z1), p(b, -1, z1), p(b, 1, z1), p(a, 1, z1), (0, 0, 1))
    for k in (1, -1):
        s.quad(p(a, k, z0), p(a, k, z1), p(b, k, z1), p(b, k, z0), (nx * k * 2 / wide, ny * k * 2 / wide, 0))


def stars(s, x0, x1, y0, y1, cell, wide, z0, z1, keep=lambda x, y: True, boss=None):
    """A screen of eight-pointed stars tip to tip (two squares, one turned): gypsum, bronze or wood."""
    nx, ny = max(1, round((x1 - x0) / cell)), max(1, round((y1 - y0) / cell))
    cx, cy = (x1 - x0) / nx, (y1 - y0) / ny
    out = []
    for i in range(nx):
        for j in range(ny):
            x, y = x0 + (i + 0.5) * cx, y0 + (j + 0.5) * cy
            if not keep(x, y):
                continue
            out.append((x, y, cx, cy))
            for turn in (0, 1):
                k = [(x + 0.5 * cx * math.cos(TAU * (q / 4 + turn / 8)), y + 0.5 * cy * math.sin(TAU * (q / 4 + turn / 8))) for q in range(4)]
                for a, b in zip(k, k[1:] + k[:1]):
                    bar(s, a, b, wide, z0, z1)
    if boss:
        mat, col = s.mat, s.col
        s.of(*boss)
        for x, y, *_ in out:
            with s.go(at(x, y, z0, pitch=90)):
                s.lathe([(cell * 0.12, 0.0), (cell * 0.105, (z1 - z0) * 1.1), (cell * 0.055, (z1 - z0) * 1.7), (0.0, (z1 - z0) * 1.9)], 8)
        s.of(mat, col)
    return out


def coloured(s, cells, cols, z):
    """Coloured glass behind such a screen: a colour for the stars' hearts, one for their points, two for what is between."""
    s.of("pane", cols[0])
    low, high = min(c[1] for c in cells), max(c[1] for c in cells)
    for x, y, cx, cy in cells:
        # (The lamps hang behind the middle: weaker towards the edges, and no two panes of one glass.)
        t = (0.66 + 0.42 * s.rand.random()) * (1.0 - 0.3 * abs((y - low) / (high - low + 0.01) - 0.45))
        between = cols[2] if (round(x / cx) + round(y / cy)) % 2 else cols[3]
        s.of("pane", shade(between, t))
        s.quad((x - cx / 2, y - cy / 2, z - 0.006), (x + cx / 2, y - cy / 2, z - 0.006), (x + cx / 2, y + cy / 2, z - 0.006), (x - cx / 2, y + cy / 2, z - 0.006), (0, 0, 1))
        s.of("pane", shade(cols[1], t))
        s.plate([(x + cx * (0.5 if k % 2 == 0 else 0.3827) * math.cos(TAU * k / 16), y + cy * (0.5 if k % 2 == 0 else 0.3827) * math.sin(TAU * k / 16)) for k in range(16)], z - 0.003, z - 0.003)
        s.of("pane", shade(mix(cols[0], cols[1], 0.35 * s.rand.random() ** 2), t))
        s.plate([(x + cx * 0.37 * math.cos(TAU * (k + 0.5) / 8), y + cy * 0.37 * math.sin(TAU * (k + 0.5) / 8)) for k in range(8)], z, z)


def tiles(s, x0, x1, y0, y1, z, cols, q=0.055, keep=lambda x, y: True):
    """Cut tile: small squares and the lozenges between them, set in white."""
    nx, ny = max(1, round((x1 - x0) / q)), max(1, round((y1 - y0) / q))
    cx, cy = (x1 - x0) / nx, (y1 - y0) / ny
    for i in range(nx):
        for j in range(ny):
            x, y = x0 + (i + 0.5) * cx, y0 + (j + 0.5) * cy
            if not keep(x, y):
                continue
            a, b = min(i, nx - 1 - i), j % 6
            c = cols[4] if (a == 0 and nx > 2) else cols[(1, 0, 3, 0, 2, 0)[(b + a) % 6]]
            s.of("tile", shade(c, 0.88 + 0.24 * s.rand.random()))
            k = 0.47
            s.quad((x - cx * k, y - cy * k, z), (x + cx * k, y - cy * k, z), (x + cx * k, y + cy * k, z), (x - cx * k, y + cy * k, z), (0, 0, 1))


def braid(s, x, y, w, h, z, col, stuff="stone"):
    """A band of two strands plaited one over the other, a small lozenge in each eye, between two fillets."""
    n = max(2, round(w / (h * 0.95)))
    each, high = w / n, h * 0.27
    s.of(stuff, col)
    for side in (-1, 1):
        slab(s, x - w / 2, x + w / 2, y + side * h * 0.44 - h * 0.035, y + side * h * 0.44 + h * 0.035, z, z + 0.014, 0.0)
        for i in range(n):
            pts = [(x - w / 2 + each * (i + k / 8), y + side * high * math.sin(math.pi * (i + k / 8))) for k in range(9)]
            for k, (p, q) in enumerate(zip(pts, pts[1:])):
                # (Each strand goes over the other at every second crossing.)
                up = 0.006 if (k < 4) == ((i % 2 == 0) == (side > 0)) else 0.0
                bar(s, p, q, h * 0.11, z, z + 0.012 + up)
    for i in range(n):
        with s.go(at(x - w / 2 + each * (i + 0.5), y, z, roll=45)):
            s.box((0, 0, 0.006), (h * 0.13, h * 0.13, 0.014), 0.0, skip="z")


# ---- The parts of an opening

def ring_of_stones(s, style, c, spring, wide, z, n=13, deep=0.025):
    """The arch's own stones, by turns of the town's colours, a little proud of the face."""
    pts, cols = [(x, spring + y) for x, y in c], COURSES.get(style, (STONE[style], shade(STONE[style], 0.93)))
    run = [0.0]
    for a, b in zip(pts, pts[1:]):
        run.append(run[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))

    def on(t, out):
        t = min(max(t, 0.0), run[-1])
        k = next(i for i in range(len(run) - 1) if run[i + 1] >= t - 1e-9)
        a, b = pts[k], pts[k + 1]
        m = run[k + 1] - run[k] or 1.0
        u = (t - run[k]) / m
        nx, ny = -(b[1] - a[1]) / m, (b[0] - a[0]) / m
        return (a[0] + (b[0] - a[0]) * u + nx * out, a[1] + (b[1] - a[1]) * u + ny * out)
    for k in range(n):
        s.of(STUFF[style] if style != "baghdadi" else "tile", shade(cols[(k if k <= n // 2 else n - 1 - k) % len(cols)], 0.95 + 0.1 * s.rand.random()))
        a, b = run[-1] * k / n + 0.003, run[-1] * (k + 1) / n - 0.003
        inner, outer = [on(a + (b - a) * i / 3, 0.0) for i in range(4)], [on(a + (b - a) * i / 3, wide) for i in range(4)]
        # (At the crown the two sides lean together: neither passes the middle.)
        outer = [(min(x, -0.002) if k < n // 2 else max(x, 0.002) if k > n // 2 else x, y) for x, y in outer]
        s.plate(inner + outer[::-1], z, z + deep)


def colonnette(s, x, y0, y1, z, r, col, stuff="marble"):
    s.of(stuff, col)
    with s.go(at(x, y0, z)):
        h = y1 - y0
        s.lathe([(r * 1.7, 0), (r * 1.7, 0.05), (r * 1.25, 0.08), (r * 1.35, 0.11), (r, 0.14), (r, h - 0.2), (r * 1.2, h - 0.19), (r * 1.05, h - 0.17), (r * 1.7, h - 0.06), (r * 1.7, h)], 12)


def grille(s, x0, x1, y0, y1, z, col, step=0.125, knots=True):
    """Upright and level rods with a knot where they cross."""
    s.of("metal", col)
    nx, ny = max(2, round((x1 - x0) / step)), max(2, round((y1 - y0) / step))
    for i in range(1, nx):
        x = x0 + (x1 - x0) * i / nx
        s.pole((x, y0, z), (x, y1, z), 0.009, 6, caps=False)
    for j in range(1, ny):
        y = y0 + (y1 - y0) * j / ny
        s.pole((x0, y, z), (x1, y, z), 0.009, 6, caps=False)
        if knots:
            for i in range(1, nx):
                s.ball((x0 + (x1 - x0) * i / nx, y, z), 0.021, 6, 4)


def shutters(s, x0, x1, y0, y1, z, col, knobs=True):
    """Two leaves with sunk panels, shut."""
    mid = (x0 + x1) / 2
    for a, b, k in ((x0, mid - 0.004, 0.96), (mid + 0.004, x1, 1.04)):
        s.of("wood", shade(col, 0.72 * k))
        slab(s, a, b, y0, y1, z - 0.03, z, 0.0)
        s.of("wood", shade(col, k))
        w, h, n = b - a, y1 - y0, max(2, round((y1 - y0) / 0.55))
        for x in (a, b - w * 0.16):
            slab(s, x, x + w * 0.16, y0, y1, z, z + 0.018, 0.004)
        for j in range(n + 1):
            y = y0 + (h - w * 0.16) * j / n
            slab(s, a + w * 0.16, b - w * 0.16, y, y + w * 0.16, z, z + 0.016, 0.004)
            if j < n:
                slab(s, a + w * 0.28, b - w * 0.28, y + w * 0.28, y + (h - w * 0.16) / n - w * 0.12, z, z + 0.01, 0.006)
    if knobs:
        s.of("brass", BRASS)
        for x in (mid - 0.05, mid + 0.05):
            s.ball((x, (y0 + y1) / 2, z + 0.035), 0.02, 8, 5)


def frame(s, style, c, spring, foot, x1, y0, y1, deep, sill=True):
    """The stone the opening is set in: its face, its sides, the way in, the mouldings round it. Gives the face's z."""
    f, col, stuff = FACE[style], STONE[style], STUFF[style]
    path = way_round(c, foot, spring)
    if style in ("damascene",):
        # In courses, light and dark.
        n = round((y1 - y0) / 0.3)
        cols = COURSES[style]
        r = -c[0][0]
        for k in range(n):
            a, b = y0 + (y1 - y0) * k / n, y0 + (y1 - y0) * (k + 1) / n
            for sx in (-1, 1):
                inside = r
                if b > spring:
                    # (Beside the arch each course ends where the arch's stones begin.)
                    inside = 0.0
                s.of(stuff, shade(cols[k % len(cols)], 0.95 + 0.1 * s.rand.random()))
                if inside:
                    slab(s, min(sx * (r + 0.004), sx * x1), max(sx * (r + 0.004), sx * x1), a + 0.002, b - 0.002, 0.0, f, 0.005)
        s.of(stuff, cols[0])
        k = next(i for i in range(n) if y0 + (y1 - y0) * (i + 1) / n > spring)
        low = y0 + (y1 - y0) * k / n
        around(s, c, spring, foot, x1, low, y1, f)
        for sx in (-1, 1):
            s.quad((sx * x1, low, 0), (sx * x1, low, f), (sx * x1, y1, f), (sx * x1, y1, 0), (sx, 0, 0))
    else:
        s.of(stuff, col)
        around(s, c, spring, foot, x1, y0, y1, f)
        for sx in (-1, 1):
            s.quad((sx * x1, y0, 0), (sx * x1, y0, f), (sx * x1, y1, f), (sx * x1, y1, 0), (sx, 0, 0), [(0, y0), (f, y0), (f, y1), (0, y1)])
    s.of(stuff, col)
    s.quad((-x1, y1, f), (x1, y1, f), (x1, y1, 0), (-x1, y1, 0), (0, 1, 0))
    s.quad((-x1, y0, 0), (x1, y0, 0), (x1, y0, f), (-x1, y0, f), (0, -1, 0))
    # The way in to the glass.
    s.of("plaster" if style in ("maghrebi", "gulf") else stuff if style != "baghdadi" else "plaster", shade(col, 0.96))
    swept(s, path, [(0.0, -deep), (0.0, f)])
    if sill:
        s.quad((-R, foot, -deep), (R, foot, -deep), (R, foot, f), (-R, foot, f), (0, 1, 0))
    return f


def rim(s, style, x1, y0, y1, f, foot=False):
    """The moulding round the whole frame."""
    path = [(-x1, y0), (-x1, y1), (x1, y1), (x1, y0)]
    prof = {"damascene": [(-0.05, f), (-0.045, f + 0.025), (0.0, f + 0.035), (0.025, f + 0.02), (0.025, 0.0)],
            "maghrebi": [(-0.04, f), (-0.04, f + 0.03), (0.02, f + 0.03), (0.02, 0.0)],
            "baghdadi": [(-0.085, f), (-0.08, f + 0.025), (-0.045, f + 0.045), (-0.01, f + 0.025), (0.0, f), (0.0, 0.0)],
            "gulf": [(-0.06, f), (-0.06, f + 0.02), (-0.03, f + 0.02), (-0.03, f + 0.04), (0.02, f + 0.04), (0.02, 0.0)],
            "modern": [(-0.02, f), (-0.02, f + 0.035), (0.02, f + 0.035), (0.02, 0.0)]}[style]
    if style == "baghdadi":
        s.of("tile", TILE["baghdadi"][0])
    else:
        s.of(STUFF[style], shade(STONE[style], 1.05))
    swept(s, path if foot else path, prof, shut=not foot)


def filled(s, style, c, spring, foot, z):
    """What closes the opening: a grille or leaves below, coloured glass in gypsum over them (`z`: the glass)."""
    r = -c[0][0]
    top = spring + max(y for _, y in c)
    part = 2.72 if style == "damascene" else 2.4 if style in ("gulf", "maghrebi", "baghdadi") else foot
    if part > foot:
        s.of("wood", shade(WOOD[style], 0.35))
        s.quad((-r, foot, z), (r, foot, z), (r, part, z), (-r, part, z), (0, 0, 1))
        shutters(s, -r, r, foot + 0.01, part, z + 0.04, WOOD[style], style not in ("damascene", "baghdadi"))
        if style in ("damascene", "baghdadi"):
            grille(s, -r, r, foot, part, -0.05, IRON, 0.125 if style != "damascene" else 0.143)
        elif style == "maghrebi":
            grille(s, -r, r, foot, part, -0.05, IRON, 0.2, False)
            for i in range(5):
                for j in range(5):
                    # Curls of wrought iron in each square.
                    x, y = -r + (i + 0.5) * 0.2, foot + (j + 0.5) * (part - foot) / 5
                    s.tube([(x + 0.06 * (1 - k / 9) * math.cos(k * 0.9), y + 0.06 * (1 - k / 9) * math.sin(k * 0.9), -0.05) for k in range(8)], 0.005, 4, caps=False)
        # The stone between the two.
        s.of(STUFF[style] if style != "baghdadi" else "tile", shade(STONE[style], 1.0) if style != "baghdadi" else TILE["baghdadi"][1])
        slab(s, -r, r, part, part + 0.17, z - 0.02, -0.02, 0.01)
        if style == "damascene":
            # Joggled: stones that hook into each other, by turns light and dark.
            cols = COURSES[style]
            for k in range(7):
                x = -r + (k + 0.5) * 2 * r / 7
                s.of("stone", cols[k % 2])
                w = r / 7
                s.plate([(x - w * 1.25, part + 0.01), (x + w * 0.75, part + 0.01), (x + w * 0.75, part + 0.06), (x + w * 1.25, part + 0.09), (x + w * 0.75, part + 0.12), (x + w * 0.75, part + 0.16), (x - w * 1.25, part + 0.16),
                         (x - w * 1.25, part + 0.12), (x - w * 0.75, part + 0.09), (x - w * 1.25, part + 0.06)], -0.02, -0.012)
        part += 0.17
    keep = lambda x, y: y < spring + 0.1 or abs(x) < 0.08 + r * math.sqrt(max(0.0, 1.0 - ((y - spring - 0.12) / (top - spring)) ** 2)) + 0.06  # noqa: E731
    if style == "modern":
        s.of("metal", BRONZE)
        cells = stars(s, -r - 0.02, r + 0.02, part, top + 0.02, 0.26, 0.022, z + 0.03, z + 0.055, keep)
    else:
        s.of("plaster", GYPSUM)
        cells = stars(s, -r - 0.03, r + 0.03, part, top + 0.03, 0.265 if style != "gulf" else 0.21, 0.03, z + 0.004, z + 0.05, keep)
    coloured(s, cells, GLASS[style], z)
    if style != "modern":
        # A border of plain gypsum in the opening's edge.
        s.of("plaster", GYPSUM)
        swept(s, way_round([(x * 0.93, y * 0.95) for x, y in c], part, spring), [(0.0, z + 0.004), (0.0, z + 0.055), (0.05, z + 0.055)])


# ---- The pieces

def window(style):
    s = Shape("mosq_win_" + style, "concrete")
    c = arch(R, ARCH[style])
    spring = {"horseshoe": 3.62, "lancet": 3.55}.get(ARCH[style], 3.8 if ARCH[style] != "low" else 3.86)
    x1, y0, y1 = 0.79, 1.24, 4.76
    f = frame(s, style, c, spring, SILL, x1, y0, y1, DEEP)
    rim(s, style, x1, y0, y1, f)
    apex = spring + max(y for _, y in c)
    if style == "damascene":
        ring_of_stones(s, style, c, spring, 0.17, f, 11)
        s.of("stone", STONE[style])
        swept(s, [(x, spring + y) for x, y in c], [(0.17, f + 0.025), (0.175, f + 0.04), (0.2, f + 0.04), (0.215, f)])
    if style in ("maghrebi", "baghdadi"):
        cols = TILE[style]
        w = 0.17 if style == "maghrebi" else 0.14
        a = x1 - (0.05 if style == "maghrebi" else 0.1)
        for sx in (-1, 1):
            tiles(s, min(sx * a, sx * (a - w)), max(sx * a, sx * (a - w)), y0 + 0.2, y1 - 0.08, f + 0.004, cols)
        near = lambda x, y: math.hypot(x / 1.0, (y - spring) * (R / (apex - spring))) > R + 0.1 and y > spring  # noqa: E731
        tiles(s, -(a - w), a - w, spring, y1 - 0.08, f + 0.004, cols, keep=near)
        s.of("plaster" if style == "maghrebi" else "tile", GYPSUM if style == "maghrebi" else cols[0])
        swept(s, way_round(c, SILL, spring), [(0.0, f), (0.0, f + 0.03), (0.03, f + 0.045), (0.06, f + 0.03), (0.075, f)])
    if style == "gulf":
        s.of("plaster", shade(STONE[style], 1.05))
        swept(s, way_round(c, SILL, spring), [(0.0, f), (0.0, f + 0.025), (0.055, f + 0.025), (0.055, f + 0.045), (0.1, f + 0.045), (0.1, f)])
    if style == "modern":
        # Light let into the edge, that burns at night.
        s.of("lampglass", (1.0, 0.8, 0.52))
        swept(s, way_round(c, SILL, spring), [(-0.004, -0.2), (-0.004, -0.17)])
    # The sill, on two small brackets.
    s.of(STUFF[style] if style != "baghdadi" else "stone", shade(STONE[style], 1.04))
    slab(s, -0.7, 0.7, SILL - 0.1, SILL, 0.0, f + 0.09, 0.012)
    slab(s, -0.64, 0.64, SILL - 0.15, SILL - 0.1, 0.0, f + 0.045, 0.008)
    filled(s, style, c, spring, SILL, -DEEP)
    return s


def high(style):
    """The small window over each: an arch of coloured glass, or a round one. Its foot at 0."""
    s = Shape("mosq_high_" + style, "concrete")
    f = FACE[style] * 0.8
    if style in ("damascene", "baghdadi"):
        r, y = 0.46, 0.75
        path = [(r * math.sin(TAU * k / 24), y - r * math.cos(TAU * k / 24)) for k in range(24)][::-1]
        path = [(-x, py) for x, py in path][::-1]
        s.of(STUFF[style], STONE[style])
        # (Round: the ring is walked the way that keeps its outside outside.)
        path = [(-r * math.sin(TAU * k / 24), y - r * math.cos(TAU * k / 24)) for k in range(24)]
        swept(s, path, [(0.0, -DEEP), (0.0, f)], shut=True)
        swept(s, path, [(0.0, f), (0.03, f + 0.03), (0.06, f)], shut=True)
        cols = COURSES[style] if style != "baghdadi" else (TILE[style][0], TILE[style][1])
        for k in range(24):
            a, b = path[k], path[(k + 1) % 24]
            s.of("stone" if style != "baghdadi" else "tile", shade(cols[(k // 1) % 2 if style != "damascene" else k % len(cols)], 0.95 + 0.1 * s.rand.random()))
            o = lambda p, q: ((p[0]) * q, y + (p[1] - y) * q)  # noqa: E731
            s.plate([o(a, 1.13), o(a, 1.45), o(b, 1.45), o(b, 1.13)], 0.0, f)
        s.of(STUFF[style], STONE[style])
        swept(s, path, [(r * 0.45, f), (r * 0.46, f + 0.02), (r * 0.55, f + 0.02), (r * 0.56, 0.0)], shut=True)
        s.of("plaster", GYPSUM)
        inside = lambda px, py: math.hypot(px, py - y) < r + 0.1  # noqa: E731
        cells = stars(s, -r - 0.02, r + 0.02, y - r - 0.02, y + r + 0.02, 0.235, 0.03, -DEEP + 0.004, -DEEP + 0.05, inside)
        coloured(s, cells, GLASS[style], -DEEP)
        return s
    r = 0.36
    c = arch(r, ARCH[style])
    spring = {"horseshoe": 0.82, "lancet": 0.8}.get(ARCH[style], 0.95)
    top = spring + max(y for _, y in c)
    s.of(STUFF[style], STONE[style])
    around(s, c, spring, 0.1, r + 0.2, 0.0, top + 0.18, f)
    for sx in (-1, 1):
        x = sx * (r + 0.2)
        s.quad((x, 0, 0), (x, 0, f), (x, top + 0.18, f), (x, top + 0.18, 0), (sx, 0, 0))
    s.quad((-r - 0.2, top + 0.18, f), (r + 0.2, top + 0.18, f), (r + 0.2, top + 0.18, 0), (-r - 0.2, top + 0.18, 0), (0, 1, 0))
    s.quad((-r - 0.2, 0, 0), (r + 0.2, 0, 0), (r + 0.2, 0, f), (-r - 0.2, 0, f), (0, -1, 0))
    swept(s, way_round(c, 0.1, spring), [(0.0, -DEEP), (0.0, f), (0.0, f + 0.025), (0.05, f + 0.025), (0.06, f)])
    s.quad((-r, 0.1, -DEEP), (r, 0.1, -DEEP), (r, 0.1, f), (-r, 0.1, f), (0, 1, 0))
    rim(s, style, r + 0.2, 0.0, top + 0.18, f)
    if style == "maghrebi":
        tiles(s, -r - 0.14, -r - 0.07, 0.08, top + 0.1, f + 0.004, TILE[style], 0.035)
        tiles(s, r + 0.07, r + 0.14, 0.08, top + 0.1, f + 0.004, TILE[style], 0.035)
    metal = style == "modern"
    s.of("metal" if metal else "plaster", BRONZE if metal else GYPSUM)
    keep = lambda x, y: y < spring + 0.12 or abs(x) < (r + 0.08) * (1.15 - (y - spring) / (top - spring) * 0.75)  # noqa: E731
    cells = stars(s, -r - 0.02, r + 0.02, 0.1, top + 0.03, 0.24 if metal else 0.19, 0.026, -DEEP + 0.004, -DEEP + 0.045, keep)
    coloured(s, cells, GLASS[style], -DEEP)
    return s


GATE_R, GATE_X, GATE_TOP, GATE_DEEP = 1.05, 1.56, 5.2, 0.55


def leaf_of_door(s, style, x0, x1, y0, y1, z):
    """A leaf of the great door: a field of stars in strips over planks, plates of brass at its head and foot, a ring to knock with."""
    col, w = WOOD[style], x1 - x0
    s.of("wood", shade(col, 0.6))
    s.quad((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), (0, 0, 1), [(y0, x0), (y0, x1), (y1, x1), (y1, x0)])
    s.of("wood", col)
    b = 0.09
    slab(s, x0, x0 + b, y0, y1, z, z + 0.035, 0.005)
    slab(s, x1 - b, x1, y0, y1, z, z + 0.035, 0.005)
    rows = (y0, y0 + 0.62, y1 - 0.62, y1 - b)
    for y in rows:
        slab(s, x0 + b, x1 - b, y, y + b, z, z + 0.033, 0.005)
    brass = style in ("damascene", "maghrebi", "baghdadi")
    s.of("wood", shade(col, 1.16))
    stars(s, x0 + b, x1 - b, rows[1] + b, rows[2], (w - 2 * b) / 2, 0.022, z, z + 0.022, boss=("brass", BRASS) if brass else ("wood", shade(col, 1.3)))
    for y, t in ((rows[0] + b, rows[1]), (rows[2] + b, rows[3])):
        s.of("brass" if brass else "wood", shade(BRASS, 0.85) if brass else shade(col, 0.95))
        slab(s, x0 + b + 0.03, x1 - b - 0.03, y + 0.03, t - 0.03, z, z + 0.012, 0.004)
        s.of("brass" if brass else "wood", BRASS if brass else shade(col, 1.2))
        stars(s, x0 + b + 0.05, x1 - b - 0.05, y + 0.05, t - 0.05, 0.36, 0.012, z + 0.012, z + 0.02)
    s.of("brass", BRASS)
    n = 12
    for k in range(n):
        y = y0 + 0.08 + (y1 - y0 - 0.16) * k / (n - 1)
        for x in (x0 + b / 2, x1 - b / 2):
            with s.go(at(x, y, z + 0.034, pitch=90)):
                s.lathe([(0.018, 0), (0.014, 0.01), (0, 0.016)], 7)


def gate(style):
    s = Shape("mosq_gate_" + style, "concrete")
    kind = ARCH[style] if style != "damascene" else "pointed"
    c = arch(GATE_R, kind, 12)
    spring = {"horseshoe": 3.05, "lancet": 2.85}.get(kind, 3.35)
    f = FACE[style] + 0.09
    keep_face, FACE[style] = FACE[style], f
    x1, y1 = GATE_X, GATE_TOP
    path = way_round(c, 0.0, spring)
    apex = spring + max(y for _, y in c)
    frame(s, style, c, spring, 0.0, x1, 0.0, y1, GATE_DEEP, sill=False)
    rim(s, style, x1, 0.0, y1, f, foot=True)
    FACE[style] = keep_face
    stuff, col = STUFF[style], STONE[style]
    if style == "damascene":
        ring_of_stones(s, style, c, spring, 0.27, f, 17)
        s.of("stone", shade(col, 1.04))
        swept(s, [(x, spring + y) for x, y in c], [(0.27, f + 0.025), (0.275, f + 0.05), (0.31, f + 0.05), (0.33, f)])
    if style in ("maghrebi", "baghdadi"):
        cols = TILE[style]
        a = x1 - (0.06 if style == "maghrebi" else 0.1)
        for sx in (-1, 1):
            tiles(s, min(sx * a, sx * (a - 0.24)), max(sx * a, sx * (a - 0.24)), 0.35, y1 - 0.1, f + 0.004, cols, 0.06)
        near = lambda x, y: math.hypot(x, (y - spring) * (GATE_R / (apex - spring))) > GATE_R + 0.17 and y > spring  # noqa: E731
        tiles(s, -(a - 0.24), a - 0.24, spring, y1 - 0.1, f + 0.004, cols, 0.06, keep=near)
        s.of("plaster" if style == "maghrebi" else "tile", GYPSUM if style == "maghrebi" else cols[0])
        swept(s, path, [(0.0, f), (0.0, f + 0.04), (0.05, f + 0.07), (0.1, f + 0.04), (0.13, f)])
    if style in ("gulf", "modern"):
        s.of(stuff, shade(col, 1.05))
        swept(s, path, [(0.0, f), (0.0, f + 0.03), (0.09, f + 0.03), (0.09, f + 0.06), (0.17, f + 0.06), (0.17, f)])
        if style == "modern":
            s.of("lampglass", (1.0, 0.8, 0.52))
            swept(s, path, [(-0.004, -0.42), (-0.004, -0.38)])
    if style == "gulf":
        for sx in (-1, 1):
            with s.go(at(sx * 1.24, 4.66, f, pitch=90)):
                s.of("plaster", shade(col, 1.05))
                s.lathe([(0.17, 0), (0.17, 0.02), (0.13, 0.03), (0.12, 0.012), (0.07, 0.02), (0.05, 0.045), (0, 0.05)], 16)
    # In the opening: the doors, a carved lintel, coloured glass under the arch.
    z, head = -GATE_DEEP, 2.72
    leaf_of_door(s, style, -GATE_R, -0.006, 0.03, head, z)
    leaf_of_door(s, style, 0.006, GATE_R, 0.03, head, z)
    s.of("brass", BRASS)
    slab(s, -0.03, 0.03, 0.03, head, z + 0.02, z + 0.05, 0.006)
    for sx in (-1, 1):
        with s.go(at(sx * 0.24, 1.35, z + 0.03)):
            s.ball((0, 0.09, 0.01), 0.04, 10, 6)
            s.tube([(0.07 * math.sin(TAU * k / 12), 0.02 - 0.07 * math.cos(TAU * k / 12), 0.035) for k in range(12)], 0.009, 6, close=True)
    s.of(stuff if style != "baghdadi" else "stone", shade(col, 1.03))
    slab(s, -GATE_R, GATE_R, head, head + 0.34, z - 0.02, z + 0.14, 0.012)
    s.of("tile" if style in TILE else "stone", TILE[style][1] if style in TILE else shade(col, 0.72))
    slab(s, -GATE_R + 0.08, GATE_R - 0.08, head + 0.05, head + 0.29, z + 0.13, z + 0.145, 0.0)
    braid(s, 0.0, head + 0.17, 2 * GATE_R - 0.26, 0.22, z + 0.145, rgb("#e9dfc4") if style != "modern" else BRASS)
    s.of("plaster", GYPSUM)
    low = head + 0.34
    r = GATE_R
    keep = lambda x, y: y < spring + 0.1 or math.hypot(x / r, (y - spring) / (apex - spring)) < 1.12  # noqa: E731
    cells = stars(s, -r - 0.02, r + 0.02, low, apex + 0.03, 0.3, 0.034, z + 0.004, z + 0.06, keep)
    coloured(s, cells, GLASS[style], z)
    # The threshold, worn, and a lantern on its chain.
    s.of("marble", rgb("#cfc8ba"))
    slab(s, -GATE_R - 0.02, GATE_R + 0.02, -0.12, 0.03, z, f + 0.16, 0.012, skip="zy")
    s.of("brass", shade(BRASS, 0.8))
    y = apex - 0.62
    s.pole((0, apex - 0.02, -0.2), (0, y + 0.3, -0.2), 0.006, 5, caps=False)
    with s.go(at(0, y, -0.2)):
        s.lathe([(0.0, 0.32), (0.05, 0.28), (0.13, 0.22), (0.135, 0.2)], 8)
        s.lathe([(0.1, 0.0), (0.11, -0.02), (0.05, -0.05), (0.0, -0.09)][::-1], 8)
        for k in range(8):
            a = TAU * k / 8
            s.pole((0.1 * math.cos(a), 0, 0.1 * math.sin(a)), (0.132 * math.cos(a), 0.2, 0.132 * math.sin(a)), 0.007, 4, caps=False)
        s.of("lampglass", (1.0, 0.76, 0.45))
        s.lathe([(0.09, 0.0), (0.122, 0.2)], 8)
    s.bulb((0, y + 0.05, 0.3))
    return s


def over(style):
    """What stands over the portal where the wall is high: a plaited band, a window of three lights, a heavy top. Its foot at 0, 2.9 m tall."""
    s = Shape("mosq_over_" + style, "concrete")
    f, stuff, col = FACE[style] + 0.09, STUFF[style], STONE[style]
    x1, top = GATE_X, 2.9
    s.of(stuff, col)
    r, foot, spring = 0.34, 0.86, {"horseshoe": 1.42, "lancet": 1.4}.get(ARCH[style], 1.56)
    c = arch(r, ARCH[style], 6)
    apex = spring + max(y for _, y in c)
    each = 2 * x1 / 3
    for k in (-1, 0, 1):
        with s.go(at(k * each, 0, 0)):
            s.of(stuff, col)
            around(s, c, spring, foot, each / 2, 0.0, top - 0.5, f, (k * each, 0))
            s.of("plaster" if style in ("maghrebi", "gulf", "baghdadi") else stuff, shade(col, 0.97))
            swept(s, way_round(c, foot, spring), [(0.0, -DEEP), (0.0, f)])
            s.quad((-r, foot, -DEEP), (r, foot, -DEEP), (r, foot, f), (-r, foot, f), (0, 1, 0))
            if style == "damascene":
                ring_of_stones(s, style, c, spring, 0.12, f, 9)
            else:
                s.of("tile" if style == "baghdadi" else stuff, TILE["baghdadi"][0] if style == "baghdadi" else shade(col, 1.05))
                swept(s, way_round(c, foot, spring), [(0.0, f), (0.0, f + 0.03), (0.055, f + 0.03), (0.06, f)])
            if style in TILE:
                near = lambda x, y: math.hypot(x, (y - spring) * (r / (apex - spring))) > r + 0.1  # noqa: E731,B023
                tiles(s, -each / 2 + 0.03, each / 2 - 0.03, spring, top - 0.53, f + 0.004, TILE[style], 0.06, keep=near)
            metal = style == "modern"
            s.of("metal" if metal else "plaster", BRONZE if metal else GYPSUM)
            keep = lambda x, y: y < spring + 0.12 or abs(x) < (r + 0.08) * (1.15 - (y - spring) / (apex - spring) * 0.75)  # noqa: E731,B023
            cells = stars(s, -r - 0.02, r + 0.02, foot, apex + 0.03, 0.235, 0.026, -DEEP + 0.004, -DEEP + 0.045, keep)
            coloured(s, cells, GLASS[style], -DEEP)
    if style not in TILE:
        for k in (-0.5, 0.5):
            colonnette(s, k * each, foot, spring, f + 0.01, 0.035, rgb("#cbc2ae"))
    s.of(stuff, col)
    for sx in (-1, 1):
        s.quad((sx * x1, 0, 0), (sx * x1, 0, f), (sx * x1, top - 0.5, f), (sx * x1, top - 0.5, 0), (sx, 0, 0))
    # The plaited band.
    s.of("tile" if style in TILE else "stone" if style != "modern" else "marble", TILE[style][1] if style in TILE else shade(col, 0.7) if style != "modern" else rgb("#3b4a48"))
    slab(s, -x1 + 0.08, x1 - 0.08, 0.16, 0.62, f, f + 0.012, 0.0)
    braid(s, 0.0, 0.39, 2 * x1 - 0.3, 0.42, f + 0.012, rgb("#eadfc2") if style != "modern" else BRASS)
    s.of(stuff if style != "baghdadi" else "tile", shade(col, 1.05) if style != "baghdadi" else TILE["baghdadi"][0])
    for y in (0.13, 0.65):
        slab(s, -x1, x1, y - 0.03, y + 0.03, f, f + 0.035, 0.01)
    # The top: tiers of niches, or a plain cornice.
    with s.go(at(0, top, 0)):
        tiers(s, style, -x1, x1, f, 0.5)
    return s


def tiers(s, style, x0, x1, f, tall):
    """A cornice's foot-to-top from y = -tall to 0, standing out more with each tier (`f`: where it starts from)."""
    stuff, col = STUFF[style], STONE[style]
    w = x1 - x0
    if style in ("damascene", "maghrebi"):
        # Niches over niches, each row out over the one under it and half a niche along.
        rows = 2
        h, out = (tall - 0.12) / rows, 0.2 / rows
        n = max(2, round(w / 0.25))
        for k in range(rows):
            z1, y0 = f + out * (k + 1), -tall + h * k
            c = arch(w / n * 0.38, "pointed", 4)
            up = h * 0.28
            for i in range(n + (k % 2)):
                x = x0 + w * (i + (0.5 if k % 2 == 0 else 0.0)) / n
                a, b = max(x0, x - w / n / 2), min(x1, x + w / n / 2)
                if b - a < w / n * 0.9:
                    s.of(stuff, col)
                    slab(s, a, b, y0, y0 + h, 0.0, z1, 0.0)
                    continue
                s.of(stuff, shade(col, 0.97 + 0.06 * s.rand.random()))
                with s.go(at(x, y0, 0)):
                    around(s, c, up, 0.0, w / n / 2, 0.0, h, z1, (x, y0))
                    swept(s, way_round(c, 0.0, up), [(0.0, z1 - out * 1.6), (0.0, z1)])
                    s.of(stuff, shade(col, 0.8))
                    s.quad((-w / n * 0.4, 0, z1 - out * 1.5), (w / n * 0.4, 0, z1 - out * 1.5), (w / n * 0.4, h, z1 - out * 1.5), (-w / n * 0.4, h, z1 - out * 1.5), (0, 0, 1))
                    # Its underside, on both sides of the niche.
                    s.of(stuff, col)
                    for sx in (-1, 1):
                        s.quad((sx * w / n * 0.38, 0, z1 - out * 1.1), (sx * w / n / 2, 0, z1 - out * 1.1), (sx * w / n / 2, 0, z1), (sx * w / n * 0.38, 0, z1), (0, -1, 0))
            for sx, x in ((-1, x0), (1, x1)):
                s.quad((x, y0, 0), (x, y0, z1), (x, y0 + h, z1), (x, y0 + h, 0), (sx, 0, 0))
        z = f + out * rows + 0.05
    elif style == "baghdadi":
        # Bricks set corner out between two courses of tile.
        n = max(4, round(w / 0.125))
        s.of("tile", TILE[style][0])
        slab(s, x0, x1, -tall, -tall + 0.1, 0.0, f + 0.06, 0.012)
        for i in range(n):
            s.of("brick", shade(col, 0.94 + 0.12 * s.rand.random()))
            with s.go(at(x0 + w * (i + 0.5) / n, -tall + 0.19, f + 0.045, yaw=45)):
                s.box((0, 0, 0), (0.085, 0.16, 0.085), 0.004)
        s.of("brick", col)
        slab(s, x0, x1, -tall + 0.1, -tall + 0.28, 0.0, f + 0.04, 0.0)
        s.of("tile", TILE[style][1])
        slab(s, x0, x1, -tall + 0.28, -0.12, 0.0, f + 0.12, 0.012)
        z = f + 0.18
    else:
        steps = ((0.0, 0.04), (0.3, 0.08), (0.55, 0.14)) if style == "gulf" else ((0.0, 0.05), (0.6, 0.12))
        s.of(stuff, col)
        for k, (a, o) in enumerate(steps):
            b = steps[k + 1][0] if k + 1 < len(steps) else 1.0
            slab(s, x0, x1, -tall + (tall - 0.12) * a, -tall + (tall - 0.12) * b, 0.0, f + o, 0.008)
        if style == "gulf":
            for i in range(max(2, round(w / 0.25))):
                n = max(2, round(w / 0.25))
                slab(s, x0 + w * (i + 0.28) / n, x0 + w * (i + 0.72) / n, -tall + (tall - 0.12) * 0.3, -tall + (tall - 0.12) * 0.55, 0.0, f + 0.12, 0.006)
        else:
            s.of("lampglass", (1.0, 0.8, 0.52))
            slab(s, x0, x1, -tall - 0.012, -tall, f, f + 0.03, 0.0)
        z = f + steps[-1][1] + 0.05
    s.of(stuff if style != "baghdadi" else "brick", shade(col, 1.05))
    slab(s, x0, x1, -0.12, 0.0, 0.0, z, 0.014)
    return z


MERLON = {
    "damascene": [(-0.36, 0), (-0.36, 0.26), (-0.24, 0.26), (-0.24, 0.48), (-0.12, 0.48), (-0.12, 0.66), (0.0, 0.78)],
    "maghrebi": [(-0.4, 0), (-0.4, 0.18), (-0.3, 0.18), (-0.3, 0.34), (-0.2, 0.34), (-0.2, 0.5), (-0.1, 0.5), (-0.1, 0.66), (0.0, 0.66)],
    "baghdadi": [(-0.36, 0), (-0.36, 0.4), (-0.32, 0.54), (-0.22, 0.67), (-0.1, 0.77), (0.0, 0.85)],
    "gulf": [(-0.3, 0), (-0.3, 0.34), (-0.26, 0.47), (-0.17, 0.58), (-0.07, 0.65), (0.0, 0.73)],
    "modern": [(-0.2, 0), (-0.2, 0.44), (-0.17, 0.58), (-0.1, 0.72), (0.0, 0.86)]}


def crest(style):
    """A metre of the wall's top: the cornice under it, and what stands on it. Its foot the wall's top, 0."""
    s = Shape("mosq_crest_" + style, "concrete")
    stuff, col = STUFF[style], STONE[style]
    tiers(s, style, -0.5, 0.5, 0.0, 0.62)
    half = MERLON[style]
    whole = half + [(-x, y) for x, y in reversed(half) if x < 0]
    whole = whole[::-1]
    with s.go(at(0, 0, 0)):
        s.of(stuff if style != "baghdadi" else "brick", shade(col, 1.02))
        slab(s, -0.5, 0.5, 0.0, 0.09, -0.16, 0.06, 0.01, skip="")
        with s.go(at(0, 0.09, 0)):
            s.plate(whole, -0.13, 0.03)
            inner = [(x * 0.62, 0.09 + y * 0.72) for x, y in whole]
            if style == "baghdadi":
                s.of("tile", TILE[style][0])
                s.plate(inner, 0.03, 0.042)
            elif style in ("damascene", "gulf"):
                s.of(stuff, shade(col, 1.08))
                s.plate(inner, 0.03, 0.048)
            elif style == "maghrebi":
                s.of("tile", TILE[style][2])
                slab(s, -0.4, 0.4, 0.0, 0.05, 0.03, 0.045, 0.0)
    return s


def corner(style):
    """What fills the corner where two walls' tops meet: it stands out as they do both ways from x = 0, z = 0."""
    s = Shape("mosq_corner_" + style, "concrete")
    out = {"damascene": 0.25, "maghrebi": 0.25, "baghdadi": 0.18, "gulf": 0.19, "modern": 0.17}[style]
    s.of(STUFF[style], STONE[style])
    n = 3
    for k in range(n):
        o = out * (k + 1) / n
        slab(s, 0.0, o, -0.62 + 0.5 * k / n, -0.62 + 0.5 * (k + 1) / n, 0.0, o, 0.006, skip="")
    s.of(STUFF[style], shade(STONE[style], 1.05))
    slab(s, 0.0, out, -0.12, 0.0, 0.0, out, 0.012, skip="")
    return s


def band(style):
    """A metre of the carved course between the two rows of windows. Its middle at 0."""
    s = Shape("mosq_band_" + style, "concrete")
    stuff, col = STUFF[style], STONE[style]
    s.of(stuff if style != "baghdadi" else "brick", shade(col, 1.04))
    slab(s, -0.5, 0.5, 0.12, 0.18, 0.0, 0.075, 0.012)
    slab(s, -0.5, 0.5, -0.18, -0.12, 0.0, 0.075, 0.012)
    s.of(stuff if style != "baghdadi" else "tile", shade(col, 0.86) if style != "baghdadi" else TILE[style][1])
    slab(s, -0.5, 0.5, -0.12, 0.12, 0.0, 0.02, 0.0)
    if style in TILE:
        tiles(s, -0.5, 0.5, -0.115, 0.115, 0.022, TILE[style], 0.0585 if style == "maghrebi" else 0.077)
    else:
        s.of(stuff, shade(col, 1.06))
        stars(s, -0.5, 0.5, -0.12, 0.12, 0.25, 0.022, 0.02, 0.045)
    return s


def foot(style):
    """A metre of the wall's foot: larger stones, a little proud, a moulding over them."""
    s = Shape("mosq_foot_" + style, "concrete")
    stuff, col = STUFF[style], STONE[style]
    if style == "maghrebi":
        s.of("plaster", col)
        slab(s, -0.5, 0.5, -0.6, 0.78, 0.0, 0.05, 0.0)
        tiles(s, -0.5, 0.5, 0.12, 0.76, 0.052, TILE[style], 0.0625)
    else:
        cols = COURSES.get(style, (col, shade(col, 0.95)))
        for k in range(2):
            y0, y1 = (-0.6, 0.38) if k == 0 else (0.38, 0.76)
            for i in range(2):
                x = -0.5 + 0.5 * i
                s.of("stone" if style not in ("modern",) else "marble", shade(cols[1] if style in ("damascene",) and k == 0 else mix(col, (0.45, 0.4, 0.34), 0.12), 0.93 + 0.12 * s.rand.random()))
                slab(s, x + 0.002, x + 0.498, y0, y1 - 0.004, 0.0, 0.07 - 0.015 * k, 0.012)
    s.of(stuff if style != "baghdadi" else "stone", shade(col, 1.03))
    slab(s, -0.5, 0.5, 0.76, 0.84, 0.0, 0.095, 0.016)
    return s


def make():
    return [f(k) for k in STYLES for f in (window, high, gate, over, crest, corner, band, foot)]
