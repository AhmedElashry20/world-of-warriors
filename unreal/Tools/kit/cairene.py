"""Old Cairo: the houses of Al-Muizz and Gamaliya, their turned-wood bays, the plastered apartment houses of the
Khedives' and the king's time with louvred shutters and iron balconies, and the brick storeys built on top of all
of it. Measures from the streets themselves: a roshan two storeys high is rare, one storey (3 m) common; a tall
window is 1.1 x 2.1 m; a Khedivial cornice stands out 60-70 cm."""

import math

from kit import *                                # noqa: F401,F403
from kit import Style, parts
from kit.mesh import lerp

kit = Style("cairene")


# ---- windows

def tall_window(m, p, over=None, plain=False):
    """Louvred leaves in a moulded frame; behind them, where they stand open, the glazed casement."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep)
    if plain:
        m.surround(w, h, [(0.10, 0.0), (0.10, 0.018), (0.09, 0.026), (0.008, 0.026), (0.0, 0.018), (0.0, -0.01)], PLASTER)
    else:
        m.surround(w, h, parts.ARCHITRAVE, STONE)
    with m.at(z=0.0):
        parts.sill(m, w, STONE, out=0.10 if not plain else 0.075, over=0.17 if not plain else 0.12, brackets=not plain)
    if over:
        parts.hood(m, w, h + 0.23, STONE, over, high=0.27 if over == "pointed" else 0.22)
    if p.state == "shut":
        parts.dark(m, -w / 2, 0, w / 2, h, -min(0.10, p.deep))
    else:
        parts.casement(m, w, h, -p.deep, PAINT, 2, 2, top=0.36, ajar=p.rng.choice((0, 0, 35)))
    parts.leaves(m, w, h, -0.026, p.state, PAINT, p.rng, mid=p.rng.choice((0.42, 0.45)), solid=0.0)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


SHUTTERS = {"shut": 4, "open": 2, "ajar": 2, "half": 2}


@kit.piece("tall", role="window", w=1.1, h=2.05, weight=3, states=SHUTTERS, sill=0.55)
def tall(m, p):
    tall_window(m, p)


@kit.piece("fine_flat", role="window", w=1.1, h=2.1, weight=2, states=SHUTTERS, sill=0.5)
def fine_flat(m, p):
    tall_window(m, p, "flat")


@kit.piece("fine_pointed", role="window", w=1.1, h=2.1, weight=2, states=SHUTTERS, sill=0.5)
def fine_pointed(m, p):
    tall_window(m, p, "pointed")


@kit.piece("fine_round", role="window", w=1.1, h=2.1, weight=1, states=SHUTTERS, sill=0.5)
def fine_round(m, p):
    tall_window(m, p, "round")


@kit.piece("plain", role="window", w=1.05, h=1.6, weight=3, states=SHUTTERS, sill=0.85)
def plain(m, p):
    tall_window(m, p, None, True)


@kit.piece("barred", role="window", w=1.0, h=1.45, weight=1, states={"": 1}, variants=2, sill=0.95)
def barred(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep)
    parts.sill(m, w, CONCRETE, out=0.06, over=0.06, thick=0.07)
    parts.casement(m, w, h, -p.deep, PAINT, 2, 1 + p.variant, top=0.3 * p.variant)
    parts.bars(m, w, h, -0.03, IRON, pitch=0.13, rails=3 + p.variant, scrolls=p.variant == 1)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("sliding", role="window", w=1.3, h=1.2, weight=2, states={"shut": 3, "part": 2, "net": 1}, sill=1.0)
def sliding(m, p):
    """Aluminium, two panes that slide past each other: what the new storeys have."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.006, lip=0.03)
    parts.sill(m, w, CONCRETE, out=0.05, over=0.05, thick=0.05)
    z, a, f = -p.deep + 0.02, w / 2, 0.035
    for box, skip in (((-a, 0, z, -a + f, h, z + 0.075), "xz"), ((a - f, 0, z, a, h, z + 0.075), "Xz"), ((-a, 0, z, a, f, z + 0.075), "yz"), ((-a, h - f, z, a, h, z + 0.075), "Yz")):
        m.box(*box, STEEL, bevel=0.003, skip=skip)
    slide = 0.0 if p.state != "part" else p.rng.uniform(0.25, 0.42)
    for k, (x0, x1, dz) in enumerate(((-a + f, 0.02, 0.045), (-0.02 - slide, a - f - slide, 0.015))):
        for box in ((x0, f, z + dz, x0 + 0.04, h - f, z + dz + 0.022), (x1 - 0.04, f, z + dz, x1, h - f, z + dz + 0.022), (x0 + 0.04, f, z + dz, x1 - 0.04, f + 0.05, z + dz + 0.022), (x0 + 0.04, h - f - 0.04, z + dz, x1 - 0.04, h - f, z + dz + 0.022)):
            m.box(*box, STEEL, bevel=0.003)
        m.pane(x0 + 0.04, f + 0.05, x1 - 0.04, h - f - 0.04, z + dz + 0.01, of=(-a, 0, a, h))
    parts.dark(m, -a + f, f, a - f, h - f, z + 0.004)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("small", role="window", w=0.75, h=1.0, weight=1, states={"shut": 2, "ajar": 1}, sill=1.15)
def small(m, p):
    """A kitchen's or a stair's little window, boards for shutters."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.008)
    m.box(-w / 2 - 0.16, h, -0.02, w / 2 + 0.16, h + 0.16, 0.012, CONCRETE, bevel=0.008, grain="x")
    parts.dark(m, -w / 2, 0, w / 2, h, -min(0.12, p.deep))
    for side in (1, -1):
        turn = 0.5 if p.state == "shut" else p.rng.uniform(8, 60)
        with m.at(-side * w / 2, 0.01, -0.03, scale=(side, 1, 1)):
            with m.at(yaw=-turn):
                lw = w / 2 - 0.006
                for k in range(3):
                    m.box(lw * k / 3 + 0.002, 0, -0.011, lw * (k + 1) / 3 - 0.002, h - 0.02, 0.011, WOOD, bevel=0.003)
                for y in (0.14, h - 0.2):
                    m.box(0.02, y, 0.011, lw - 0.02, y + 0.08, 0.03, WOOD, bevel=0.005, grain="x", skip="z")
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("blocked", role="window", w=1.0, h=1.4, weight=0.3, variants=2, sill=0.95)
def blocked(m, p):
    """Walled up long ago, not very well."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), 0.12, soft=0.01)
    y, row = 0.0, 0
    while y < h - 0.01:
        x = -w / 2 - (0.125 if row % 2 else 0.0)
        while x < w / 2:
            x0, x1 = max(-w / 2, x + 0.006), min(w / 2, x + 0.244)
            if x1 - x0 > 0.03 and not (p.variant and y > h * 0.8 and p.rng.random() < 0.6):
                m.box(x0, y + 0.006, -0.12, x1, min(h, y + 0.068), -0.045 + p.rng.uniform(-0.008, 0.008), BRICK, bevel=0.004, grain="x", skip="z")
            x += 0.25
        y += 0.074
        row += 1
    with m.shade(0.6):
        m.quad(-w / 2, 0, w / 2, h * (0.8 if p.variant else 1.0), -0.056, CONCRETE)
    parts.dark(m, -w / 2, 0, w / 2, h, -0.118)
    if p.thin:
        parts.back_of(m, w, h, -0.13)


@kit.piece("stucco", role="window", w=0.85, h=1.5, weight=0.5, variants=2, sill=1.05, thin=True)
def stucco(m, p):
    """A qamariyya: an arched window of pierced plaster over coloured glass."""
    w, h = p.w, p.h
    rise = w * 0.55
    line = opening(w, h - rise, rise, "pointed", n=18)
    m.recess(line, 0.13, lip=0.0, soft=0.01)
    spandrels(m, w, h, line)
    m.surround_line(line, [(0.07, 0.0), (0.07, 0.02), (0.05, 0.034), (0.02, 0.034), (0.0, 0.02), (0.0, -0.01)], STONE)
    tracery(m, line, w, h, -0.085, 0.03, p.variant)
    m.plate_flat(line, -0.11, (GLASS,))
    if p.thin:
        parts.back_of(m, w, h, -0.144)


def spandrels(m, w, h, line, s=WALL, z=0.0025):
    """The wall made good between an arched hole and the square one cut for it."""
    line = line if area(line) > 0 else line[::-1]
    head = [q for q in line if q[1] > 1e-6]                       # (from the right foot over to the left)
    right = [q for q in head if q[0] >= -1e-6]
    left = [q for q in head if q[0] <= 1e-6]
    a = w * 0.5 + 0.02
    m.plate_flat(clean([(a, right[0][1]), (a, h + 0.02), (0.0, h + 0.02)] + right[::-1]), z, s)
    m.plate_flat(clean([(-a, h + 0.02), (-a, left[-1][1])] + left[::-1] + [(0.0, h + 0.02)]), z, s)


def tracery(m, line, w, h, z, thick, kind):
    """Plaster cut into stars and rings, held in the opening."""
    m.plate_ring(line, 0.05, z, z + thick, PLASTER)
    step = 0.17
    r = step * 0.52
    ny, nx = int(h / (step * 0.87)) + 1, int(w / step) + 1
    inside = inset(line, 0.03)
    for j in range(ny + 1):
        for i in range(-nx, nx + 1):
            x, y = (i + (0.5 if j % 2 else 0.0)) * step, 0.06 + j * step * 0.87
            if not within(inside, x, y):
                continue
            if kind == 0:
                m.tube([(x + r * math.cos(t * math.pi / 6), y + r * math.sin(t * math.pi / 6), z + thick * 0.5) for t in range(12)], 0, PLASTER, flat=(0.011, thick * 0.5), closed=True)
            else:
                pts = [((r if t % 2 == 0 else r * 0.55) * math.cos(t * math.pi / 6), (r if t % 2 == 0 else r * 0.55) * math.sin(t * math.pi / 6)) for t in range(12)]
                m.tube([(x + a, y + b, z + thick * 0.5) for a, b in pts], 0, PLASTER, flat=(0.010, thick * 0.5), closed=True)


def within(poly, x, y):
    odd = False
    for i in range(len(poly)):
        (ax, ay), (bx, by) = poly[i - 1], poly[i]
        if (ay > y) != (by > y) and x < ax + (y - ay) / (by - ay) * (bx - ax):
            odd = not odd
    return odd


# ---- the window one shoots through: 1.0 x 1.7 m, a real hole

@kit.piece("gap_louvre", role="hole", w=1.0, h=1.7, weight=3, deep=0.17, variants=2)
def gap_louvre(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.01)
    m.surround(w, h, parts.ARCHITRAVE, STONE)
    parts.sill(m, w, STONE, out=0.09, over=0.15, brackets=p.variant == 0)
    a, f = w / 2, 0.05
    for box, skip in (((-a, 0, -0.15, -a + f, h, -0.09), "x"), ((a - f, 0, -0.15, a, h, -0.09), "X"), ((-a, h - f, -0.15, a, h, -0.09), "Y")):
        m.box(*box, PAINT, skip=skip)
    parts.leaves(m, w, h, -0.026, "open", PAINT, p.rng, broken=0.12)


@kit.piece("gap_plain", role="hole", w=1.0, h=1.7, weight=2, deep=0.17)
def gap_plain(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.012)
    parts.sill(m, w, CONCRETE, out=0.06, over=0.08, thick=0.07)
    m.box(-w / 2 - 0.2, h, -0.01, w / 2 + 0.2, h + 0.2, 0.014, CONCRETE, bevel=0.01, grain="x")
    a, f = w / 2, 0.045
    for box, skip in (((-a, 0, -0.16, -a + f, h, -0.10), "x"), ((a - f, 0, -0.16, a, h, -0.10), "X"), ((-a, h - f, -0.16, a, h, -0.10), "Y")):
        m.box(*box, WOOD, skip=skip)


# ---- the wooden bays

def mashrabiya(m, w, h, d, p, fronts, pitch=0.052, crown=True, roof=0.16, open_=False, top=0.44, low=0.52):
    """A bay of turned wood: consoles, a floor, panels below, fine lattice at the height of the eyes, a row of wide
    lattice over it, a carved frieze and a sloping roof. Its box stands on y = 0."""
    a = w * 0.5
    post = 0.07
    WALLS = [(-a, 0, 0), (-a, 0, d), (a, 0, d), (a, 0, 0)]

    def round_(y, prof, s=WOOD):
        m.sweep([(x, y, z) for x, _, z in WALLS], prof, s, axis=(0, 1, 0))

    # What holds it up: carved consoles, beams' ends and boards under its floor.
    n = max(2, round(w / 0.85) + 1)
    for k in range(n):
        with m.at(lerp(-a + 0.09, a - 0.09, k / (n - 1)), -0.10, 0):
            m.bracket(d * 0.93, 0.34 + d * 0.32, 0.11, WOOD)
    for k in range(int(w / 0.17)):
        x = -a + 0.02 + k * (w - 0.04) / int(w / 0.17)
        m.box(x + 0.002, -0.10, 0.0, x + (w - 0.04) / int(w / 0.17) - 0.002, -0.072, d - 0.01, WOOD, bevel=0.004, grain="z", skip="z")
    round_(-0.075, [(-0.03, -0.03), (0.0, -0.03), (0.012, -0.02), (0.03, 0.0), (0.045, 0.012), (0.045, 0.05), (0.03, 0.06), (0.018, 0.075), (0.0, 0.085), (-0.03, 0.085)])
    # The dark room behind, with what light there is in it.
    m.pane(-a + 0.05, low * 0.5, a - 0.05, h - 0.1, 0.012, of=(-a, -0.4, a, h), dim=True)
    y_low, y_top = low, h - 0.30 - top
    ys = [(0.02, y_low), (y_low + 0.055, y_top), (y_top + 0.05, h - 0.30)]
    # Corner posts and rails, with a turned bead up each corner.
    for x in (-1, 1):
        m.box(*sorted((x * a, x * (a - post)))[:1], 0, d - post, *sorted((x * a, x * (a - post)))[1:], h - 0.26, d, WOOD, bevel=0.014)
        m.box(*sorted((x * a, x * (a - 0.045)))[:1], 0, 0, *sorted((x * a, x * (a - 0.045)))[1:], h - 0.26, 0.055, WOOD, bevel=0.006, skip="z")
    for y in (y_low, y_top):
        round_(y, [(-0.045, 0.0), (0.004, 0.0), (0.016, 0.012), (0.02, 0.026), (0.014, 0.042), (0.0, 0.052), (-0.045, 0.052)])
    # Faces: (the frame that turns onto it, how wide it is, how many panels).
    faces = [(dict(x=0, z=d), w - 2 * post, fronts), (dict(x=-a, z=d * 0.5 - 0.006, yaw=-90), d - post - 0.055, 1), (dict(x=a, z=d * 0.5 - 0.006, yaw=90), d - post - 0.055, 1)]
    for at, wide, cells in faces:
        with m.at(**at):
            for k in range(cells):
                x0, x1 = -wide / 2 + wide * k / cells, -wide / 2 + wide * (k + 1) / cells
                if k:
                    m.box(x0 - 0.022, 0.02, -0.055, x0 + 0.022, h - 0.30, 0.002, WOOD, bevel=0.008)
                    x0 += 0.022
                if k < cells - 1:
                    x1 -= 0.022
                pw = x1 - x0
                parts.panel(m, x0, ys[0][0], x1, ys[0][1], -0.045, WOOD, rail=0.045, thick=0.035)
                y0, y1 = ys[1]
                for bx in ((x0, y0, x0 + 0.032, y1), (x1 - 0.032, y0, x1, y1), (x0 + 0.032, y0, x1 - 0.032, y0 + 0.032), (x0 + 0.032, y1 - 0.032, x1 - 0.032, y1)):
                    m.box(bx[0], bx[1], -0.05, bx[2], bx[3], -0.012, WOOD, bevel=0.005)
                sash = None
                if open_ and at.get("yaw") is None and k == cells // 2:
                    # A small sash of it pushed out from below.
                    sash = (y0 + (y1 - y0) * 0.28, y0 + (y1 - y0) * 0.78)
                with m.at((x0 + x1) / 2, (y0 + y1) / 2, -0.03):
                    if sash is None:
                        m.lattice(pw - 0.064, y1 - y0 - 0.064, pitch, WOOD, thick=pitch * 0.46, sides=4)
                if sash:
                    lo, hi = sash
                    for q0, q1 in ((y0 + 0.032, lo), (hi, y1 - 0.032)):
                        with m.at((x0 + x1) / 2, (q0 + q1) / 2, -0.03):
                            m.lattice(pw - 0.064, q1 - q0, pitch, WOOD, thick=pitch * 0.46, sides=4)
                    with m.at((x0 + x1) / 2, hi, -0.02, pitch=-24):
                        W2, H2 = pw - 0.075, hi - lo
                        for bx in ((-W2 / 2, -H2, -W2 / 2 + 0.03, 0), (W2 / 2 - 0.03, -H2, W2 / 2, 0), (-W2 / 2 + 0.03, -H2, W2 / 2 - 0.03, -H2 + 0.03), (-W2 / 2 + 0.03, -0.03, W2 / 2 - 0.03, 0)):
                            m.box(bx[0], bx[1], -0.014, bx[2], bx[3], 0.014, WOOD, bevel=0.004)
                        with m.at(0, -H2 / 2, 0):
                            m.lattice(W2 - 0.06, H2 - 0.06, pitch, WOOD, thick=pitch * 0.46, sides=4)
                # The row over it: wider lattice under little arches.
                y0, y1 = ys[2]
                m.box(x0, y0, -0.045, x0 + 0.028, y1, -0.01, WOOD, bevel=0.005)
                m.box(x1 - 0.028, y0, -0.045, x1, y1, -0.01, WOOD, bevel=0.005)
                with m.at((x0 + x1) / 2, (y0 + y1) / 2, -0.032):
                    m.lattice(pw - 0.056, y1 - y0, pitch * 1.75, WOOD, thick=pitch * 0.62, sides=5)
                fret(m, x0 + 0.028, x1 - 0.028, y1, -0.012, 0.012, min(0.16, (y1 - y0) * 0.45))
    # The frieze and its hanging points, the cornice, the roof.
    yf = h - 0.30
    round_(yf, [(-0.05, 0.0), (0.0, 0.0), (0.01, 0.01), (0.01, 0.035), (0.0, 0.045), (0.0, 0.16), (0.012, 0.17), (0.03, 0.20), (0.055, 0.215), (0.09, 0.225), (0.10, 0.24), (0.10, 0.275), (0.085, 0.29), (-0.05, 0.30)])
    for at, wide in ((dict(x=0, z=d), w), (dict(x=-a, z=d * 0.5, yaw=-90), d), (dict(x=a, z=d * 0.5, yaw=90), d)):
        with m.at(**at):
            q = max(2, round(wide / 0.115))
            for k in range(q):
                x = -wide / 2 + wide * (k + 0.5) / q
                m.plate([(x - 0.04, yf + 0.055), (x + 0.04, yf + 0.055), (x + 0.04, yf + 0.10), (x + 0.02, yf + 0.13), (x, yf + 0.15), (x - 0.02, yf + 0.13), (x - 0.04, yf + 0.10)], 0.0, 0.012, WOOD, bevel=0.004, back=False)
    if crown:
        # Pointed boards hanging from the eave.
        for at, wide in ((dict(x=0, z=d + 0.085), w + 0.17), (dict(x=-a - 0.085, z=d * 0.5 + 0.04, yaw=-90), d + 0.08), (dict(x=a + 0.085, z=d * 0.5 + 0.04, yaw=90), d + 0.08)):
            with m.at(**at):
                q = max(2, round(wide / 0.105))
                g = wide / q
                for k in range(q):
                    x = -wide / 2 + g * (k + 0.5)
                    y = h - 0.04
                    m.plate([(x - g * 0.48, y), (x - g * 0.48, y - 0.07), (x - g * 0.3, y - 0.085), (x - g * 0.16, y - 0.115), (x, y - 0.14), (x + g * 0.16, y - 0.115), (x + g * 0.3, y - 0.085), (x + g * 0.48, y - 0.07), (x + g * 0.48, y)], 0.0, 0.014, WOOD, bevel=0.003)
    e = 0.12
    y = h - 0.005
    boards = max(3, round((w + 2 * e) / 0.19))
    for k in range(boards):
        x0, x1 = lerp(-a - e, a + e, k / boards), lerp(-a - e, a + e, (k + 1) / boards)
        t = m.pick.uniform(-0.004, 0.004)
        run = math.hypot(d + e, roof)
        with m.at((x0 + x1) / 2, y + roof + t, 0.0, pitch=math.degrees(math.atan2(roof, d + e))):
            m.box(-(x1 - x0) / 2 + 0.002, -0.012, 0, (x1 - x0) / 2 - 0.002, 0.012, run, WOOD, bevel=0.004, grain="z")
    for x in (-1, 1):
        with m.at(x * (a + 0.02), 0, 0, yaw=-90 if x < 0 else 90):
            s = -1 if x > 0 else 1
            pts = [(0, y), (s * (d + 0.06), y), (s * (d + 0.06), y + 0.012), (0, y + roof - 0.012)]
            m.plate(pts if area(pts) > 0 else pts[::-1], -0.012, 0.012, WOOD)


def fret(m, x0, x1, y, z0, z1, high, s=WOOD):
    """A board cut into a little arch, hung between two posts."""
    w = x1 - x0
    c = (x0 + x1) / 2
    top = [(c + q[0], y - high * 1.0 + q[1]) for q in arch(w * 0.94, 0.0, high * 0.74, "pointed", 14)]
    # (Two halves, so that each is a simple shape.)
    half = [q for q in top if q[0] >= c - 1e-6]
    m.plate(clean([(x1, y - high), (x1, y), (c, y)] + half[::-1]), z0, z1, s, bevel=0.003)
    half = [q for q in top if q[0] <= c + 1e-6]
    m.plate(clean([(c, y), (x0, y), (x0, y - high)] + half[::-1]), z0, z1, s, bevel=0.003)


@kit.piece("mash_s", role="bay", w=1.15, h=2.1, weight=2, cut=False, sill=0.62, states={"": 3, "open": 1}, stretch=(0.92, 1.1), room=0.1)
def mash_s(m, p):
    mashrabiya(m, 1.15, 2.1, 0.46, p, 2, top=0.36, low=0.40, roof=0.12, open_=p.state == "open")


@kit.piece("mash_m", role="bay", w=1.9, h=2.65, weight=3, cut=False, sill=0.32, states={"": 3, "open": 1}, stretch=(0.93, 1.1), room=0.1)
def mash_m(m, p):
    mashrabiya(m, 1.9, 2.65, 0.66, p, 3, open_=p.state == "open")


@kit.piece("mash_l", role="bay", w=2.75, h=2.85, weight=2, cut=False, sill=0.22, stretch=(0.94, 1.12), room=0.1)
def mash_l(m, p):
    mashrabiya(m, 2.75, 2.85, 0.82, p, 4, pitch=0.056, top=0.50, low=0.58, roof=0.2)


@kit.piece("screen", role="window", w=1.15, h=1.7, weight=0.6, sill=0.8, variants=1)
def screen(m, p):
    """A flat lattice in the wall, no bay."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep)
    parts.sill(m, w, STONE, out=0.07, over=0.1)
    m.surround(w, h, [(0.09, 0.0), (0.09, 0.03), (0.075, 0.042), (0.02, 0.042), (0.0, 0.028), (0.0, -0.03)], WOOD)
    m.pane(-w / 2, 0, w / 2, h, -min(p.deep, 0.2) + 0.004, dim=True)
    z = -0.05
    m.box(-0.022, 0, z - 0.03, 0.022, h, z + 0.02, WOOD, bevel=0.006)
    for x in (-1, 1):
        for lo, hi, q in ((0.0, h * 0.68, 0.05), (h * 0.68, h, 0.085)):
            m.box(*((-w / 2, 0.022)[x > 0],), lo, z - 0.02, *((-0.022, w / 2)[x > 0],), lo + 0.045, z + 0.015, WOOD, bevel=0.005, grain="x")
            with m.at(x * (w / 4 + 0.011), (lo + 0.045 + hi) / 2, z):
                m.lattice(w / 2 - 0.022, hi - lo - 0.045, q, WOOD, thick=q * 0.46, sides=4)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


# ---- balconies: y = 0 is their floor

def balcony_door(m, p, w, h, state, over=None):
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep)
    m.surround(w, h, parts.ARCHITRAVE, STONE)
    if over:
        parts.hood(m, w, h + 0.21, STONE, over, high=0.25)
    if state == "shut":
        parts.dark(m, -w / 2, 0, w / 2, h, -min(0.10, p.deep))
    else:
        parts.casement(m, w, h, -p.deep, PAINT, 2, 2, top=0.4, ajar=p.rng.choice((0, 0, 50)))
    parts.leaves(m, w, h, -0.026, state, PAINT, p.rng, mid=0.6, solid=0.2)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


DOORS = {"shut": 3, "half": 2, "open": 2}


@kit.piece("iron_a", role="balcony", w=1.15, h=2.45, weight=3, states=DOORS, sill=0.03, room=0.05)
def iron_a(m, p):
    balcony_door(m, p, p.w, p.h, p.state, "flat")
    with m.at(0, 0.0, 0):
        parts.slab(m, 1.95, 0.78, 0.14, STONE)
        parts.consoles(m, 1.95, 0.72, 0.44, 0.14, STONE, 0.24, 2, y=-0.139)
        parts.railing(m, 1.83, 0.71, 0.98, IRON, "scroll")


@kit.piece("iron_b", role="balcony", w=1.15, h=2.4, weight=2, states=DOORS, sill=0.03, room=0.05)
def iron_b(m, p):
    """Round-bellied bars, a heavier cornice over the door."""
    balcony_door(m, p, p.w, p.h, p.state, "round")
    parts.slab(m, 2.1, 0.70, 0.13, STONE)
    parts.consoles(m, 2.1, 0.62, 0.52, 0.12, STONE, 0.2, 3, y=-0.129)
    parts.railing(m, 1.96, 0.56, 0.96, IRON, "heart", pitch=0.10, belly=0.10)
    if p.rng.random() < 0.6:
        pots(m, 1.7, 0.42, p.rng)


def pots(m, w, z, rng):
    x = -w / 2
    while x < w / 2:
        r = rng.uniform(0.09, 0.14)
        with m.at(x + r, 0.004, z):
            m.lathe([(r * 0.7, 0), (r * 0.98, r * 1.5), (r * 1.08, r * 1.5), (r * 1.08, r * 1.75), (r * 0.9, r * 1.75), (r * 0.88, r * 1.6), (0, r * 1.55)], BRICK, 12)
            for k in range(rng.randint(7, 14)):
                a, up, out = rng.uniform(0, 6.28), rng.uniform(0.12, 0.42), rng.uniform(0.05, 0.20)
                q = (math.cos(a) * out, r * 1.6 + up, math.sin(a) * out)
                m.tube([(0, r * 1.5, 0), (q[0] * 0.4, r * 1.5 + up * 0.7, q[2] * 0.4), q], 0.004, LEAF, 3)
                for j in range(5):
                    t = 0.45 + 0.13 * j
                    c = (q[0] * t, r * 1.5 + up * t * 1.05, q[2] * t)
                    b, s = rng.uniform(0, 6.28), rng.uniform(0.035, 0.07)
                    e, f = (math.cos(b) * s, rng.uniform(-0.3, 0.5) * s, math.sin(b) * s), (-math.sin(b) * s * 0.45, s * 0.2, math.cos(b) * s * 0.45)
                    pts = [c, tuple(c[i] + e[i] * 0.5 + f[i] for i in range(3)), tuple(c[i] + e[i] for i in range(3)), tuple(c[i] + e[i] * 0.5 - f[i] for i in range(3))]
                    m.face(pts, LEAF)
                    m.face(pts[::-1], LEAF)
        x += rng.uniform(0.3, 0.7)


@kit.piece("rendered", role="balcony", w=1.3, h=2.2, weight=2, states={"shut": 2, "open": 1, "wash": 2}, sill=0.03, room=0.05)
def rendered(m, p):
    """The king's time and after: a plain slab, a rendered parapet with a rail, washing out in front."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.01)
    m.surround(w, h, [(0.09, 0.0), (0.09, 0.02), (0.08, 0.026), (0.008, 0.026), (0.0, 0.018), (0.0, -0.01)], PLASTER)
    if p.state == "shut":
        parts.dark(m, -w / 2, 0, w / 2, h, -min(0.10, p.deep))
        parts.leaves(m, w, h, -0.026, "shut", PAINT, p.rng, mid=0.55, solid=0.2)
    else:
        parts.casement(m, w, h, -p.deep, PAINT, 2, 2, top=0.0, ajar=p.rng.choice((0, 55)))
        parts.leaves(m, w, h, -0.026, "open", PAINT, p.rng, mid=0.55, solid=0.2)
    W, D = 2.3, 0.92
    parts.slab(m, W, D, 0.16, CONCRETE, fancy=False)
    a, t = W / 2, 0.09
    H = 0.62
    for box in ((-a, 0, 0, -a + t, H, D), (a - t, 0, 0, a, H, D), (-a + t, 0, D - t, a - t, H, D)):
        m.box(*box, WALL, bevel=0.015, skip="y")
    m.sweep([(-a, H, 0), (-a, H, D), (a, H, D), (a, H, 0)], [(-t - 0.02, 0.0), (-t - 0.02, 0.05), (0.02, 0.05), (0.02, 0.0)], CONCRETE, axis=(0, 1, 0), wrap=True)
    rail = [(-a + t / 2, H + 0.32, 0.0), (-a + t / 2, H + 0.32, D - t / 2), (a - t / 2, H + 0.32, D - t / 2), (a - t / 2, H + 0.32, 0.0)]
    m.tube(rail, 0.018, IRON, 8)
    m.tube([(x, y - 0.15, z) for x, y, z in rail], 0.010, IRON, 6)
    n = 5
    for k in range(n + 1):
        x = lerp(-a + t / 2, a - t / 2, k / n)
        m.tube([(x, H + 0.04, D - t / 2), (x, H + 0.32, D - t / 2)], 0.010, IRON, 6)
    if p.state == "wash":
        for q in (0, 1):
            with m.at(0, H + 0.30, D + 0.05 + 0.14 * q):
                parts.laundry(m, W - 0.1, p.rng, z=0.0)
        for x in (-a + 0.05, a - 0.05):
            m.tube([(x, H + 0.30, D - t / 2), (x, H + 0.32, D + 0.24)], 0.008, IRON, 5)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("closed_in", role="balcony", w=1.3, h=2.1, weight=1, cut=False, sill=0.0, states={"": 1}, variants=2, room=0.05)
def closed_in(m, p):
    """A balcony somebody made a room of: aluminium and glass on its parapet, boards, an air conditioner."""
    W, D, H, T = 2.4, 1.0, 0.85, 2.45
    a = W / 2
    parts.slab(m, W + 0.04, D + 0.02, 0.17, CONCRETE, fancy=False)
    for box, sk in (((-a, 0, 0, -a + 0.1, H, D), "yz"), ((a - 0.1, 0, 0, a, H, D), "yz"), ((-a + 0.1, 0, D - 0.1, a - 0.1, H, D), "yxX")):
        m.box(*box, WALL if p.variant == 0 else BRICK, bevel=0.01, skip=sk)
    z = D - 0.07
    n = 4
    for k in range(n + 1):
        x = lerp(-a + 0.03, a - 0.03, k / n)
        m.box(x - 0.025, H, z - 0.02, x + 0.025, T, z + 0.03, STEEL, bevel=0.004)
    for y in (H, H + (T - H) * 0.68, T - 0.05):
        m.box(-a, y, z - 0.02, a, y + 0.05, z + 0.035, STEEL, bevel=0.004, grain="x")
        for x in (-1, 1):
            m.box(*sorted((x * a, x * (a - 0.05)))[:1], y, 0, *sorted((x * a, x * (a - 0.05)))[1:], y + 0.05, z, STEEL, bevel=0.004, grain="z")
    m.pane(-a + 0.03, H + 0.05, a - 0.03, T - 0.05, z)
    for x in (-1, 1):
        q = [(x * (a - 0.02), H + 0.05, 0), (x * (a - 0.02), H + 0.05, z), (x * (a - 0.02), T - 0.05, z), (x * (a - 0.02), T - 0.05, 0)]
        m.face(q, (GLASS,), n=(x, 0, 0), uv=[(0, 0), (z, 0), (z, T - H), (0, T - H)], size=(z, T - H))
    m.box(-a - 0.05, T, 0, a + 0.05, T + 0.06, D + 0.08, METAL if p.variant else CONCRETE, bevel=0.012, grain="x", skip="z")
    if p.variant:
        with m.at(-a + 0.62, T - 1.55 - 0.62, D - 0.10):
            parts.ac(m, p.rng)


@kit.piece("wooden", role="balcony", w=1.1, h=2.3, weight=0.7, states={"shut": 1, "half": 1}, sill=0.03, room=0.08)
def wooden(m, p):
    """A gallery of wood: turned balusters, posts, a boarded roof."""
    balcony_door(m, p, p.w, p.h, p.state)
    W, D = 2.2, 0.85
    a = W / 2
    for k in range(4):
        with m.at(lerp(-a + 0.1, a - 0.1, k / 3), -0.09, 0):
            m.bracket(D * 0.92, 0.42, 0.09, WOOD)
    n = 13
    for k in range(n):
        x0, x1 = lerp(-a, a, k / n), lerp(-a, a, (k + 1) / n)
        m.box(x0 + 0.002, -0.05, 0, x1 - 0.002, 0.0, D, WOOD, bevel=0.005, grain="z", skip="z")
    m.sweep([(-a, 0, 0), (-a, 0, D), (a, 0, D), (a, 0, 0)], [(0.0, -0.11), (0.018, -0.11), (0.03, -0.09), (0.03, -0.03), (0.016, -0.01), (0.0, 0.0)], WOOD, axis=(0, 1, 0))
    top = 2.34
    line = [(-a + 0.05, 0.03), (-a + 0.05, D - 0.05), (a - 0.05, D - 0.05), (a - 0.05, 0.03)]
    for x, z in line + [(0.0, D - 0.05)]:
        m.box(x - 0.04, 0, z - 0.04 if z > 0.1 else 0.0, x + 0.04, 0.95, z + 0.04, WOOD, bevel=0.01)
        with m.at(x, 0.95, max(z, 0.045)):
            m.lathe([(0.035, 0), (0.042, 0.03), (0.026, 0.07), (0.034, 0.5), (0.034, 0.75), (0.022, 1.1), (0.04, 1.16), (0.04, top - 0.95)], WOOD, 8)
    prof = [(0.018, 0.0), (0.024, 0.03), (0.014, 0.07), (0.025, 0.2), (0.028, 0.28), (0.013, 0.46), (0.02, 0.5), (0.013, 0.54), (0.022, 0.68), (0.022, 0.78)]
    for p0, p1 in zip(line, line[1:]):
        l = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        q = max(1, round(l / 0.12))
        for k in range(1, q):
            with m.at(lerp(p0[0], p1[0], k / q), 0.06, lerp(p0[1], p1[1], k / q)):
                m.lathe(prof, WOOD, 6)
        m.tube([(p0[0], 0.88, p0[1]), (p1[0], 0.88, p1[1])], 0, WOOD, flat=(0.035, 0.022))
        m.tube([(p0[0], 0.06, p0[1]), (p1[0], 0.06, p1[1])], 0, WOOD, flat=(0.025, 0.018))
        m.tube([(p0[0], top - 0.03, p0[1]), (p1[0], top - 0.03, p1[1])], 0, WOOD, flat=(0.04, 0.05))
    for k in range(12):
        x0, x1 = lerp(-a - 0.1, a + 0.1, k / 12), lerp(-a - 0.1, a + 0.1, (k + 1) / 12)
        with m.at((x0 + x1) / 2, top + 0.22 + m.pick.uniform(-0.004, 0.004), 0, pitch=11):
            m.box(-(x1 - x0) / 2 + 0.002, -0.012, 0, (x1 - x0) / 2 - 0.002, 0.012, D + 0.16, WOOD, bevel=0.004, grain="z")


# ---- the ground floor's own windows and its doors

@kit.piece("grille", role="low", w=1.0, h=1.5, weight=3, variants=2, sill=1.15)
def grille(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep)
    m.surround(w, h, [(0.14, 0.0), (0.14, 0.02), (0.125, 0.032), (0.012, 0.032), (0.0, 0.02), (0.0, -0.01)], STONE)
    parts.sill(m, w, STONE, out=0.08, over=0.16)
    parts.casement(m, w, h, -p.deep, PAINT, 2, 1, top=0.0)
    parts.bars(m, w, h, -0.02 if p.variant else -0.005, IRON, pitch=0.11, rails=2 + p.variant, belly=0.0 if p.variant else 0.075, scrolls=bool(p.variant))
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("slit", role="low", w=0.7, h=0.95, weight=1, sill=2.0)
def slit(m, p):
    """High up in a stone wall: a square hole, bars crossed and collared where they meet."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.018)
    parts.dark(m, -w / 2, 0, w / 2, h, -p.deep)
    nx, ny = 4, 5
    for k in range(1, nx):
        x = lerp(-w / 2, w / 2, k / nx)
        m.tube([(x, -0.01, -0.09), (x, h + 0.01, -0.09)], 0.011, IRON, 6)
        for j in range(1, ny):
            with m.at(x, lerp(0, h, j / ny), -0.09):
                m.lathe([(0.0, -0.026), (0.018, -0.02), (0.026, 0.0), (0.018, 0.02), (0.0, 0.026)], IRON, 8)
    for j in range(1, ny):
        y = lerp(0, h, j / ny)
        m.tube([(-w / 2 - 0.01, y, -0.09), (w / 2 + 0.01, y, -0.09)], 0.011, IRON, 6)
    # (A flat arch of three stones and a relieving gap over it.)
    with m.at(0, h, 0):
        for k in range(5):
            x0, x1 = lerp(-0.52, 0.52, k / 5), lerp(-0.52, 0.52, (k + 1) / 5)
            lean = 0.05
            m.plate([(x0 + 0.003, 0.004), (x1 - 0.003, 0.004), (x1 - 0.003 + (k + 1 - 2.5) * lean, 0.30), (x0 + 0.003 + (k - 2.5) * lean, 0.30)], 0, 0.012, STONE if k % 2 else STONE2, bevel=0.005, back=False)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


def flat_arch(m, w, y, high, s=(STONE, STONE2), n=9, z=0.03, joggle=0.035):
    """A lintel of joggled stones in two colours (ablaq), its foot at y."""
    for k in range(n):
        u0, u1 = k / n - 0.5, (k + 1) / n - 0.5
        lo0, lo1, hi0, hi1 = u0 * w, u1 * w, u0 * w * 1.12, u1 * w * 1.12
        j0 = joggle if k > 0 else 0.0
        j1 = joggle if k < n - 1 else 0.0
        pts = [(lo0, y), (lo1, y), (lerp(lo1, hi1, 0.38), y + high * 0.38), (lerp(lo1, hi1, 0.38) + j1, y + high * 0.45), (lerp(lo1, hi1, 0.68) + j1, y + high * 0.68), (lerp(lo1, hi1, 0.68), y + high * 0.75), (hi1, y + high),
               (hi0, y + high), (lerp(lo0, hi0, 0.68), y + high * 0.75), (lerp(lo0, hi0, 0.68) + j0, y + high * 0.68), (lerp(lo0, hi0, 0.38) + j0, y + high * 0.45), (lerp(lo0, hi0, 0.38), y + high * 0.38)]
        m.plate(clean(pts), 0, z + m.pick.uniform(-0.002, 0.002), s[k % 2], bevel=0.004, back=False)


def jambs(m, w, h, wide, s=(STONE, STONE2), z=0.03, course=0.3, foot=0.0):
    """A door's sides built of long and short stones in turn."""
    n = max(2, round(h / course))
    for k in range(n):
        y0, y1 = foot + (h - foot) * k / n, foot + (h - foot) * (k + 1) / n
        out = wide if k % 2 else wide * 0.72
        for x in (-1, 1):
            x0, x1 = sorted((x * w / 2, x * (w / 2 + out)))
            m.box(x0, y0 + 0.002, -0.05, x1, y1 - 0.002, z + m.pick.uniform(-0.002, 0.002), s[k % 2], bevel=0.006, grain="x", skip="z")


def planked(m, w, h, z, s=WOOD, rows=4, cols=5, ring=True):
    """One leaf of an old door: planks, iron bands across them, rows of studs. From x = 0 to w."""
    n = max(2, round(w / 0.16))
    for k in range(n):
        x0, x1 = w * k / n, w * (k + 1) / n
        m.box(x0 + 0.0015, 0.012, z, x1 - 0.0015, h, z + 0.04 + m.pick.uniform(-0.002, 0.002), s, bevel=0.004, skip="z")
    for j in range(rows):
        y = lerp(0.18, h - 0.18, j / (rows - 1))
        m.box(0.01, y - 0.045, z + 0.038, w - 0.01, y + 0.045, z + 0.046, IRON, bevel=0.002, grain="x", skip="z")
        parts.studs(m, 0.06, y - 0.022, w - 0.06, y + 0.022, z + 0.045, cols, 2, 0.013)
    if ring:
        parts.knocker(m, w - 0.12, h * 0.5, z + 0.045)


@kit.piece("door_studded", role="door", w=1.3, h=2.45, weight=2, deep=0.36, floors=(0, 0))
def door_studded(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, STONE, lip=0.0)
    jambs(m, w, h, 0.34, course=0.31)
    flat_arch(m, w + 0.62, h, 0.38)
    m.run(-w / 2 - 0.42, w / 2 + 0.42, h + 0.38, [(0, 0), (0.035, 0.0), (0.05, 0.03), (0.075, 0.045), (0.075, 0.075), (0.0, 0.10)], STONE)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.07, 0.03, STONE2, bevel=0.012, grain="x", skip="yz")
    z = -min(0.24, p.deep - 0.02) - 0.0
    m.box(-w / 2, 0.07, z - 0.02, -w / 2 + 0.07, h, z + 0.07, WOOD, bevel=0.008, skip="x")
    m.box(w / 2 - 0.07, 0.07, z - 0.02, w / 2, h, z + 0.07, WOOD, bevel=0.008, skip="X")
    m.box(-w / 2 + 0.07, h - 0.09, z - 0.02, w / 2 - 0.07, h, z + 0.07, WOOD, bevel=0.008, grain="x", skip="xXY")
    lw = w / 2 - 0.075
    with m.at(-w / 2 + 0.07, 0.07, 0):
        planked(m, lw, h - 0.165, z)
    with m.at(w / 2 - 0.07, 0.07, 0, scale=(-1, 1, 1)):
        planked(m, lw, h - 0.165, z, ring=False)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("door_glazed", role="door", w=1.35, h=2.75, weight=2, deep=0.32, variants=2, floors=(0, 0))
def door_glazed(m, p):
    """An apartment house's street door: iron scrolls over glass, a fanlight, a moulded frame."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, STONE, lip=0.0)
    m.surround(w, h, [(0.24, 0.0), (0.24, 0.035), (0.21, 0.05), (0.19, 0.045), (0.17, 0.03), (0.06, 0.028), (0.045, 0.04), (0.012, 0.04), (0.0, 0.025), (0.0, -0.01)], STONE)
    parts.hood(m, w, h + 0.36, STONE, "flat", out=0.12, over=0.27, brackets=False)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.06, 0.03, STONE2, bevel=0.01, grain="x", skip="yz")
    z = -min(0.22, p.deep - 0.01)
    top = h - 0.62
    m.box(-w / 2, top, z - 0.01, w / 2, top + 0.08, z + 0.07, PAINT, bevel=0.008, grain="x")
    m.pane(-w / 2 + 0.05, top + 0.08, w / 2 - 0.05, h - 0.05, z + 0.01)
    for box in ((-w / 2, 0.06, z - 0.01, -w / 2 + 0.05, h, z + 0.06), (w / 2 - 0.05, 0.06, z - 0.01, w / 2, h, z + 0.06), (-w / 2 + 0.05, h - 0.05, z - 0.01, w / 2 - 0.05, h, z + 0.06)):
        m.box(*box, PAINT, bevel=0.006)
    c = top + 0.08
    for k in range(1, 8):
        a = math.pi * k / 8
        m.tube([(0.10 * math.cos(a), c + 0.10 * math.sin(a), z + 0.04), ((w / 2 - 0.05) * math.cos(a), c + 0.44 * math.sin(a), z + 0.04)], 0.007, IRON, 5)
    m.tube([(0.10 * math.cos(math.pi * t / 8), c + 0.10 * math.sin(math.pi * t / 8), z + 0.04) for t in range(9)], 0.008, IRON, 5)
    for x in (-1, 1):
        x0, x1 = sorted((x * 0.004, x * (w / 2 - 0.05)))
        parts.panel(m, x0, 0.07, x1, 0.72, z, PAINT, rail=0.08, thick=0.045)
        for box in ((x0, 0.72, z, x0 + 0.075, top, z + 0.045), (x1 - 0.075, 0.72, z, x1, top, z + 0.045), (x0 + 0.075, top - 0.08, z, x1 - 0.075, top, z + 0.045)):
            m.box(*box, PAINT, bevel=0.006)
        m.pane(x0 + 0.075, 0.72, x1 - 0.075, top - 0.08, z + 0.012)
        cx, wide = (x0 + x1) / 2, x1 - x0 - 0.15
        with m.at(cx, 0.73, 0):
            parts.bars(m, wide, top - 0.82, z + 0.035, IRON, pitch=0.095, rails=4 if p.variant else 3, scrolls=True)
    parts.knocker(m, 0.05, 1.05, z + 0.045, 0.03, BRASS)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("door_sheet", role="door", w=1.1, h=2.2, weight=1.5, deep=0.2, variants=2, floors=(0, 0))
def door_sheet(m, p):
    """Sheet iron in a frame, painted more than once."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.01)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.05, 0.02, CONCRETE, bevel=0.01, grain="x", skip="yz")
    z = -0.12
    f = 0.045
    for box in ((-w / 2, 0.05, z - 0.01, -w / 2 + f, h, z + 0.05), (w / 2 - f, 0.05, z - 0.01, w / 2, h, z + 0.05), (-w / 2 + f, h - f, z - 0.01, w / 2 - f, h, z + 0.05)):
        m.box(*box, PAINT, bevel=0.004)
    n = 1 if p.variant else 2
    for k in range(n):
        x0, x1 = lerp(-w / 2 + f, w / 2 - f, k / n) + 0.003, lerp(-w / 2 + f, w / 2 - f, (k + 1) / n) - 0.003
        m.box(x0, 0.055, z, x1, h - f - 0.004, z + 0.03, PAINT, bevel=0.004)
        for y0, y1 in ((0.14, 0.95), (1.02, h - f - 0.1)):
            m.box(x0 + 0.07, y0, z + 0.03, x1 - 0.07, y1, z + 0.042, PAINT, bevel=0.008, skip="z")
        if p.variant:
            for q in range(6):
                X = lerp(x0 + 0.12, x1 - 0.12, q / 5)
                m.tube([(X, 1.15, z + 0.052), (X, h - f - 0.2, z + 0.052)], 0.007, IRON, 5)
    m.box(-0.05, 1.0, z + 0.03, 0.0, 1.14, z + 0.05, IRON, bevel=0.004)
    m.tube([(-0.025, 1.09, z + 0.05), (-0.025, 1.09, z + 0.09), (-0.12, 1.09, z + 0.09)], 0.009, IRON, 6)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("way_ablaq", role="real_door", w=1.2, h=2.3, weight=2, deep=0.17)
def way_ablaq(m, p):
    """Round an open door: stones of two colours, a lintel of joggled ones, a moulding over all."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, STONE, lip=0.0, soft=0.02)
    jambs(m, w, h, 0.36, course=0.29)
    flat_arch(m, w + 0.66, h, 0.4)
    y = h + 0.44
    m.sweep([(w / 2 + 0.44, 0.05, 0), (w / 2 + 0.44, y, 0), (-w / 2 - 0.44, y, 0), (-w / 2 - 0.44, 0.05, 0)], [(0.055, 0.0), (0.055, 0.03), (0.04, 0.05), (0.018, 0.05), (0.0, 0.03), (0.0, 0.0)], STONE)


@kit.piece("way_plain", role="real_door", w=1.2, h=2.3, weight=2, deep=0.17)
def way_plain(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.014)
    m.surround(w, h, [(0.2, 0.0), (0.2, 0.03), (0.18, 0.045), (0.05, 0.04), (0.035, 0.05), (0.01, 0.05), (0.0, 0.03), (0.0, -0.02)], STONE)
    parts.hood(m, w, h + 0.32, STONE, "flat", out=0.11, over=0.24, brackets=False)


# ---- shops

@kit.piece("roller", role="shop", w=2.6, h=2.55, weight=3, deep=0.2, variants=2, states={"down": 3, "low": 1}, floors=(0, 0))
def roller(m, p):
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.01)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.06, 0.02, CONCRETE, bevel=0.012, grain="x", skip="yz")
    parts.dark(m, -w / 2, 0, w / 2, h, -p.deep + 0.004)
    with m.at(0, 0.06, 0):
        parts.roller(m, w, h - 0.06, -0.10, PAINT if p.variant else METAL, up=0.0 if p.state == "down" else 0.16)
    board(m, w, h + 0.14, 0.55, p)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


def board(m, w, y, high, p):
    """The board over a shop: a frame, a painted field, a lamp on an arm now and then."""
    a = w / 2 + 0.05
    m.box(-a, y, 0, a, y + high, 0.045, PAINT, bevel=0.006, grain="x", skip="z")
    m.sweep([(a, y, 0.045), (a, y + high, 0.045), (-a, y + high, 0.045), (-a, y, 0.045)], [(0.0, -0.045), (0.012, -0.03), (0.012, 0.016), (0.0, 0.022), (-0.03, 0.022), (-0.045, 0.004), (-0.045, 0.0)], WOOD, closed=True)
    if p.variant:
        for x in (-w * 0.28, w * 0.28):
            m.tube(curve((x, y + high, 0.02), (x, y + high + 0.10, 0.10), (x, y + high + 0.07, 0.30), n=5), 0.009, IRON, 6)
            with m.at(x, y + high + 0.05, 0.31, pitch=24):
                m.lathe([(0.075, -0.07), (0.07, -0.04), (0.03, 0.0), (0.012, 0.03), (0.0, 0.035)], IRON, 12)


@kit.piece("open_shop", role="shop", w=2.6, h=2.6, weight=3, deep=0.3, variants=2, floors=(0, 0))
def open_shop(m, p):
    """Open, its goods to be seen: its doors folded back on both sides, a step, the board over it."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.012)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.10, 0.02, STONE2, bevel=0.012, grain="x", skip="yz")
    m.pane(-w / 2, 0.10, w / 2, h, -min(0.24, p.deep - 0.01), shop=True)
    for x in (-1, 1):
        x0, x1 = sorted((x * w / 2, x * (w / 2 - 0.09)))
        m.box(x0, 0.10, -p.deep + 0.02, x1, h, -0.03, WOOD, bevel=0.008)
        # (Folded leaves against the jamb.)
        x0, x1 = sorted((x * (w / 2 - 0.095), x * (w / 2 - 0.15)))
        m.box(x0, 0.14, -p.deep + 0.05, x1, h - 0.12, -0.04, PAINT, bevel=0.006)
    m.box(-w / 2 + 0.09, h - 0.10, -p.deep + 0.02, w / 2 - 0.09, h, -0.03, WOOD, bevel=0.008, grain="x")
    if p.variant:
        # A counter with sacks and boxes, inside the line of the wall.
        parts.panel(m, -w / 2 + 0.16, 0.10, w / 2 * 0.25, 0.92, -0.12, WOOD, rail=0.07, thick=0.05)
        m.box(-w / 2 + 0.14, 0.92, -0.22, w / 2 * 0.27, 0.96, -0.02, WOOD, bevel=0.006, grain="x")
    board(m, w, h + 0.14, 0.55, p)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("shut_shop", role="shop", w=2.4, h=2.55, weight=2, deep=0.22, floors=(0, 0))
def shut_shop(m, p):
    """Four tall leaves of boards with an iron bar across them: a bazaar shop at prayer time."""
    w, h = p.w, p.h
    m.recess(rect(-w / 2, 0, w / 2, h), p.deep, soft=0.014)
    m.box(-w / 2, 0, -p.deep, w / 2, 0.10, 0.02, STONE2, bevel=0.012, grain="x", skip="yz")
    z = -0.12
    parts.dark(m, -w / 2, 0.1, w / 2, h, z - 0.02)
    for k in range(4):
        x0, x1 = lerp(-w / 2, w / 2, k / 4) + 0.004, lerp(-w / 2, w / 2, (k + 1) / 4) - 0.004
        parts.panel(m, x0, 0.11, x1, 1.0, z, PAINT, rail=0.07, thick=0.045)
        parts.panel(m, x0, 1.0, x1, h - 0.03, z, PAINT, rail=0.07, thick=0.045)
    m.box(-w / 2 + 0.05, 1.13, z + 0.045, w / 2 - 0.05, 1.18, z + 0.057, IRON, bevel=0.003, grain="x")
    m.box(-0.05, 1.10, z + 0.05, 0.05, 1.2, z + 0.085, BRASS, bevel=0.008)
    board(m, w, h + 0.12, 0.5, p)
    if p.thin:
        parts.back_of(m, w, h, -p.deep - 0.004)


@kit.piece("awning", role="loose", w=2.7, h=0.8, weight=1, cut=False, variants=2)
def awning(m, p):
    parts.awning(m, 2.75, 1.05 if p.variant else 1.15, 0.5 if p.variant else 0.32, rng=p.rng, scallop=not p.variant)


@kit.piece("front", role="shopfront", w=3.6, h=2.78, weight=1, deep=0.12, cut=False)
def front(m, p):
    """Before a real shop: posts and a board, the way in left as it is."""
    w, h = p.w, p.h
    for x in (-1, 1):
        x0, x1 = sorted((x * (w / 2 - 0.02), x * (w / 2 + 0.12)))
        m.box(x0, 0, 0, x1, h, 0.07, WOOD, bevel=0.01, skip="z")
        m.box(x0 - 0.015, 0, 0, x1 + 0.015, 0.25, 0.085, WOOD, bevel=0.01, skip="z")
    m.pane(-w / 2, 0.0, w / 2, h, 0.02, shop=True)
    board(m, w + 0.2, h, 0.55, p)


# ---- a house of prayer's: made to the size the city's own record gives (a scale of this one)

@kit.piece("arch_window", role="arch", w=1.0, h=3.035, weight=1, deep=0.34, variants=2, sill=1.4)
def arch_window(m, p):
    """Tall and pointed: an iron grille below, pierced plaster over it, an arch of stones in two colours."""
    w, h = p.w, p.h
    rise = w * 0.62
    line = opening(w, h - rise, rise, "pointed", n=22)
    m.recess(line, p.deep, lip=0.0, soft=0.014)
    spandrels(m, w, h, line)
    m.ring_of_stones(w, h - rise, rise, 0.24, 0.0, 0.03, (STONE, STONE2), 11, "pointed", joggle=0.02)
    n = 7
    for k in range(n):
        y0, y1 = (h - rise) * k / n, (h - rise) * (k + 1) / n
        for x in (-1, 1):
            x0, x1 = sorted((x * w / 2, x * (w / 2 + (0.24 if k % 2 else 0.17))))
            m.box(x0, y0 + 0.002, -0.04, x1, y1 - 0.002, 0.03, (STONE, STONE2)[k % 2], bevel=0.006, grain="x", skip="z")
    parts.sill(m, w, STONE, out=0.09, over=0.28)
    mid = (h - rise) * 0.72
    z = -0.16
    m.box(-w / 2, mid - 0.05, z - 0.06, w / 2, mid + 0.05, z + 0.06, STONE, bevel=0.012, grain="x", skip="xX")
    parts.bars(m, w, mid - 0.05, z, IRON, pitch=0.12, rails=5, scrolls=p.variant == 0)
    upper = [(-w / 2, mid + 0.05), (w / 2, mid + 0.05)] + [q for q in (line if area(line) > 0 else line[::-1]) if q[1] > mid + 0.06]
    m.plate_ring(upper, 0.05, z - 0.02, z + 0.02, PLASTER)
    inside = inset(upper, 0.03)
    step, r = 0.17, 0.085
    for j in range(20):
        for i in range(-6, 7):
            x, y = (i + (0.5 if j % 2 else 0.0)) * step, mid + 0.12 + j * step * 0.87
            if y < h and within(inside, x, y):
                pts = [((r if t % 2 == 0 else r * 0.55) * math.cos(t * math.pi / 6), (r if t % 2 == 0 else r * 0.55) * math.sin(t * math.pi / 6)) for t in range(12)]
                m.tube([(x + a, y + b, z) for a, b in pts], 0, PLASTER, flat=(0.010, 0.016), closed=True)
    m.plate_flat(line, -p.deep + 0.02, (GLASS,))


@kit.piece("mamluk_bay", role="arch", w=2.1, h=7.2, weight=2, deep=0.26, variants=2, of=(1.0, 3.035), down=0.62, settle=0.0015)
def mamluk_bay(m, p):
    """What the fronts on Al-Muizz street are made of: a shallow recess nearly as tall as the wall, banded in two stones,
    a grilled window at its foot, an arched light of pierced plaster over it, rows of stalactites to bring it out again."""
    w, h, d = p.w, p.h, p.deep
    a = w / 2
    m.recess(rect(-a, 0, a, h), d, STONE, lip=0.05, soft=0.016)
    foot, low_w, low_h = 0.50, 1.12, 2.05
    up, up_w, up_h = 3.62, 0.92, 1.86
    head = h - 1.36
    holes = [(-low_w / 2, low_w / 2, foot, foot + low_h), (-up_w / 2, up_w / 2, up, up + up_h)]
    # Its back, course by course, each stone its own.
    n = round(head / 0.335)
    for k in range(n):
        y0, y1 = head * k / n, head * (k + 1) / n
        s = (STONE, STONE2)[k % 2]
        spans = [(-a, a)]
        for x0, x1, h0, h1 in holes:
            if y1 > h0 + 1e-4 and y0 < h1 - 1e-4:
                spans = [(-a, x0), (x1, a)]
        cut = [(h0, h1) for _, _, h0, h1 in holes if y0 < h0 < y1 or y0 < h1 < y1]
        for x0, x1 in spans:
            x = x0
            while x < x1 - 1e-4:
                e = min(x1, x + p.rng.uniform(0.42, 0.75))
                e = x1 if x1 - e < 0.2 else e
                m.quad(x, y0, e, y1, -d + p.rng.uniform(0.0, 0.004), s, size=(e - x, y1 - y0))
                x = e
        for h0, h1 in cut:                       # (a course a window ends in: made good beside its frame)
            for x0, x1, q0, q1 in holes:
                if (q0, q1) == (h0, h1):
                    lo, hi = (y0, h0) if y0 < h0 < y1 else (h1, y1)
                    m.quad(x0, lo, x1, hi, -d + 0.001, s, size=(x1 - x0, hi - lo))
    # The window at a man's height: marble jambs, an iron grille, a flat arch of joggled stones, a relieving slit.
    with m.at(0, foot, -d):
        m.recess(rect(-low_w / 2, 0, low_w / 2, low_h), 0.16, STONE, lip=0.0, soft=0.01)
        jambs(m, low_w, low_h, 0.17, z=0.03)
        with m.at(0, 0.0, 0.0):
            flat_arch(m, low_w, low_h, 0.36, n=9, z=0.035)
        parts.sill(m, low_w, STONE, out=0.08, over=0.2)
        parts.bars(m, low_w, low_h, -0.05, IRON, pitch=0.14, rails=6, scrolls=p.variant == 0)
        m.pane(-low_w / 2, 0, low_w / 2, low_h, -0.155, dim=True)
    # A moulded band between the two lights, with bosses along it.
    m.run(-a + 0.002, a - 0.002, 3.16, [(-0.002, -0.05), (0.03, -0.05), (0.045, -0.03), (0.045, 0.11), (0.03, 0.13), (-0.002, 0.13)], STONE, z=-d)
    for k in range(9):
        with m.at(-a + w * (k + 0.5) / 9, 3.20, -d + 0.045, pitch=90):
            m.lathe([(0.062, 0.0), (0.056, 0.008), (0.03, 0.014), (0.026, 0.022), (0.0, 0.026)], STONE2 if k % 2 else STONE, 8)
    # The arched light: a ring of two stones, stars of plaster, coloured glass a lamp shows at night.
    rise = up_w * 0.6
    line = opening(up_w, up_h - rise, rise, "pointed", n=20)
    with m.at(0, up, -d):
        m.recess(line, 0.15, STONE, lip=0.0, soft=0.012)
        spandrels(m, up_w, up_h, line, STONE, z=0.005)
        m.ring_of_stones(up_w, up_h - rise, rise, 0.19, 0.0, 0.035, (STONE, STONE2), 11, "pointed", joggle=0.018)
        jambs(m, up_w, up_h - rise, 0.16, z=0.03, course=0.21)
        tracery(m, line, up_w, up_h, -0.09, 0.03, p.variant)
        m.plate_flat(line, -0.125, (GLASS,))
    # Stalactites: four rows of little pointed niches, each standing out over the one below, to the wall's own face.
    rows = 4
    high = (h - head) / rows
    m.box(-a, head - 0.05, -d, a, head + 0.01, -d + 0.05, STONE, bevel=0.01, grain="x", skip="xXz")
    for q in range(rows):
        y0, y1 = head + high * q, head + high * (q + 1)
        z0, z1 = -d + 0.03 + (d - 0.03) * q / rows, -d + 0.03 + (d - 0.03) * (q + 1) / rows
        cells = 7 if q % 2 else 8
        g = w / cells
        m.box(-a + 0.001, y1 - 0.035, -d, a - 0.001, y1, z1 - 0.004, STONE, bevel=0.006, grain="x", skip="xXz")
        with m.shade(0.8):
            m.quad(-a, y0, a, y1, z0 - 0.012, STONE)
        for k in range(cells):
            x = -a + g * k
            fret(m, x + 0.002, x + g - 0.002, y1 - 0.03, z1 - 0.05, z1, high * 0.80, STONE if (k + q) % 2 else STONE2)
            if k:
                # The drop that hangs between two of them.
                with m.at(x, y0 + high * 0.17, z1 - 0.028):
                    m.lathe([(0.0, -0.085), (0.012, -0.07), (0.020, -0.045), (0.034, -0.01), (0.036, 0.012), (0.02, 0.03)], STONE, 6)


@kit.piece("portal", role="portal", w=2.1, h=4.734, weight=1, deep=0.6)
def portal(m, p):
    """A mosque's shut door under a trefoil: ablaq stones, stone benches, bronze-studded leaves, a stucco light over it."""
    w, h = p.w, p.h
    rise = w * 0.6
    line = opening(w, h - rise, rise, "pointed", n=30)
    m.recess(line, p.deep, STONE, lip=0.0, soft=0.02)
    spandrels(m, w, h, line, STONE)
    m.ring_of_stones(w, h - rise, rise, 0.36, 0.0, 0.05, (STONE, STONE2), 15, "pointed", joggle=0.03, key=0.05)
    n = 11
    for k in range(n):
        y0, y1 = (h - rise) * k / n, (h - rise) * (k + 1) / n
        for x in (-1, 1):
            x0, x1 = sorted((x * w / 2, x * (w / 2 + (0.42 if k % 2 else 0.30))))
            m.box(x0, y0 + 0.002, -0.05, x1, y1 - 0.002, 0.05, (STONE, STONE2)[k % 2], bevel=0.008, grain="x", skip="z")
    dw, dh = w * 0.72, 2.75
    z = -p.deep + 0.02
    m.box(-w / 2, 0, -p.deep, w / 2, 0.16, 0.03, STONE2, bevel=0.015, grain="x", skip="yz")
    # The wall round the leaves, in courses; the lintel; the leaves.
    for k in range(9):
        y0, y1 = 0.16 + (dh - 0.16) * k / 9, 0.16 + (dh - 0.16) * (k + 1) / 9
        for x in (-1, 1):
            x0, x1 = sorted((x * dw / 2, x * (w / 2 - 0.001)))
            m.box(x0, y0 + 0.002, z, x1, y1 - 0.002, z + 0.16, (STONE, STONE2)[k % 2], bevel=0.006, grain="x", skip="z")
    with m.at(0, 0, z):
        flat_arch(m, w * 0.985 / 1.12, dh, 0.42, n=9, z=0.17)
    parts.dark(m, -dw / 2, 0.16, dw / 2, dh, z + 0.005)
    for x in (-1, 1):
        with m.at(x * dw / 2, 0.17, 0, scale=(-x, 1, 1)):
            lw, lh = dw / 2 - 0.004, dh - 0.18
            m.box(0, 0, z + 0.01, lw, lh, z + 0.06, WOOD, bevel=0.006, skip="z")
            m.sweep([(lw - 0.05, 0.05, z + 0.06), (lw - 0.05, lh - 0.05, z + 0.06), (0.05, lh - 0.05, z + 0.06), (0.05, 0.05, z + 0.06)], [(0.03, 0.0), (0.03, 0.006), (0.0, 0.012), (-0.03, 0.006), (-0.03, 0.0)], BRASS, closed=True)
            cx, cy = lw / 2, lh / 2
            for r, q in ((lw * 0.36, 16), (lw * 0.24, 8), (lw * 0.11, 8)):
                pts = [(cx + (r if t % 2 == 0 else r * 0.78) * math.cos(t * math.pi / q), cy + (r if t % 2 == 0 else r * 0.78) * math.sin(t * math.pi / q)) for t in range(2 * q)]
                m.plate(pts, z + 0.055, z + 0.07 + 0.006 * (0.36 * lw - r) / lw * 10, BRASS, bevel=0.003, back=False)
            for y in (0.32, lh - 0.32):
                m.plate([(cx - 0.17, y), (cx, y - 0.17), (cx + 0.17, y), (cx, y + 0.17)], z + 0.055, z + 0.07, BRASS, bevel=0.003, back=False)
            parts.studs(m, 0.05, 0.05, lw - 0.05, lh - 0.05, z + 0.065, 6, 14, 0.010, BRASS)
            parts.knocker(m, lw - 0.13, lh * 0.5 - 0.05, z + 0.07, 0.055, BRASS)
    y = dh + 0.42
    m.box(-w / 2 + 0.001, y, z, w / 2 - 0.001, y + 0.14, z + 0.2, STONE, bevel=0.02, grain="x", skip="xXz")
    upper = [(-w * 0.3, y + 0.3), (w * 0.3, y + 0.3)] + [(q[0] * 0.6, y + 0.3 + (q[1]) * 0.62) for q in arch(w, 0.62, rise, "pointed", 20)]
    m.plate_flat(line, z + 0.04, STONE2)
    m.plate_ring(upper, 0.06, z + 0.04, z + 0.10, STONE)
    m.plate_flat(inset(upper, 0.05), z + 0.05, (GLASS,))
    inside = inset(upper, 0.05)
    for j in range(14):
        for i in range(-6, 7):
            x, yy = (i + (0.5 if j % 2 else 0.0)) * 0.17, y + 0.38 + j * 0.148
            if within(inside, x, yy):
                m.tube([(x + 0.085 * math.cos(t * math.pi / 6), yy + 0.085 * math.sin(t * math.pi / 6), z + 0.075) for t in range(12)], 0, PLASTER, flat=(0.010, 0.016), closed=True)
    # The two stone benches a portal has, inside its depth.
    for x in (-1, 1):
        x0, x1 = sorted((x * w / 2, x * (dw / 2 + 0.02)))
        m.box(x0, 0.16, z + 0.16, x1, 0.62, -0.04, STONE, bevel=0.02, skip="z")


# ---- what is set along courses and hung on walls

def row(name, step, many=5, **more):
    """A thing set along a course, and `many` of it in a row `step` apart: one instance where there would be five."""
    def keep(make):
        kit.piece(name, role="loose", cut=False, **more)(make)

        def rowed(m, p):
            for k in range(many):
                with m.at((k - (many - 1) / 2.0) * step):
                    make(m, p)
        kit.piece(name + "s", role="loose", cut=False, **more)(rowed)
        return make
    return keep


@row("modillion", 0.44)
def modillion(m, p):
    m.bracket(0.46, 0.24, 0.15, STONE)


@row("dentil", 0.16)
def dentil(m, p):
    m.box(-0.045, -0.085, 0, 0.045, 0, 0.075, STONE, bevel=0.005, skip="zY")


@row("rafter", 0.42)
def rafter(m, p):
    """A roof beam's end under a wooden eave."""
    pts = [(0, 0), (0.62, 0), (0.62, -0.045), (0.58, -0.09), (0.5, -0.105), (0.46, -0.14), (0, -0.14)]
    with m.at(yaw=-90):
        m.plate(pts[::-1], -0.045, 0.045, WOOD, bevel=0.006)


@row("merlon", 0.62)
def merlon(m, p):
    """A stepped merlon, on the coping of a stone house or a mosque."""
    pts = [(-0.27, 0), (0.27, 0), (0.27, 0.16), (0.19, 0.16), (0.19, 0.31), (0.11, 0.31), (0.11, 0.46), (0.045, 0.46), (0.045, 0.60), (-0.045, 0.60), (-0.045, 0.46), (-0.11, 0.46), (-0.11, 0.31), (-0.19, 0.31), (-0.19, 0.16), (-0.27, 0.16)]
    m.plate(pts, -0.22, -0.03, STONE, bevel=0.014)


@row("leaf_merlon", 0.56)
def leaf_merlon(m, p):
    """The fleur-de-lis merlon of the Mamluk mosques."""
    half = [(0.17, 0.0), (0.15, 0.10), (0.09, 0.20), (0.115, 0.26), (0.20, 0.30), (0.235, 0.38), (0.215, 0.45), (0.165, 0.46), (0.15, 0.42), (0.10, 0.43), (0.11, 0.52), (0.085, 0.62), (0.04, 0.72), (0.0, 0.80)]
    m.plate(clean(half + [(-x, y) for x, y in half[-2::-1]]), -0.21, -0.04, STONE, bevel=0.014)


@kit.piece("quoin", role="loose", cut=False, variants=2, settle=0)
def quoin(m, p):
    """Ten courses of corner stones, from the corner along the wall; the other wall's are short where these are long."""
    for k in range(10):
        m.box(-0.022, 0.35 * k + 0.004, -0.02, (0.52 if (k + p.variant) % 2 == 0 else 0.30) + p.rng.uniform(-0.02, 0.02), 0.35 * k + 0.346, 0.024 + p.rng.uniform(-0.003, 0.003), STONE, bevel=0.012, grain="x", skip="z")


@kit.piece("ac", role="loose", cut=False, variants=2)
def ac(m, p):
    parts.ac(m, p.rng)


@kit.piece("dish", role="loose", cut=False, variants=3)
def dish(m, p):
    parts.dish(m, p.rng)


@kit.piece("pipe", role="loose", cut=False, settle=0.006)
def pipe(m, p):
    parts.downpipe(m, 3.6)


@kit.piece("lantern", role="loose", cut=False)
def lantern(m, p):
    parts.lantern(m, IRON, 1.15)


@kit.piece("wash", role="loose", cut=False, variants=3)
def wash(m, p):
    """Two lines of washing on arms under a window."""
    for z in (0.32, 0.5):
        with m.at(0, 0.0, z):
            parts.laundry(m, 1.7, p.rng, z=0.0)
    for x in (-0.86, 0.86):
        m.tube([(x, 0.0, 0.0), (x, 0.0, 0.54)], 0.009, IRON, 5)
        m.tube([(x, -0.22, 0.004), (x, 0.0, 0.4)], 0.007, IRON, 5)


@kit.piece("meter", role="loose", cut=False, variants=2)
def meter(m, p):
    """The electricity company's box and the cables that come to it."""
    m.box(-0.19, 0, 0, 0.19, 0.52, 0.12, METAL, bevel=0.008, skip="z")
    m.box(-0.16, 0.03, 0.12, 0.16, 0.49, 0.126, METAL, bevel=0.003, skip="z")
    m.box(0.11, 0.22, 0.124, 0.135, 0.30, 0.137, IRON, bevel=0.002)
    for k in range(3 + p.variant):
        x = -0.12 + 0.07 * k
        top = 1.5 + 0.35 * k
        m.tube(curve((x, 0.52, 0.05), (x + p.rng.uniform(-0.03, 0.03), 0.9, 0.022), (x + p.rng.uniform(-0.06, 0.06), top, 0.02), n=5), 0.011, CABLE, 5)


@kit.piece("cables", role="loose", cut=False, variants=2, settle=0)
def cables(m, p):
    """Lines strung along a front from hook to hook, 6 m of them."""
    for k in range(4 + p.variant * 2):
        y = -0.045 * k + p.rng.uniform(-0.02, 0.02)
        pts = []
        for j in range(4):
            x0, x1 = -3 + 1.5 * j, -1.5 + 1.5 * j
            dip = p.rng.uniform(0.02, 0.13)
            pts += [(lerp(x0, x1, t / 6), y - dip * 4 * (t / 6) * (1 - t / 6), 0.05 + 0.012 * k * (1 if k % 2 else -1) * 0.4) for t in range(6)]
        pts.append((3.0, y, 0.05))
        m.tube(pts, p.rng.uniform(0.006, 0.011), CABLE, 5)
    for j in range(5):
        x = -3 + 1.5 * j
        m.box(x - 0.012, -0.045 * 5, 0, x + 0.012, 0.03, 0.05, IRON, bevel=0.002)


@kit.piece("rebar", role="loose", cut=False, variants=2, settle=0)
def rebar(m, p):
    """A column that waits for the next storey: its stump and its rusty bars."""
    h = 0.35 + 0.3 * p.variant
    m.box(-0.15, 0, -0.32, 0.15, h, -0.02, CONCRETE, bevel=0.012, skip="y")
    for x in (-0.1, 0.1):
        for z in (-0.27, -0.07):
            b = p.rng.uniform(0.7, 1.15)
            m.tube(curve((x, h - 0.02, z), (x + p.rng.uniform(-0.02, 0.02), h + b * 0.5, z), (x + p.rng.uniform(-0.12, 0.12), h + b, z + p.rng.uniform(-0.12, 0.12)), n=4), 0.008, IRON, 5)


# ---- courses: (out, up)

kit.course("plinth", [(0.0, 0.0), (0.055, 0.0), (0.055, 0.62), (0.045, 0.655), (0.022, 0.675), (0.012, 0.70), (0.0, 0.70)], STONE)
kit.course("skirting", [(0.0, 0.0), (0.028, 0.0), (0.028, 0.78), (0.018, 0.80), (0.0, 0.80)], CONCRETE)
kit.course("string", [(0.0, -0.09), (0.02, -0.09), (0.028, -0.06), (0.055, -0.035), (0.085, -0.025), (0.085, 0.015), (0.07, 0.03), (0.0, 0.05)], STONE)
kit.course("belt", [(0.0, -0.20), (0.03, -0.20), (0.03, -0.055), (0.05, -0.04), (0.08, -0.015), (0.11, -0.005), (0.11, 0.035), (0.095, 0.05), (0.0, 0.075)], STONE)
kit.course("lip", [(0.0, -0.05), (0.045, -0.05), (0.05, -0.044), (0.05, 0.04), (0.042, 0.05), (0.0, 0.055)], PLASTER)
kit.course("cornice", [(0.0, -0.62), (0.025, -0.62), (0.025, -0.40), (0.045, -0.385), (0.05, -0.345), (0.07, -0.33), (0.07, -0.22), (0.10, -0.205), (0.52, -0.20), (0.525, -0.19), (0.525, -0.11), (0.545, -0.10), (0.575, -0.075),
                       (0.61, -0.035), (0.645, -0.02), (0.65, -0.01), (0.65, 0.02), (0.63, 0.03), (0.0, 0.075)], STONE, every=0.44, piece=[("modillions", 5), ("modillion", 1)], out=0.045, down=-0.205)
kit.course("cornice_small", [(0.0, -0.38), (0.02, -0.38), (0.02, -0.24), (0.04, -0.225), (0.045, -0.13), (0.13, -0.12), (0.135, -0.05), (0.16, -0.035), (0.20, -0.01), (0.235, 0.0), (0.24, 0.035), (0.225, 0.045), (0.0, 0.08)], STONE,
           every=0.16, piece=[("dentils", 5), ("dentil", 1)], out=0.044, down=-0.135)
kit.course("eave", [(0.0, -0.16), (0.02, -0.16), (0.02, 0.0), (0.70, -0.025), (0.705, -0.02), (0.705, 0.035), (0.69, 0.045), (0.0, 0.11)], WOOD, every=0.42, piece=[("rafters", 5), ("rafter", 1)], out=0.02, down=-0.002)
kit.course("coping", [(0.0, -0.05), (0.03, -0.05), (0.055, -0.035), (0.06, 0.0), (0.06, 0.035), (0.045, 0.05), (-0.29, 0.065), (-0.31, 0.05), (-0.31, -0.02), (-0.25, -0.03)], STONE, cap=True)
kit.course("coping_plain", [(0.0, -0.03), (0.03, -0.03), (0.035, 0.0), (0.035, 0.035), (0.025, 0.045), (-0.27, 0.05), (-0.28, 0.035), (-0.28, -0.02), (-0.25, -0.03)], CONCRETE, cap=True)
kit.course("crest", [(0.0, -0.05), (0.03, -0.05), (0.055, -0.035), (0.06, 0.0), (0.06, 0.035), (0.045, 0.05), (-0.29, 0.065), (-0.31, 0.05), (-0.31, -0.02), (-0.25, -0.03)], STONE, cap=True, every=0.62, piece=[("merlons", 5), ("merlon", 1)], down=0.055)
kit.course("leaves", [(0.0, -0.05), (0.03, -0.05), (0.055, -0.035), (0.06, 0.0), (0.06, 0.035), (0.045, 0.05), (-0.29, 0.065), (-0.31, 0.05), (-0.31, -0.02), (-0.25, -0.03)], STONE, cap=True, every=0.56, piece=[("leaf_merlons", 5), ("leaf_merlon", 1)], down=0.055)


# ---- the houses

GREENS = [(0.05, 0.10, 0.07), (0.11, 0.17, 0.12), (0.20, 0.26, 0.19), (0.08, 0.16, 0.16)]
BROWNS = [(0.14, 0.07, 0.04), (0.19, 0.12, 0.07), (0.09, 0.05, 0.03)]
GREYS = [(0.21, 0.22, 0.20), (0.15, 0.20, 0.23), (0.30, 0.30, 0.26)]
# Dressed stone and painted stucco under a century's dust: 0.3 is a light one, 0.4 newly painted.
STONES = [(0.285, 0.222, 0.148), (0.33, 0.268, 0.186), (0.245, 0.195, 0.132), (0.36, 0.305, 0.225), (0.30, 0.255, 0.20)]
LIMESTONE = [(0.40, 0.33, 0.225), (0.43, 0.36, 0.255)]

kit.character(
    "old_house", weight=3, when=lambda b: 2 <= b.levels <= 5,
    bay=(2.7, 3.6), columns=[("MW", 3), ("WM", 2), ("M", 1)], floors={1: "MW"}, top="W",
    bay_={"mash_s": 2, "mash_m": 3, "mash_l": 2}, window={"screen": 2, "tall": 2, "plain": 2, "barred": 1, "stucco": 1}, low={"grille": 1, "slit": 3}, door={"door_studded": 1},
    real_door={"way_ablaq": 1}, shop={"shut_shop": 3, "open_shop": 3, "roller": 1}, shops=0.35, lows=0.5,
    courses=[("plinth", 0), ("string", 1), ("cornice_small", "top"), ("coping", "cap")], finish=[("ashlar", 0, 1)],
    paints=GREENS + BROWNS, trims=STONES, extras=[("lantern", 0.5, "door"), ("dish", 0.35, "roof"), ("cables", 0.35, "run"), ("pipe", 0.28, "corner"), ("ac", 0.05, "under"), ("meter", 0.4, "foot"), ("awning", 0.5, "shop")])

kit.character(
    "roshan_house", weight=1, when=lambda b: 3 <= b.levels <= 5,
    bay=(2.9, 3.5), columns=[("M", 2), ("MMW", 1)], top="W", bay_={"mash_m": 2, "mash_l": 3}, window={"screen": 2, "stucco": 1, "plain": 1}, low={"slit": 1}, door={"door_studded": 1}, real_door={"way_ablaq": 1},
    shop={"shut_shop": 2, "open_shop": 3}, shops=0.4, lows=0.6, courses=[("plinth", 0), ("belt", 1), ("eave", "top"), ("crest", "cap")], finish=[("ablaq", 0, 1)],
    paints=BROWNS, trims=STONES, extras=[("lantern", 0.7, "door"), ("cables", 0.2, "run"), ("pipe", 0.28, "corner"), ("awning", 0.4, "shop")])

kit.character(
    "khedivial", weight=3, when=lambda b: b.levels >= 3,
    bay=(2.6, 3.3), columns=[("BW", 3), ("WB", 2), ("W", 1)], floors={1: "W"}, window={"fine_flat": 3, "fine_pointed": 2, "fine_round": 1, "tall": 1}, balcony={"iron_a": 3, "iron_b": 2}, low={"grille": 1}, door={"door_glazed": 3, "door_studded": 1},
    real_door={"way_plain": 2, "way_ablaq": 1}, hole={"gap_louvre": 1}, shop={"roller": 3, "open_shop": 3, "shut_shop": 1}, shops=0.5, lows=0.7,
    courses=[("plinth", 0), ("belt", 1), ("string", "last"), ("cornice", "top"), ("coping", "cap")],
    paints=GREENS + GREYS, trims=STONES, extras=[("quoin", 0.6, "quoins"), ("ac", 0.16, "under"), ("dish", 0.5, "roof"), ("pipe", 0.28, "corner"), ("wash", 0.06, "under"), ("cables", 0.3, "run"), ("meter", 0.4, "foot"), ("awning", 0.6, "shop"), ("lantern", 0.15, "door")])

kit.character(
    "plastered", weight=3, when=lambda b: b.levels >= 2,
    bay=(2.6, 3.4), columns=[("RW", 2), ("W", 2), ("WR", 2)], floors={1: "W"}, window={"plain": 4, "tall": 1, "barred": 1}, balcony={"rendered": 4, "iron_a": 1}, low={"grille": 2}, door={"door_sheet": 2, "door_glazed": 2},
    real_door={"way_plain": 1}, hole={"gap_louvre": 1, "gap_plain": 1}, shop={"roller": 4, "open_shop": 3}, shops=0.5, lows=0.6,
    courses=[("skirting", 0), ("lip", 1), ("lip", "last"), ("cornice_small", "top"), ("coping_plain", "cap")],
    paints=GREENS + BROWNS + GREYS, trims=STONES, extras=[("ac", 0.22, "under"), ("wash", 0.14, "under"), ("dish", 0.7, "roof"), ("pipe", 0.28, "corner"), ("cables", 0.5, "run"), ("meter", 0.6, "foot"), ("awning", 0.6, "shop")])

kit.character(
    "brick_infill", weight=2, when=lambda b: b.levels >= 4 and not b.stone,
    bay=(2.7, 3.3), columns=[("RW", 2), ("W", 2), ("RWW", 1)], floors={1: "W"}, window={"sliding": 3, "small": 1, "plain": 2, "barred": 1, "blocked": 0.4}, balcony={"rendered": 2, "closed_in": 2}, low={"grille": 1}, door={"door_sheet": 1},
    real_door={"way_plain": 1}, hole={"gap_plain": 1}, shop={"roller": 4, "open_shop": 2}, shops=0.6, lows=0.5,
    courses=[("skirting", 0), ("lip", 1)], finish=[("brick", 2, "cap")], frame=0.26,
    paints=GREENS + BROWNS + GREYS, trims=STONES, extras=[("ac", 0.25, "under"), ("wash", 0.2, "under"), ("dish", 0.9, "roof"), ("rebar", 0.8, "columns"), ("pipe", 0.28, "corner"), ("cables", 0.6, "run"), ("meter", 0.6, "foot"), ("awning", 0.4, "shop")])

kit.character(
    "prayer", weight=0, bay=(3.4, 4.4), columns=[("A", 1)], arch={"mamluk_bay": 5, "arch_window": 1}, door={"door_studded": 1}, window={"stucco": 1}, low={"slit": 1}, shops=0, lows=0, real_door={"way_ablaq": 1},
    courses=[("plinth", 0), ("string", 1), ("cornice_small", "top"), ("leaves", "cap")], finish=[("ablaq", 0, "cap")], paints=BROWNS, trims=LIMESTONE, extras=[("lantern", 0.8, "door")])


def pick(b, city):
    """A house of prayer is one whatever the seed says; the rest by weight (None)."""
    return "prayer" if b.kind in ("mosque", "worship") else None


kit.pick = pick
