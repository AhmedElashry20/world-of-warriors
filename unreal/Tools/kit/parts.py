"""What every style's pieces have in common: windows and their leaves, railings, shop shutters, awnings,
consoles, and what people hang on a front. Each draws into a Mesh; the origin is the middle of the
opening's foot unless it says otherwise (see kit/__init__.py for the axes)."""

import math

from .mesh import (BRASS, CABLE, CLOTH, CONCRETE, GLASS, IRON, LEAF, METAL, PAINT, PLASTER, SHOP, STEEL, STONE, WOOD, arch, clean, curve,
                   lerp, opening, scroll)


def dark(m, x0, y0, x1, y1, z):
    """The unlit inside behind something shut."""
    with m.shade(0.1):
        m.quad(x0, y0, x1, y1, z, CABLE, tone=0.2)


def back_of(m, w, h, z, s=PLASTER):
    """The room's side of a thin window's box (rooms begin 14 cm behind the wall)."""
    m.face([(-w * 0.5 - 0.05, -0.05, z), (w * 0.5 + 0.05, -0.05, z), (w * 0.5 + 0.05, h + 0.05, z), (-w * 0.5 - 0.05, h + 0.05, z)], s, n=(0, 0, -1))


def casement(m, w, h, z, s=PAINT, leaves=2, bars=2, top=0.0, frame=0.055, thick=0.05, glass=True, ajar=0.0, broken=0.0):
    """A glazed window: its frame, `leaves` leaves with `bars` bars across each, a fanlight `top` high over them.
    `z`: the frame's back."""
    a = w * 0.5
    f, d = frame, thick
    m.box(-a, 0, z, -a + f, h, z + d, s, skip="xz")
    m.box(a - f, 0, z, a, h, z + d, s, skip="Xz")
    m.box(-a + f, 0, z, a - f, f, z + d, s, grain="x", skip="yz")
    m.box(-a + f, h - f, z, a - f, h, z + d, s, grain="x", skip="Yz")
    y1 = h - f
    if top:
        y1 = h - f - top
        m.box(-a + f, y1 - 0.045, z, a - f, y1, z + d + 0.012, s, grain="x", skip="xXz")
        for k in range(1, leaves):
            x = lerp(-a + f, a - f, k / leaves)
            m.box(x - 0.014, y1, z + 0.008, x + 0.014, h - f, z + d * 0.8, s, bevel=0.003, skip="yYz")
        y1 -= 0.045
    lw = (w - 2 * f) / leaves
    st = 0.052
    for k in range(leaves):
        x0 = -a + f + k * lw
        with m.at(x0 if k * 2 < leaves else x0 + lw, 0, z + d * 0.55, yaw=(ajar if k * 2 < leaves else -ajar) * m.pick.uniform(0.5, 1.2), scale=(1.0 if k * 2 < leaves else -1.0, 1.0, 1.0)):
            lo, hi, b = 0.002, lw - 0.002, 0.03
            m.box(lo, f + 0.002, -b * 0.5, lo + st, y1 - 0.002, b, s, bevel=0.005)
            m.box(hi - st, f + 0.002, -b * 0.5, hi, y1 - 0.002, b, s, bevel=0.005)
            m.box(lo + st, f + 0.002, -b * 0.5, hi - st, f + 0.09, b * 0.9, s, bevel=0.005, grain="x", skip="xX")
            m.box(lo + st, y1 - 0.06, -b * 0.5, hi - st, y1 - 0.002, b * 0.9, s, bevel=0.005, grain="x", skip="xX")
            for j in range(1, bars + 1):
                y = lerp(f + 0.09, y1 - 0.06, j / (bars + 1))
                m.box(lo + st, y - 0.012, -b * 0.3, hi - st, y + 0.012, b * 0.7, s, bevel=0.004, grain="x", skip="xX")
    if glass:
        m.pane(-a + f, f, a - f, h - f, z + d * 0.45)
    if broken:
        dark(m, -a + f, f, a - f, h - f, z + 0.002)


def leaf(m, w, h, s=PAINT, thick=0.036, mid=0.42, broken=0.05, solid=0.0, arch_top=0.0, pitch=0.046):
    """A louvred shutter's leaf hung at x = 0, going to x = w; its middle at z = 0. `mid`: where its middle rail is;
    `solid`: the share of its foot that is a panel."""
    d, st, r = thick * 0.5, min(0.068, w * 0.16), 0.075
    m.box(0, 0, -d, st, h, d, s, bevel=0.005)
    m.box(w - st, 0, -d, w, h, d, s, bevel=0.005)
    y0 = r * 1.4
    m.box(st, 0, -d, w - st, y0, d, s, bevel=0.005, grain="x", skip="xX")
    m.box(st, h - r, -d, w - st, h, d, s, bevel=0.005, grain="x", skip="xX")
    if solid:
        y2 = y0 + (h - y0 - r) * solid
        m.box(st, y2, -d, w - st, y2 + r, d, s, bevel=0.005, grain="x", skip="xX")
        m.box(st, y0, -d * 0.3, w - st, y2, d * 0.3, s, bevel=0.002, skip="xXyY")
        m.box(st + 0.035, y0 + 0.035, -d * 0.75, w - st - 0.035, y2 - 0.035, d * 0.75, s, bevel=0.012)
        y0 = y2 + r
    ym = y0 + (h - r - y0) * mid
    m.box(st, ym - r * 0.45, -d, w - st, ym + r * 0.45, d, s, bevel=0.005, grain="x", skip="xX")
    for lo, hi in ((y0, ym - r * 0.45), (ym + r * 0.45, h - r)):
        m.louvres(st - 0.004, lo, w - st + 0.004, hi, 0, s, pitch=pitch, deep=thick * 1.25, broken=broken)
        # (The rod that tilts them.)
        m.box(w * 0.5 - 0.009, lo + 0.04, d * 1.15, w * 0.5 + 0.009, hi - 0.04, d * 1.15 + 0.012, s, bevel=0.003)
    for y in (h * 0.12, h * 0.86):
        m.box(-0.004, y - 0.016, d, min(0.2, w * 0.45), y + 0.016, d + 0.004, IRON, bevel=0.0015, skip="z")
        m.tube([(0.0, y - 0.035, d * 0.4), (0.0, y + 0.035, d * 0.4)], 0.009, IRON, 6)


def leaves(m, w, h, z, state, s=PAINT, rng=None, broken=0.06, **more):
    """A pair of louvred leaves hung in the wall's face: "shut", "ajar", "open" (folded back on the wall), "half"."""
    rng = rng or m.pick
    lw = w * 0.5 - 0.004
    turn = {"shut": (0.6, -0.4), "ajar": (rng.uniform(12, 30), rng.uniform(2, 24)), "open": (rng.uniform(158, 172), rng.uniform(150, 171)), "half": (rng.uniform(160, 171), 1.0)}[state]
    if state == "half" and rng.random() < 0.5:
        turn = turn[::-1]
    for side, a in ((1, turn[0]), (-1, turn[1])):
        with m.at(-side * (w * 0.5 + (0.012 if a > 90 else 0.0)), 0.006, z + (0.036 if a > 90 else 0.0), scale=(side, 1, 1)):
            with m.at(yaw=-a):
                leaf(m, lw, h - 0.014, s, broken=broken, **more)


def sill(m, w, s=STONE, out=0.09, thick=0.06, over=0.09, brackets=False, z0=0.0):
    """A window's sill, its top at y = 0, sloped to shed the rain."""
    a = w * 0.5 + over
    m.run(-a, a, 0, [(z0, -thick), (out - 0.012, -thick), (out - 0.012, -thick + 0.012), (out, -thick + 0.016), (out, -0.016), (out - 0.008, -0.006), (z0, 0.004)], s)
    if brackets:
        for x in (-a + 0.09, a - 0.09):
            with m.at(x, -thick, 0):
                m.bracket(out * 0.8, 0.13, 0.07, s)


ARCHITRAVE = [(0.135, 0.0), (0.135, 0.028), (0.118, 0.040), (0.100, 0.036), (0.086, 0.026), (0.034, 0.024), (0.026, 0.030), (0.010, 0.030), (0.0, 0.018), (0.0, -0.01)]


def hood(m, w, y, s=STONE, kind="flat", out=0.16, high=0.30, over=0.20, brackets=True):
    """What stands over a fine window: a flat cornice, a pediment ("pointed") or a curved one ("round")."""
    a = w * 0.5 + over
    k = out / 0.16
    prof = [(0.0, 0.0), (0.04 * k, 0.0), (0.045 * k, 0.02), (0.07 * k, 0.035), (0.10 * k, 0.05), (0.13 * k, 0.055), (0.13 * k, 0.085), (0.15 * k, 0.095), (0.16 * k, 0.115), (0.155 * k, 0.125), (0.0, 0.14)]
    m.run(-a + 0.06, a - 0.06, y - 0.12, [(0.0, 0.0), (0.028, 0.0), (0.028, 0.12), (0.0, 0.12)], s)      # the frieze
    m.run(-a, a, y, prof, s)
    if kind == "pointed":
        m.rake([(-a, y + 0.13, 0), (0, y + 0.13 + high, 0), (a, y + 0.13, 0)], [(p[0], p[1] * 0.75) for p in prof], s)
        m.plate_flat([(-a + 0.05, y + 0.13), (a - 0.05, y + 0.13), (0, y + 0.13 + high - 0.02)], 0.02, s)
        with m.at(0, y + 0.13 + high * 0.36, 0.018):
            m.lathe([(0.0, -0.05), (0.05, -0.02), (0.06, 0.0), (0.05, 0.02), (0.0, 0.05)], s, 8)
    elif kind == "round":
        top = arch(2 * a, y + 0.13, high, "flat", 14)[::-1]
        m.rake([(p[0], p[1], 0) for p in top], [(p[0], p[1] * 0.75) for p in prof], s)
        m.plate_flat(clean([(-a + 0.02, y + 0.12), (a - 0.02, y + 0.12)] + [(p[0], p[1] + 0.01) for p in top[::-1][1:-1]]), 0.02, s)
    if brackets:
        for x in (-a + 0.075, a - 0.075):
            with m.at(x, y, 0):
                m.bracket(out * 0.72, 0.26, 0.075, s)


def bars(m, w, h, z, s=IRON, pitch=0.12, y0=0.0, rails=3, r=0.0075, spear=False, belly=0.0, scrolls=False):
    """A window's iron grille: upright round bars through flat rails, let into the reveal."""
    a = w * 0.5
    n = max(2, round(w / pitch))
    ys = [y0 + h * (k + 0.5) / rails if rails > 1 else y0 + h * 0.5 for k in range(rails)]
    ys[0], ys[-1] = y0 + min(0.14, h * 0.12), y0 + h - min(0.14, h * 0.12)
    for y in ys:
        m.tube([(-a - 0.02, y, z), (a + 0.02, y, z)], 0, s, flat=(0.013, 0.005))
    for k in range(1, n):
        x = -a + w * k / n
        if belly:
            path = [(x, y0 + 0.02, z), (x, y0 + h * 0.10, z + belly * 0.75), (x, y0 + h * 0.24, z + belly), (x, y0 + h * 0.42, z + belly * 0.5), (x, y0 + h * 0.6, z + 0.004), (x, y0 + h - 0.02, z)]
            path = curve(*path, n=3)
        else:
            path = [(x, y0 + 0.01, z), (x, y0 + h - 0.01, z)]
        m.tube(path, r, s, 6)
        if spear:
            with m.at(x, y0 + h - 0.01, z):
                m.lathe([(r, 0.0), (0.016, 0.02), (0.013, 0.05), (0.0, 0.1)], s, 6)
    if scrolls and rails > 2:
        for k in range(n):
            x = -a + w * (k + 0.5) / n
            y = (ys[0] + ys[1]) * 0.5
            q = w / n * 0.34
            m.tube([(p[0], p[1], z) for p in scroll(x, y + q, q, 1.2, 270, 1, 14)], 0.004, s, 4)
            m.tube([(p[0], p[1], z) for p in scroll(x, y - q, q, 1.2, 90, 1, 14)], 0.004, s, 4)


def railing(m, w, deep, h=0.98, s=IRON, kind="scroll", pitch=0.115, z0=0.0, foot=0.07, belly=0.0):
    """A balcony's iron railing round its three free sides, its foot at y = 0: posts at the corners, and between the
    rails what `kind` says: "bars", "scroll" (a band of scrolls and rings), "heart", "cross"."""
    a, z1 = w * 0.5, deep
    corner = [(-a, z0), (-a, z1), (a, z1), (a, z0)]

    def side(p, q):
        l = math.hypot(q[0] - p[0], q[1] - p[1])
        return l, ((q[0] - p[0]) / l, (q[1] - p[1]) / l)

    def ring(y, prof):
        m.sweep([(x, y, z) for x, z in corner], prof, s)

    # The handrail (a rounded flat bar), the two lower rails.
    m.tube([(x, h, z) for x, z in corner], 0, s, flat=(0.022, 0.008))
    m.tube([(x, h - 0.012, z) for x, z in corner], 0, s, flat=(0.011, 0.006))
    for y in (foot, h * 0.80):
        m.tube([(x, y, z) for x, z in corner], 0, s, flat=(0.010, 0.006))
    for x, z in corner[1:3]:
        with m.at(x, 0, z):
            m.lathe([(0.017, 0.0), (0.017, 0.05), (0.012, 0.07), (0.012, h * 0.45), (0.018, h * 0.47), (0.018, h * 0.52), (0.012, h * 0.54), (0.012, h), (0.020, h + 0.012), (0.026, h + 0.035), (0.018, h + 0.06), (0.0, h + 0.07)], s, 8)
    for p, q in zip(corner, corner[1:]):
        l, d = side(p, q)
        out = (-d[1], d[0]) if (p[0] < 0 and q[0] < 0) or (p[0] > 0 and q[0] > 0) else (0.0, 1.0)
        if p[0] < 0 and q[0] < 0:
            out = (-1.0, 0.0)
        elif p[0] > 0 and q[0] > 0:
            out = (1.0, 0.0)
        n = max(2, round(l / pitch))
        step = l / n
        yaw = math.degrees(math.atan2(-d[1], d[0]))
        with m.at(p[0], 0, p[1], yaw=yaw):
            for k in range(1, n):
                x = k * step
                if belly:
                    sign = 1.0 if out[1] > 0 or True else -1.0
                    path = curve((x, foot, 0), (x, h * 0.12, sign * belly * 0.8), (x, h * 0.28, sign * belly), (x, h * 0.5, sign * belly * 0.35), (x, h * 0.72, 0), (x, h - 0.01, 0), n=3)
                    m.tube(path, 0.0065, s, 5)
                else:
                    m.tube([(x, foot, 0), (x, h - 0.01, 0)], 0.0065, s, 5)
            lo, hi = foot, h * 0.80
            for k in range(n):
                x = (k + 0.5) * step
                if kind in ("scroll", "heart"):
                    c = (hi + h) * 0.5
                    q = min(step * 0.40, (h - hi) * 0.42)
                    m.tube([(x + q * math.cos(t * math.pi / 5), c + q * math.sin(t * math.pi / 5), 0) for t in range(10)], 0.0045, s, 4, closed=True)
                    if kind == "scroll" and not belly:
                        yy = lerp(lo, hi, 0.5)
                        q = step * 0.36
                        up = scroll(x, yy + q * 1.25, q, 1.15, 270, 1 if k % 2 else -1, 12)
                        dn = scroll(x, yy - q * 1.25, q, 1.15, 90, 1 if k % 2 else -1, 12)
                        m.tube(up, 0.0045, s, 4)
                        m.tube(dn, 0.0045, s, 4)
                        m.tube([(x, yy + 0.25 * q, 0), (x, yy - 0.25 * q, 0)], 0.0045, s, 4)
                elif kind == "cross":
                    m.tube([(k * step, lo, 0.004), ((k + 1) * step, hi, 0.004)], 0.0045, s, 4)


def slab(m, w, deep, thick=0.13, s=STONE, fancy=True):
    """A balcony's floor, its top at y = 0, its edge moulded."""
    a = w * 0.5
    if fancy:
        prof = [(-deep * 0.6, -thick), (-0.05, -thick), (-0.045, -thick + 0.02), (-0.02, -thick + 0.035), (-0.014, -thick + 0.055), (0.0, -thick + 0.062), (0.0, -0.022), (-0.008, -0.006), (-0.018, 0.0), (-deep * 0.6, 0.004)]
    else:
        prof = [(-deep * 0.6, -thick), (-0.03, -thick), (-0.03, -thick + 0.012), (-0.012, -thick + 0.012), (-0.002, -thick), (0.0, -thick + 0.008), (0.0, -0.01), (-0.008, 0.0), (-deep * 0.6, 0.004)]
    m.sweep([(-a, 0, 0), (-a, 0, deep), (a, 0, deep), (a, 0, 0)], prof, s, axis=(0, 1, 0), caps=False)
    k = deep * 0.55
    m.box(-a + 0.02, -thick + 0.001, 0, a - 0.02, 0.003, deep - 0.02, s, bevel=0.0, skip="xXz")


def consoles(m, w, deep, high=0.42, wide=0.13, s=STONE, inside=0.22, n=2, y=0.0):
    for k in range(n):
        x = lerp(-w * 0.5 + inside, w * 0.5 - inside, k / (n - 1))
        with m.at(x, y, 0):
            m.bracket(deep * 0.86, high, wide, s)


def roller(m, w, h, z, s=METAL, up=0.0, box=0.0, rng=None):
    """A roller shutter down over an opening (`up`: how much of it is rolled up), its slats, bottom bar, guides, lock.
    `box`: how high the case it winds into is (over the opening's head)."""
    a = w * 0.5
    y0 = h * up
    pitch = 0.075
    n = max(1, int((h - y0) / pitch))
    prof = []
    for k in range(n + 1):
        y = y0 + k * (h - y0) / n
        prof += [(0.0, y)] if k == n else [(0.0, y), (0.006, y + 0.010), (0.016, y + 0.024), (0.017, y + 0.044), (0.008, y + 0.062)]
    with m.at(0, 0, z):
        m.run(-a + 0.02, a - 0.02, 0, prof, s, caps=False, smooth=60)
        m.box(-a + 0.025, y0 - 0.005, -0.012, a - 0.025, y0 + 0.075, 0.03, s, bevel=0.006, grain="x")
        for x in (-a * 0.55, a * 0.55):
            m.box(x - 0.05, y0 + 0.01, 0.03, x + 0.05, y0 + 0.045, 0.048, IRON, bevel=0.004)
        for x in (-1, 1):
            lo, hi = sorted((x * a, x * (a - 0.06)))
            m.box(lo, 0, -0.03, hi, h, 0.045, STEEL, bevel=0.004)
        if box:
            m.box(-a - 0.03, h - 0.02, -0.03, a + 0.03, h + box, 0.17, s, bevel=0.012, grain="x")
            m.box(-a - 0.05, h + box * 0.35, -0.03, -a - 0.028, h + box * 0.7, 0.19, STEEL, bevel=0.004)


def awning(m, w, deep=1.05, drop=0.55, val=0.22, s=CLOTH, sag=0.05, rng=None, scallop=True):
    """A cloth awning hung at y = 0 on the wall over a shop, its frame and valance; it ends `drop` + `val` lower."""
    rng = rng or m.pick
    a = w * 0.5
    bays = max(2, round(w / 0.95))
    ph = rng.uniform(0, 6)

    def at(u, v):
        x = lerp(-a, a, u)
        rib = abs(math.sin(u * bays * math.pi))
        dip = sag * rib * math.sin(math.pi * v) + 0.012 * math.sin(u * 21 + ph) * v
        return (x, -drop * v - dip, 0.02 + (deep - 0.02) * v)

    m.sheet(bays * 6, 6, at, s, thick=0.006, tone=0.3)
    n = bays * 5

    def fall(u, v):
        x = lerp(-a, a, u)
        cut = (0.55 + 0.45 * abs(math.sin(u * n * 0.5 * math.pi)) ** 0.6) if scallop else 1.0
        return (x, -drop - 0.004 - val * v * cut, deep + 0.006 + 0.02 * v * math.sin(u * 17 + ph) + 0.012 * math.sin(u * bays * math.pi * 2))

    m.sheet(n * 4, 2, fall, s, thick=0.005, tone=0.6)
    m.tube([(-a, -drop, deep), (a, -drop, deep)], 0.014, STEEL, 6)
    m.tube([(-a, -0.01, 0.03), (a, -0.01, 0.03)], 0.016, STEEL, 6)
    for x in (-a + 0.02, a - 0.02):
        m.tube([(x, -drop, deep), (x, -drop - 0.03, 0.02)], 0.011, STEEL, 6)
        m.tube([(x, -0.01, 0.03), (x, -drop, deep)], 0.010, STEEL, 6)
        m.box(x - 0.03, -drop - 0.08, 0.0, x + 0.03, -drop + 0.02, 0.012, STEEL, bevel=0.003)


def ac(m, rng, s=METAL):
    """An air conditioner's outside half on its bracket, the middle of its back at the wall; y = 0 its foot."""
    w, h, d = 0.78, 0.54, 0.29
    z = 0.12
    m.box(-w / 2, 0, z, w / 2, h, z + d, s, bevel=0.014)
    cx, cy, r = -0.10, h * 0.5, 0.215
    m.plate([(cx + (r + 0.02) * math.cos(t * math.pi / 14), cy + (r + 0.02) * math.sin(t * math.pi / 14)) for t in range(28)], z + d - 0.002, z + d + 0.006, s, bevel=0.003, back=False)
    with m.shade(0.25):
        m.plate_flat([(cx + r * math.cos(t * math.pi / 14), cy + r * math.sin(t * math.pi / 14)) for t in range(28)], z + d + 0.0065, CABLE)
    for q in range(1, 8):
        rr = r * q / 7.5
        m.tube([(cx + rr * math.cos(t * math.pi / 9), cy + rr * math.sin(t * math.pi / 9), z + d + 0.018) for t in range(18)], 0.0024, STEEL, 4, closed=True)
    for t in range(6):
        a = t * math.pi / 3
        m.tube([(cx + 0.03 * math.cos(a), cy + 0.03 * math.sin(a), z + d + 0.018), (cx + r * math.cos(a), cy + r * math.sin(a), z + d + 0.012)], 0.003, STEEL, 4)
    for k in range(9):
        m.box(0.17, 0.08 + k * 0.045, z + d, w / 2 - 0.03, 0.092 + k * 0.045, z + d + 0.006, s, bevel=0.002, skip="z", grain="x")
    for x in (-w * 0.36, w * 0.36):
        m.box(x - 0.018, -0.035, 0.0, x + 0.018, -0.002, z + d * 0.9, STEEL, bevel=0.003, grain="z")
        m.box(x - 0.018, -0.30, 0.0, x + 0.018, 0.0, 0.022, STEEL, bevel=0.003)
        m.tube([(x, -0.27, 0.012), (x, -0.03, z + d * 0.78)], 0.009, STEEL, 5)
    # Its pipes, down the wall and in.
    x = w / 2 - 0.06
    m.tube(curve((x, 0.1, z + 0.1), (x + 0.10, 0.06, z), (x + 0.13, -0.05, 0.04), (x + 0.12, -0.35, 0.022), (x + 0.12, -0.75, 0.02), n=5), 0.013, CABLE, 6)
    m.tube(curve((x, 0.05, z + 0.1), (x + 0.07, 0.0, z), (x + 0.09, -0.1, 0.035), (x + 0.085, -0.75, 0.018), n=5), 0.009, METAL, 6)


def dish(m, rng):
    """A satellite dish on its post, standing on y = 0 (a parapet's coping), facing out and up."""
    m.tube([(0, 0.0, 0), (0, 0.52, 0)], 0.018, STEEL, 8)
    m.box(-0.07, 0, -0.07, 0.07, 0.012, 0.07, STEEL, bevel=0.002)
    R = rng.uniform(0.34, 0.46)
    with m.at(0, 0.56, 0.06, yaw=rng.uniform(-30, 30), pitch=-rng.uniform(32, 46)):
        rings = [(0.0, 0.0), (0.35, 0.018), (0.7, 0.068), (0.94, 0.122), (1.0, 0.138), (1.01, 0.13)]
        with m.at(pitch=90):
            m.lathe([(R * a, b * R / 0.4) for a, b in rings][::-1], METAL, 20, smooth=80)
            m.lathe([(R * a * 0.995, b * R / 0.4 - 0.004) for a, b in rings], METAL, 20, smooth=80)
        m.tube([(0, -R * 0.96, 0.10), (0, -R * 0.35, R * 1.15)], 0.009, STEEL, 5)
        m.box(-0.03, -R * 0.40, R * 1.10, 0.03, -R * 0.26, R * 1.24, CABLE, bevel=0.01)


def downpipe(m, h, s=IRON, r=0.045):
    """A rain pipe down the wall with its collars, y = 0 its foot."""
    z = r + 0.03
    m.tube([(0, 0.12, z), (0, h, z)], r, s, 10)
    m.tube(curve((0, 0.14, z), (0, 0.05, z + 0.01), (0, 0.0, z + 0.07), n=4), r, s, 10)
    k = 0.35
    while k < h:
        with m.at(0, k, z):
            m.lathe([(r, -0.05), (r + 0.012, -0.045), (r + 0.012, 0.03), (r + 0.004, 0.04), (r, 0.045)], s, 10)
        m.box(-0.012, k - 0.02, 0, 0.012, k + 0.02, z, s, bevel=0.002)
        k += 1.5


def laundry(m, w, rng, y=0.0, z=0.3):
    """Washing on a line `w` long at y = 0: shirts, sheets, towels, each its own cloth."""
    a = w * 0.5
    dip = lambda x: -0.05 * (1 - (x / a) ** 2)      # noqa: E731
    m.tube([(lerp(-a, a, k / 10), y + dip(lerp(-a, a, k / 10)), z) for k in range(11)], 0.0025, CABLE, 4)
    x = -a + 0.1
    while x < a - 0.3:
        cw = rng.uniform(0.28, 0.62)
        ch = rng.uniform(0.4, 0.85)
        if x + cw > a - 0.05:
            break
        ph, tone = rng.uniform(0, 6), rng.random()

        def at(u, v, x=x, cw=cw, ch=ch, ph=ph):
            X = x + cw * u
            pinch = 0.03 * math.sin(math.pi * u) * v
            return (X + pinch * math.sin(ph), y + dip(X) - ch * v - 0.02 * math.sin(math.pi * u) * (1 - v), z + 0.05 * v * math.sin(u * 9 + ph) + 0.03 * v * v)
        m.sheet(9, 6, at, CLOTH, thick=0.004, tone=tone)
        for u in (0.06, 0.94):
            X = x + cw * u
            m.box(X - 0.006, y + dip(X) - 0.03, z - 0.008, X + 0.006, y + dip(X) + 0.03, z + 0.008, WOOD, bevel=0.002)
        x += cw + rng.uniform(0.03, 0.3)


def panel(m, x0, y0, x1, y1, z, s, rail=0.05, thick=0.03, raise_=0.6):
    """A framed panel of joinery: a frame round it, its middle raised and bevelled."""
    d = thick
    m.box(x0, y0, z, x0 + rail, y1, z + d, s, bevel=0.005, skip="z")
    m.box(x1 - rail, y0, z, x1, y1, z + d, s, bevel=0.005, skip="z")
    m.box(x0 + rail, y0, z, x1 - rail, y0 + rail, z + d, s, bevel=0.005, grain="x", skip="xXz")
    m.box(x0 + rail, y1 - rail, z, x1 - rail, y1, z + d, s, bevel=0.005, grain="x", skip="xXz")
    m.quad(x0 + rail, y0 + rail, x1 - rail, y1 - rail, z + d * 0.25, s)
    g = min(0.03, (x1 - x0 - 2 * rail) * 0.15, (y1 - y0 - 2 * rail) * 0.15)
    if x1 - x0 - 2 * rail - 2 * g > 0.03 and y1 - y0 - 2 * rail - 2 * g > 0.03:
        m.box(x0 + rail + g, y0 + rail + g, z, x1 - rail - g, y1 - rail - g, z + d * lerp(0.4, 1.0, raise_), s, bevel=min(0.012, d * 0.5), skip="z")


def studs(m, x0, y0, x1, y1, z, nx, ny, r=0.011, s=IRON):
    for i in range(nx):
        for j in range(ny):
            with m.at(lerp(x0, x1, i / max(1, nx - 1)), lerp(y0, y1, j / max(1, ny - 1)), z, pitch=90):
                m.lathe([(r, 0.0), (r * 0.9, r * 0.45), (r * 0.5, r * 0.8), (0.0, r * 0.95)], s, 6)


def knocker(m, x, y, z, r=0.05, s=IRON):
    with m.at(x, y, z, pitch=90):
        m.lathe([(r * 0.8, 0.0), (r * 0.75, 0.006), (r * 0.35, 0.012), (r * 0.22, 0.028), (0.0, 0.032)], s, 10)
    m.tube([(x + r * math.sin(t * math.pi / 8), y - r * 0.9 - r * math.cos(t * math.pi / 8) * 1.0, z + 0.022) for t in range(16)], 0.006, s, 6, closed=True)


def lantern(m, s=IRON, scale=1.0):
    """A wall lantern on its arm, y = 0 at the arm."""
    with m.at(scale=scale):
        m.box(-0.045, -0.16, 0, 0.045, 0.10, 0.014, s, bevel=0.004)
        m.tube(curve((0, -0.12, 0.012), (0, -0.05, 0.14), (0, 0.06, 0.26), (0, 0.09, 0.36), n=5), 0.010, s, 6)
        m.tube([(0.0, p[1], p[0]) for p in scroll(0.15, -0.02, 0.055, 1.2, 180, 1, 14)], 0.005, s, 4)
        with m.at(0, -0.33, 0.36):
            m.lathe([(0.0, -0.05), (0.03, -0.03), (0.062, 0.0), (0.07, 0.012)], s, 6)
            for k in range(6):
                a = k * math.pi / 3
                m.tube([(0.065 * math.cos(a), 0.01, 0.065 * math.sin(a)), (0.10 * math.cos(a), 0.25, 0.10 * math.sin(a))], 0.0055, s, 4)
                b = a + math.pi / 3
                m.face([(0.063 * math.cos(a), 0.01, 0.063 * math.sin(a)), (0.063 * math.cos(b), 0.01, 0.063 * math.sin(b)), (0.098 * math.cos(b), 0.25, 0.098 * math.sin(b)), (0.098 * math.cos(a), 0.25, 0.098 * math.sin(a))],
                       (GLASS,), n=(math.cos(a + 0.52), 0, math.sin(a + 0.52)), size=(0.0, 0.0))
            m.lathe([(0.118, 0.245), (0.12, 0.26), (0.07, 0.33), (0.03, 0.36), (0.03, 0.38), (0.012, 0.40), (0.012, 0.43), (0.0, 0.44)], s, 6)
