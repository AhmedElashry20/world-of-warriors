#!/usr/bin/env python3
"""Synthesised incoming mortar shell (our own work, no samples):

    python3 tools/audio/make_mortar_sounds.py

mortar_whistle: 1.6 s of a falling shell's whistle: a tone gliding down from about 1.9 kHz to
                700 Hz (the shell coming closer and slowing in pitch), with air hiss through a
                band that follows it, growing louder to the end.
48 kHz mono 16-bit WAV into assets/audio/weapons/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "weapons"


def whistle(seed):
    rng = np.random.default_rng(seed)
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    u = t / t[-1]
    # Pitch: a gentle glide down, faster at the end; a slight wobble from the fins.
    f = 1900.0 * (700.0 / 1900.0) ** (u ** 1.6) * (1.0 + 0.006 * np.sin(2 * np.pi * 7.0 * t))
    phase = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(phase) + 0.25 * np.sin(2 * phase)
    # Air: noise shaped around the tone (amplitude-modulated by the tone's own phase).
    noise = rng.standard_normal(n)
    hiss = noise * (0.5 + 0.5 * np.sin(phase)) * 0.35
    env = (0.08 + 0.92 * u ** 2.2) * np.minimum(1.0, (1.0 - u) * 40.0 + 0.0001)
    x = (tone * 0.7 + hiss) * env
    fade = int(0.02 * SR)
    x[:fade] *= np.linspace(0, 1, fade)
    return x * 0.8 / max(np.abs(x).max(), 1e-6)


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f} s")


def main():
    write("mortar_whistle", whistle(71))


if __name__ == "__main__":
    main()
