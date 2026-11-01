#!/usr/bin/env python3
"""Synthesised heavy breathing (our own work, no samples):

    python3 tools/audio/make_breath_sounds.py

breath_heavy_1..2: one hard breath after a sprint: a quick rough inhale through the mouth and a
                   longer, lower exhale (band-passed noise shaped like air through the throat).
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


def breath(seed):
    rng = np.random.default_rng(seed)
    n = int(1.25 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    inhale_end = rng.uniform(0.32, 0.4)
    inhale = np.clip(t / 0.06, 0, 1) * np.clip((inhale_end - t) / 0.08, 0, 1)
    exhale = np.clip((t - inhale_end - 0.05) / 0.08, 0, 1) * np.clip((1.2 - t) / 0.45, 0, 1)
    x = band(noise, 900, 3400) * inhale * 0.8 + band(noise, 350, 1700) * exhale
    # A little rasp in the throat on the way out.
    rasp = np.sin(2 * np.pi * 110 * t) * 0.5 + 0.5
    x += band(noise, 200, 600) * exhale * rasp * 0.25
    fade = int(0.02 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x * 0.35 / max(np.abs(x).max(), 1e-6)


def save(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f} s")


if __name__ == "__main__":
    for i in range(2):
        save(f"breath_heavy_{i + 1}", breath(301 + i))
