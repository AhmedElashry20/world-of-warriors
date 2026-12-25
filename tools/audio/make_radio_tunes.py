#!/usr/bin/env python3
"""What the radios by the city's shops play (scenes/maps/radios.gd): two tunes written for this game and played
here note by note, an oud, a qanun, a line of violins and a frame drum, heard through an old set's small
speaker. Our own melodies, no recording and no known song. 24 kHz mono, each a whole number of bars, so
that they go round without a seam.   Needs numpy."""
import os
import wave
import numpy as np

SR = 24000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets/audio/ambience")
rng = np.random.default_rng(1970)


def low(x, hz):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / hz) ** 2), len(x))


def high(x, hz):
    return x - low(x, hz)


def pluck(hz, sec, bright, ring):
    """A plucked string (Karplus-Strong), tuned to the fraction of a sample."""
    n = SR / hz
    m = int(n)
    buf = low(rng.uniform(-1, 1, m), bright)
    buf -= buf.mean()
    out = []
    for _ in range(int(sec * SR / m) + 2):
        out.append(buf)
        buf = ring * 0.5 * (buf + np.roll(buf, 1))
    s = np.concatenate(out)
    # (Read a little faster or slower: the string's length is not a whole number of samples.)
    s = np.interp(np.arange(int(sec * SR)) * (m + 0.5) / n, np.arange(len(s)), s)
    k = min(len(s), int(0.05 * SR))
    s[-k:] *= np.linspace(1, 0, k)
    return s / max(1e-6, np.abs(s).max())


def oud(hz, sec):
    s = pluck(hz, sec, 3200, 0.994) + 0.5 * pluck(hz * 1.0018, sec, 2600, 0.994)
    t = np.arange(len(s)) / SR
    # The belly of the oud, and the plectrum's tick.
    return s + low(s, 260) * 0.8 + high(rng.normal(size=len(s)), 1800) * np.exp(-t / 0.004) * 0.10


def qanun(hz, sec):
    return pluck(hz, sec, 7000, 0.997) + 0.6 * pluck(hz * 1.0025, sec, 7000, 0.997)


def violins(hz, sec):
    n = int(sec * SR)
    t = np.arange(n) / SR
    s = np.zeros(n)
    for d, a in ((0.9965, 0.8), (1.0, 1.0), (1.0031, 0.8)):
        ph = 2 * np.pi * hz * d * t + 0.11 * np.sin(2 * np.pi * rng.uniform(5.1, 5.9) * t + rng.uniform(0, 6)) * np.clip(t / 0.25, 0, 1)
        s += a * sum(np.sin(ph * k) / k ** 1.15 for k in range(1, 10))
    e = np.clip(t / 0.09, 0, 1) * np.clip((sec - t) / 0.12, 0, 1)
    return s * e / 3


def dum():
    t = np.arange(int(0.5 * SR)) / SR
    return np.sin(2 * np.pi * (82 * t + 1.1 * (1 - np.exp(-t * 32)))) * np.exp(-t * 9) + low(rng.normal(size=len(t)), 800) * np.exp(-t * 60) * 0.8


def tak(soft=1.0):
    t = np.arange(int(0.22 * SR)) / SR
    return (high(rng.normal(size=len(t)), 1500) * np.exp(-t * 55) * 0.5 + np.sin(2 * np.pi * 330 * t) * np.exp(-t * 42) * 0.45) * soft


def riq(soft):
    t = np.arange(int(0.16 * SR)) / SR
    return high(rng.normal(size=len(t)), 5200) * np.exp(-t * 38) * 0.30 * soft


class Tune:
    """`steps`: the scale's degrees in semitones; a bar has eight eighths; "." holds the note, "-" rests."""

    def __init__(self, root, steps, bpm, bars):
        self.root, self.steps, self.e = root, steps, 60.0 / bpm / 2
        self.n = int(round(bars * 8 * self.e * SR))
        self.x = np.zeros(self.n)

    def hz(self, degree):
        o, d = divmod(degree, 7)
        return self.root * 2 ** ((self.steps[d] + 12 * o) / 12)

    def put(self, s, at, amp):
        i = int(at * SR) % self.n
        # (Round the end into the beginning: a loop.)
        idx = (i + np.arange(len(s))) % self.n
        np.add.at(self.x, idx, s * amp)

    def line(self, bars, start, play, amp, octave=0, trill=True):
        notes = []
        for b, bar in enumerate(bars):
            for k, c in enumerate(bar.split()):
                if c == ".":
                    notes[-1][1] += 1
                elif c != "-":
                    notes.append([int(c) + 7 * octave, 1, (start + b) * 8 + k])
        for d, long_, at in notes:
            when = at * self.e + rng.normal(0, 0.006)
            sec = long_ * self.e
            if trill and long_ >= 3:
                # A long note on the oud is kept up with the plectrum, quicker and softer.
                self.put(play(self.hz(d), 0.7), when, amp)
                k = 1
                while k * self.e / 3 < sec - 0.05:
                    self.put(play(self.hz(d), 0.5), when + k * self.e / 3, amp * (0.34 + 0.12 * (k % 3 == 0)))
                    k += 1
            else:
                if trill and long_ == 1 and rng.random() < 0.18:
                    self.put(play(self.hz(d + 1), 0.12), when - 0.05, amp * 0.4)
                self.put(play(self.hz(d), max(sec * 1.7, 0.35) if trill else sec), when, amp * rng.uniform(0.85, 1.05))

    def drums(self, bars, pattern, amp):
        for b in range(bars):
            for k, c in enumerate(pattern):
                at = (b * 8 + k) * self.e + rng.normal(0, 0.004)
                if c == "D":
                    self.put(dum(), at, amp)
                elif c == "T":
                    self.put(tak(), at, amp * 0.8)
                elif c == "t":
                    self.put(tak(0.5), at, amp * 0.7)
                self.put(riq(1.0 if k % 2 == 0 else 0.6), at, amp * 0.8)
            if b % 4 == 3:
                for j in range(4):
                    self.put(tak(0.5 + 0.12 * j), (b * 8 + 6) * self.e + j * self.e / 2, amp * 0.6)

    def save(self, name):
        x = self.x / np.abs(self.x).max()
        # The set: a small paper speaker in a wooden box, a valve pushed a little, the station's breath.
        two = np.concatenate([x, x])
        y = np.tanh(high(low(two, 3300), 330) * 3.2)
        y = high(low(y, 3800), 260) + low(high(y, 480), 900) * 0.6
        y = y[self.n // 2: self.n // 2 + self.n]
        y = np.roll(y, self.n // 2)
        t = np.arange(self.n) / SR
        y /= np.abs(y).max()
        hiss = high(low(rng.normal(size=self.n), 3600), 900)
        y = y * (1.0 + 0.05 * np.sin(2 * np.pi * round(self.n / SR * 0.3) * t / t[-1])) + hiss * 0.012
        y = y / np.abs(y).max() * 0.8
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((y * 32767).astype("<i2").tobytes())
        print(name, "%.1f s" % (self.n / SR))


def evening():
    """In Hijaz: the evening, unhurried."""
    m = Tune(146.83, [0, 1, 4, 5, 7, 8, 10], 88, 16)
    a = ["0 . 1 2 3 . 2 1", "2 3 4 . 4 5 4 3", "3 4 5 4 3 2 1 2", "1 . 0 . . . -3 0",
         "0 2 3 4 . 5 4 .", "6 5 4 5 4 3 . 2", "3 2 1 3 2 1 0 1", "0 . . . 0 . - -"]
    b = ["7 . 7 6 5 . 4 .", "5 6 7 8 7 . 6 5", "4 5 6 5 4 3 2 3", "4 . . . 4 5 4 .",
         "3 . 4 5 4 3 2 .", "2 3 4 3 2 1 2 .", "1 2 3 2 1 0 1 .", "0 . -3 . 0 . . ."]
    m.line(a + b, 0, oud, 0.9)
    m.line(a[4:], 4, qanun, 0.22, 1)
    m.line(b, 8, qanun, 0.26, 1)
    m.line(["- - - - - - - -", "- - - - - - - -", "- - - - - - - -", "- - - - 7 6 5 4"], 0, violins, 0.30, 0, False)
    m.line(["7 . . . . . 4 .", "7 . . . 8 . 7 .", "4 . . . . . 2 .", "4 . . . 7 6 5 4", "3 . . . . . 2 .", "2 . . . . . 1 .", "1 . . . . . . .", "0 . . . 4 3 2 1"], 8, violins, 0.24, 1, False)
    m.drums(16, "DT-TD-T-", 0.55)
    m.save("radio_1")


def road():
    """In Bayati, its second degree a quarter-tone low: a song for the road, quicker."""
    m = Tune(130.81, [0, 1.5, 3, 5, 7, 8, 10], 104, 16)
    a = ["3 3 4 3 2 . 1 0", "1 2 3 . 3 4 3 2", "2 . 3 4 5 4 3 2", "3 . . . 2 3 2 1",
         "0 . 1 2 3 2 1 .", "2 3 4 3 2 1 0 -1", "0 1 2 1 0 -1 -2 -1", "0 . . . - - 0 2"]
    b = ["4 . 4 5 6 . 5 4", "7 . 6 5 6 5 4 .", "4 5 4 3 4 3 2 .", "3 . . . 3 4 5 4",
         "6 . 5 4 5 4 3 .", "4 3 2 3 2 1 . 0", "1 2 3 2 1 0 -1 0", "0 . . . 0 . - -"]
    m.line(a + b, 0, oud, 0.85, 0)
    m.line(b, 8, violins, 0.30, 1, False)
    m.line(["- - - - - - - -", "- - - - 7 6 5 4", "- - - - - - - -", "- - - - 6 5 4 3"], 0, qanun, 0.4, 1)
    m.line(["- - - - 7 6 5 4", "- - - - 6 5 4 3", "- - - - - - - -", "- - - - 4 5 6 7"], 4, violins, 0.26, 1, False)
    m.drums(16, "DDtTD-Tt", 0.55)
    m.save("radio_2")


evening()
road()
