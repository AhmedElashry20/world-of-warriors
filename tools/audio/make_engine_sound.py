#!/usr/bin/env python3
"""Synthesised car engine loop (our own work, no samples):

    python3 tools/audio/make_engine_sound.py

engine_loop: a four-cylinder petrol engine at a steady 900 rpm (two firings a turn: 30 Hz), each
             firing a short pulse through the exhaust's resonances, with a little intake hiss and
             a slow unevenness between cylinders. Exactly 54 firings long (1.8 s), so it loops
             without a seam; the game raises its pitch with the car's speed.
48 kHz mono 16-bit WAV into assets/audio/world/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"
FIRE_HZ = 30.0
FIRINGS = 54


def resonate(x, modes):
    """Filters `x` through a few resonances (freq Hz, bandwidth Hz, gain) in the frequency domain
    (circular, so the loop stays seamless)."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X = np.fft.rfft(x)
    shape = sum(g / (1.0 + ((f - fr) / bw) ** 2) for fr, bw, g in modes)
    return np.fft.irfft(X * shape, len(x))


def engine(seed):
    rng = np.random.default_rng(seed)
    n = int(round(FIRINGS / FIRE_HZ * SR))
    x = np.zeros(n)
    period = SR / FIRE_HZ
    # Each cylinder a little different in strength, the same every turn (so the loop repeats).
    strength = [1.0, 0.86, 0.95, 0.9]
    pulse_len = int(0.012 * SR)
    pt = np.arange(pulse_len) / SR
    pulse = np.sin(2 * np.pi * 95 * pt) * np.exp(-pt / 0.004)
    for k in range(FIRINGS):
        at = int(round(k * period))
        seg = pulse * strength[k % 4]
        end = min(at + pulse_len, n)
        x[at:end] += seg[: end - at]
    # The exhaust: a low boom and a mid rasp; a little intake hiss.
    x = resonate(x, [(60, 25, 1.0), (180, 60, 0.6), (420, 140, 0.25)])
    hiss = resonate(rng.standard_normal(n), [(1800, 900, 0.02)])
    x = x + hiss
    x = np.tanh(x / max(np.abs(x).max(), 1e-6) * 1.6) / np.tanh(1.6)
    return x * 0.7


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f} s")


def main():
    write("engine_loop", engine(71))


if __name__ == "__main__":
    main()
