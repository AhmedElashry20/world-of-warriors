#!/usr/bin/env python3
"""The city lights' sounds (core/net/city_lights.gd), made here from nothing: a lamp's glass going, a
quarter's power cut (the breaker's clack, the hum running down) and put back. 48 kHz mono, our own work."""
import os
import wave
import numpy as np

SR = 48000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets/audio/world")
rng = np.random.default_rng(20261225)


def save(name, x, peak=0.82):
    x = x / np.max(np.abs(x)) * peak
    n = int(0.02 * SR)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def ring(x, at, freq, amp, decay):
    i = int(at * SR)
    t = np.arange(min(len(x) - i, int(decay * 7 * SR))) / SR
    x[i:i + len(t)] += amp * np.sin(2 * np.pi * freq * t + rng.uniform(0, 6)) * np.exp(-t / decay)


def noise(n, lo, hi):
    s = np.fft.rfft(rng.normal(size=n))
    f = np.fft.rfftfreq(n, 1 / SR)
    s *= np.exp(-((np.log2(np.maximum(f, 1)) - np.log2((lo * hi) ** 0.5)) / (np.log2(hi / lo) / 2)) ** 2)
    y = np.fft.irfft(s, n)
    return y / np.max(np.abs(y))


# Glass: the pop of the bulb, the pane's crack, then its bits on the ground a second long.
n = int(1.25 * SR)
t = np.arange(n) / SR
x = noise(n, 1800, 9000) * np.exp(-t / 0.018) * 1.2 + noise(n, 90, 420) * np.exp(-t / 0.03) * 0.8
for _ in range(26):
    ring(x, rng.uniform(0, 0.02), rng.uniform(2400, 9500), rng.uniform(0.05, 0.16), rng.uniform(0.01, 0.05))
for _ in range(70):
    at = 0.62 + abs(rng.normal(0, 0.13))
    if at < 1.15:
        ring(x, at, rng.uniform(3200, 11000), rng.uniform(0.02, 0.13) * np.exp(-(at - 0.62) * 3), rng.uniform(0.006, 0.03))
save("glass_out", x)


def clack(x, at, amp):
    i = int(at * SR)
    m = len(x) - i
    s = np.arange(m) / SR
    x[i:] += amp * (noise(m, 700, 4500) * np.exp(-s / 0.012) + 0.9 * np.sin(2 * np.pi * 148 * s) * np.exp(-s / 0.05))
    for f in (612, 1130, 1890):
        ring(x, at, f, amp * 0.3, 0.05)


def hum(t, bend, level):
    phase = 2 * np.pi * np.cumsum(50 * bend) / SR
    return level * sum(a * np.sin(k * phase) for k, a in ((1, 0.5), (2, 1.0), (4, 0.5), (6, 0.3), (8, 0.16)))


# The power cut: the breaker, then a whole quarter's hum running down.
n = int(1.7 * SR)
t = np.arange(n) / SR
x = hum(t, np.clip(1 - np.maximum(t - 0.06, 0) * 0.55, 0.15, 1), 0.34 * np.exp(-np.maximum(t - 0.06, 0) / 0.42))
clack(x, 0.05, 0.9)
clack(x, 0.12, 0.35)
save("power_off", x)

# And back: the breaker, the hum up, the tubes' ticking as they catch.
x = hum(t, np.clip(0.55 + t * 1.6, 0, 1), 0.36 * np.clip(t / 0.35, 0, 1) * np.exp(-np.maximum(t - 0.6, 0) / 0.4))
clack(x, 0.05, 0.9)
for at in (0.3, 0.37, 0.52, 0.58, 0.8):
    ring(x, at, 3900 + 900 * rng.random(), 0.22, 0.008)
    ring(x, at, 6100, 0.12, 0.012)
save("power_on", x)
