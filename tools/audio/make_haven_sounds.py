#!/usr/bin/env python3
"""The guest house's sounds (core/match/havens.gd), made here from nothing: an iron ring on a heavy wooden
door, three hurried knocks and two; and the door itself, the bolt drawn, the hinge, the leaf home.
48 kHz mono, our own work."""
import os
import wave
import numpy as np

SR = 48000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets/audio/world")
rng = np.random.default_rng(20261226)


def save(name, x, peak=0.85):
    x = x / np.max(np.abs(x)) * peak
    n = int(0.03 * SR)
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


def hit(x, at, amp, iron=1.0, low=1.0):
    """One blow on the door: the iron's tick, the planks' knock, the room behind it answering."""
    i = int(at * SR)
    m = min(len(x) - i, int(0.7 * SR))
    t = np.arange(m) / SR
    y = noise(m, 900, 5200) * np.exp(-t / 0.004) * 0.55 * iron
    for f, a, d in ((118, 0.9, 0.075), (187, 0.8, 0.06), (263, 0.55, 0.045), (412, 0.35, 0.03), (655, 0.22, 0.02)):
        f *= rng.uniform(0.985, 1.015)
        y += low * a * np.sin(2 * np.pi * f * t * (1 + 0.04 * np.exp(-t / 0.01))) * np.exp(-t / d)
    for f, a, d in ((2140, 0.10, 0.05), (3380, 0.07, 0.035), (5210, 0.04, 0.02)):
        y += iron * a * np.sin(2 * np.pi * f * rng.uniform(0.99, 1.01) * t) * np.exp(-t / d)
    y += noise(m, 90, 380) * np.exp(-t / 0.16) * 0.18 * low
    x[i:i + m] += amp * y


x = np.zeros(int(1.55 * SR))
for at, amp in ((0.0, 0.8), (0.21, 0.9), (0.41, 1.0), (0.82, 0.95), (1.0, 1.0)):
    hit(x, at, amp * rng.uniform(0.94, 1.04))
    # The ring falling back on its plate.
    hit(x, at + 0.055, 0.12, 1.2, 0.15)
save("knock", x)

n = int(1.5 * SR)
x = np.zeros(n)
t = np.arange(n) / SR
# The bolt: iron along wood, then its stop.
k = (t > 0.02) & (t < 0.2)
x[k] += (noise(n, 1200, 4200) * 0.35 * (0.6 + 0.4 * np.sin(2 * np.pi * 34 * t)))[k]
hit(x, 0.2, 0.55, 1.3, 0.5)
# The hinge: a rough low tone that slips, up and down.
bend = 210 + 90 * np.sin(2 * np.pi * 0.85 * (t - 0.3)) + 26 * np.cumsum(rng.normal(size=n)) / np.sqrt(np.arange(n) + 4000)
phase = 2 * np.pi * np.cumsum(bend) / SR
grit = 0.55 + 0.45 * np.sign(np.sin(phase * 0.125 + 2.0 * np.sin(2 * np.pi * 5 * t)))
creak = sum(np.sin(phase * h) / h ** 0.8 for h in range(1, 9)) * grit
env = np.clip((t - 0.3) / 0.08, 0, 1) * np.clip((1.02 - t) / 0.12, 0, 1)
soft = np.convolve(creak * env, np.hanning(17) / np.hanning(17).sum(), "same")
x += soft * 0.11 + noise(n, 300, 1400) * env * 0.05
hit(x, 1.06, 0.9, 0.4, 1.0)
hit(x, 1.12, 0.3, 1.2, 0.3)
save("haven_door", x)
