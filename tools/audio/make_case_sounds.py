#!/usr/bin/env python3
"""Synthesised sounds of spent cases landing (our own work, no samples):

    python3 tools/audio/make_case_sounds.py

case_tinkle_1..3: a brass case hitting stone and bouncing twice or three times, each hit a few
                  high, inharmonic ringing partials (a thin metal tube) over a tick of noise.
shell_drop_1..2:  a shotgun's plastic hull with its brass head: a dull knock and a short roll.
case_hit_hard_1..4: ONE brass case striking stone, tile or metal: a bright ring, short (each
                  bounce the game's case makes plays one, so the bounces come from the case itself).
case_hit_soft_1..3: a brass case landing in sand or earth: a dull tick and a little grit, almost no ring.
shell_hit_hard_1..2 / shell_hit_soft_1..2: the same for a shotgun's hull.
48 kHz mono 16-bit WAV into assets/audio/world/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"


def hit(t, at, partials, tau, amp, rng, noise=0.5):
    tt = np.clip(t - at, 0, None)
    on = t >= at
    x = sum(np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * g for f, g in partials) * np.exp(-tt / tau)
    x += rng.standard_normal(len(t)) * np.exp(-tt / 0.0015) * noise
    return x * on * amp


def finish(x, peak):
    fade = int(0.02 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x * peak / max(np.abs(x).max(), 1e-6)


def tinkle(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.6 * SR)) / SR
    base = rng.uniform(3900, 4600)
    # A thin tube: partials at roughly 1, 2.76, 5.4 times the lowest, a little detuned per case.
    partials = [(base, 1.0), (base * rng.uniform(2.7, 2.8), 0.55), (base * rng.uniform(5.3, 5.5), 0.25), (base * 0.43, 0.3)]
    x = np.zeros_like(t)
    at, amp = 0.005, 1.0
    for _ in range(rng.integers(3, 5)):
        x += hit(t, at, partials, rng.uniform(0.03, 0.06), amp, rng)
        at += rng.uniform(0.07, 0.16) * amp ** 0.5
        amp *= rng.uniform(0.35, 0.55)
    return finish(x, 0.5)


def shell_drop(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.5 * SR)) / SR
    x = hit(t, 0.005, [(620.0, 1.0), (1350.0, 0.5), (2900.0, 0.3)], 0.025, 1.0, rng, noise=1.0)
    x += hit(t, 0.11, [(640.0, 1.0), (1400.0, 0.5)], 0.02, 0.4, rng, noise=0.6)
    # A short roll on the ground: soft gritty noise.
    roll = rng.standard_normal(len(t)) * ((t > 0.14) & (t < 0.42)) * np.exp(-(t - 0.14) / 0.12)
    x += np.convolve(roll, np.ones(12) / 12, "same") * 0.15
    return finish(x, 0.45)


def case_hit_hard(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.35 * SR)) / SR
    base = rng.uniform(3700, 4900)
    partials = [(base, 1.0), (base * rng.uniform(2.7, 2.8), 0.6), (base * rng.uniform(5.3, 5.5), 0.3), (base * 0.42, 0.35),
                (base * rng.uniform(8.8, 9.2), 0.12)]
    x = hit(t, 0.004, partials, rng.uniform(0.035, 0.07), 1.0, rng, noise=0.7)
    # The case rattling as it settles from the strike: one faint second touch.
    x += hit(t, rng.uniform(0.018, 0.03), partials, 0.02, 0.18, rng, noise=0.3)
    return finish(x, 0.5)


def case_hit_soft(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.18 * SR)) / SR
    # Brass into sand: the ring is choked at once; what is heard is a dull tick and grit.
    x = hit(t, 0.003, [(900.0 * rng.uniform(0.9, 1.1), 1.0), (2400.0, 0.4), (4300.0, 0.15)], 0.006, 1.0, rng, noise=0.9)
    grit = rng.standard_normal(len(t)) * ((t > 0.004) & (t < 0.07)) * np.exp(-np.clip(t - 0.004, 0, None) / 0.02)
    grit = np.convolve(grit, np.ones(5) / 5, "same")
    x += grit * 0.35
    return finish(x, 0.3)


def shell_hit(seed, hard):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.3 * SR)) / SR
    if hard:
        x = hit(t, 0.004, [(600.0 * rng.uniform(0.95, 1.05), 1.0), (1350.0, 0.5), (2900.0, 0.3), (5200.0, 0.12)], 0.022, 1.0, rng, noise=1.0)
        return finish(x, 0.42)
    x = hit(t, 0.003, [(320.0, 1.0), (780.0, 0.4)], 0.012, 1.0, rng, noise=0.8)
    grit = rng.standard_normal(len(t)) * ((t > 0.004) & (t < 0.09)) * np.exp(-np.clip(t - 0.004, 0, None) / 0.025)
    x += np.convolve(grit, np.ones(8) / 8, "same") * 0.3
    return finish(x, 0.3)


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f} s")


def main():
    for i in range(3):
        write(f"case_tinkle_{i + 1}", tinkle(71 + i))
    for i in range(2):
        write(f"shell_drop_{i + 1}", shell_drop(81 + i))
    for i in range(4):
        write(f"case_hit_hard_{i + 1}", case_hit_hard(91 + i))
    for i in range(3):
        write(f"case_hit_soft_{i + 1}", case_hit_soft(101 + i))
    for i in range(2):
        write(f"shell_hit_hard_{i + 1}", shell_hit(111 + i, True))
        write(f"shell_hit_soft_{i + 1}", shell_hit(121 + i, False))


if __name__ == "__main__":
    main()
