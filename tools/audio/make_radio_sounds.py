#!/usr/bin/env python3
"""Synthesised field-radio sounds (our own work, no samples), for a story mission's radio lines:

    python3 tools/audio/make_radio_sounds.py

radio_in:  the squelch as a line comes in (a key click, a short burst of band-limited hiss).
radio_out: the squelch tail as it ends (hiss falling off, the release click).
48 kHz mono 16-bit WAV into assets/audio/world/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"


def band(x, lo, hi):
    """Keeps `x` between `lo` and `hi` Hz (a radio's narrow voice band), soft-edged."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X = np.fft.rfft(x)
    shape = 1.0 / (1.0 + (lo / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / hi) ** 4)
    return np.fft.irfft(X * shape, len(x))


def click(n, at, freq, tau, amp):
    t = np.arange(n) / SR - at
    on = t >= 0
    return np.where(on, np.sin(2 * np.pi * freq * t) * np.exp(-np.maximum(t, 0) / tau) * amp, 0.0)


def write(name, x):
    x = x / max(np.max(np.abs(x)), 1e-9) * 0.7
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print("wrote", name, "%.2f s" % (len(x) / SR))


def main():
    rng = np.random.default_rng(7)
    OUT.mkdir(parents=True, exist_ok=True)
    # In: a click at the start, then 0.22 s of hiss swelling in fast and cut off.
    n = int(SR * 0.3)
    t = np.arange(n) / SR
    hiss = band(rng.standard_normal(n), 400.0, 3200.0)
    env = np.clip(t / 0.01, 0, 1) * np.clip((0.24 - t) / 0.03, 0, 1)
    # A wobble, as a weak signal's.
    wobble = 1.0 + 0.35 * np.sin(2 * np.pi * 27.0 * t + rng.uniform(0, 6.28))
    x = hiss * env * wobble * 0.6 + click(n, 0.0, 1800.0, 0.004, 1.0) + click(n, 0.235, 1300.0, 0.003, 0.6)
    write("radio_in", x)
    # Out: a softer hiss falling away over 0.3 s, and the release click.
    n = int(SR * 0.38)
    t = np.arange(n) / SR
    hiss = band(rng.standard_normal(n), 500.0, 2800.0)
    env = np.clip(t / 0.01, 0, 1) * np.exp(-t / 0.09)
    x = hiss * env * 0.5 + click(n, 0.0, 1500.0, 0.003, 0.8)
    write("radio_out", x)


if __name__ == "__main__":
    main()
