#!/usr/bin/env python3
"""The opening film's sound (tools/film): made here, note by note, with the game's own recorded weapons,
steps and winds laid in. Usage: make_sound.py <cut.json> <out.wav>  (cut.json: cut.py writes it: each
shot's name, its start and its length). Needs numpy."""
import json, os, sys, wave
import numpy as np

SR = 48000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio")
rng = np.random.default_rng(11)


def load(path):
    w = wave.open(os.path.join(ROOT, path))
    n, ch, sr, sw = w.getnframes(), w.getnchannels(), w.getframerate(), w.getsampwidth()
    raw = w.readframes(n)
    if sw == 2:
        x = np.frombuffer(raw, "<i2").astype(float) / 32768
    elif sw == 3:
        b = np.frombuffer(raw, np.uint8).reshape(-1, 3).astype(np.int32)
        x = ((b[:, 0] | b[:, 1] << 8 | b[:, 2] << 16) ^ 0x800000) - 0x800000
        x = x / 8388608.0
    else:
        x = (np.frombuffer(raw, np.uint8).astype(float) - 128) / 128
    x = x.reshape(-1, ch).mean(1)
    return np.interp(np.arange(0, len(x), sr / SR), np.arange(len(x)), x)


def low(x, hz):
    """A one-pole low pass, twice (in the frequency domain: no loop)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / hz) ** 2), len(x))


def high(x, hz):
    return x - low(x, hz)


def tone(hz, sec, kind="saw", vib=0.0):
    t = np.arange(int(sec * SR)) / SR
    ph = 2 * np.pi * hz * t + vib * np.sin(2 * np.pi * 4.6 * t)
    if kind == "sine":
        return np.sin(ph)
    return sum(np.sin(ph * k) / k for k in range(1, 14)) * 0.6


def env(n, a, r):
    e = np.ones(n)
    a, r = min(int(a * SR), n), min(int(r * SR), n)
    e[:a] *= np.linspace(0, 1, a) ** 1.5
    e[n - r:] *= np.linspace(1, 0, r) ** 1.5
    return e


class Mix:
    def __init__(self, sec):
        self.x = np.zeros((int(sec * SR) + SR * 2, 2))
        self.wet = np.zeros((int(sec * SR) + SR * 2, 2))

    def put(self, s, at, db=0.0, pan=0.0, wet=0.0):
        i = int(at * SR)
        if i < 0:
            s, i = s[-i:], 0
        s = s[: len(self.x) - i] * 10 ** (db / 20)
        for c, g in enumerate((np.sqrt(0.5 - pan / 2), np.sqrt(0.5 + pan / 2))):
            self.x[i:i + len(s), c] += s * g * 1.414
            self.wet[i:i + len(s), c] += s * g * wet * 1.414

    def out(self, sec):
        n = int(2.6 * SR)
        t = np.arange(n) / SR
        y = self.x.copy()
        for c in range(2):
            ir = rng.standard_normal(n) * np.exp(-t * 2.4)
            ir = low(high(ir, 180), 4200)
            ir /= np.sqrt((ir ** 2).sum())
            m = len(self.wet) + n
            y[:, c] += np.fft.irfft(np.fft.rfft(self.wet[:, c], m) * np.fft.rfft(ir, m), m)[: len(y)]
        y = np.tanh(y * 1.05)[: int(sec * SR)]
        f = int(1.2 * SR)
        y[-f:] *= np.linspace(1, 0, f)[:, None]
        return y / max(1e-6, np.abs(y).max()) * 0.92


def boom(size=1.0):
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    s = np.sin(2 * np.pi * (34 * t + 26 * (1 - np.exp(-t * 11)))) * np.exp(-t * 2.2)
    return s * size + low(rng.standard_normal(n), 160) * np.exp(-t * 6) * 2.0 * size


def daf(strong=True):
    """A frame drum: a deep stroke on the skin (dum) or a sharp one at its rim (tak)."""
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    if strong:
        return np.sin(2 * np.pi * (72 * t + 14 * (1 - np.exp(-t * 30)))) * np.exp(-t * 9) + low(rng.standard_normal(n), 900) * np.exp(-t * 45) * 0.8
    return high(rng.standard_normal(n), 1400) * np.exp(-t * 60) * 0.5 + np.sin(2 * np.pi * 310 * t) * np.exp(-t * 38) * 0.35


def oud(hz, sec=1.6):
    """A plucked string (Karplus-Strong, in blocks of its own length)."""
    n = int(SR / hz)
    buf = low(rng.uniform(-1, 1, n), 5200)
    out = []
    for k in range(int(sec * SR / n) + 1):
        out.append(buf)
        buf = 0.497 * (buf + np.roll(buf, 1))
    s = np.concatenate(out)[: int(sec * SR)]
    return s / np.abs(s).max() * env(len(s), 0.002, 0.3)


def radio(n):
    t = np.arange(n) / SR
    s = high(low(rng.standard_normal(n), 3400), 700) * 0.12
    s[: int(0.05 * SR)] += np.sin(2 * np.pi * 1450 * t[: int(0.05 * SR)]) * 0.35
    s[-int(0.07 * SR):] += np.sin(2 * np.pi * 980 * t[-int(0.07 * SR):]) * 0.35
    return s


# Hijaz on D: D Eb F# G A Bb C
D = 73.42
HIJAZ = [1.0, 1.0595, 1.2599, 1.3348, 1.4983, 1.5874, 1.7818, 2.0]


def main():
    cut = json.load(open(sys.argv[1]))
    at = {s["name"]: s["start"] for s in cut["shots"]}
    ln = {s["name"]: s["length"] for s in cut["shots"]}
    total = cut["total"]
    m = Mix(total)
    dark = at["blackout"] + 3.6
    # The night: its air under everything, thinner in the dark, and the dawn's wind and birds.
    night = np.resize(load("ambience/night.wav"), int(dark * SR))
    m.put(night * env(len(night), 1.5, 0.05), 0, -13)
    traffic = np.resize(load("ambience/traffic.wav"), int(dark * SR))
    m.put(low(traffic, 900) * env(len(traffic), 1.0, 0.05), 0, -20)
    if "dawn" in at:
        wind = np.resize(load("ambience/wind.wav"), int((ln["dawn"] + 3.5) * SR))
        m.put(wind * env(len(wind), 1.2, 2.0), at["dawn"] - 0.6, -9)
        birds = np.resize(load("ambience/birds.wav"), int(ln["dawn"] * SR))
        m.put(birds * env(len(birds), 1.5, 1.5), at["dawn"] + 0.4, -16)
    # A low string note that never leaves, a fifth over it, darker and nearer until the lights go.
    for hz, db, pan in ((D / 2, -15, 0), (D, -21, -0.4), (D * 1.4983, -26, 0.4)):
        s = tone(hz, dark, vib=0.12)
        t = np.arange(len(s)) / SR
        s = low(s, 420) * (0.35 + 0.65 * (t / dark) ** 1.6)
        m.put(s * env(len(s), 2.5, 0.03), 0, db, pan, 0.3)
    # The oud: a question, once over each city.
    phrase = [(0, 4), (0.42, 5), (0.84, 4), (1.3, 2), (1.72, 1), (2.2, 0)]
    for t0, up in ((1.0, 2), (at.get("neon", 9.0) + 0.1, 2)):
        for dt, k in phrase:
            m.put(oud(D * up * HIJAZ[k]), t0 + dt, -10, -0.15, 0.5)
    # The drum under them from the second city on, quicker once they are seen.
    beat = 60 / 84
    t0 = at.get("file", 5.0)
    k = 0
    while t0 + k * beat / 2 < dark - 0.4:
        now = t0 + k * beat / 2
        hot = now >= at.get("convoy", 99)
        step = k % 8
        if step in (0, 3) or (hot and step in (4, 6)):
            m.put(daf(True), now, -7 if hot else -11, 0.1, 0.25)
        elif step in (2, 6) or (hot and step in (5, 7)):
            m.put(daf(False), now, -13 if hot else -17, 0.3, 0.3)
        k += 1
    # The radio, before each word.
    for s in cut["shots"]:
        for line in s.get("lines", []):
            if line.get("radio"):
                m.put(radio(int(line["for"] * SR * 0.55)), s["start"] + line["at"], -17, -0.3)
    # Engines down the avenue: a rising growl, and by.
    if "convoy" in at:
        n = int((ln["convoy"] + 0.6) * SR)
        t = np.arange(n) / SR
        ph = 2 * np.pi * np.cumsum(46 + 10 * t / t[-1] + 2 * np.sin(t * 7)) / SR
        eng = sum(np.sin(ph * h + h) / h ** 0.8 for h in range(1, 12)) + low(rng.standard_normal(n), 700) * 1.6
        m.put(low(eng, 700) * (t / t[-1]) ** 2.0 * env(n, 0.3, 0.35), at["convoy"], -13, 0.1, 0.1)
    # The lights: a breaker for each stretch of the avenue, nearer and nearer, then nothing.
    b = at["blackout"]
    off = load("world/power_off.wav") if os.path.exists(os.path.join(ROOT, "world/power_off.wav")) else boom(0.4)
    for i in range(7):
        m.put(off, b + 0.7 + 2.9 * (1 - (1 - (i + 1) / 7) ** 0.67), -15 + i * 1.8, (-1) ** i * 0.3, 0.7)
    rise = high(rng.standard_normal(int(2.9 * SR)), 600)
    rt = np.arange(len(rise)) / len(rise)
    m.put(low(rise, 5200) * rt ** 3, b + 0.75, -17, 0, 0.2)
    m.put(boom(1.2), dark, -3, 0, 0.6)
    # The fight: the picture's own shots (cut.py takes their times from the shots' logs).
    for kind, when, pan in cut.get("bangs", []):
        name = {"rifle": "weapons/ak_close.wav", "far": "weapons/ak_far.wav", "blast": "weapons/explosion_close.wav"}[kind]
        m.put(load(name), when, {"rifle": -9, "far": -12, "blast": 0}[kind], pan, 0.35)
        if kind == "blast":
            m.put(boom(1.5), when, 0, 0, 0.8)
    for s in ("fire", "blast"):
        if s in at:
            for i in range(int(ln[s] / (beat / 2))):
                m.put(daf(i % 2 == 0), at[s] + i * beat / 2, -8 if i % 2 == 0 else -14, 0.1, 0.2)
    if "door" in at:
        m.put(load("world/knock.wav"), at["door"] + 3.0, -2, 0, 0.3)
        m.put(load("world/haven_door.wav"), at["door"] + 4.0, -4, 0, 0.3)
    # The dawn: the same phrase, answered; and the name.
    if "dawn" in at:
        a = at["dawn"]
        for hz, db, pan in ((D, -17, -0.3), (D * 1.4983, -20, 0.3), (D * 2, -22, 0.0), (D * 2.5198, -25, 0.2)):
            s = low(tone(hz, total - a + 0.3, vib=0.1), 900)
            m.put(s * env(len(s), 2.4, 1.2), a, db, pan, 0.6)
        for dt, k in [(0, 0), (0.42, 1), (0.84, 2), (1.3, 3), (1.72, 4), (2.6, 4)]:
            m.put(oud(D * 2 * HIJAZ[k], 2.4), a + 0.6 + dt, -9, -0.15, 0.6)
    if "title" in at:
        m.put(boom(1.4), at["title"] + 0.15, -1, 0, 0.9)
        for k, p in ((0, -0.3), (4, 0.3), (7, 0)):
            m.put(oud(D * 2 * HIJAZ[k], 3.0), at["title"] + 0.15 + 0.04 * k, -8, p, 0.8)
    y = (m.out(total) * 32767).astype("<i2")
    w = wave.open(sys.argv[2], "wb")
    w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes(y.tobytes())
    print("sound", round(total, 2), "s")


main()
