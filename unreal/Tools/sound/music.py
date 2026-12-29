"""Music for the cafes' radios and the lobby: our own short pieces, one pair for each region, in its maqam and
its rhythm, played here note by note: oud, qanun, santur, lyre, nay, strings, frame drum, goblet drum, riq,
iron clappers, hands. Nobody's tune, nobody's recording.

A tune is written as "step:beats" (step 1 is the maqam's own note, 0 the one under it, 8 its octave; "-" a
rest; a trailing ' tells the player to trill it, a trailing ~ to slide into it)."""

import numpy as np

from book import once
from dsp import SR, add, band, drift, ease, high, low, resonances, secs, split, struck, sweep, tail_of, times

# Cents over the maqam's own note, seven steps (the half-flat steps as they are sung, not on any piano).
MAQAM = {
    "rast": (0, 204, 355, 498, 702, 906, 1057),
    "bayati": (0, 147, 294, 498, 702, 792, 996),
    "hijaz": (0, 112, 385, 498, 702, 840, 996),
    "saba": (0, 147, 294, 385, 702, 792, 996),
    "nahawand": (0, 204, 294, 498, 702, 792, 1088),
    "maya": (0, 204, 386, 498, 702, 906, 996),
    "five": (0, 204, 498, 702, 906),   # (Five notes to the octave: Sudan.)
}


def pitch(maqam, step, tonic):
    s = MAQAM[maqam]
    k = step - 1
    return tonic * 2 ** (k // len(s) + s[k % len(s)] / 1200.0)


# ---------------------------------------------------------------- Those who play

def string(hz, seconds, r, courses, bright, ring, at, start=0.0):
    """Plucked strings by their overtones: `courses` strings nearly in tune, plucked `at` a share of their
    length (what has a knot there is not heard), the high ones dying first. `start`: a slide into the note."""
    n = secs(min(seconds, ring * 1.1))
    t = times(n)
    x = np.zeros(n)
    bend = 1.0 - start * np.exp(-t / 0.045) if start else None
    for c in range(courses):
        f = hz * (1 + (c - (courses - 1) / 2) * 0.0011 * r.uniform(0.6, 1.4))
        ph = 2 * np.pi * f * t if bend is None else sweep(f * bend)
        for k in range(1, 40):
            fk = f * k * np.sqrt(1 + 0.00006 * k * k)
            if fk > SR * 0.44:
                break
            a = abs(np.sin(np.pi * k * at)) / k ** 1.05 / np.sqrt(1 + (fk / bright) ** 2.4)
            if a < 0.002:
                continue
            x += a * np.exp(-6.91 * t / (ring / (1 + 0.13 * k + (fk / 3800.0) ** 2))) * np.sin(ph * fk / f + r.uniform(-0.3, 0.3))
    x[:secs(0.001)] *= np.linspace(0, 1, secs(0.001))
    return x / courses * ease(n, 0, 0.03)


def oud(hz, seconds, r, hard=1.0, slide=0.0):
    x = string(hz, seconds + 0.25, r, 2, 1500 + 1500 * hard, 2.2 * (110 / hz) ** 0.35, 0.17, slide)
    m = min(secs(0.02), len(x))
    pick = band(r.standard_normal(m) * np.exp(-times(m) / 0.003), 700, 5000)
    x[:m] += pick * 0.09 * hard
    return resonances(x, [(112, 45, 0.5), (205, 60, 0.7), (395, 100, 0.45), (780, 200, 0.2)], 0.7) * hard


def qanun(hz, seconds, r, hard=1.0, slide=0.0):
    return string(hz, seconds + 0.6, r, 3, 4200 + 2000 * hard, 2.4 * (220 / hz) ** 0.3, 0.11, slide) * hard * 0.9


def santur(hz, seconds, r, hard=1.0, slide=0.0):
    x = string(hz, seconds + 0.7, r, 4, 5200, 2.6 * (220 / hz) ** 0.3, 0.07, 0.0)
    m = min(secs(0.012), len(x))
    x[:m] += band(r.standard_normal(m) * np.exp(-times(m) / 0.0015), 1500, 6000) * 0.12
    return x * hard * 0.9


def lyre(hz, seconds, r, hard=1.0, slide=0.0):
    """The coast's five steel strings, and Sudan's."""
    return high(string(hz, seconds + 0.2, r, 1, 3600, 1.1, 0.24, slide), 160) * hard


def nay(hz, seconds, r, hard=1.0, slide=0.0):
    n = secs(seconds)
    t = times(n)
    shake = 1 + 0.0075 * np.sin(2 * np.pi * 5.3 * t + r.uniform(0, 6)) * np.clip((t - 0.28) / 0.3, 0, 1)
    f = hz * shake * (1 - (slide + 0.018) * np.exp(-t / 0.05))
    ph = sweep(f)
    x = np.sin(ph) + 0.30 * np.sin(2 * ph + 0.5) + 0.20 * np.sin(3 * ph) + 0.05 * np.sin(4 * ph)
    air = r.standard_normal(n)
    breath = band(air, hz * 0.9, hz * 2.6, 1)
    x = x * (1 + 0.12 * (2 * drift(n, 7, r, False) - 1)) + breath / breath.std() * 0.10 + high(air, 3000) * 0.005
    return x * ease(n, 0.07, 0.09) * hard * 0.42


def strings(hz, seconds, r, hard=1.0, slide=0.0):
    n = secs(seconds + 0.06)
    t = times(n)
    x = np.zeros(n)
    for d in (0.9968, 1.0, 1.0027):
        f = hz * d * (1 + 0.005 * np.sin(2 * np.pi * r.uniform(5.2, 6.0) * t + r.uniform(0, 6)) * np.clip(t / 0.3, 0, 1)) * (1 - (slide + 0.006) * np.exp(-t / 0.05))
        ph = sweep(f)
        x += sum(np.sin(k * ph + k) / k ** 1.05 for k in range(1, 22) if hz * k < SR * 0.42)
    return resonances(x, [(300, 120, 0.5), (480, 160, 0.5), (1100, 400, 0.5), (2700, 900, 0.35)], 0.35) * ease(n, 0.06, 0.09) * hard * 0.18


def rebab(hz, seconds, r, hard=1.0, slide=0.0):
    """One string under a bow, the desert's own: nasal, close to a voice."""
    n = secs(seconds + 0.03)
    t = times(n)
    f = hz * (1 + 0.009 * np.sin(2 * np.pi * 5.8 * t) * np.clip((t - 0.12) / 0.2, 0, 1)) * (1 - (slide + 0.02) * np.exp(-t / 0.04)) * (1 + 0.002 * r.standard_normal())
    ph = sweep(f)
    x = sum(np.sin(k * ph + 0.7 * k) / k ** 0.8 for k in range(1, 20) if hz * k < SR * 0.42) + 0.12 * r.standard_normal(n)
    return resonances(x, [(520, 140, 1.0), (980, 180, 0.9), (1750, 350, 0.5)], 0.12) * ease(n, 0.035, 0.05) * hard * 0.22


PLAYERS = {"oud": oud, "qanun": qanun, "santur": santur, "lyre": lyre, "nay": nay, "strings": strings, "rebab": rebab}


# ---------------------------------------------------------------- Those who beat

def skin(r, hz, ring, hard, slap):
    """A drum's skin: a disc's own modes, its middle or its edge struck."""
    ratios = ((1.0, 1.0), (1.59, 0.6), (2.14, 0.45), (2.30, 0.3), (2.65, 0.25), (2.92, 0.2), (3.5, 0.15), (4.2, 0.1))
    modes = [(hz * q * r.uniform(0.99, 1.01), ring / (1 + 0.9 * (q - 1)), a * (1.0 if q == 1.0 else 0.4 + slap)) for q, a in ratios]
    x = struck(modes, secs(min(ring * 1.3, 0.9)), 0.0018 if slap < 0.5 else 0.0004, r)
    m = secs(0.03)
    x[:m] += band(r.standard_normal(m) * np.exp(-times(m) / 0.004), 500 + 1500 * slap, 3000 + 4500 * slap) * (0.10 + 0.35 * slap)
    return x * hard


def beat(what, r, hard):
    """One stroke: D the middle, T the edge, k a light edge, S a slap, j the riq's cymbals, q iron clappers, c hands."""
    if what == "D":
        return skin(r, r.uniform(74, 80), 0.42, hard, 0.0) * 1.2
    if what == "d":
        return skin(r, r.uniform(92, 98), 0.3, hard, 0.05) * 0.8
    if what == "T":
        return skin(r, r.uniform(330, 350), 0.10, hard, 0.8) * 0.8
    if what == "k":
        return skin(r, r.uniform(350, 380), 0.07, hard, 0.6) * 0.38
    if what == "S":
        return skin(r, r.uniform(240, 260), 0.08, hard, 1.2) * 0.8
    if what in "jq":
        base = (5200, 6900, 8800, 11200) if what == "j" else (1900, 3100, 4600, 6400)
        x = np.zeros(secs(0.22))
        for k in range(5 if what == "j" else 2):
            modes = split([(f * r.uniform(0.96, 1.04), (0.10 if what == "j" else 0.05), r.uniform(0.5, 1)) for f in base], r)
            add(x, secs(r.uniform(0, 0.012) if what == "j" else 0.016 * k), struck(modes, secs(0.16), 0.00008, r), 0.12 if what == "j" else 0.16)
        return x * hard
    x = np.zeros(secs(0.09))
    for k in range(6):   # (Hands: six men, not quite together.)
        m = secs(0.03)
        add(x, secs(r.uniform(0, 0.018)), band(r.standard_normal(m) * np.exp(-times(m) / 0.005), r.uniform(700, 1100), 3400), 0.14)
    return x * hard


# ---------------------------------------------------------------- The pieces

def read(tune):
    out = []
    for w in tune.split():
        step, long = w.split(":")
        mark = long[-1] if long[-1] in "'~" else ""
        out.append((None if step == "-" else int(step), float(long.rstrip("'~")), mark))
    return out


def length(tune):
    return sum(q for _, q, _ in read(tune))


class Band:
    """A hall with its players: each a place from left to right, all laid down as they play."""

    def __init__(self, seconds, r, maqam, tonic, tempo, swing=0.0):
        self.n, self.r, self.maqam, self.tonic, self.beat_, self.swing = secs(seconds), r, maqam, tonic, 60.0 / tempo, swing
        self.sound = np.zeros((2, self.n))
        self.end = 0.0

    def put(self, at, x, side, a):
        left, right = np.cos((side + 1) * np.pi / 4), np.sin((side + 1) * np.pi / 4)
        add(self.sound[0], secs(at), x, a * left)
        add(self.sound[1], secs(at), x, a * right)
        self.end = max(self.end, at + len(x) / SR)

    def play(self, who, tune, at, side=0.0, a=1.0, octave=0, follow=False):
        """`tune` from beat `at`. `follow`: a second player on the same tune: a hair later, plainer or with
        his own turns, as two men play one line."""
        r, q = self.r, self.beat_
        late = r.uniform(0.012, 0.022) if follow else 0.0
        for i, (step, long, mark) in enumerate(read(tune)):
            if step is not None:
                f = pitch(self.maqam, step, self.tonic) * 2.0 ** octave
                t = at * q + late + r.normal(0, 0.006)
                hard = (1.0 if abs(at % 2) < 0.01 else 0.82) * r.uniform(0.88, 1.08)
                make = PLAYERS[who]
                plucked = who in ("oud", "qanun", "santur", "lyre")
                slide = 0.055 if mark == "~" else 0.0
                if mark == "'" and long * q > 0.2:
                    over = pitch(self.maqam, step + 1, self.tonic) * 2.0 ** octave
                    if plucked:
                        # The plectrum going to and fro (oud), or the note and its neighbour (qanun).
                        rate = r.uniform(10.5, 12.5)
                        count = max(int(long * q * rate), 2)
                        for k in range(count):
                            g = f if who in ("oud", "lyre") or k % 2 == 0 else over
                            self.put(t + k / rate, make(g, 0.25 if k < count - 1 else 0.5, r, hard * (0.55 + 0.3 * k / count)), side, a)
                    else:
                        short = 0.085
                        for k, g in enumerate((f, over, f, over)):
                            self.put(t + k * short, make(g, short + 0.05, r, hard * 0.85), side, a)
                        self.put(t + 4 * short, make(f, max(long * q - 4 * short, 0.1), r, hard), side, a)
                else:
                    if plucked and not follow and long >= 1.0 and r.random() < 0.35:   # (A grace note, struck and left.)
                        self.put(t - 0.055, make(pitch(self.maqam, step + r.choice([1, -1]), self.tonic) * 2.0 ** octave, 0.1, r, hard * 0.5), side, a)
                    self.put(t, make(f, long * q, r, hard, slide), side, a)
                    if plucked and long >= 2.0:   # (A long note is not left to die: the octave under it, then again.)
                        self.put(t + q, make(f / 2 if who == "oud" else f, long * q - q, r, hard * 0.45), side, a)
            at += long
        return at

    def rhythm(self, pattern, step, at, beats, side=0.0, a=1.0, fill=True):
        """`pattern` a stroke a `step` of a beat, round and round for `beats`; the last bar turns over."""
        r = self.r
        k, t = 0, at
        while t < at + beats - 1e-6:
            c = pattern[k % len(pattern)]
            last = fill and t >= at + beats - len(pattern) * step / 2 and beats > 2 * len(pattern) * step
            if c == "." and r.random() < (0.35 if last else 0.10):
                c = "k"
            if c != ".":
                late = self.swing * self.beat_ * step if k % 2 else 0.0
                self.put(t * self.beat_ + late + r.normal(0, 0.004), beat(c, r, r.uniform(0.82, 1.05)), side, a)
            t += step
            k += 1

    def drone(self, who, step, at, beats, every, side=0.0, a=0.4, octave=-1):
        t = at
        while t < at + beats - 1e-6:
            self.put(t * self.beat_ + self.r.normal(0, 0.005), PLAYERS[who](pitch(self.maqam, step, self.tonic) * 2.0 ** octave, every * self.beat_, self.r, 0.8), side, a)
            t += every

    def hall(self, wet, seconds):
        n = min(self.n, secs(self.end + seconds * 0.6))
        size = 1 << int(np.ceil(np.log2(n + secs(seconds * 1.2))))
        dry = self.sound[:, :n]
        out = []
        for ear in range(2):
            ir = tail_of(seconds, self.r, 5200, 180, 0.012)
            other = dry[ear] * 0.7 + dry[1 - ear] * 0.3
            out.append(dry[ear] + wet * np.fft.irfft(np.fft.rfft(other, size) * np.fft.rfft(ir, size), size)[:n])
        return np.stack(out)


def taqsim(b, who, phrases, side=0.0, a=1.0):
    """One player alone, in no measure: each phrase its own breath. `phrases`: (tune, seconds a beat, rest after)."""
    keep, t = b.beat_, 0.3
    for tune, slow, rest in phrases:
        b.beat_ = slow
        end = b.play(who, tune, t / slow, side, a)
        t = end * slow + rest
    b.beat_ = keep
    return t / keep


def gulf(r, take):
    """Bayati on D, the sea's rhythm with hands in it; the second slower, the lyre's."""
    b = Band(120, r, "bayati", 146.8, (104, 84)[take], 0.05)
    a = "5:1 5:0.5 6:0.5 5:0.5 4:0.5 3:1 4:1 3:0.5 2:0.5 1:2 " if take == 0 else "1:1 2:0.5 3:0.5 4:2' 5:0.5 4:0.5 3:0.5 2:0.5 3:2 "
    c = "8:1.5 7:0.5 6:0.5 5:0.5 6:1 5:0.5 4:0.5 3:0.5 4:0.5 5:2' " if take == 0 else "4:1 4:0.5 5:0.5 6:1 5:1 4:0.5 3:0.5 4:0.5 3:0.5 2:2 "
    z = "3:0.5 4:0.5 3:0.5 2:0.5 1:1 2:1 3:0.5 2:0.5 1:3 " if take == 0 else "3:0.5 2:0.5 1:0.5 0:0.5 1:1 3:1 2:0.5 3:0.5 2:0.5 1:2.5 "
    t = taqsim(b, "oud", [("1:2 2:1 3:1 4:3' 3:0.7 2:0.7 1:2", 0.30, 0.7), ("4:1 5:1 6:1 5:3' 4:0.7 3:0.7 4:0.7 3:0.7 2:1 1:4", 0.27, 0.8)], -0.2)
    t = np.ceil(t)
    drum, hands = ("D..kD.T.", "..c...cc") if take == 0 else ("D...T.D.D...T...", "....c.......c.c.")
    for round_, (one, two) in enumerate(((a, z), (a, z), (c, z), (a, z), (c, z), (a, z))):
        line = one + two
        long = length(line)
        b.rhythm(drum, 0.5 if take == 0 else 0.25, t, long, 0.1, 0.5)
        b.rhythm("k.kkk.kk", 0.25, t, long, -0.35, 0.22)
        if round_ > 0:
            b.rhythm(hands, 0.5 if take == 0 else 0.25, t, long, 0.45, 0.5, False)
        b.play("oud", line, t, -0.25, 0.9)
        if round_ in (1, 3, 5):
            b.play("qanun" if take == 0 else "lyre", line, t, 0.35, 0.42, 1, True)
        if round_ >= 2:
            b.play("strings", line, t, 0.1, 0.55, 1, True)
        b.drone("oud", 1, t, long, 4, -0.25, 0.45)
        t += long
    return b.hall(0.30, 1.3)


def najd(r, take):
    """The desert's: a one-string fiddle over frame drums that turn slowly in six."""
    b = Band(120, r, "rast" if take == 0 else "bayati", 130.8 if take == 0 else 146.8, (92, 76)[take])
    a = "1:1 1:0.5 2:1 3:0.5 3:1 2:0.5 1:1.5 " if take == 0 else "4:1.5 3:0.5 4:0.5 5:0.5 4:1 3:0.5 2:1.5 "
    c = "3:1 4:0.5 5:1.5 4:0.5 3:0.5 2:0.5 3:1.5 " if take == 0 else "5:1.5' 4:0.5 3:0.5 4:0.5 3:1 2:0.5 3:1.5 "
    z = "2:0.5 3:0.5 2:0.5 1:1 0:0.5 1:3 " if take == 0 else "2:0.5 3:0.5 2:0.5 1:1 2:0.5 1:3 "
    t = taqsim(b, "rebab", [("1:1 2:1 3:4' 2:1 3:0.6 2:0.6 1:3", 0.32, 0.6), ("3:1~ 4:1 5:5' 4:1 3:1 2:1 1:4", 0.30, 0.6)], 0.0, 0.9)
    t = np.ceil(t)
    for round_ in range(7 if take == 0 else 6):
        line = (a + z) if round_ % 3 != 2 else (c + z)
        long = length(line)
        for man, side in enumerate((-0.6, 0.0, 0.6)):
            b.rhythm(("D..T.k", "d..k.k", "D....T")[man] if round_ or man == 1 else "D.....", 0.5, t, long, side, (0.42, 0.34, 0.36)[man], man == 0)
        if round_ >= 2:
            b.rhythm("...c.c", 0.5, t, long, 0.3, 0.4, False)
        b.play("rebab", line, t, 0.0, 0.95, 0)
        if round_ in (2, 3, 5, 6):
            b.play("oud", line, t, -0.35, 0.55, 0, True)
        t += long
    return b.hall(0.22, 1.6)


def hijaz(r, take):
    """The Red Sea's lyre, quick, with a goblet drum; maqam Hijaz on D."""
    b = Band(120, r, "hijaz", 146.8, (118, 96)[take], 0.04)
    a = "1:0.5 2:0.5 3:1 3:0.5 4:0.5 5:1 4:0.5 3:0.5 2:0.5 3:0.5 2:0.5 1:1.5 " if take == 0 else "5:1 4:0.5 3:0.5 4:1' 3:0.5 2:0.5 3:0.5 2:0.5 1:1 2:0.5 1:1.5 "
    c = "5:0.5 5:0.5 6:0.5 5:0.5 4:0.5 5:0.5 4:0.5 3:0.5 4:1 3:0.5 2:0.5 3:2' " if take == 0 else "8:1 7:0.5 6:0.5 5:1' 6:0.5 5:0.5 4:0.5 3:0.5 4:0.5 5:0.5 3:2 "
    z = "3:0.5 4:0.5 3:0.5 2:0.5 1:0.5 0:0.5 1:1 2:0.5 3:0.5 2:0.5 1:2.5 "
    t = 1.0
    b.play("lyre", "1:0.5 5:0.5 1:0.5 5:0.5 3:0.5 5:0.5 1:1 " * 2, t, -0.2, 0.9)
    t += 8
    for round_ in range(8 if take == 0 else 6):
        line = (a + z) if round_ % 4 != 2 else (c + z)
        long = length(line)
        b.rhythm("D.TkD.T." if take == 0 else "D.kTk.D.T.k.", 0.5, t, long, 0.15, 0.55)
        b.rhythm("c..c..c.", 0.5, t, long, 0.5, 0.42 if round_ % 2 else 0.0, False)
        b.play("lyre", line, t, -0.25, 0.95, 1 if round_ % 4 == 3 else 0)
        if round_ >= 1:
            b.play("oud", line, t, 0.2, 0.6, 0, True)
        if round_ >= 3:
            b.play("nay", line, t, 0.35, 0.5, 1, True)
        t += long
    return b.hall(0.26, 1.2)


def egypt(r, take):
    """Cairo's: a small orchestra, Rast on C over maqsum, or Bayati slow over a big beat."""
    b = Band(125, r, "rast" if take == 0 else "bayati", 130.8 if take == 0 else 146.8, (100, 80)[take], 0.05)
    a = "5:0.5 5:0.5 6:0.5 5:0.5 4:0.5 3:0.5 4:1 3:0.5 4:0.5 3:0.5 2:0.5 1:2 " if take == 0 else "1:0.5 3:0.5 4:1 4:0.5 5:0.5 4:0.5 3:0.5 4:0.5 3:0.5 2:0.5 3:0.5 1:2 "
    c = "8:1 8:0.5 9:0.5 8:0.5 7:0.5 6:0.5 7:0.5 6:0.5 5:0.5 6:0.5 5:0.5 5:2' " if take == 0 else "8:1 7:0.5 6:0.5 7:1 6:0.5 5:0.5 6:0.5 5:0.5 4:0.5 5:0.5 4:2' "
    z = "3:0.5 4:0.5 5:0.5 4:0.5 3:0.5 2:0.5 3:0.5 2:0.5 1:1 -1:0.5 0:0.5 1:2 " if take == 0 else "4:0.5 3:0.5 2:0.5 3:0.5 2:0.5 1:0.5 0:0.5 2:0.5 1:1 0:0.5 2:0.5 1:2 "
    t = taqsim(b, "qanun", [("1:0.7 2:0.7 3:0.7 4:0.7 5:4' 4:0.7 3:0.7 2:0.7 1:3", 0.26, 0.5), ("5:0.7 6:0.7 7:0.7 8:4' 7:0.7 6:0.7 5:0.7 4:0.7 3:0.7 2:0.7 1:4", 0.24, 0.6)], 0.3, 0.75)
    t = np.ceil(t)
    drum = "DT.TD.T." if take == 0 else "D.kTk.T.D...T.k."
    for round_ in range(6 if take == 0 else 5):
        line = (a + z) if round_ % 3 != 2 else (c + z)
        long = length(line)
        b.rhythm(drum, 0.5, t, long, 0.1, 0.6)
        b.rhythm("j.jjj.jj", 0.25 if take else 0.5, t, long, 0.45, 0.32, False)
        half = length(a if round_ % 3 != 2 else c)
        b.play("strings", line, t, -0.35, 0.75, 1)
        b.play("strings", line, t, 0.35, 0.45, 0, True)
        if round_ % 2 == 1:
            b.play("nay", line, t, 0.0, 0.55, 1, True)
        b.play("qanun", line, t, 0.4, 0.45, 1, True)
        b.play("oud", line, t, -0.1, 0.5, 0, True)
        # (The answer in the gap the tune leaves.)
        b.play("qanun", "5:0.25 6:0.25 7:0.25 8:0.25 7:0.25 6:0.25 5:0.25 4:0.25", t + half - 1.75, 0.45, 0.4, 1)
        t += long
    return b.hall(0.34, 1.5)


def levant(r, take):
    """Damascus and Beirut: a sama'i of ten beats in Nahawand; and a light one in two."""
    b = Band(125, r, "nahawand", 130.8, (126, 112)[take], 0.03)
    if take == 0:
        a = "5:1 4:0.5 3:0.5 4:1 3:1 2:1 3:0.5 2:0.5 1:1 0:1 1:2 "
        c = "5:0.5 6:0.5 5:1 8:2' 7:1 6:0.5 5:0.5 6:1 5:2 4:1 "
        e = "3:1 4:0.5 5:0.5 4:1 3:0.5 2:0.5 1:1 2:1 3:0.5 2:0.5 1:3 "
        drum, step = "D..T.DDT..", 1.0
        order = (a, e, a, e, c, e, c, e, a, e)
    else:
        a = "1:0.5 3:0.5 5:0.5 5:0.5 6:0.5 5:0.5 4:0.5 3:0.5 4:0.5 4:0.5 5:0.5 4:0.5 3:0.5 2:0.5 1:1 "
        c = "8:1 7:0.5 8:0.5 9:0.5 8:0.5 7:0.5 6:0.5 5:0.5 6:0.5 5:0.5 4:0.5 5:2' "
        e = "3:0.5 4:0.5 3:0.5 2:0.5 3:0.5 2:0.5 1:0.5 0:0.5 1:0.5 2:0.5 3:0.5 2:0.5 1:2 "
        drum, step = "D.kTk.T.", 0.5
        order = (a, e, a, e, c, e, a, e, c, e, a, e)
    t = taqsim(b, "oud", [("1:1 2:1 3:1 5:4' 4:0.7 3:0.7 2:0.7 1:3", 0.27, 0.7), ("5:0.7 6:0.7 5:0.7 4:0.7 3:3' 2:0.7 1:0.7 0:0.7 1:4", 0.27, 0.6)], -0.2)
    t = np.ceil(t)
    for round_, line in enumerate(order):
        long = length(line)
        b.rhythm(drum, step, t, long, 0.1, 0.5)
        b.rhythm("j.j.jj.j.j" if take == 0 else "jjj.jj.j", step, t, long, 0.4, 0.3, False)
        b.play("qanun", line, t, 0.35, 0.6, 1)
        b.play("oud", line, t, -0.25, 0.75, 0, True)
        if round_ % 4 in (2, 3):
            b.play("nay", line, t, 0.1, 0.6, 1, True)
        if round_ >= len(order) // 2:
            b.play("strings", line, t, -0.1, 0.5, 1, True)
        t += long
    return b.hall(0.34, 1.6)


def iraq(r, take):
    """Baghdad: a hammered santur, Saba over a limping ten; and Bayati in a slow four."""
    b = Band(125, r, "saba" if take == 0 else "bayati", 146.8, (190, 88)[take])
    if take == 0:
        a = "1:1 2:1 3:1 4:2' 3:1 2:1 3:1 2:1 1:1 "
        c = "4:2 3:1 4:1 5:1 4:1 3:1 2:1 3:2' "
        e = "3:1 2:1 3:1 4:1 3:1 2:1 1:1 2:1 1:2 "
        drum, step = "D..T.D.T..", 1.0
        order = (a, e, a, e, c, e, c, e, a, e, c, e, a, e)
    else:
        a = "4:1 3:0.5 4:0.5 5:1' 4:0.5 3:0.5 4:0.5 3:0.5 2:0.5 1:0.5 2:2 "
        c = "5:1 6:0.5 5:0.5 8:1.5' 7:0.5 6:0.5 5:0.5 6:0.5 5:0.5 4:2 "
        e = "3:0.5 4:0.5 3:0.5 2:0.5 1:1 0:0.5 2:0.5 1:0.5 2:0.5 3:0.5 2:0.5 1:2 "
        drum, step = "D..kT...D.D.T.k.", 0.25
        order = (a, e, a, e, c, e, a, e, c, e)
    t = taqsim(b, "santur", [("1:1 2:1 3:1 4:4' 3:0.8 2:0.8 1:3", 0.25, 0.7), ("4:0.8 5:0.8 4:0.8 3:0.8 4:3' 3:0.8 2:0.8 3:0.8 2:0.8 1:4", 0.24, 0.7)], 0.1, 0.9)
    t = np.ceil(t)
    for round_, line in enumerate(order):
        long = length(line)
        b.rhythm(drum, step, t, long, -0.1, 0.5)
        b.rhythm("j..j.j.j.j" if take == 0 else "j.jjj.jj", step, t, long, 0.45, 0.26, False)
        b.play("santur", line, t, 0.15, 0.8, 1)
        if round_ >= 2:
            b.play("rebab", line, t, -0.35, 0.5, 1, True)
        if round_ % 4 >= 2:
            b.play("oud", line, t, -0.2, 0.6, 0, True)
        t += long
    return b.hall(0.28, 1.4)


def maghreb(r, take):
    """Algiers and Tripoli: strings and oud together, a six with iron clappers; and a slow one."""
    b = Band(125, r, "maya" if take == 0 else "hijaz", 146.8, (132, 92)[take])
    a = "5:1 5:0.5 6:1 5:0.5 4:1 3:0.5 4:1.5 " if take == 0 else "3:1 4:0.5 5:1.5' 4:0.5 3:0.5 2:0.5 3:1.5 "
    c = "8:1 7:0.5 8:1.5 6:1 7:0.5 5:1.5 " if take == 0 else "5:1 6:0.5 5:1 4:0.5 5:0.5 4:0.5 3:0.5 4:1.5 "
    z = "3:1 4:0.5 3:0.5 2:0.5 1:0.5 2:0.5 0:0.5 1:2 " if take == 0 else "3:0.5 4:0.5 3:0.5 2:1 1:0.5 2:0.5 0:0.5 1:2 "
    t = taqsim(b, "oud", [("1:0.8 2:0.8 3:0.8 5:3' 4:0.8 3:0.8 2:0.8 1:3", 0.26, 0.6), ("5:0.8 6:0.8 8:3' 7:0.8 6:0.8 5:0.8 4:0.8 3:0.8 2:0.8 1:4", 0.24, 0.6)], -0.25)
    t = np.ceil(t)
    for round_ in range(11 if take == 0 else 8):
        line = (a + z) if round_ % 4 != 2 else (c + z)
        long = length(line)
        b.rhythm("D.TT.k" if take == 0 else "D..T.k", 0.5, t, long, 0.05, 0.52)
        if round_ >= 1:
            b.rhythm("q.qq.q", 0.5, t, long, 0.5, 0.42, False)
        b.play("strings", line, t, 0.25, 0.75, 1)
        b.play("oud", line, t, -0.3, 0.85, 0, True)
        if round_ % 2 == 1:
            b.play("lyre", line, t, -0.05, 0.4, 1, True)
        b.drone("oud", 1, t, long, 3, -0.3, 0.4)
        t += long
    return b.hall(0.28, 1.3)


def sudan(r, take):
    """Khartoum: five notes, a lyre and strings, a drum that leans forward."""
    b = Band(125, r, "five", 146.8, (112, 90)[take], 0.08)
    a = "4:0.5 5:0.5 6:1 5:0.5 4:0.5 3:1 4:0.5 3:0.5 2:0.5 3:0.5 2:2 " if take == 0 else "6:1 5:0.5 4:0.5 5:1 4:0.5 3:0.5 4:0.5 3:0.5 2:0.5 1:0.5 2:2 "
    c = "6:0.5 6:0.5 7:0.5 6:0.5 8:1 7:0.5 6:0.5 5:0.5 6:0.5 5:0.5 4:0.5 5:2' " if take == 0 else "8:1.5 7:0.5 6:0.5 7:0.5 6:0.5 5:0.5 6:0.5 5:0.5 4:0.5 5:0.5 4:2' "
    z = "4:0.5 5:0.5 4:0.5 3:0.5 2:0.5 3:0.5 2:0.5 1:0.5 0:0.5 2:0.5 1:1 1:2 "
    t = 1.0
    b.play("lyre", "1:0.5 3:0.5 4:0.5 3:0.5 6:0.5 4:0.5 3:0.5 2:0.5 " * 2, t, -0.2, 0.9)
    t += 8
    for round_ in range(7 if take == 0 else 5):
        line = (a + z) if round_ % 3 != 2 else (c + z)
        long = length(line)
        b.rhythm("D..TD.T." if take == 0 else "D..T..D.D..T.T..", 0.5 if take == 0 else 0.25, t, long, 0.1, 0.56)
        b.rhythm("k.kk.kk.", 0.5, t, long, -0.45, 0.3)
        b.rhythm("..c...c.", 0.5, t, long, 0.5, 0.42 if round_ % 2 else 0.0, False)
        b.play("strings", line, t, 0.3, 0.8, 1)
        b.play("lyre", line, t, -0.25, 0.7, 1, True)
        if round_ >= 2:
            b.play("oud", line, t, -0.05, 0.5, 0, True)
        b.drone("oud", 1, t, long, 2, 0.0, 0.4)
        t += long
    return b.hall(0.26, 1.2)


REGIONS = {"gulf": gulf, "najd": najd, "hijaz": hijaz, "egypt": egypt, "levant": levant, "iraq": iraq, "maghreb": maghreb, "sudan": sudan}


def small_speaker(x, r):
    """What comes out of a shop's old set: no bottom, no top, a paper cone that gives a little, a mains hum."""
    m = x.mean(axis=0)
    m = m / (np.abs(m).max() + 1e-9)
    m = np.tanh(2.2 * band(m, 240, 5200, 2)) / 2.2
    m = resonances(m, [(420, 160, 0.5), (1450, 500, 0.7), (3100, 900, 0.5)], 0.75)
    t = times(len(m))
    return m + m.std() * (0.012 * np.sin(2 * np.pi * 100 * t) + 0.010 * band(r.standard_normal(len(m)), 500, 5000))


def put():
    for name, piece in REGIONS.items():
        def make(r, take, piece=piece):
            return small_speaker(piece(r, take), r)
        make.__name__ = "radio_" + name
        once(2, 16000, db=-20.0, folder="Radio", whole=True)(make)


put()



@once(3, 32000, db=-17.0, folder="Lobby", whole=True)
def lobby_maqam(r, take):
    """The lobby's: three of the pieces as they were played, in their hall."""
    piece, which = ((levant, 0), (gulf, 1), (egypt, 0))[take]
    return piece(r, which)
