"""What a place makes of a shot: the walls' answer to a rifle, a pistol and a grenade in the open desert, a
square, a street, a lane, a covered market and a room (the shot itself is the recording; this is laid under
it); and a bullet going by without its crack."""

import numpy as np

from book import once
from dsp import SR, add, band, ease, high, low, resonances, secs, shape, times

# Each place: its first walls (metres to them, how many, how strong), how long it rings (s), how much of
# that is there, how bright it stays, the lowest it carries.
PLACES = {
    "open": dict(walls=((70, 2, 0.08), (150, 3, 0.15), (290, 2, 0.12)), ring=2.6, tail=0.42, top=1500, low=45, gap=0.05),
    "square": dict(walls=((14, 3, 0.20), (32, 7, 0.40), (58, 7, 0.34)), ring=1.7, tail=0.50, top=3200, low=60, gap=0.03),
    "street": dict(walls=((5, 6, 0.42), (13, 6, 0.32), (45, 6, 0.30), (95, 4, 0.18)), ring=1.35, tail=0.62, top=3800, low=70, gap=0.015),
    "lane": dict(walls=((1.6, 9, 0.60), (4, 9, 0.42), (17, 5, 0.22)), ring=0.75, tail=0.8, top=4800, low=95, gap=0.006),
    "covered": dict(walls=((2.5, 8, 0.55), (6, 9, 0.45), (22, 5, 0.28)), ring=1.15, tail=1.0, top=4000, low=80, gap=0.008),
    "room": dict(walls=((1.5, 9, 0.70), (3.2, 9, 0.55), (6, 5, 0.3)), ring=0.42, tail=1.25, top=5500, low=110, gap=0.003),
}


def answer(place, r):
    """A place's echo of one sharp crack, for one ear: each wall gives it back late, weaker, duller and
    broken up by its windows and ledges; then all of them together, dying."""
    p = PLACES[place]
    n = secs(p["ring"] * 1.25 + 0.3)
    out = np.zeros(n)
    for metres, count, strength in p["walls"]:
        for k in range(count):
            d = metres * r.uniform(0.8, 1.45) * (1 + 0.12 * k)
            at = secs(2 * d / 343.0)
            m = secs(0.004 + 0.00025 * d ** 1.1)
            bits = r.standard_normal(m) * np.exp(-np.linspace(0, 4, m)) * (r.random(m) < 0.3)
            bits[0] = 1.5
            bits = low(bits, max(420, 7000 * np.exp(-d / 75.0)), 1 if d < 40 else 2)
            add(out, at, bits / np.sqrt((bits ** 2).sum()), strength * r.choice([-1, 1]) * r.uniform(0.55, 1.0) / (1 + d / 160.0))
    t = times(n)
    tail = np.zeros(n)
    for lo, hi, share, keep in ((p["low"], 280, 1.25, 1.0), (280, 900, 1.0, 1.0), (900, 2200, 0.72, 0.75), (2200, max(p["top"], 2400), 0.45, 0.55)):
        b = band(r.standard_normal(n), lo, hi, 2)
        tail += b / b.std() * keep * np.exp(-6.91 * t / (p["ring"] * share))
    tail *= np.clip((t - p["gap"]) / (p["gap"] * 3 + 0.004), 0, 1)
    tail /= np.sqrt((tail ** 2).sum())
    return shape(out + tail * p["tail"], lambda f: 1 / np.sqrt(1 + (f / p["top"]) ** 2.2))


def crack(weight, r):
    """The pressure of a shot at some metres: up at once, down past nothing and back; and its gas behind it."""
    push, gas, deep = {"light": (0.00028, 0.006, 0.25), "heavy": (0.0005, 0.011, 0.6), "boom": (0.0042, 0.06, 1.6)}[weight]
    n = secs(gas * 9)
    t = times(n)
    x = (1 - t / push) * np.exp(-t / push) * 1.4
    x += band(r.standard_normal(n), 120, 5000 if weight != "boom" else 1600, 1) * np.exp(-t / gas) * 0.55
    x = high(x, 40)
    x += np.sin(2 * np.pi * (75 if weight != "boom" else 46) * t) * np.exp(-t / (gas * 2.2)) * deep * 0.5
    return x


def tail(place, weight, r):
    ears = [answer(place, r) for _ in range(2)]
    # (What both ears share, so that the middle does not fall out.)
    mid = (ears[0] + ears[1]) * 0.5
    out = []
    shot = crack(weight, r)
    for e in ears:
        y = np.convolve(0.62 * e + 0.5 * mid, shot)[:len(e)] if len(shot) < 400 else np.fft.irfft(np.fft.rfft(e * 0.62 + mid * 0.5, 2 * len(e)) * np.fft.rfft(shot, 2 * len(e)), 2 * len(e))[:len(e)]
        out.append(y * ease(len(y), 0.0, 0.25))
    return np.stack(out)


def put():
    """tail_<place>_<weight>: light and heavy twice each, a blast once."""
    for place in PLACES:
        for weight, takes in (("light", 2), ("heavy", 2), ("boom", 1)):
            def make(r, take, place=place, weight=weight):
                return tail(place, weight, r)
            make.__name__ = "tail_%s_%s" % (place, weight)
            once(takes, 32000 if place in ("lane", "room", "covered") else 24000, db=-15.0, folder="Tails")(make)


put()


@once(6, folder="Tails", sr=32000)
def whizz(r, take):
    """A bullet that has lost its crack going past the ear: a hiss that drops as it goes."""
    n = secs(0.34)
    t = times(n)
    way = (t - 0.10) * r.uniform(230, 300)
    d = np.sqrt(way ** 2 + r.uniform(0.6, 1.6) ** 2)
    hz = r.uniform(1900, 2700) * (1 - 0.42 * np.clip(way / d, -1, 1))
    x = high(r.standard_normal(n), 700, 1)
    ph = 2 * np.pi * np.cumsum(hz) / SR
    tone = (low(x * np.cos(ph), 420) * np.cos(ph) + low(x * np.sin(ph), 420) * np.sin(ph)) * 3.0
    return (tone + 0.25 * band(x, 1200, 8000)) * (1.0 / (0.4 + d)) ** 0.9 * ease(n, 0.01, 0.12)


@once(7, folder="Tails")
def ricochet(r, take):
    """A spent bullet off stone, tumbling away."""
    n = secs(r.uniform(0.45, 0.8))
    t = times(n)
    u = t / t[-1]
    hz = r.uniform(2400, 3600) * (1 - 0.62 * u ** r.uniform(0.5, 0.9))
    spin = r.uniform(70, 130) * (1 - 0.3 * u)
    ph = 2 * np.pi * np.cumsum(hz) / SR
    x = (np.sin(ph) + 0.4 * np.sin(2 * ph + 1)) * (0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(spin) / SR))
    air = band(r.standard_normal(n), 900, 5000)
    tone = low(air * np.cos(ph), 160) * np.cos(ph)
    x = (x * 0.35 + tone / (tone.std() + 1e-9) * 0.5) * np.exp(-3.6 * u) * ease(n, 0.004, 0.15)
    hit = band(r.standard_normal(secs(0.012)) * np.exp(-times(secs(0.012)) / 0.0016), 1200, 9000)
    add(x, 0, hit / np.abs(hit).max(), 0.9)
    return resonances(x, [(1500, 900, 0.4)], 0.8)
