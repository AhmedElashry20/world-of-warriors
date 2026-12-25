#!/usr/bin/env python3
"""The city's pigeons (core/match/flocks.gd), made here from nothing: a flock going up, each bird's wings
clapping and then beating away, and the cooing of a pair that feeds. 48 kHz mono, our own work."""
import os
import wave
import numpy as np

SR = 48000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets/audio/world")
rng = np.random.default_rng(20261225)


def save(name, x, peak=0.85):
    x = x / np.max(np.abs(x)) * peak
    n = int(0.05 * SR)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def noise(n, lo, hi):
    s = np.fft.rfft(rng.normal(size=n))
    f = np.fft.rfftfreq(n, 1 / SR)
    s *= np.exp(-((np.log2(np.maximum(f, 1)) - np.log2((lo * hi) ** 0.5)) / (np.log2(hi / lo) / 2)) ** 2)
    y = np.fft.irfft(s, n)
    return y / np.max(np.abs(y))


def flock(secs=3.4, birds=15):
    n = int(secs * SR)
    x = np.zeros(n)
    for _ in range(birds):
        at = rng.uniform(0.0, 0.5) ** 1.4
        rate = rng.uniform(8.5, 11.0)
        near = rng.uniform(0.35, 1.0)
        body = rng.uniform(330, 520)
        k = 0
        while at < secs - 0.12:
            # The first strokes clap over the back, sharp; then the soft push of each beat, further and further off.
            gone = k / 26.0
            clap = max(0.0, 1.0 - k / 7.0)
            m = int(0.085 * SR)
            t = np.arange(m) / SR
            stroke = noise(m, body, body * 5.5) * np.sin(np.pi * np.clip(t / 0.075, 0, 1)) ** 1.6 * 0.5
            stroke += noise(m, 1400, 6500) * np.exp(-t / 0.006) * 0.9 * clap
            i = int(at * SR)
            e = min(n - i, m)
            x[i:i + e] += stroke[:e] * near * np.exp(-gone * 2.6) * rng.uniform(0.75, 1.1)
            at += 1.0 / (rate * (1.0 - 0.22 * min(gone, 1.0))) * rng.uniform(0.94, 1.06)
            k += 1
    # The air of all of them together.
    t = np.arange(n) / SR
    x += noise(n, 260, 1500) * np.clip(t / 0.12, 0, 1) * np.exp(-t / 0.9) * 0.5
    return x


def coo(secs=2.3):
    n = int(secs * SR)
    x = np.zeros(n)
    # "Oo-roo-coo-t'coo": soft hollow tones about 400 Hz, a throaty tremble on the long one.
    for at, long_, f0, f1, amp, shake in ((0.05, 0.20, 385, 420, 0.5, 0.0), (0.30, 0.52, 430, 392, 1.0, 1.0), (0.92, 0.22, 398, 424, 0.65, 0.3),
                                          (1.22, 0.50, 436, 385, 0.95, 1.0), (1.82, 0.26, 402, 372, 0.45, 0.0)):
        m = int(long_ * SR)
        t = np.arange(m) / SR
        u = t / long_
        f = f0 + (f1 - f0) * u + 16 * np.sin(np.pi * u)
        ph = 2 * np.pi * np.cumsum(f) / SR
        env = np.sin(np.pi * np.clip(u, 0, 1)) ** 0.7
        env *= 1.0 - shake * 0.42 * (0.5 + 0.5 * np.sin(2 * np.pi * 24 * t))
        y = np.sin(ph) + 0.16 * np.sin(2 * ph + 0.4) + 0.05 * np.sin(3 * ph)
        y += noise(m, 250, 800) * 0.10
        i = int(at * SR)
        x[i:i + m] += y * env * amp
    return x


save("flock_rise", flock())
save("coo", coo(), 0.6)
