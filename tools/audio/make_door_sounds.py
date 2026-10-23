#!/usr/bin/env python3
"""Synthesised door sounds (our own work, no samples):

    python3 tools/audio/make_door_sounds.py

door_open: the latch lifting, then the old hinge creaking as a heavy wooden leaf swings (a
           stick-slip pulse train whose rate wanders, through the resonances of the plank and frame).
door_shut: the leaf swinging in, the thud of wood on the frame, the iron ring rattling against it.
48 kHz mono 16-bit WAV into assets/audio/world/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"


def resonate(x, modes):
    """Filters `x` through a few resonances (freq Hz, bandwidth Hz, gain) in the frequency domain."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X = np.fft.rfft(x)
    shape = sum(g / (1.0 + ((f - fr) / bw) ** 2) for fr, bw, g in modes)
    return np.fft.irfft(X * shape, len(x))


def click(t, at, freqs, tau, amp, rng):
    tt = np.clip(t - at, 0, None)
    on = t >= at
    x = sum(np.sin(2 * np.pi * f * tt) for f in freqs) * np.exp(-tt / tau) * on * amp
    return x + rng.standard_normal(len(t)) * np.exp(-tt / 0.002) * on * amp * 0.7


def finish(x, peak):
    x = np.tanh(x * 1.3) / np.tanh(1.3)
    fade = int(0.05 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x * peak / max(np.abs(x).max(), 1e-6)


def door_open(seed):
    rng = np.random.default_rng(seed)
    dur = 1.1
    t = np.arange(int(dur * SR)) / SR
    x = click(t, 0.02, [2600.0, 4100.0], 0.006, 0.5, rng)
    # Creak: stick-slip pulses, the rate rising then falling as the leaf speeds up and stops.
    rate = 38.0 + 70.0 * np.sin(np.clip((t - 0.12) / 0.8, 0, 1) * np.pi) + 8.0 * np.sin(2 * np.pi * 3.1 * t)
    phase = np.cumsum(rate) / SR
    pulses = np.zeros_like(t)
    edges = np.nonzero(np.diff(np.floor(phase)) > 0)[0]
    for i in edges:
        if t[i] > 0.12:
            pulses[i] = rng.uniform(0.6, 1.0)
    env = np.clip((t - 0.12) / 0.08, 0, 1) * np.clip((1.0 - t) / 0.15, 0, 1)
    creak = resonate(pulses * env, [(520.0, 40.0, 1.0), (880.0, 60.0, 0.7), (1450.0, 90.0, 0.4), (2300.0, 150.0, 0.2)])
    x += creak / max(np.abs(creak).max(), 1e-6) * 0.8
    # The air and the wood moving: a little low noise under it.
    x += resonate(rng.standard_normal(len(t)), [(180.0, 80.0, 1.0)]) * env * 0.02
    return finish(x, 0.65)


def door_shut(seed):
    rng = np.random.default_rng(seed)
    dur = 0.9
    t = np.arange(int(dur * SR)) / SR
    swish = resonate(rng.standard_normal(len(t)), [(300.0, 200.0, 1.0)]) * np.exp(-((t - 0.08) / 0.05) ** 2) * 0.02
    x = swish
    hit = 0.14
    tt = np.clip(t - hit, 0, None)
    on = t >= hit
    # The thud: the leaf's low body and a knock of the plank on the frame.
    x += np.sin(2 * np.pi * 105.0 * tt) * np.exp(-tt / 0.09) * on * 1.0
    x += np.sin(2 * np.pi * 240.0 * tt) * np.exp(-tt / 0.05) * on * 0.6
    knock = resonate(rng.standard_normal(len(t)) * np.exp(-tt / 0.01) * on, [(430.0, 70.0, 1.0), (760.0, 90.0, 0.6), (1300.0, 160.0, 0.3)])
    x += knock / max(np.abs(knock).max(), 1e-6) * 0.9
    # The latch catching and the iron ring knocking twice against the wood.
    x += click(t, hit + 0.012, [3300.0, 5200.0], 0.008, 0.35, rng)
    for at, a in [(hit + 0.09, 0.3), (hit + 0.21, 0.15)]:
        x += click(t, at, [1900.0, 2950.0, 4600.0], 0.025, a, rng)
    return finish(x, 0.8)


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f} s")


def main():
    write("door_open", door_open(61))
    write("door_shut", door_shut(62))


if __name__ == "__main__":
    main()
