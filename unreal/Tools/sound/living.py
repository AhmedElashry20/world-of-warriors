"""What lives in the cities beside the people: sparrows, doves, bulbuls, mynas, crows, kites, gulls, swifts,
an owl, a rooster; crickets and cicadas; cats, dogs, goats. A bird is a whistle bent quickly, a throat is a
buzz through its mouth's resonances."""

import numpy as np

from air import fit
from book import loop, once
from dsp import SR, add, among, band, click, curve, drift, ease, high, low, painted, resonances, secs, sweep, times


# ---------------------------------------------------------------- Throats

def whistle(points, seconds, r, over=(1.0,), attack=0.008, release=0.02, breath=0.0, wobble=(0.0, 0.0)):
    """A whistled note: its pitch by (share of the note, Hz), `over` its overtones' strengths, `wobble` a
    quick bending (turns a second, share of the pitch)."""
    n = secs(seconds)
    hz = np.exp(np.interp(np.linspace(0, 1, n), [p[0] for p in points], np.log([p[1] for p in points])))
    if wobble[0] > 0:
        hz = hz * (1.0 + wobble[1] * np.sin(2 * np.pi * wobble[0] * times(n) + r.uniform(0, 6.28)))
    ph = sweep(hz)
    x = np.zeros(n)
    for k, a in enumerate(over):
        x += a * np.sin((k + 1) * ph) * (hz * (k + 1) < SR * 0.45)
    if breath > 0:
        x += breath * band(r.standard_normal(n), hz.min() * 0.8, hz.max() * 2.0)
    return x * ease(n, attack, release)


def throat(hz, mouth, r, rough=0.02, tilt=1.1, breath=0.05, split_at=None):
    """A voice that is not a man's: pulses at `hz` (a curve), `mouth` its resonances (Hz, width, gain; or a
    pair of such lists it goes between), `rough` how unsteady, `split_at` a second beat an octave under."""
    n = len(hz)
    jitter = 1.0 + rough * (2 * drift(n, 34, r, False) - 1) + rough * 0.6 * (2 * drift(n, 90, r, False) - 1)
    ph = sweep(hz * jitter)
    x = np.zeros(n)
    top = int(SR * 0.45 / max(hz.min(), 40))
    for k in range(1, min(top, 60) + 1):
        x += np.sin(k * ph + 0.3 * k) / k ** tilt * (hz * k < SR * 0.45)
    if split_at is not None:
        x *= 1.0 - split_at * (0.5 + 0.5 * np.sin(ph / 2))
    x += breath * r.standard_normal(n) * 3.0
    if isinstance(mouth, tuple):
        go = np.linspace(0, 1, n)
        return resonances(x, mouth[0]) * (1 - go) + resonances(x, mouth[1]) * go
    return resonances(x, mouth)


# ---------------------------------------------------------------- Birds of the street

def chirp(r, f=None):
    """One sparrow's chirp: up, over and down in a twentieth of a second, often two joined."""
    f = f or r.uniform(3300, 4700)
    t = r.uniform(0.045, 0.085)
    shape = [(0, f * r.uniform(0.75, 0.95)), (0.3, f * r.uniform(1.15, 1.4)), (0.65, f), (1, f * r.uniform(0.6, 0.8))]
    x = whistle(shape, t, r, (1.0, 0.25, 0.08), 0.004, 0.02, wobble=(r.uniform(90, 170), 0.03))
    if r.random() < 0.4:
        y = whistle([(0, f * 1.1), (1, f * 0.75)], t * 0.7, r, (1.0, 0.2), 0.004, 0.02)
        x = np.concatenate([x, np.zeros(secs(0.012)), y * 0.8])
    return x


@once(12, sr=32000)
def sparrow(r, take):
    """One or two sparrows on a wire."""
    n = secs(r.uniform(1.6, 3.4))
    out = np.zeros(n)
    for bird in range(1 + take % 2):
        f, t, a = r.uniform(3300, 4600), r.uniform(0.02, 0.4), r.uniform(0.5, 1.0)
        while t < n / SR - 0.2:
            add(out, secs(t), chirp(r, f * r.uniform(0.95, 1.05)), a * r.uniform(0.6, 1.0))
            t += r.choice([0.22, 0.3, 0.55]) * r.uniform(0.85, 1.2)
    return among(out, 0.10, 0.4, r, 9000)


@loop(2, 17, db=-24.0, sr=32000)
def roost(r, n, take):
    """A tree full of sparrows before sunset."""
    out = np.zeros(n)
    birds = 34 if take == 0 else 20
    for bird in range(birds):
        f, a, far_off = r.uniform(3000, 5200), r.gamma(1.5, 0.4), r.random()
        t = r.uniform(0, 1.0)
        rate = r.uniform(2.2, 4.6)
        while t < n / SR:
            if r.random() < 0.86:
                add(out, secs(t), chirp(r, f * r.uniform(0.93, 1.07)), a * r.uniform(0.4, 1.0) * (1 - 0.6 * far_off), True)
            t += 1 / rate * r.uniform(0.7, 1.4)
            if r.random() < 0.05:
                t += r.uniform(0.6, 2.0)
    return among(out, 0.35, 0.6, r, 7000, True)


@once(9)
def dove(r, take):
    """A laughing dove on a ledge: five soft notes, the middle ones up; or a collared dove's three."""
    f = r.uniform(430, 560)
    out = np.zeros(secs(4.0))
    t = 0.05
    if take % 3 != 2:
        for k, (up, long, a) in enumerate([(0.95, 0.10, 0.6), (1.10, 0.13, 0.9), (1.28, 0.16, 1.0), (1.05, 0.22, 0.9), (0.95, 0.24, 0.7)]):
            add(out, secs(t), whistle([(0, f * up * 0.9), (0.35, f * up), (1, f * up * 0.86)], long * r.uniform(0.9, 1.1), r, (1.0, 0.10, 0.04), 0.025, 0.05, 0.05), a)
            t += long + r.uniform(0.035, 0.06)
        t += 0.2
    else:
        for phrase in range(2):
            for up, long, a in ((1.0, 0.24, 0.7), (1.13, 0.5, 1.0), (0.97, 0.22, 0.6)):
                add(out, secs(t), whistle([(0, f * up * 0.92), (0.25, f * up), (0.8, f * up * 0.99), (1, f * up * 0.88)], long, r, (1.0, 0.13, 0.04), 0.04, 0.07, 0.05), a)
                t += long + 0.07
            t += r.uniform(0.35, 0.5)
    return among(out[:secs(min(t + 0.3, 4.0))], 0.16, 0.6, r, 4000)


@once(6)
def wings(r, take):
    """A few pigeons going up: claps, then the beat of it going away."""
    n = secs(r.uniform(1.6, 2.6))
    out = np.zeros(n)
    for bird in range(int(r.integers(2, 6))):
        t, rate, a = r.uniform(0.0, 0.35), r.uniform(8.0, 10.5), r.uniform(0.5, 1.0)
        k = 0
        while t < n / SR - 0.1:
            m = secs(0.05)
            puff = band(r.standard_normal(m), 250, 2600, 1) * curve(m, [(0, 0), (0.15, 1), (0.5, 0.35), (1, 0)])
            fall = np.exp(-t * 1.3)
            add(out, secs(t), puff / puff.std() * 0.3, a * fall)
            if k < 7:
                add(out, secs(t + 0.004), click(r, 0.0018, 900, 5200), a * fall * 1.6)
            t += 1 / rate * r.normal(1.0, 0.04)
            k += 1
    return among(out, 0.14, 0.4, r, 6000)


@once(8, sr=32000)
def bulbul(r, take):
    """A bulbul's short round phrase, never twice the same."""
    out = np.zeros(secs(2.4))
    t = 0.03
    base = r.uniform(1500, 2000)
    for k in range(int(r.integers(4, 8))):
        a, b, c = (base * 2 ** (r.integers(0, 9) / 12.0) for _ in range(3))
        long = r.uniform(0.07, 0.17)
        add(out, secs(t), whistle([(0, a), (0.45, b), (1, c)], long, r, (1.0, 0.16, 0.05), 0.012, 0.03, 0.02), r.uniform(0.6, 1.0))
        t += long + r.uniform(0.015, 0.07)
    return among(out[:secs(t + 0.35)], 0.14, 0.5, r, 8000)


@once(8, sr=32000)
def myna(r, take):
    """A myna in a palm: a scold, a whistle, a gurgle, in any order (the Gulf's own street bird now)."""
    out = np.zeros(secs(2.8))
    t = 0.03
    for k in range(int(r.integers(3, 6))):
        what = r.integers(3)
        if what == 0:
            n = secs(r.uniform(0.09, 0.16))
            for j in range(2):
                x = throat(np.linspace(1150, 900, n) * r.uniform(0.95, 1.1), [(2300, 500, 1.0), (3900, 900, 0.7)], r, 0.05, 0.8, 0.12) * ease(n, 0.008, 0.03)
                add(out, secs(t), x / np.abs(x).max(), 0.8)
                t += n / SR + 0.05
        elif what == 1:
            f = r.uniform(1700, 2700)
            long = r.uniform(0.14, 0.3)
            add(out, secs(t), whistle([(0, f), (0.6, f * r.uniform(1.1, 1.4)), (1, f * r.uniform(0.8, 1.1))], long, r, (1.0, 0.2), 0.015, 0.04, 0.02), 0.8)
            t += long + 0.06
        else:
            for j in range(int(r.integers(3, 6))):
                f = r.uniform(1000, 1500)
                add(out, secs(t), whistle([(0, f * 0.8), (0.5, f * 1.3), (1, f * 0.8)], 0.05, r, (1.0, 0.4, 0.2), 0.006, 0.014), 0.7)
                t += 0.065
        t += r.uniform(0.04, 0.2)
        if t > 2.3:
            break
    return among(out[:secs(min(t + 0.3, 2.8))], 0.12, 0.5, r, 8000)


@once(7)
def crow(r, take):
    """A hooded crow on an aerial, two to four calls."""
    out = np.zeros(secs(3.6))
    t = 0.05
    f = r.uniform(430, 540)
    for k in range(2 + take % 3):
        n = secs(r.uniform(0.24, 0.36))
        x = throat(f * curve(n, [(0, 0.85), (0.2, 1.05), (0.7, 1.0), (1, 0.8)]), [(1150, 260, 1.0), (1750, 300, 0.9), (2900, 600, 0.45)], r, 0.10, 0.7, 0.2, 0.35) * ease(n, 0.02, 0.09)
        add(out, secs(t), x / np.abs(x).max(), r.uniform(0.75, 1.0))
        t += n / SR + r.uniform(0.18, 0.4)
    return among(out[:secs(min(t + 0.5, 3.6))], 0.25, 0.9, r, 4500, extra=0.2)


@once(6, sr=32000)
def kite(r, take):
    """A kite turning over the river: one long note falling, and its trill."""
    f = r.uniform(2300, 2800)
    out = np.zeros(secs(2.6))
    add(out, secs(0.04), whistle([(0, f * 0.9), (0.2, f * 1.12), (1, f * 0.82)], 0.55, r, (1.0, 0.22, 0.07), 0.03, 0.05, 0.03), 0.9)
    long = r.uniform(0.7, 1.2)
    add(out, secs(0.64), whistle([(0, f * 0.95), (0.4, f * 1.03), (1, f * 0.8)], long, r, (1.0, 0.25, 0.08), 0.03, 0.2, 0.03, (r.uniform(13, 17), 0.075)), 0.8)
    return among(out[:secs(1.1 + long)], 0.22, 1.1, r, 6000, extra=0.3)


@once(10)
def gull(r, take):
    """A gull over the harbour: single cries, and the long laugh, each lower than the last."""
    out = np.zeros(secs(5.0))
    t = 0.05
    f = r.uniform(780, 1050)
    laugh = take % 2 == 0
    count = int(r.integers(6, 11)) if laugh else int(r.integers(1, 4))
    for k in range(count):
        long = r.uniform(0.16, 0.22) if laugh and k > 1 else r.uniform(0.35, 0.6)
        n = secs(long)
        up = (1.18 - 0.03 * k) if laugh else r.uniform(0.95, 1.1)
        hz = f * up * curve(n, [(0, 0.72), (0.22, 1.12), (0.6, 1.0), (1, 0.76)])
        x = throat(hz, [(1900, 420, 1.0), (3000, 600, 0.7), (4700, 900, 0.3)], r, 0.025, 0.75, 0.05) * ease(n, 0.025, 0.07)
        add(out, secs(t), x / np.abs(x).max(), r.uniform(0.7, 1.0) * (1 - 0.04 * k))
        t += long + (r.uniform(0.05, 0.09) if laugh else r.uniform(0.25, 0.8))
    return among(out[:secs(min(t + 0.4, 5.0))], 0.12, 1.2, r, 5000, extra=0.2)


@once(6, sr=32000)
def swifts(r, take):
    """Swifts screaming round the roofs at dusk, near and gone."""
    n = secs(r.uniform(2.4, 3.6))
    out = np.zeros(n)
    for bird in range(int(r.integers(3, 7))):
        t = r.uniform(0, n / SR - 1.0)
        long = r.uniform(0.45, 0.9)
        f = r.uniform(4600, 6200)
        x = whistle([(0, f * 0.85), (0.25, f * 1.08), (0.7, f), (1, f * 0.82)], long, r, (1.0, 0.3), 0.06, 0.12, 0.10, (r.uniform(105, 150), 0.04))
        add(out, secs(t), x, r.uniform(0.3, 1.0))
    e = curve(n, [(0, 0.1), (r.uniform(0.35, 0.6), 1), (1, 0.05)])
    return among(out * e, 0.2, 0.8, r, 8000)


@once(4)
def owl(r, take):
    """A scops owl in a garden: one clear note, and after three seconds again."""
    f = r.uniform(1150, 1320)
    out = np.zeros(secs(6.4))
    for k in range(2):
        add(out, secs(0.05 + 2.9 * k + r.uniform(0, 0.15)), whistle([(0, f * 0.97), (0.3, f), (1, f * 0.93)], 0.24, r, (1.0, 0.06), 0.03, 0.1, 0.01), 1.0)
    return among(out[:secs(4.6)], 0.25, 1.2, r, 5000)


@once(5, 24000)
def rooster(r, take):
    """A rooster on some roof, before it is light."""
    f = r.uniform(430, 540)
    notes = [(0.16, [(0, 0.85), (0.5, 1.15), (1, 1.05)], 0.8), (0.14, [(0, 1.1), (1, 1.25)], 0.85), (0.30, [(0, 1.25), (0.4, 1.62), (1, 1.5)], 1.0),
             (r.uniform(0.7, 1.05), [(0, 1.5), (0.15, 1.72), (0.6, 1.6), (0.85, 1.35), (1, 0.95)], 1.0)]
    out = np.zeros(secs(2.4))
    t = 0.04
    for long, shape, a in notes:
        n = secs(long)
        x = throat(f * curve(n, shape), [(1050, 260, 0.9), (1850, 350, 1.0), (3100, 600, 0.6)], r, 0.03, 0.8, 0.06) * ease(n, 0.02, 0.05 if long < 0.5 else 0.2)
        add(out, secs(t), x / np.abs(x).max(), a)
        t += long + 0.035
    return among(out[:secs(min(t + 0.4, 2.4))], 0.3, 1.2, r, 4500, extra=0.3)


# ---------------------------------------------------------------- The night's and the heat's own

@loop(3, 13, db=-27.0, sr=32000)
def cricket(r, n, take):
    """One corner's crickets, two or three of them: each a file drawn over a wing, its own note and time."""
    t = times(n)
    out = np.zeros(n)
    for insect in range(2 + take % 2):
        f = r.uniform(4100, 5000)
        whole = n / SR
        chirps = int(round(whole * r.uniform(2.0, 3.1)))   # (A whole number of chirps in the loop: no seam.)
        phase = (t * chirps / whole + r.random()) % 1.0
        pulses = int(r.integers(3, 5))
        gate = np.zeros(n)
        for k in range(pulses):
            u = (phase - 0.05 - k * 0.095) / 0.055
            gate += np.where((u > 0) & (u < 1), np.sin(np.pi * np.clip(u, 0, 1)) ** 0.7, 0)
        rest = drift(n, 0.25, r) > 0.16
        rest = low(rest.astype(float), 6, 1, True)
        cycles = round(f * whole)
        out += np.sin(2 * np.pi * cycles / whole * t + 0.3 * np.sin(2 * np.pi * 3 * t / whole)) * gate * rest * r.uniform(0.35, 1.0)
    return out + 0.02 * band(r.standard_normal(n), 3500, 6000, 2, True)


@loop(2, 15, db=-24.0, sr=32000)
def cicada(r, n, take):
    """Cicadas in a pine at noon: the whole tree swelling and sinking."""
    swell = [drift(n, 0.5, r) for _ in range(4)]
    hop = 256
    def picture(t, f):
        i = np.minimum((t[:, 0] * SR).astype(int), n - 1)
        g = 0.0
        for k, (hz, wide) in enumerate(((4300, 420), (5600, 520), (7300, 700), (8900, 900))):
            g = g + np.exp(-((f - hz) / wide) ** 2) * (0.35 + 0.65 * swell[k][i][:, None]) / (1 + 0.35 * k)
        return g
    x = fit(painted(n // hop * hop, picture, r, hop), n)
    t = times(n)
    whole = n / SR
    rasp = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * round(118 * whole) / whole * t)) * (0.6 + 0.4 * np.sin(2 * np.pi * round(3.1 * whole) / whole * t))
    return x * low(rasp, 900, 1, True)


# ---------------------------------------------------------------- Four legs

@once(7)
def cat(r, take):
    """A street cat: asking, or two of them with something to settle."""
    if take % 3 != 2:
        long = r.uniform(0.5, 0.85)
        n = secs(long)
        f = r.uniform(430, 620)
        hz = f * curve(n, [(0, 0.8), (0.3, 1.25), (0.6, 1.2), (1, 0.75)])
        x = throat(hz, ([(500, 160, 0.8), (2300, 400, 0.6), (3600, 700, 0.2)], [(1050, 250, 1.0), (1700, 300, 0.7), (3300, 700, 0.3)]), r, 0.015, 1.0, 0.03) * ease(n, 0.08, 0.2)
        return among(np.concatenate([x / np.abs(x).max(), np.zeros(secs(0.35))]), 0.2, 0.7, r, 6000)
    n = secs(r.uniform(2.0, 3.0))
    out = np.zeros(n)
    for one in range(2):
        f = r.uniform(320, 460) * (1.25 if one else 1.0)
        hz = f * (curve(n, [(0, 0.9), (0.3, 1.05), (0.55, 1.35), (0.75, 1.6), (1, 1.1)]) + 0.04 * np.sin(2 * np.pi * 5.5 * times(n) + one))
        x = throat(hz, ([(700, 180, 0.9), (1500, 300, 0.7), (3000, 600, 0.3)], [(1150, 240, 1.0), (2300, 400, 0.8), (3700, 700, 0.4)]), r, 0.04, 0.8, 0.06, 0.25)
        out += x / np.abs(x).max() * drift(n, 1.5, r, False) * 0.9
    return among(out * ease(n, 0.3, 0.3), 0.3, 0.8, r, 5000, extra=0.3)


@once(8, 24000)
def dog(r, take):
    """A dog some roofs away, a few barks at a time."""
    f = r.uniform(230, 420)
    out = np.zeros(secs(4.2))
    t = 0.05
    big = 330.0 / f
    for k in range(int(r.integers(2, 7))):
        n = secs(r.uniform(0.13, 0.2))
        hz = f * r.uniform(0.94, 1.06) * curve(n, [(0, 0.8), (0.25, 1.45), (0.6, 1.2), (1, 0.7)])
        x = throat(hz, [(620 * big ** 0.5, 180, 1.0), (1250 * big ** 0.5, 260, 0.9), (2500, 600, 0.35)], r, 0.06, 0.75, 0.16, 0.3) * ease(n, 0.012, 0.08)
        add(out, secs(t), x / np.abs(x).max(), r.uniform(0.7, 1.0))
        t += n / SR + r.choice([0.16, 0.22, 0.5]) * r.uniform(0.85, 1.2)
        if t > 3.4:
            break
    return among(out[:secs(min(t + 0.5, 4.2))], 0.45, 1.3, r, 3000, extra=0.4)


@once(5, 24000)
def goat(r, take):
    """A goat behind a mud wall."""
    out = np.zeros(secs(2.2))
    t = 0.04
    f = r.uniform(300, 480)
    for k in range(int(r.integers(1, 3))):
        long = r.uniform(0.5, 0.85)
        n = secs(long)
        shake = 1.0 + 0.055 * np.sin(2 * np.pi * r.uniform(7.5, 9.5) * times(n))
        x = throat(f * shake * curve(n, [(0, 0.95), (0.2, 1.08), (1, 0.85)]), [(750, 180, 1.0), (1650, 300, 0.8), (2700, 500, 0.4)], r, 0.03, 0.85, 0.08, 0.15)
        x *= (0.65 + 0.35 * np.sin(2 * np.pi * 8.4 * times(n))) * ease(n, 0.04, 0.15)
        add(out, secs(t), x / np.abs(x).max(), r.uniform(0.8, 1.0))
        t += long + r.uniform(0.2, 0.4)
    return among(out[:secs(min(t + 0.2, 2.2))], 0.18, 0.5, r, 5000)
