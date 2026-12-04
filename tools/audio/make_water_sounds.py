#!/usr/bin/env python3
"""Synthesised water sounds and a heartbeat (our own work, noise and sine only, no samples):

    python3 tools/audio/make_water_sounds.py

splash_in      a body entering water: a low thump, a burst of broad noise and bubbles rising
splash_out     climbing out: a shorter, lower wash
swim_stroke_1..2  an arm pulling through water: a swell of low-passed noise with a little slosh
bubbles        air escaping underwater (the drowning cue): a run of rising, short blips
heartbeat      "lub-dub": two low sine thumps, for a wounded player (played on the UI bus)
48 kHz mono 16-bit WAV into assets/audio/world/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X = np.fft.rfft(x)
    gain = np.exp(-0.5 * ((f - (lo + hi) / 2) / ((hi - lo) / 2)) ** 2)
    return np.fft.irfft(X * gain, len(x))


def lowpass(x, fc):
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / fc) ** 4), len(x))


def env(t, attack, decay):
    return np.clip(t / attack, 0, 1) * np.exp(-t / decay)


def bubbles_into(x, rng, start, count, span, level):
    """Short rising blips (a bubble's ring rises as it shrinks), scattered over `span` seconds."""
    for _ in range(count):
        t0 = start + rng.uniform(0, span)
        f0 = rng.uniform(300, 900)
        n = int(0.05 * SR)
        t = np.arange(n) / SR
        blip = np.sin(2 * np.pi * (f0 * t + 3000 * t * t)) * np.exp(-t / 0.012)
        i = int(t0 * SR)
        if i + n < len(x):
            x[i:i + n] += blip * level * rng.uniform(0.4, 1.0)


def splash_in(seed):
    rng = np.random.default_rng(seed)
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    thump = np.sin(2 * np.pi * (70 - 25 * t / 0.3).clip(40) * t) * env(t, 0.004, 0.09)
    wash = lowpass(band(noise, 300, 5000), 4500) * env(t, 0.01, 0.22)
    x = thump * 0.8 + wash * 0.9
    bubbles_into(x, rng, 0.05, 14, 1.0, 0.18)
    x[-int(0.05 * SR):] *= np.linspace(1, 0, int(0.05 * SR))
    return x * 0.6 / np.abs(x).max()


def splash_out(seed):
    rng = np.random.default_rng(seed)
    n = int(1.0 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    wash = lowpass(band(noise, 200, 3000), 2500) * env(t, 0.06, 0.2)
    drips = np.zeros(n)
    bubbles_into(drips, rng, 0.1, 8, 0.7, 0.2)
    x = wash * 0.8 + drips
    x[-int(0.05 * SR):] *= np.linspace(1, 0, int(0.05 * SR))
    return x * 0.5 / np.abs(x).max()


def stroke(seed):
    rng = np.random.default_rng(seed)
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    swell = np.sin(np.pi * np.clip(t / 0.7, 0, 1)) ** 1.5
    x = lowpass(band(noise, 150, 2200), 1800) * swell
    # A little slosh: slow ripples in the level.
    x *= 0.75 + 0.25 * np.sin(2 * np.pi * rng.uniform(5, 9) * t)
    bubbles_into(x, rng, 0.2, 4, 0.5, 0.05)
    x[-int(0.04 * SR):] *= np.linspace(1, 0, int(0.04 * SR))
    return x * 0.4 / np.abs(x).max()


def bubbles(seed):
    rng = np.random.default_rng(seed)
    n = int(1.4 * SR)
    x = np.zeros(n)
    bubbles_into(x, rng, 0.0, 22, 1.2, 0.5)
    x += lowpass(band(rng.standard_normal(n), 200, 1200), 900) * 0.04 * np.exp(-np.arange(n) / SR / 0.6)
    x[-int(0.05 * SR):] *= np.linspace(1, 0, int(0.05 * SR))
    return x * 0.5 / np.abs(x).max()


def heartbeat():
    n = int(1.0 * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for t0, f, level in [(0.0, 52.0, 1.0), (0.3, 44.0, 0.7)]:
        i = int(t0 * SR)
        m = n - i
        tt = np.arange(m) / SR
        x[i:] += np.sin(2 * np.pi * f * tt * (1 - 0.3 * tt)) * env(tt, 0.012, 0.07) * level
    # A touch of the chest's thud above the sine, so small speakers carry it.
    x += np.sin(2 * np.pi * 104 * t) * env(t, 0.01, 0.04) * 0.25
    return x * 0.8 / np.abs(x).max()


def save(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f} s  peak {np.abs(x).max():.2f}")


if __name__ == "__main__":
    save("splash_in", splash_in(901))
    save("splash_out", splash_out(902))
    save("swim_stroke_1", stroke(903))
    save("swim_stroke_2", stroke(904))
    save("bubbles", bubbles(905))
    save("heartbeat", heartbeat())
