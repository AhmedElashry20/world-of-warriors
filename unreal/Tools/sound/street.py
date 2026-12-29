"""The street's work and its rest: smiths, coffee mortars, tea glasses, backgammon, carts, shutters, tailors,
barbers. Each from what is struck, rubbed or rolled (dsp.py), many takes of each, no two alike."""

import numpy as np

from book import loop, once
from dsp import (SR, add, among, band, bubble, bubbles, click, curve, ease, high, low, resonances, secs, seamless, shape, split, stick_slip,
                 struck, sweep, times)


# ---------------------------------------------------------------- The smiths

def sheet(r, f0, count, ring, bright):
    """A thin dished sheet's modes: crowded, stretched upward, the low ones ringing the longest."""
    out = []
    for k in range(count):
        hz = f0 * (1.0 + 0.62 * k + 0.055 * k * k) * r.uniform(0.97, 1.03)
        out.append((hz, ring / (1.0 + 0.16 * k), r.uniform(0.35, 1.0) * np.exp(-k / bright)))
    return out


@once(12, sr=32000)
def copper(r, take):
    """A coppersmith raising a tray on his stake: runs of quick even blows, the piece turned a little after
    each, now and then a second smith's hammer under his."""
    n = secs(r.uniform(3.2, 6.0))
    out = np.zeros(n)
    for smith in range(2 if take % 3 == 2 else 1):
        f0 = r.uniform(330, 760) * (0.72 if smith else 1.0)
        modes = split(sheet(r, f0, 26, r.uniform(0.22, 0.42), 11.0), r, 0.006)
        stake = [(r.uniform(2900, 3500), 0.22, 0.5), (r.uniform(5200, 6100), 0.14, 0.35)]
        rate = r.uniform(3.3, 5.2)
        t = 0.06 + smith * 0.13
        while t < n / SR - 0.5:
            # A run of blows, the last ones lighter, then the piece is looked at.
            run = int(r.integers(5, 14))
            for k in range(run):
                if t > n / SR - 0.45:
                    break
                hard = (1.0 if k % 4 == 0 else 0.74) * r.uniform(0.82, 1.1) * (0.6 if k > run - 3 else 1.0)
                where = r.uniform(0, 6.28)
                here = [(hz * r.uniform(0.998, 1.002), ring, a * (0.45 + 0.55 * abs(np.cos(where + i * 1.7)))) for i, (hz, ring, a) in enumerate(modes)]
                blow = struck(here + stake, secs(0.5), 0.00009 + 0.00006 * r.random(), r)
                add(blow, 0, click(r, 0.002, 1800, 9000), 0.5)
                add(out, secs(t), blow, hard * (0.5 if smith else 1.0))
                t += (1.0 / rate) * r.normal(1.0, 0.035)
            t += r.uniform(0.35, 1.1)
    return among(out, 0.16, 0.5, r, 6000, extra=0.3)


@once(6)
def anvil(r, take):
    """Iron on an anvil, three streets away: one, two and a rebound."""
    n = secs(r.uniform(3.5, 5.0))
    out = np.zeros(n)
    ring = [(r.uniform(820, 900), 0.9, 0.5), (r.uniform(1960, 2200), 1.1, 1.0), (r.uniform(3550, 3900), 0.8, 0.7), (5400, 0.5, 0.4), (7300, 0.3, 0.2)]
    t = 0.05
    while t < n / SR - 1.0:
        add(out, secs(t), struck(ring, secs(1.2), 0.00012, r), r.uniform(0.8, 1.0))
        if r.random() < 0.6:
            add(out, secs(t + 0.17), struck(ring, secs(0.8), 0.00007, r), 0.22)
        t += r.choice([0.55, 0.6, 1.1]) * r.normal(1, 0.03)
    return among(out, 0.4, 0.9, r, 4500, extra=0.5)


@once(7, db=-17.0)
def mortar(r, take):
    """The brass coffee mortar of a Najdi guest room: beans broken with dull blows at the bottom, and the
    pestle let ring on its rim between them, as a man calls his neighbours to the coffee."""
    bell = split([(r.uniform(1080, 1240), 1.3, 1.0), (r.uniform(2380, 2600), 1.0, 0.75), (r.uniform(3850, 4200), 0.75, 0.5), (r.uniform(5600, 6100), 0.45, 0.3),
                  (r.uniform(7900, 8600), 0.3, 0.15)], r, 0.003)
    beat = r.uniform(0.155, 0.19)
    patterns = ["B.r.B.rrB.r.B...", "B.rrB.r.B.rrBrr.", "BrrBrrB.BrrBrrB.", "B...r.r.B...rrr.", "B.r.rrB.B.r.rrB."]
    p = patterns[int(r.integers(len(patterns)))] + patterns[int(r.integers(len(patterns)))]
    out = np.zeros(secs(beat * len(p) + 1.4))
    for k, c in enumerate(p):
        t = 0.05 + k * beat + r.normal(0, 0.006)
        if c == "B":
            blow = struck([(150, 0.09, 1.0), (330, 0.07, 0.6)] + [(hz, 0.12, a * 0.35) for hz, _, a in bell], secs(0.4), 0.0011, r)
            crunch = band(r.standard_normal(secs(0.07)) * np.exp(-times(secs(0.07)) / 0.016) * (r.random(secs(0.07)) < 0.25), 900, 6000)
            add(out, secs(t), blow, r.uniform(0.8, 1.0))
            add(out, secs(t + 0.004), crunch, 0.8)
        elif c == "r":
            add(out, secs(t), struck([(hz, ring, a * r.uniform(0.6, 1.0)) for hz, ring, a in bell], secs(1.3), 0.00016, r), r.uniform(0.35, 0.55))
    return among(out, 0.12, 0.45, r, 6000)


@once(5, db=-18.0)
def pestle(r, take):
    """A wooden mortar in Khartoum: coffee and ginger pounded, three and three."""
    beat = r.uniform(0.17, 0.21)
    p = ["X.xX.xX.xX.x", "XxxX..XxxX..", "X..XxxX..Xxx"][take % 3] * 2
    out = np.zeros(secs(beat * len(p) + 0.6))
    body = [(r.uniform(105, 130), 0.10, 1.0), (r.uniform(235, 270), 0.08, 0.7), (510, 0.05, 0.4), (880, 0.03, 0.25), (1500, 0.02, 0.12)]
    for k, c in enumerate(p):
        if c == ".":
            continue
        t = 0.04 + k * beat + r.normal(0, 0.008)
        hard = 1.0 if c == "X" else 0.5
        add(out, secs(t), struck([(hz * r.uniform(0.98, 1.02), q, a) for hz, q, a in body], secs(0.25), 0.0012, r), hard)
        add(out, secs(t), click(r, 0.012, 700, 4000) * 0.35, hard)
    return among(out, 0.15, 0.4, r)


# ---------------------------------------------------------------- The cafe

def glass(r, f0, full=0.5):
    """A small tea glass, `full` of tea: its bell modes, lower the more there is in it."""
    f0 *= 1.0 - 0.22 * full
    ring = 0.28 * (1.0 - 0.55 * full)
    return split([(f0, ring, 1.0), (f0 * 2.32, ring * 0.7, 0.8), (f0 * 3.95, ring * 0.45, 0.45), (f0 * 5.6, ring * 0.3, 0.2)], r, 0.006)


@once(14, sr=32000)
def tea(r, take):
    """Sugar stirred in a little glass, a glass set back on its saucer, tea poured from high up."""
    kind = ("stir", "stir", "set", "pour", "stir", "tray", "set")[take % 7]
    f0 = r.uniform(2100, 3100)
    if kind == "stir":
        turns = int(r.integers(6, 15))
        rate = r.uniform(4.8, 7.2)
        out = np.zeros(secs(turns / rate + 1.2))
        g = glass(r, f0, r.uniform(0.4, 0.7))
        t = 0.03
        for k in range(turns):
            for side in (0.0, 0.42):
                here = [(hz * r.uniform(0.997, 1.003), q, a * r.uniform(0.5, 1.0)) for hz, q, a in g]
                add(out, secs(t + side / rate), struck(here, secs(0.3), 0.00007, r), r.uniform(0.25, 1.0) * (0.55 if side else 1.0))
            t += 1.0 / rate * r.normal(1.0, 0.07)
        if r.random() < 0.7:   # (The spoon tapped off on the rim, and laid down.)
            for k, a in ((0.10, 1.0), (0.24, 0.8)):
                add(out, secs(t + k), struck(glass(r, f0 * 1.1, 0.4), secs(0.4), 0.00005, r), a)
            add(out, secs(t + 0.62), struck([(3300, 0.12, 1.0), (5200, 0.1, 0.7), (7900, 0.06, 0.4)], secs(0.2), 0.00008, r), 0.5)
        return among(out, 0.10, 0.35, r, 8000)
    if kind == "set":
        out = np.zeros(secs(0.9))
        china = [(r.uniform(1500, 1900), 0.10, 1.0), (r.uniform(3100, 3700), 0.08, 0.7), (r.uniform(5200, 6000), 0.05, 0.4)]
        t = 0.02
        for k in range(int(r.integers(1, 4))):
            add(out, secs(t), struck(china + [(hz, q * 0.6, a * 0.6) for hz, q, a in glass(r, f0, 0.8)], secs(0.3), 0.00012, r), 1.0 / (1 + 1.6 * k))
            add(out, secs(t), struck([(190, 0.05, 1.0), (420, 0.04, 0.5)], secs(0.1), 0.001, r), 0.35 / (1 + k))
            t += r.uniform(0.035, 0.09)
        return among(out, 0.10, 0.35, r, 8000)
    if kind == "tray":
        out = np.zeros(secs(1.4))
        for k in range(int(r.integers(5, 11))):
            add(out, secs(r.uniform(0.02, 0.9)), struck(glass(r, f0 * r.uniform(0.85, 1.25), r.uniform(0, 0.6)), secs(0.4), 0.00008, r), r.uniform(0.15, 0.8))
        add(out, secs(1.0), struck(sheet(r, 520, 16, 0.35, 7.0), secs(0.4), 0.0003, r), 0.7)
        return among(out, 0.10, 0.35, r, 8000)
    # Poured from high: thin and splashing, its note rising as the glass fills.
    n = secs(r.uniform(1.6, 2.6))
    fill = np.linspace(0, 1, n)
    x = bubbles(n, 900, 0.0006, 0.0032, r, 1.6, ease(n, 0.12, 0.25), loop=False)
    hiss = band(r.standard_normal(n), 1500, 7500) * 0.02 * ease(n, 0.1, 0.2)
    tone = band(r.standard_normal(n), 300, 6000)
    # (The air left in the glass sings: from about 900 Hz to 2600.)
    ph = sweep(900 + 1700 * fill ** 1.6)
    carry = low(tone * np.cos(ph), 130) * np.cos(ph) + low(tone * np.sin(ph), 130) * np.sin(ph)
    x = x / (x.std() + 1e-9) + hiss / 0.02 * 0.25 + carry / (carry.std() + 1e-9) * 0.55 * ease(n, 0.2, 0.2)
    return among(np.concatenate([x, np.zeros(secs(0.3))]), 0.08, 0.3, r, 8000)


@once(12, db=-19.5)
def backgammon(r, take):
    """Dice across the board and the pieces slapped home."""
    out = np.zeros(secs(3.4))
    board = [(r.uniform(330, 420), 0.07, 1.0), (r.uniform(680, 820), 0.055, 0.8), (r.uniform(1250, 1500), 0.04, 0.6), (2300, 0.025, 0.35), (3700, 0.015, 0.2)]
    t = 0.03
    for die in range(2):
        at, gap, v = t + die * r.uniform(0.01, 0.06), r.uniform(0.07, 0.12), 1.0
        while gap > 0.012 and v > 0.05:
            add(out, secs(at), struck([(hz * r.uniform(0.97, 1.03), q, a) for hz, q, a in board] + [(r.uniform(4200, 6500), 0.012, 0.9)], secs(0.12), 0.00012, r), v * 0.6)
            at += gap * r.uniform(0.8, 1.2)
            gap *= r.uniform(0.62, 0.82)
            v *= r.uniform(0.6, 0.85)
    t = at + r.uniform(0.35, 0.8)
    for k in range(int(r.integers(1, 5))):
        if t > 2.9:
            break
        if r.random() < 0.5:   # (Slid along the wood first.)
            m = secs(r.uniform(0.08, 0.16))
            add(out, secs(t) - m, band(r.standard_normal(m), 900, 4200) * ease(m, 0.03, 0.02), 0.06)
        add(out, secs(t), struck([(hz * r.uniform(0.96, 1.04), q * 1.2, a) for hz, q, a in board] + [(r.uniform(2600, 3300), 0.02, 0.8)], secs(0.15), 0.00016, r), r.uniform(0.7, 1.15))
        add(out, secs(t + r.uniform(0.012, 0.03)), struck([(1700, 0.02, 1), (3100, 0.012, 0.7)], secs(0.05), 0.00012, r), 0.35)
        t += r.choice([0.16, 0.28, 0.45]) * r.uniform(0.9, 1.15)
    return among(out[:secs(min(t + 0.35, 3.4))], 0.10, 0.35, r, 7000)


@loop(2, 11, db=-26.0)
def burner(r, n, take):
    """A gas ring under the kettles: a soft roar, and the water just off the boil ticking."""
    roar = band(r.standard_normal(n), 160, 900, 1, True) + 0.5 * band(r.standard_normal(n), 900, 5200, 1, True)
    from dsp import drift
    roar *= 0.9 + 0.1 * drift(n, 9.0, r)
    simmer = bubbles(n, 55 if take else 90, 0.0012, 0.006, r, 1.5)
    lid = np.zeros(n)
    t = 0.0
    while t < n / SR:
        if r.random() < 0.5:
            for k in range(int(r.integers(2, 6))):
                add(lid, secs(t + k * 0.055), struck([(1800, 0.08, 1), (2900, 0.06, 0.8), (4700, 0.04, 0.5)], secs(0.12), 0.0002, r), r.uniform(0.2, 0.6), True)
        t += r.uniform(1.2, 3.4)
    return roar / roar.std() + simmer / simmer.std() * 0.55 + lid * 0.8


# ---------------------------------------------------------------- What rolls and shuts

def cart(r, n, speed, load=1.0):
    """Two iron-shod wheels over laid stones: each joint knocks the wheel, the wheel the box, the box what
    lies in it."""
    out = np.zeros(n)
    wood = [(r.uniform(85, 105), 0.12, 1.0), (r.uniform(150, 190), 0.10, 0.9), (r.uniform(270, 330), 0.07, 0.6), (460, 0.05, 0.4), (740, 0.03, 0.25)]
    iron = [(r.uniform(900, 1100), 0.06, 0.8), (r.uniform(1700, 2100), 0.05, 0.7), (2900, 0.04, 0.5), (4300, 0.025, 0.3)]
    for wheel in range(2):
        s = r.uniform(0, 0.1)
        stones = r.uniform(0.1, 0.15)
        k = 0
        while True:
            t = s / speed
            if t >= n / SR - 0.2:
                break
            hard = r.gamma(0.8, 0.8)   # (Most joints are nothing, a few jolt the whole cart.)
            add(out, secs(t), struck(wood, secs(0.16), 0.0024, r), hard * load)
            add(out, secs(t), struck(iron, secs(0.09), 0.0002, r), hard * 0.42)
            if r.random() < 0.16:
                add(out, secs(t + r.uniform(0.01, 0.04)), struck([(1350, 0.05, 1), (2450, 0.04, 0.8), (5100, 0.02, 0.4)], secs(0.08), 0.00015, r), hard * 0.35)
            s += stones * r.normal(1.0, 0.16)
            k += 1
        hub = stick_slip(n, 34 + 6 * np.sin(2 * np.pi * speed / 1.9 * times(n)), 0.05, r) * np.maximum(0, np.sin(2 * np.pi * speed / 1.9 * times(n) + wheel)) ** 3
        out += resonances(hub, [(620, 90, 1.0), (1180, 120, 0.7)]) * 0.5
    roll = band(r.standard_normal(n), 60, 420, 3)
    return out / out.std() + roll / roll.std() * 0.22


@once(5)
def handcart(r, take):
    n = secs(r.uniform(8.0, 10.0))
    return cart(r, n, r.uniform(0.95, 1.35), r.uniform(0.7, 1.1)) * ease(n, 1.2, 1.6)


@once(4, db=-18.5)
def hooves(r, take):
    """A donkey before a cart, at a walk; in some, a trot."""
    n = secs(r.uniform(8.0, 10.0))
    out = cart(r, n, 1.5, 1.0) * 0.30
    step = 0.62 if take < 3 else 0.36
    t = 0.1
    legs = [(r.uniform(720, 860), 1.0), (r.uniform(900, 1080), 0.85), (r.uniform(760, 900), 0.95), (r.uniform(980, 1150), 0.8)]
    order = [0, 0.27, 0.5, 0.77] if take < 3 else [0, 0.03, 0.5, 0.53]
    while t < n / SR - 0.6:
        for (hz, a), share in zip(legs, order):
            hard = a * r.uniform(0.75, 1.1)
            clop = struck([(hz, 0.045, 1.0), (hz * 1.9, 0.03, 0.55), (hz * 3.1, 0.02, 0.3), (240, 0.04, 0.5)], secs(0.09), 0.0004, r)
            add(out, secs(t + share * step * 2 + r.normal(0, 0.012)), clop, hard * 2.6)
            add(out, secs(t + share * step * 2 + 0.03), click(r, 0.012, 1500, 6000), hard * 0.35)
        t += step * 2 * r.normal(1.0, 0.03)
    for k in range(int(r.integers(8, 16))):   # (A bell on the collar.)
        add(out, secs(r.uniform(0.2, n / SR - 0.6)), struck(split([(2350, 0.35, 1), (3900, 0.25, 0.7), (6100, 0.15, 0.4)], r), secs(0.4), 0.0001, r), r.uniform(0.15, 0.5))
    return out * ease(n, 1.2, 1.6)


@once(6, sr=32000)
def bicycle(r, take):
    """A bicycle's bell, twice, its wheel ticking by."""
    n = secs(r.uniform(1.8, 2.6))
    out = np.zeros(n)
    f0 = r.uniform(1750, 2450)
    bell = split([(f0, 1.3, 1.0), (f0 * 2.02, 0.9, 0.6), (f0 * 2.74, 0.8, 0.55), (f0 * 4.1, 0.4, 0.3), (f0 * 5.3, 0.25, 0.2)], r, 0.004)
    t = 0.03
    for ring in range(int(r.integers(1, 4))):
        rate = r.uniform(24, 31)
        m = int(r.integers(7, 13))
        for k in range(m):
            add(out, secs(t + k / rate), struck([(hz, q, a * r.uniform(0.7, 1)) for hz, q, a in bell], secs(1.4), 0.00008, r), 0.4 + 0.6 * np.sin(np.pi * (k + 0.5) / m))
        t += m / rate + r.uniform(0.10, 0.2)
    for k in range(int(n / SR * 15)):
        add(out, secs(k / 15.0), click(r, 0.0012, 2500, 8000), 0.12)
    return among(out, 0.15, 0.5, r, 8000, extra=0.3)


@once(6)
def shutter(r, take):
    """A shop's steel shutter run up its rails, or let down and slammed."""
    down = take % 2 == 0
    length = r.uniform(1.0, 2.0)
    n = secs(length + 1.3)
    out = np.zeros(n)
    slats = int(r.integers(26, 40))
    u = np.linspace(0, 1, slats)
    at = length * (u ** 0.62 if down else u ** 0.85)
    plate = [(r.uniform(150, 210), 0.22, 0.8)] + sheet(r, r.uniform(300, 420), 22, 0.2, 9.0)
    for k, t in enumerate(at):
        here = [(hz * (1.0 + 0.0035 * k) * r.uniform(0.99, 1.01), q, a * r.uniform(0.4, 1.0)) for hz, q, a in plate]
        add(out, secs(t + 0.02 + r.normal(0, 0.004)), struck(here, secs(0.3), 0.00025, r), r.uniform(0.35, 1.0) * (0.5 + 0.5 * u[k] if down else 1.0 - 0.3 * u[k]))
    scrape = band(r.standard_normal(secs(length)), 800, 4200, 3) * ease(secs(length), 0.08, 0.05)
    add(out, secs(0.02), scrape, 0.06)
    if down:
        slam = struck([(62, 0.28, 1.4), (118, 0.24, 1.0)] + [(hz, q * 2.2, a) for hz, q, a in plate], secs(0.9), 0.0011, r)
        add(out, secs(length + 0.03), slam, 2.6)
        for k in range(5):
            add(out, secs(length + 0.09 + 0.045 * k), struck(plate, secs(0.25), 0.0004, r), 0.6 / (1 + k))
    else:
        add(out, secs(length + 0.03), struck([(90, 0.16, 1.0), (210, 0.14, 0.9)] + plate, secs(0.5), 0.0009, r), 1.3)
    return among(out, 0.28, 0.7, r, 5000, extra=0.4)


# ---------------------------------------------------------------- Trades behind their fronts

@once(7)
def sewing(r, take):
    """A tailor's machine: seams run up, one after another, the foot lifted between."""
    n = secs(r.uniform(2.6, 5.0))
    speed = np.zeros(n)
    t = 0.1
    while t < n / SR - 0.7:
        m = r.uniform(0.5, 1.7)
        a, b = secs(t), min(secs(t + m), n)
        top = r.uniform(11, 19)
        speed[a:b] = top * np.minimum(np.linspace(0, 6, b - a), 1.0) * np.minimum(np.linspace(8, 0, b - a), 1.0)
        t += m + r.uniform(0.25, 0.8)
    turn = np.cumsum(speed) / SR
    out = np.zeros(n)
    box = [(210, 0.05, 1.0), (430, 0.04, 0.8), (980, 0.03, 0.6), (1900, 0.02, 0.5), (3400, 0.012, 0.35)]
    for share, a in ((0.0, 1.0), (0.46, 0.6), (0.7, 0.3)):
        at = np.nonzero(np.diff(np.floor(turn + share)))[0]
        for k in at:
            add(out, k, struck([(hz * r.uniform(0.98, 1.02), q, g) for hz, q, g in box], secs(0.07), 0.0003, r), a * r.uniform(0.8, 1.1))
    whirr = sum(np.sin(sweep(speed * h * 6.0)) / h for h in (1, 2, 3, 5)) * (speed / 15.0)
    return among(out + low(whirr, 1500) * 0.10, 0.12, 0.35, r, 6000, extra=0.2)


@once(6, sr=32000)
def scissors(r, take):
    """A barber's scissors, snipping air between the cuts."""
    n = secs(r.uniform(1.6, 3.4))
    out = np.zeros(n)
    t = 0.03
    rate = r.uniform(3.0, 4.6)
    while t < n / SR - 0.25:
        for k in range(int(r.integers(2, 7))):
            if t > n / SR - 0.2:
                break
            m = secs(r.uniform(0.045, 0.075))
            shear = band(r.standard_normal(m), 2600, 11000) * curve(m, [(0, 0), (0.2, 0.3), (0.85, 1.0), (1, 0)])
            hard = r.uniform(0.5, 1.0)
            add(out, secs(t), shear, 0.45 * hard)
            add(out, secs(t) + m, struck([(3900, 0.05, 1), (6200, 0.045, 0.9), (8800, 0.03, 0.6), (1650, 0.03, 0.3)], secs(0.09), 0.00006, r), hard)
            t += 1.0 / rate * r.normal(1, 0.08)
        t += r.uniform(0.15, 0.6)
    return among(out, 0.10, 0.35, r, 9000)


@once(7, db=-19.5)
def bakery(r, take):
    """Dough slapped flat from hand to hand, the long peel scraping the oven's floor, trays set down."""
    n = secs(r.uniform(2.2, 4.0))
    out = np.zeros(n)
    if take % 3 != 2:
        t = 0.05
        while t < n / SR - 0.4:
            hard = r.uniform(0.5, 1.0)
            m = secs(0.11)
            slap = low(r.standard_normal(m), 1500, 1) * np.exp(-times(m) / 0.012)
            add(out, secs(t), slap / slap.std() * 0.16 + struck([(120, 0.06, 1), (230, 0.05, 0.6)], m, 0.003, r) * 0.7, hard)
            t += r.choice([0.27, 0.29, 0.31, 0.62]) * r.normal(1, 0.05)
    else:
        for k in range(2):
            m = secs(r.uniform(0.5, 0.9))
            drag = band(r.standard_normal(m), 500, 4500, 1) * (0.5 + 0.5 * low(r.standard_normal(m), 30) / 0.05 * 0.1) * curve(m, [(0, 0), (0.15, 1), (0.8, 0.7), (1, 0)])
            add(out, secs(0.05 + k * 1.25), drag / (np.abs(drag).max() + 1e-9), 0.5)
        add(out, secs(1.0), struck([(160, 0.09, 1), (370, 0.07, 0.8), (900, 0.04, 0.5)], secs(0.2), 0.001, r), 0.9)
        add(out, secs(n / SR - 0.7), struck(sheet(r, 380, 18, 0.3, 8), secs(0.5), 0.0003, r), 0.8)
    return among(out, 0.14, 0.4, r)


@loop(1, 12, 24000, db=-27.0)
def oven(r, n, take):
    """The bakery's oven: a gas flame's low roar down a brick throat."""
    from dsp import drift
    x = band(r.standard_normal(n), 45, 260, 1, True) * (0.75 + 0.25 * drift(n, 5.0, r)) + 0.35 * band(r.standard_normal(n), 260, 1700, 1, True) * (0.7 + 0.3 * drift(n, 11.0, r))
    return resonances(x, [(74, 30, 1.0), (152, 50, 0.7), (310, 90, 0.4)], 0.6, True)


@once(4)
def press(r, take):
    """A juice shop's cane press: the motor takes the load, the cane splits."""
    n = secs(r.uniform(3.6, 5.0))
    t = times(n)
    load = curve(n, [(0, 0), (0.06, 0.3), (0.2, 1), (0.6, 0.9), (0.8, 0.4), (0.93, 0.3), (1, 0)])
    f = 49.0 * (1.0 - 0.09 * load) * curve(n, [(0, 0.3), (0.06, 1), (0.93, 1), (1, 0.4)])
    ph = sweep(f)
    hum = sum(np.sin(h * ph + h) / h ** 0.7 for h in (2, 4, 6, 8, 12)) * (0.4 + 0.6 * load)
    gears = sum(np.sin(h * ph * 11.0 + h) / h for h in (1, 2, 3)) * (0.25 + 0.3 * load) * (1 + 0.3 * np.sin(ph))
    crack = np.zeros(n)
    for k in r.integers(0, n, int(120 * n / SR)):
        if r.random() < load[k] - 0.3:
            add(crack, k, click(r, r.uniform(0.001, 0.004), 900, 6500), r.random() ** 2)
    x = band(hum, 70, 900) * 0.4 + band(gears, 300, 3200) * 0.5 + crack * 2.2 + band(r.standard_normal(n), 300, 3000) * 0.12 * load
    return among(x * ease(n, 0.05, 0.2), 0.14, 0.4, r)


@once(5, sr=32000)
def pages(r, take):
    """A bookseller's street: leaves turned, a book shut."""
    n = secs(r.uniform(0.9, 1.7))
    out = np.zeros(n)
    t = 0.02
    for k in range(int(r.integers(1, 4))):
        m = secs(r.uniform(0.22, 0.4))
        if secs(t) + m > n:
            break
        x = high(r.standard_normal(m), 1400, 1) * (r.random(m) < 0.35)
        out[secs(t):secs(t) + m] += band(x, 900, 9000) * curve(m, [(0, 0), (0.2, 0.7), (0.4, 0.25), (0.75, 1), (1, 0)])
        t += m / SR + r.uniform(0.05, 0.25)
    if take % 2:
        add(out, n - secs(0.25), struck([(170, 0.05, 1), (390, 0.035, 0.7), (850, 0.02, 0.4)], secs(0.12), 0.002, r), 1.4)
    return among(out, 0.1, 0.35, r, 8000)


# ---------------------------------------------------------------- Those who call without words

@once(5)
def gas_bottles(r, take):
    """The gas seller: a spanner on a full bottle, his own rhythm down the street."""
    f0 = r.uniform(560, 680)
    can = split([(f0, 0.9, 0.8), (f0 * 2.31, 1.1, 1.0), (f0 * 2.86, 0.8, 0.7), (f0 * 4.24, 0.6, 0.6), (f0 * 5.75, 0.4, 0.35), (f0 * 7.9, 0.25, 0.2)], r, 0.004)
    p = ["X.xxX.xxX...", "Xx.Xx.X.X...", "X.x.XxX.x.X.", "XxxxX...XxxxX...", "X..x..X.X..x..X."][take]
    beat = r.uniform(0.125, 0.155)
    out = np.zeros(secs(beat * len(p) * 2 + 1.2))
    for k, c in enumerate(p * 2):
        if c != ".":
            here = [(hz, q, a * r.uniform(0.6, 1)) for hz, q, a in can]
            add(out, secs(0.03 + k * beat + r.normal(0, 0.007)), struck(here, secs(1.2), 0.00008, r), (1.0 if c == "X" else 0.55) * r.uniform(0.85, 1.1))
    return among(out, 0.4, 1.0, r, 5000, extra=0.4)


@once(5, sr=32000)
def brass_cups(r, take):
    """The liquorice-drink seller's two brass saucers, clapped in one hand as he walks."""
    f0 = r.uniform(1900, 2500)
    cup = split([(f0, 0.5, 1.0), (f0 * 1.58, 0.45, 0.8), (f0 * 2.36, 0.35, 0.7), (f0 * 3.21, 0.25, 0.5), (f0 * 4.4, 0.15, 0.3)], r, 0.012)
    p = ["x.xXx.xX", "xxXx.xX.", "X.xxX.xx", "xXx.xXx.", "X.xXxxX."][take]
    beat = r.uniform(0.105, 0.13)
    out = np.zeros(secs(beat * len(p) * 3 + 0.9))
    for k, c in enumerate(p * 3):
        if c != ".":
            short = 0.35 if c == "x" else 1.0   # (Held together after the clap, or let ring.)
            here = [(hz, q * short, a * r.uniform(0.6, 1)) for hz, q, a in cup]
            t = 0.03 + k * beat + r.normal(0, 0.005)
            add(out, secs(t), struck(here, secs(0.7), 0.00007, r), 0.55 if c == "x" else 1.0)
            add(out, secs(t + 0.006), struck([(hz * 1.017, q, a) for hz, q, a in here], secs(0.5), 0.00006, r), 0.4)
    return among(out, 0.22, 0.6, r, 8000, extra=0.3)


@once(5)
def bells(r, take):
    """Goats somewhere behind the houses: iron bells, no two on one note."""
    n = secs(r.uniform(3.0, 5.0))
    out = np.zeros(n)
    for goat in range(int(r.integers(2, 5))):
        f0 = r.uniform(680, 1450)
        bell = [(f0, 0.22, 1.0), (f0 * 1.73, 0.18, 0.8), (f0 * 2.65, 0.12, 0.6), (f0 * 4.1, 0.08, 0.35)]
        t = r.uniform(0, 0.8)
        while t < n / SR - 0.4:
            for k in range(int(r.integers(1, 5))):
                add(out, secs(t), struck(bell, secs(0.3), 0.00025, r), r.uniform(0.2, 0.8))
                t += r.uniform(0.13, 0.32)
            t += r.exponential(0.7)
    return among(out, 0.2, 0.5, r, extra=0.2)


@once(5)
def well_wheel(r, take):
    """The wooden wheel over a Najdi well, crying as the rope is drawn: low, high and low again as it turns."""
    n = secs(r.uniform(4.0, 6.0))
    t = times(n)
    pull = curve(n, [(0, 0), (0.1, 1), (0.42, 1), (0.5, 0.1), (0.58, 1), (0.92, 1), (1, 0)])
    turn = 0.62 * r.uniform(0.9, 1.1)
    hz = (118 + 34 * np.sin(2 * np.pi * turn * t) + 9 * np.sin(2 * np.pi * turn * 3 * t + 1)) * (0.8 + 0.2 * pull) * r.uniform(0.85, 1.15)
    x = stick_slip(n, hz, 0.012, r, 0.5) * pull
    y = resonances(x, [(hz0 * r.uniform(0.94, 1.06), wide, a) for hz0, wide, a in ((355, 60, 1.0), (690, 90, 0.9), (1150, 130, 0.6), (1900, 260, 0.3))])
    knock = np.zeros(n)
    for k in range(int(n / SR * turn)):
        add(knock, secs((k + 0.3) / turn), struck([(130, 0.08, 1), (310, 0.06, 0.7), (720, 0.04, 0.4)], secs(0.15), 0.0012, r), r.uniform(0.4, 0.8))
    y = y / np.abs(y).max() + knock * 0.35
    return among(y, 0.12, 0.4, r)


# ---------------------------------------------------------------- What the wind moves

@once(9)
def cloth(r, take):
    """Washing on a line: a sheet filling and snapping."""
    n = secs(r.uniform(2.2, 4.2))
    gust = curve(n, [(0, 0), (r.uniform(0.15, 0.3), 1), (0.6, r.uniform(0.5, 0.9)), (1, 0)])
    out = np.zeros(n)
    t = 0.05
    while t < n / SR - 0.25:
        g = gust[secs(t)]
        m = secs(r.uniform(0.07, 0.16))
        flap = low(r.standard_normal(m), 900 + 2600 * g, 1) * curve(m, [(0, 0), (0.12, 1), (0.4, 0.35), (1, 0)])
        add(out, secs(t), flap / (flap.std() + 1e-9), 0.4 * g * r.uniform(0.4, 1.0))
        if r.random() < 0.3 * g:   # (The hem cracks.)
            add(out, secs(t) + m // 3, click(r, 0.0022, 900, 6500), 2.6 * g)
        t += r.uniform(0.09, 0.24) / (0.55 + 0.6 * g)
    rustle = band(r.standard_normal(n), 500, 3500, 1) * gust ** 1.5
    return out + rustle / rustle.std() * 0.12


@once(7)
def awning(r, take):
    """A shop's canvas on its frame: a deep whump, its ropes and rings after it."""
    n = secs(r.uniform(1.6, 3.0))
    out = np.zeros(n)
    t = 0.05
    for k in range(int(r.integers(2, 6))):
        if t > n / SR - 0.5:
            break
        hard = r.uniform(0.4, 1.0)
        m = secs(0.32)
        whump = low(r.standard_normal(m), 420, 1) * curve(m, [(0, 0), (0.08, 1), (0.3, 0.3), (1, 0)])
        add(out, secs(t), whump / whump.std() * 0.5 + struck([(58, 0.18, 1), (97, 0.14, 0.7)], m, 0.004, r), hard)
        add(out, secs(t + 0.03), click(r, 0.004, 500, 3800), hard * 0.9)
        for j in range(int(r.integers(0, 4))):
            add(out, secs(t + r.uniform(0.05, 0.3)), struck([(2100, 0.06, 1), (3600, 0.05, 0.7)], secs(0.1), 0.00015, r), hard * 0.16)
        t += r.uniform(0.25, 0.7)
    return out


@once(5)
def hinge(r, take):
    """A tin sign swinging on its hooks."""
    n = secs(r.uniform(2.2, 3.8))
    t = times(n)
    swing = np.sin(2 * np.pi * r.uniform(0.6, 0.85) * t) * np.exp(-t / (n / SR * 0.7))
    speed = np.abs(np.gradient(swing) * SR) / 4.0
    hz = (210 + 170 * np.abs(swing)) * r.uniform(0.8, 1.25)
    x = stick_slip(n, hz, 0.02, r, 0.2) * np.clip(speed - 0.12, 0, None) ** 0.8
    y = resonances(x, [(1150 * r.uniform(0.9, 1.1), 60, 1.0), (2050, 90, 0.8), (3300, 140, 0.5), (640, 60, 0.4)])
    return among(y / (np.abs(y).max() + 1e-9), 0.18, 0.5, r, 6000)


@once(5)
def tin(r, take):
    """A loose sheet of roof tin shivering in a gust."""
    n = secs(r.uniform(1.4, 2.6))
    out = np.zeros(n)
    gust = curve(n, [(0, 0), (0.25, 1), (0.6, 0.7), (1, 0)])
    plate = [(r.uniform(95, 140), 0.2, 0.9)] + sheet(r, r.uniform(210, 300), 24, 0.16, 9.0)
    t = 0.04
    rate = r.uniform(13, 21)
    while t < n / SR - 0.3:
        g = gust[secs(t)] * r.uniform(0.3, 1.0)
        add(out, secs(t), struck([(hz * r.uniform(0.98, 1.02), q, a * r.uniform(0.3, 1)) for hz, q, a in plate], secs(0.25), 0.0005, r), g)
        t += 1.0 / rate * r.uniform(0.6, 1.8)
    return among(out, 0.18, 0.5, r)


@once(7, db=-18.0)
def lattice(r, take):
    """A wooden window leaf knocking in its frame (Jeddah's and Cairo's bays)."""
    n = secs(r.uniform(1.0, 2.6))
    out = np.zeros(n)
    leaf = [(r.uniform(140, 180), 0.09, 1.0), (r.uniform(290, 350), 0.08, 0.9), (r.uniform(560, 680), 0.05, 0.6), (1120, 0.035, 0.4), (2100, 0.02, 0.2)]
    t = 0.03
    for k in range(int(r.integers(1, 5))):
        if t > n / SR - 0.3:
            break
        hard = r.uniform(0.4, 1.0)
        add(out, secs(t), struck([(hz * r.uniform(0.98, 1.02), q, a) for hz, q, a in leaf], secs(0.2), 0.0007, r), hard)
        add(out, secs(t + r.uniform(0.05, 0.11)), struck(leaf, secs(0.15), 0.0008, r), hard * 0.35)
        t += r.uniform(0.3, 0.9)
    if r.random() < 0.5:
        m = min(secs(0.7), n)
        c = resonances(stick_slip(m, np.linspace(70, 130, m), 0.03, r, 0.4), [(520, 70, 1), (980, 110, 0.7), (1700, 200, 0.4)]) * ease(m, 0.15, 0.2)
        add(out, n - m, c / (np.abs(c).max() + 1e-9), 0.35)
    return among(out, 0.2, 0.5, r)


# ---------------------------------------------------------------- People, and no word of theirs

@loop(4, 15, 24000, db=-26.0)
def murmur(r, n, take):
    """A few stalls' worth of people: our own crowd (tools/audio/make_ambience.py: made voices, no words in
    them) taken apart and put together again nearer, thinner and each time otherwise."""
    import os
    from dsp import OUT, drift, read
    whole, sr = read(os.path.join(OUT, "..", "..", "..", "assets", "audio", "ambience", "crowd.wav"))
    whole = whole.mean(axis=0)
    out = np.zeros(n)
    for voice in range((2, 3, 4, 3)[take]):
        # (A little slower or faster is another man's throat.)
        speed = r.uniform(0.86, 1.18)
        m = n + secs(1.0)
        at = (r.uniform(0, len(whole)) + np.arange(m) * speed) % (len(whole) - 1)
        x = np.interp(at, np.arange(len(whole)), whole)
        x = seamless(x, n, secs(1.0))
        lo = r.uniform(180, 420)
        out += band(x, lo, lo * r.uniform(5, 9), 2, True) * (0.35 + 0.65 * drift(n, 0.5, r)) * r.uniform(0.6, 1.0)
    return among(out, 0.25, 0.7, r, 3500, True)
