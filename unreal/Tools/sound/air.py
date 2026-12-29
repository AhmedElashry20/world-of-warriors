"""What fills the air between the walls: the sea and the creek, fountains, wind in palms and over sand, rain on
canvas and tin; and the machines: coolers, generators, engines going by, horns, a ship, a site far off."""

import numpy as np

from book import loop, once
from dsp import (SR, add, among, band, bubbles, click, curve, drift, ease, engine, far, low, painted, passing, resonances, secs,
                 seamless, split, stick_slip, struck, sweep, times)


def whole(hz, n):
    """The pitch nearest `hz` that comes out even in a loop of `n` samples."""
    return round(hz * n / SR) * SR / n


def fit(x, n):
    """Something round made exactly `n` long and still round (a hair slower, not cut or patched)."""
    if len(x) == n:
        return x
    half = min(len(x), n) // 2
    return np.fft.irfft(np.fft.rfft(x)[:half], n) * (n / len(x))


# ---------------------------------------------------------------- Water

@loop(2, 27, db=-24.0)
def surf(r, n, take):
    """Small sea against a corniche's stones: each wave comes, breaks along the wall and drains back
    between the blocks, none as long or as strong as the one before."""
    length = n / SR
    waves, t = [], 0.0
    while t < length - 2.5:
        waves.append((t + r.uniform(-0.3, 0.3), r.uniform(0.6, 1.0), r.uniform(0.9, 1.6), r.uniform(2.0, 3.6)))
        t += r.uniform(3.4, 6.2)

    def picture(t, f):
        g = 0.26 / (1 + (f / 480.0) ** 1.3)   # (The sea behind the first wave never stops.)
        for at, a, up, down in waves:
            u = (t - at) % length
            rise = np.where(u < up, (u / up) ** 1.7, np.exp(-(u - up) / (down * 0.7)))
            # (The break is bright, the draining dull and then hissing over the stones.)
            top = 500 + 5200 * a * np.where(u < up, (u / up) ** 3, np.exp(-(u - up) / 0.5))
            body = 0.62 * a * rise / (1 + (f / np.maximum(top, 300)) ** 2.0) / (1 + (90 / np.maximum(f, 1)) ** 2)
            drain = np.where(u > up, np.exp(-((u - up - 1.1) / 0.9) ** 2), 0) * a * 0.10 * np.exp(-((f - 3800) / 1900.0) ** 2)
            g = g + body + drain
        return g
    x = fit(painted(n // 256 * 256, picture, r), n)
    x /= x.std()
    fizz = bubbles(n, 260, 0.0007, 0.006, r, 1.8, 0.25 + 0.75 * drift(n, 0.25, r))
    gulp = bubbles(n, 1.3, 0.011, 0.034, r, 1.2)
    return x + fizz / fizz.std() * 0.16 + gulp / (gulp.std() + 1e-9) * 0.10


@loop(2, 23, db=-28.0)
def lapping(r, n, take):
    """The creek at a quay's steps: slaps under the boats, water running back, no waves."""
    out = np.zeros(n)
    t = 0.0
    while t < n / SR:
        hard = r.uniform(0.35, 1.0)
        m = secs(r.uniform(0.25, 0.5))
        slap = band(r.standard_normal(m), 180, 700 + 1300 * hard, 2) * curve(m, [(0, 0), (0.12, 1), (0.35, 0.35), (1, 0)])
        add(out, secs(t), slap / slap.std(), 0.30 * hard, True)
        m = secs(0.6)
        run = bubbles(m, 90 * hard, 0.0025, 0.016, r, 1.5, curve(m, [(0, 0.2), (0.2, 1), (1, 0)]), False)
        add(out, secs(t + 0.05), run / (run.std() + 1e-9), 0.55 * hard, True)
        t += r.uniform(0.35, 1.5)
    under = band(r.standard_normal(n), 60, 340, 2, True) * (0.4 + 0.6 * drift(n, 0.5, r))
    return out + under / under.std() * 0.26


@loop(3, 15, db=-24.0)
def fountain(r, n, take):
    """A courtyard's fountain: threads of water into a stone basin. (Three: a thread, a bowl running over,
    a square's bigger one.)"""
    rate, big, hiss = ((420, 0.009, 0.10), (850, 0.007, 0.2), (2300, 0.0065, 0.5))[take]
    x = bubbles(n, rate, 0.0008, big, r, 1.5, 0.7 + 0.3 * drift(n, 1.6, r))
    drops = np.zeros(n)
    for k in range(int(n / SR * (3 if take < 2 else 1))):   # (Single drops off the rim: a plink each.)
        y = bubbles(secs(0.09), 30, 0.0022, 0.0048, r, 1.0, None, False, 0.3)
        add(drops, r.integers(0, n), y / (np.abs(y).max() + 1e-9), r.uniform(0.2, 1.0), True)
    s = band(r.standard_normal(n), 900, 7000, 1, True)
    x = x / x.std() + s / s.std() * hiss + drops * 1.6
    return among(x, 0.35, 0.9, r, 4000, True)


@loop(1, 14, 24000, db=-27.0)
def drains(r, n, take):
    """A gutter's spout after rain, onto stone."""
    x = bubbles(n, 700, 0.001, 0.009, r, 1.4, 0.5 + 0.5 * drift(n, 2.5, r))
    s = band(r.standard_normal(n), 500, 5000, 1, True) * (0.5 + 0.5 * drift(n, 2.5, r))
    return x / x.std() + 0.35 * s / s.std()


# ---------------------------------------------------------------- Wind and sand

@loop(2, 21, db=-25.0)
def palms(r, n, take):
    """Wind in date palms: stiff leaves rattling together, a dry rustle that runs through the crown."""
    gust = low(drift(n, 0.32, r) ** 1.5 * (0.6 + 0.4 * drift(n, 1.7, r)), 3, 1, True)

    def picture(t, f):
        i = np.minimum((t[:, 0] * SR).astype(int), n - 1)
        g = np.clip(gust[i], 0, 1)[:, None]
        return (0.12 + g) * (np.exp(-((f - 1700 - 900 * g) / 1500.0) ** 2) + 0.6 * np.exp(-((f - 4600) / 2400.0) ** 2) * g)
    x = fit(painted(n // 256 * 256, picture, r), n)
    ticks = np.zeros(n)
    count = int(n / SR * 85)
    for k in r.integers(0, n, count):
        if r.random() < 0.06 + gust[k]:
            add(ticks, k, click(r, r.uniform(0.0007, 0.002), 1500, 8000), r.random() ** 2 * gust[k], True)
    return x / x.std() + ticks / (ticks.std() + 1e-9) * 0.5


@loop(2, 19, db=-26.0)
def leaves(r, n, take):
    """Wind in a street's trees: softer and lower than palms."""
    gust = 0.15 + 0.85 * low(drift(n, 0.28, r) ** 1.2, 2, 1, True)

    def picture(t, f):
        i = np.minimum((t[:, 0] * SR).astype(int), n - 1)
        g = np.clip(gust[i], 0, 1)[:, None]
        return (0.10 + g) * (f / 700.0) / (1 + (f / (1300 + 1700 * g)) ** 2.4)
    return fit(painted(n // 256 * 256, picture, r), n)


@loop(2, 20, db=-28.0, sr=32000)
def hiss(r, n, take):
    """Sand running over the ground and against the walls: only grains, thicker and thinner."""
    gust = np.clip(0.18 + 0.82 * low(drift(n, 0.45, r) ** 1.4 * (0.5 + 0.5 * drift(n, 2.6, r)), 4, 1, True), 0, 1)
    grains = r.standard_normal(n) * (r.random(n) < 0.05 + 0.4 * gust) * gust
    a = band(grains, 2600, 11500, 1, True)
    b = band(r.standard_normal(n), 350, 1500, 1, True) * gust
    return a / a.std() + b / b.std() * 0.22


@loop(2, 18, db=-27.0)
def moan(r, n, take):
    """A strong wind finding a gap between two houses: it whistles low, up and down with the gusts."""
    gust = 0.2 + 0.8 * low(drift(n, 0.35, r) * (0.7 + 0.3 * drift(n, 1.3, r)), 2.5, 1, True)
    base = 210 if take == 0 else 330

    def picture(t, f):
        i = np.minimum((t[:, 0] * SR).astype(int), n - 1)
        g = np.clip(gust[i], 0, 1)[:, None]
        hz = base * (0.75 + 0.7 * g)
        out = 0.0
        for k, a in ((1, 1.0), (2.02, 0.35), (3.05, 0.14)):
            out = out + a * np.exp(-((f - hz * k) / (18 + 22 * k)) ** 2)
        return g ** 1.5 * out + 0.05 * g * (f > 60) / (1 + (f / 500.0) ** 2)
    return fit(painted(n // 256 * 256, picture, r), n)


# ---------------------------------------------------------------- Rain on what is over your head

@loop(2, 13, db=-24.0)
def rain_canvas(r, n, take):
    """Rain on an awning: a drumming of soft blows, each the cloth's own dull note."""
    out = np.zeros(n)
    skins = []
    for k in range(40):
        f = r.uniform(120, 330)
        m = secs(0.05)
        skins.append(low(r.standard_normal(m), 1500 + 1500 * r.random(), 1) * np.exp(-times(m) / 0.0035) * 0.6 + struck([(f, 0.05, 1.0), (f * 1.9, 0.035, 0.6), (f * 3.1, 0.02, 0.3)], m, 0.0016, r))
    for k in r.integers(0, n, int(n / SR * 240)):
        add(out, k, skins[r.integers(40)], r.gamma(1.0, 0.5), True)
    s = band(r.standard_normal(n), 1200, 6500, 1, True)
    return out / out.std() + s / s.std() * 0.16


@loop(2, 13, db=-23.0)
def rain_tin(r, n, take):
    """Rain on a tin roof: every drop a small bright ring."""
    out = np.zeros(n)
    plate = [(330, 0.09), (610, 0.08), (980, 0.07), (1490, 0.06), (2130, 0.05), (2900, 0.04), (3900, 0.03), (5200, 0.02), (6800, 0.015)]
    hits = []
    for k in range(60):
        at = r.uniform(0, 6.28)
        hits.append(struck([(f * r.uniform(0.96, 1.04), q, abs(np.cos(at * (i + 1)))) for i, (f, q) in enumerate(plate)], secs(0.1), r.uniform(0.00012, 0.0005), r))
    for k in r.integers(0, n, int(n / SR * 330)):
        add(out, k, hits[r.integers(60)], r.gamma(0.9, 0.5), True)
    s = band(r.standard_normal(n), 1500, 7500, 1, True)
    return out / out.std() + s / s.std() * 0.12


# ---------------------------------------------------------------- Machines that stand

def hum(n, parts, r, wander=0.0):
    """Steady tones that come out even in the loop: (Hz, strength)."""
    t = times(n)
    x = np.zeros(n)
    slow = 1.0 + wander * (2 * drift(n, 0.7, r) - 1)
    for hz, a in parts:
        x += a * np.sin(2 * np.pi * whole(hz, n) * t + r.uniform(0, 6.28))
    return x * slow


@loop(3, 11, 24000, db=-27.0)
def cooler_window(r, n, take):
    """An old window cooler: compressor, fan and a grille that buzzes with them; water dripping."""
    run = 48.2 + take * 0.7
    x = hum(n, [(run, 0.5), (run * 2, 1.0), (run * 3, 0.35), (run * 4, 0.55), (run * 6, 0.3), (run * 8, 0.16)], r, 0.12)
    air_ = band(r.standard_normal(n), 180, 2600, 1, True) * (0.93 + 0.07 * np.sin(2 * np.pi * whole(14.0, n) * times(n)))
    buzz = band(np.sign(np.sin(2 * np.pi * whole(run * 2, n) * times(n) + 1.2 * drift(n, 2, r))), 900, 3600, 1, True) * drift(n, 0.8, r) ** 2
    x = x / x.std() + air_ / air_.std() * 0.9 + buzz / buzz.std() * (0.22, 0.4, 0.1)[take]
    for k in range(4):
        y = bubbles(secs(0.06), 20, 0.003, 0.004, r, 1.0, None, False, 0.3)
        add(x, r.integers(0, n), y / (np.abs(y).max() + 1e-9), 0.6, True)
    return x


@loop(2, 11, 24000, db=-29.0)
def cooler_split(r, n, take):
    """A split unit's outdoor fan: smooth air and a faint note."""
    a = band(r.standard_normal(n), 110, 1500, 1, True) * (0.95 + 0.05 * np.sin(2 * np.pi * whole(13.5 + 2 * take, n) * times(n)))
    x = hum(n, [(98 + 3 * take, 1.0), (147, 0.25), (196, 0.35), (294, 0.12)], r, 0.05)
    return a / a.std() + x / x.std() * 0.35


@loop(1, 14, 24000, db=-27.0)
def chiller(r, n, take):
    """A tower's plant on its roof: big slow fans under a steady drone."""
    a = band(r.standard_normal(n), 60, 750, 1, True) * (0.8 + 0.2 * np.sin(2 * np.pi * whole(5.2, n) * times(n)))
    x = hum(n, [(49.5, 1.0), (99, 0.8), (148.5, 0.3), (247, 0.25), (396, 0.12), (590, 0.08)], r, 0.1)
    return a / a.std() + x / x.std() * 0.6


@loop(1, 10, 24000, db=-32.0)
def transformer(r, n, take):
    """A street transformer's box."""
    return hum(n, [(100, 1.0), (200, 0.55), (300, 0.35), (400, 0.2), (500, 0.13), (700, 0.07), (900, 0.04)], r, 0.04) + 0.03 * band(r.standard_normal(n), 200, 2000, 1, True)


def running(r, n, rpm, cylinders, wander, **how):
    """An engine that stands and runs, round without a seam (its last half second crossed into its first)."""
    m = n + secs(0.6)
    speed = rpm * (1.0 + wander * (2 * drift(m, 1.2, r, False) - 1) + wander * 0.5 * (2 * drift(m, 5.0, r, False) - 1))
    return seamless(engine(speed, cylinders, r, **how), n, secs(0.6))


@loop(2, 13, 24000, db=-22.0)
def generator_small(r, n, take):
    """A shop's petrol generator on the pavement: one cylinder, open to the street."""
    x = running(r, n, 2950 + 90 * take, 1, 0.012, uneven=0.0, tube=0.35, muffle=1500.0, rattle=0.6, grit=0.45)
    return among(x, 0.3, 0.6, r, 4000, True)


@loop(2, 14, 24000, db=-21.0)
def generator_big(r, n, take):
    """The street's diesel generator in its shed, that half a quarter hangs its wires on."""
    x = running(r, n, 1500, 4 if take == 0 else 6, 0.004, uneven=0.10, tube=1.6, muffle=620.0, rattle=0.8, grit=0.3)
    fan = band(r.standard_normal(n), 220, 1700, 1, True)
    knock = running(r, n, 1500, 4 if take == 0 else 6, 0.004, uneven=0.2, tube=0.15, muffle=3400.0, rattle=0.0, grit=0.9)
    knock = band(knock, 1000, 3400, 1, True)
    return among(x + fan / fan.std() * 0.35 + knock / knock.std() * 0.22, 0.3, 0.7, r, 3000, True)


@loop(1, 13, 24000, db=-25.0)
def boat_idle(r, n, take):
    """A wooden boat's old diesel turning over at the quay: slow knocks, water at the pipe."""
    x = running(r, n, 520, 2, 0.02, uneven=0.18, tube=1.9, muffle=700.0, rattle=0.5, grit=0.35)
    spit = bubbles(n, 140, 0.003, 0.014, r, 1.4, np.clip(low(np.abs(x), 12, 1, True), 0, 1.5))
    return x + spit / spit.std() * 0.35


@loop(1, 16, 24000, db=-31.0)
def site(r, n, take):
    """A tower going up some blocks away: hammering on steel, a machine backing, a crane's motor."""
    out = np.zeros(n)
    steel = [(410, 0.5, 1.0), (930, 0.45, 0.8), (1610, 0.35, 0.6), (2500, 0.2, 0.35)]
    for t0, count, gap in ((1.0, 7, 0.48), (6.3, 5, 0.52), (11.2, 8, 0.45)):
        for k in range(count):
            add(out, secs(t0 + k * gap + r.normal(0, 0.012)), struck(steel, secs(0.7), 0.0004, r), r.uniform(0.7, 1.0), True)
    for k in range(6):
        m = secs(0.42)
        add(out, secs(4.0 + k * 0.95), np.sin(2 * np.pi * 1180 * times(m)) * ease(m, 0.01, 0.02), 0.16, True)
    motor = running(r, n, 1350, 6, 0.05, tube=1.2, muffle=500.0, rattle=0.3)
    return far(among(out, 0.9, 1.8, r, 2500, True) + motor * 0.10, 420, r, True)


# ---------------------------------------------------------------- Beds: the traffic under everything

def road(r, n, cars, heavy, lift):
    """Many wheels far off: low roar with single cars swelling out of it."""
    length = n / SR
    bits = [(r.uniform(0, length), r.uniform(1.2, 3.5), r.uniform(0.2, 1.0), r.uniform(700, 1300)) for _ in range(int(cars * length))]

    def picture(t, f):
        g = 0.5 / (1 + (f / 180.0) ** 1.25)
        for at, wide, a, top in bits:
            d = np.abs((t - at + length / 2) % length - length / 2)
            g = g + a * np.exp(-(d / wide) ** 2) / (1 + (f / top) ** 2.6) * (0.35 + 0.65 * (f > 250)) * 0.6
        return g * (f > 35) * (1 + lift * np.exp(-((f - 900) / 500.0) ** 2))
    x = fit(painted(n // 512 * 512, picture, r, 512), n)
    x /= x.std()
    if heavy > 0:
        x += running(r, n, 1250, 6, 0.12, tube=2.4, muffle=300.0, rattle=0.1) * heavy * (0.2 + 0.8 * drift(n, 0.15, r))
    return x


@loop(2, 29, 24000, db=-26.0)
def highway(r, n, take):
    """A fast wide road some hundreds of metres off, never quiet."""
    return far(road(r, n, 0.6, 0.10, 0.8), 260, r, True)


@loop(2, 27, 24000, db=-25.0)
def jam(r, n, take):
    """A crowded city's streets from behind the houses: engines, brakes, small horns all over."""
    x = road(r, n, 1.1, 0.25, 0.3)
    for k in range(int(n / SR * 0.55)):
        f = r.uniform(330, 520)
        m = secs(r.choice([0.12, 0.18, 0.5]))
        y = sum(np.sin(2 * np.pi * f * h * times(m)) / h ** 0.8 + np.sin(2 * np.pi * f * 1.26 * h * times(m)) / h ** 0.8 for h in range(1, 8)) * ease(m, 0.015, 0.04)
        at, strength = r.integers(0, n), r.uniform(0.02, 0.09)
        for j in range(int(r.integers(1, 4))):
            add(x, at + j * secs(0.24), low(y, 1100, 2), strength, True)
    return far(among(x, 0.4, 1.4, r, 2200, True), 200, r, True)


@loop(1, 24, 24000, db=-31.0)
def night_town(r, n, take):
    """A town asleep: a far road, a cooler here and there, nothing near."""
    x = road(r, n, 0.10, 0.0, 0.2)
    y = hum(n, [(99, 1.0), (198, 0.3)], r, 0.2)
    return far(x, 700, r, True) + y / y.std() * 0.05


# ---------------------------------------------------------------- What goes by

@once(5, 24000, db=-17.0)
def car(r, take):
    n = secs(r.uniform(5.0, 6.5))
    v = r.uniform(8, 13)
    x = engine(np.linspace(1500, 1900, n) * r.uniform(0.9, 1.15), 4, r, tube=1.5, muffle=420.0, rattle=0.15) * 0.6
    tyre = band(r.standard_normal(n), 350, 2600, 1)
    return passing(x + tyre / tyre.std() * 0.8, v, 5.0, r) * ease(n, 0.8, 0.8)


@once(4, 24000, db=-16.0)
def minibus(r, take):
    """A worn diesel minibus: gears whining, body shaking."""
    n = secs(r.uniform(5.5, 7.0))
    speed = curve(n, [(0, 1700), (0.42, 2700), (0.47, 1750), (1, 2600)]) * r.uniform(0.92, 1.08)
    x = engine(speed, 4, r, uneven=0.2, tube=1.8, muffle=560.0, rattle=0.9, grit=0.4)
    whine = band(sum(np.sin(sweep(speed / 60 * 13 * h)) / h for h in (1, 2)), 300, 2500) * 0.12
    shake = np.zeros(n)
    for k in r.integers(0, n, int(n / SR * 22)):
        add(shake, k, struck([(420, 0.05, 1), (1100, 0.04, 0.7), (2300, 0.02, 0.4)], secs(0.07), 0.0004, r), r.random() ** 2)
    return passing(x + whine + shake * 0.5, r.uniform(6.5, 9), 4.5, r) * ease(n, 0.8, 0.8)


@once(6, 24000, db=-18.0)
def scooter(r, take):
    """A delivery scooter: one small four-stroke, up through its belt."""
    n = secs(r.uniform(4.0, 5.5))
    speed = curve(n, [(0, 4300), (0.5, 5600), (0.65, 4800), (1, 6100)]) * r.uniform(0.9, 1.1)
    x = engine(speed, 1, r, uneven=0.0, tube=0.7, muffle=950.0, rattle=0.5, grit=0.35)
    return passing(x, r.uniform(8, 12), 3.5, r) * ease(n, 0.6, 0.6)


@once(6, 24000, db=-18.0)
def tuktuk(r, take):
    """Cairo's three wheels: a flat popping single, and its thin horn in some."""
    n = secs(r.uniform(5.0, 6.5))
    speed = curve(n, [(0, 2500), (0.35, 3700), (0.42, 2600), (0.8, 3900), (1, 3300)]) * r.uniform(0.92, 1.1)
    x = engine(speed, 1, r, uneven=0.0, tube=0.55, muffle=1250.0, rattle=1.0, grit=0.5)
    if take % 2 == 0:
        t = r.uniform(0.25, 0.4) * n / SR
        for k in range(int(r.integers(2, 5))):
            m = secs(r.uniform(0.07, 0.14))
            y = band(sum(np.sin(2 * np.pi * 415 * h * times(m) + h) / h ** 0.35 for h in range(1, 14)), 700, 4200, 1) * ease(m, 0.006, 0.02)
            add(x, secs(t), y / (y.std() + 1e-9), 1.5)
            t += m / SR + 0.07
    return passing(x, r.uniform(5.5, 8), 3.5, r) * ease(n, 0.7, 0.7)


@once(5, 24000, db=-18.0)
def boat_by(r, take):
    """A water taxi crossing: a knocking diesel, its wash after it."""
    n = secs(r.uniform(9.0, 11.0))
    speed = np.full(n, r.uniform(1050, 1350)) * (1 + 0.02 * (2 * drift(n, 1.0, r, False) - 1))
    x = engine(speed, 2, r, uneven=0.12, tube=1.4, muffle=620.0, rattle=0.6, grit=0.35)
    y = passing(x, r.uniform(3.2, 4.2), 9.0, r)
    wash = bubbles(n, 260, 0.002, 0.014, r, 1.5, curve(n, [(0, 0), (0.45, 0.2), (0.62, 1), (1, 0.15)]), False)
    return (y / y.std() + wash / (wash.std() + 1e-9) * 0.35) * ease(n, 1.6, 1.8)


@once(9, 24000, db=-18.0)
def horn(r, take):
    """A car's horn in the streets: two plates a third apart, tapped or leaned on."""
    f = r.uniform(340, 460)
    g = f * r.choice([1.19, 1.26, 1.33])
    taps = ((0.10, 0.12), (0.45,), (0.09, 0.09, 0.3), (0.16,), (1.0,), (0.08, 0.08), (0.2, 0.55), (0.12, 0.12, 0.12), (0.7,))[take]
    out = np.zeros(secs(sum(taps) + 0.12 * len(taps) + 0.2))
    t = 0.02
    for long in taps:
        m = secs(long)
        hz = curve(m, [(0, 0.96), (min(0.03 / long, 0.4), 1.0), (1, 1.0)])
        y = sum((np.sin(h * sweep(f * hz) + h) + np.sin(h * sweep(g * hz) + 2 * h)) / h ** 0.55 for h in range(1, 13))
        add(out, secs(t), resonances(y, [(900, 500, 1.0), (2200, 900, 0.7)], 0.3) * ease(m, 0.008, 0.03))
        t += long + r.uniform(0.07, 0.12)
    return among(out, 0.6, 1.4, r, 2600, extra=0.8)


@once(3, 24000, db=-18.0)
def truck_horn(r, take):
    """A lorry's air horn on the ring road."""
    m = secs((0.8, 1.6, 0.5)[take])
    chord = (233.0 * r.uniform(0.95, 1.05), 1.2, 1.5)
    hz = curve(m, [(0, 0.93), (0.08, 1.0), (0.92, 1.0), (1, 0.95)])
    y = sum(np.sin(h * sweep(chord[0] * (1 if k == 0 else chord[k]) * hz) + h * k) / h ** 0.75 for h in range(1, 14) for k in range(3)) * ease(m, 0.05, 0.12)
    return far(among(y, 0.9, 2.2, r, 1800, extra=1.4), 350, r)


@once(3, 24000, db=-18.0)
def ship(r, take):
    """A ship in the roads: one long note that comes back off the city."""
    m = secs((3.2, 2.2, 4.0)[take])
    f = (72.0, 88.0, 62.0)[take]
    hz = curve(m, [(0, 0.97), (0.06, 1.0), (1, 0.995)])
    y = sum(np.sin(h * sweep(f * hz) + 0.4 * h) / h ** 0.9 * (1 + 0.1 * np.sin(2 * np.pi * 2.1 * times(m) * h)) for h in range(1, 16)) * ease(m, 0.35, 0.5)
    return far(among(y, 1.0, 3.6, r, 1400, extra=2.6), 700, r)


# ---------------------------------------------------------------- At the quay

@once(8)
def rope(r, take):
    """A mooring rope taking the boat's weight, and the wood it is made fast to."""
    n = secs(r.uniform(1.4, 2.8))
    pull = curve(n, [(0, 0), (0.25, 1), (0.6, 0.6), (0.8, 0.9), (1, 0)])
    hz = (26 + 46 * pull) * r.uniform(0.8, 1.3)
    x = stick_slip(n, hz, 0.10, r, 0.35) * pull ** 1.3
    y = resonances(x, [(310 * r.uniform(0.9, 1.1), 60, 1.0), (680, 100, 0.8), (1250, 180, 0.6), (2300, 400, 0.35)])
    return among(y / (np.abs(y).max() + 1e-9), 0.10, 0.4, r, 5000)


@once(7)
def hull(r, take):
    """Two boats' sides meeting, softly."""
    out = np.zeros(secs(1.8))
    t = 0.02
    body = [(r.uniform(70, 95), 0.22, 1.0), (r.uniform(150, 190), 0.16, 0.8), (r.uniform(280, 340), 0.10, 0.5), (620, 0.06, 0.25), (1150, 0.03, 0.12)]
    for k in range(int(r.integers(1, 4))):
        add(out, secs(t), struck(body, secs(0.5), 0.0032, r), r.uniform(0.5, 1.0) / (1 + 0.5 * k))
        t += r.uniform(0.18, 0.5)
    m = secs(0.7)
    w = bubbles(m, 70, 0.004, 0.02, r, 1.3, curve(m, [(0, 0), (0.2, 1), (1, 0)]), False)
    add(out, secs(0.1), w / (np.abs(w).max() + 1e-9), 0.3)
    return among(out, 0.10, 0.5, r, 4000)


@once(7, sr=32000)
def halyard(r, take):
    """A line slapping a mast."""
    out = np.zeros(secs(2.6))
    f = r.uniform(900, 1500)
    pole = split([(f, 0.35, 1.0), (f * 2.4, 0.28, 0.8), (f * 4.3, 0.16, 0.5), (f * 0.42, 0.2, 0.4)], r, 0.006)
    t = 0.03
    rate = r.uniform(2.2, 4.0)
    for k in range(int(r.integers(3, 8))):
        add(out, secs(t), struck(pole, secs(0.5), 0.00025, r), r.uniform(0.4, 1.0))
        t += 1 / rate * r.uniform(0.75, 1.3)
        if t > 2.1:
            break
    return among(out[:secs(min(t + 0.4, 2.6))], 0.10, 0.6, r, 6000)


@loop(3, 9, 24000, db=-22.0)
def car_run(r, n, take):
    """A car as it runs, for one that is seen to (its going past is the game's own doing): engine and tyres;
    a saloon, a worn diesel, a three-wheeler."""
    rpm, cylinders, how = ((1850, 4, dict(tube=1.5, muffle=420.0, rattle=0.15)), (2200, 4, dict(uneven=0.2, tube=1.8, muffle=560.0, rattle=0.9, grit=0.4)),
                           (3300, 1, dict(uneven=0.0, tube=0.55, muffle=1250.0, rattle=1.0, grit=0.5)))[take]
    x = running(r, n, rpm, cylinders, 0.02, **how)
    tyre = band(r.standard_normal(n), 350, 2600, 1, True)
    return x * (0.6 if take == 0 else 1.0) + tyre / tyre.std() * (0.8, 0.45, 0.3)[take]
