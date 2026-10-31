#!/usr/bin/env python3
"""Synthesised sounds of the meds (our own work, no samples):

    python3 tools/audio/make_med_sounds.py

syringe_cap:    the cap pulled off an auto-injector: a plastic snap and a short scrape.
syringe_inject: the needle in through the sleeve (a dull push), the spring's click, the medicine
                going in (a soft hiss under the plunger's rubber squeak), the needle out.
pills_shake:    a plastic bottle of capsules shaken twice (many small rattles), the cap twisted
                off with a pop.
pills_swallow:  the capsules tipped into the mouth and a swallow (a low gulp).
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
    X[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(X, len(x))


def resonate(x, modes):
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X = np.fft.rfft(x)
    shape = sum(g / (1.0 + ((f - fr) / bw) ** 2) for fr, bw, g in modes)
    return np.fft.irfft(X * shape, len(x))


def tick(t, at, freqs, tau, amp, rng, noise=0.7):
    tt = np.clip(t - at, 0, None)
    on = t >= at
    x = sum(np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) for f in freqs) * np.exp(-tt / tau) * on * amp
    return x + rng.standard_normal(len(t)) * np.exp(-tt / (tau * 0.4)) * on * amp * noise


def finish(x, peak):
    x = np.tanh(x * 1.2) / np.tanh(1.2)
    fade = int(0.03 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    x[:64] *= np.linspace(0, 1, 64)
    return x * peak / max(np.abs(x).max(), 1e-6)


def save(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f} s")


def syringe_cap(rng):
    t = np.arange(int(0.35 * SR)) / SR
    x = tick(t, 0.02, [2400, 3900, 6100], 0.006, 1.0, rng)
    # The cap sliding off: a short band of scrape.
    scrape = rng.standard_normal(len(t)) * ((t > 0.03) & (t < 0.09)) * np.exp(-np.clip(t - 0.03, 0, None) / 0.03)
    x += band(scrape, 1500, 6000) * 0.5
    x += tick(t, 0.11, [1800, 2900], 0.01, 0.35, rng)
    return finish(resonate(x, [(2600, 900, 1.0), (5200, 1500, 0.6), (900, 400, 0.3)]), 0.6)


def syringe_inject(rng):
    t = np.arange(int(1.6 * SR)) / SR
    x = np.zeros_like(t)
    # The push through the sleeve: a dull low thud with cloth noise.
    x += tick(t, 0.03, [140, 230], 0.03, 0.8, rng, noise=1.2)
    x += band(rng.standard_normal(len(t)) * ((t > 0.02) & (t < 0.12)), 300, 2500) * 0.4
    # The auto-injector's spring: a hard click.
    x += tick(t, 0.06, [3100, 4700, 7300], 0.004, 0.9, rng)
    # The medicine going in: a soft hiss rising and falling, a rubber squeak riding on it.
    env = np.clip((t - 0.12) / 0.15, 0, 1) * np.clip((1.25 - t) / 0.3, 0, 1)
    x += band(rng.standard_normal(len(t)), 2500, 9000) * env * 0.12
    squeak_f = 700 + 120 * np.sin(2 * np.pi * 3.0 * t)
    phase = 2 * np.pi * np.cumsum(squeak_f) / SR
    x += np.sin(phase) * (0.5 + 0.5 * np.sin(2 * np.pi * 37 * t)) * env * 0.06
    # The needle out: a small tick.
    x += tick(t, 1.32, [2200, 3500], 0.005, 0.35, rng)
    return finish(x, 0.55)


def pills_shake(rng):
    t = np.arange(int(0.9 * SR)) / SR
    x = np.zeros_like(t)
    # Two shakes, each a burst of capsules knocking on the plastic.
    for start in (0.02, 0.24):
        for _ in range(26):
            at = start + abs(rng.normal(0.06, 0.04))
            x += tick(t, at, [rng.uniform(2500, 5200), rng.uniform(5500, 8000)], 0.003, rng.uniform(0.2, 0.6), rng)
    # The cap twisted (a ratchet), then the pop.
    for k in range(5):
        x += tick(t, 0.55 + k * 0.03, [3800, 5600], 0.003, 0.25, rng)
    x += tick(t, 0.74, [900, 1500, 2600], 0.012, 0.9, rng)
    return finish(resonate(x, [(3200, 1500, 1.0), (6500, 2500, 0.5), (1200, 600, 0.4)]), 0.5)


def pills_swallow(rng):
    t = np.arange(int(0.8 * SR)) / SR
    x = np.zeros_like(t)
    # The capsules tipped in: a few soft ticks.
    for k in range(3):
        x += tick(t, 0.03 + k * 0.035, [2400, 3900], 0.004, 0.2, rng)
    # The gulp: a low wet rise in pitch with a throat thump.
    g = (t > 0.35) & (t < 0.55)
    f = 160 + 260 * np.clip((t - 0.35) / 0.2, 0, 1)
    phase = 2 * np.pi * np.cumsum(f) / SR
    genv = np.sin(np.clip((t - 0.35) / 0.2, 0, 1) * np.pi) * g
    x += np.sin(phase) * genv * 0.6
    x += band(rng.standard_normal(len(t)), 200, 1200) * genv * 0.25
    x += tick(t, 0.52, [90, 150], 0.03, 0.6, rng, noise=0.4)
    return finish(x, 0.5)


def main():
    rng = np.random.default_rng(20261101)
    save("syringe_cap", syringe_cap(rng))
    save("syringe_inject", syringe_inject(rng))
    save("pills_shake", pills_shake(rng))
    save("pills_swallow", pills_swallow(rng))


if __name__ == "__main__":
    main()
