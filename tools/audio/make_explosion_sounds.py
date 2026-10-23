#!/usr/bin/env python3
"""Synthesised grenade sounds (our own work, no samples):

    python3 tools/audio/make_explosion_sounds.py

explosion_close: a hard crack, a low boom sweeping down, a long low-passed rumble and falling
debris; explosion_far: the same heard from afar (high end gone, softer front, a late echo);
grenade_bounce_1/2: a small metal body knocking on stone; pin_pull: the pin and the spoon;
pump: a shotgun's slide back and forward; shell_in: a shell pushed into the tube.
48 kHz mono 16-bit WAV into assets/audio/weapons/. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

SR = 48000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "weapons"


def lp(x, cutoff, order=2):
    a = np.exp(-2.0 * np.pi * cutoff / SR)
    for _ in range(order):
        y = np.empty_like(x)
        acc = 0.0
        for i, v in enumerate(x):
            acc = (1.0 - a) * v + a * acc
            y[i] = acc
        x = y
    return x


def lp_fast(x, cutoff):
    """One-pole low-pass via an IIR in numpy chunks (long signals)."""
    from numpy import exp
    a = exp(-2.0 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1.0 - a) * x[i] + a * acc
        y[i] = acc
    return y


def hp(x, cutoff):
    return x - lp_fast(x, cutoff)


def finish(x, peak=0.89, drive=1.6):
    x = np.tanh(x * drive) / np.tanh(drive)
    return x * peak / max(np.abs(x).max(), 1e-6)


def explosion(seed, far):
    rng = np.random.default_rng(seed)
    dur = 3.2 if far else 2.6
    t = np.arange(int(dur * SR)) / SR
    out = np.zeros_like(t)
    # The crack: a few ms of hard noise.
    crack = rng.standard_normal(len(t)) * np.exp(-t / 0.006)
    out += crack * (0.5 if far else 1.6)
    # The boom: a sine sweeping 95 -> 32 Hz, decaying.
    f = 32.0 + 63.0 * np.exp(-t / 0.09)
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    out += np.sin(phase) * np.exp(-t / 0.45) * 1.3 * np.clip(t / 0.004, 0, 1)
    # Rumble: low-passed noise with a slow decay.
    rumble = lp_fast(rng.standard_normal(len(t)), 180.0)
    out += rumble * np.exp(-t / (0.9 if far else 0.7)) * 9.0
    # Mid body of the blast.
    body = lp_fast(rng.standard_normal(len(t)), 1400.0)
    out += body * np.exp(-t / 0.08) * (0.5 if far else 1.5)
    if not far:
        # Debris: grit and stones landing for a second after.
        clicks = np.zeros_like(t)
        for _ in range(140):
            at = 0.25 + rng.exponential(0.35)
            i = int(at * SR)
            if i < len(t) - 400:
                n = rng.standard_normal(300) * np.exp(-np.arange(300) / 40.0) * rng.uniform(0.05, 0.3)
                clicks[i:i + 300] += n
        out += hp(clicks, 900.0) * np.exp(-t / 1.2)
    else:
        # Far: the high end is gone and the town walls send an echo back.
        out = lp_fast(out, 900.0) * 1.4
        d = int(0.42 * SR)
        echo = np.zeros_like(out)
        echo[d:] = out[:-d] * 0.35
        out += lp_fast(echo, 500.0)
    fade = int(0.4 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
    return finish(out, drive=2.2 if not far else 1.4)


def knock(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.25 * SR)) / SR
    x = np.zeros_like(t)
    for f, tau, a in [(1850.0, 0.03, 1.0), (2950.0, 0.02, 0.6), (4400.0, 0.012, 0.4), (620.0, 0.05, 0.5)]:
        x += np.sin(2 * np.pi * f * rng.uniform(0.95, 1.05) * t) * np.exp(-t / tau) * a
    x += rng.standard_normal(len(t)) * np.exp(-t / 0.004) * 0.8
    return finish(x, peak=0.7, drive=1.2)


def pin_pull(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.35 * SR)) / SR
    x = np.zeros_like(t)
    # Ring sliding out: a short scrape, then the spoon's spring click.
    scrape = hp(rng.standard_normal(len(t)), 3000.0) * np.exp(-((t - 0.04) / 0.03) ** 2) * 0.6
    x += scrape
    for at, f in [(0.09, 3600.0), (0.2, 2400.0)]:
        tt = np.clip(t - at, 0, None)
        x += np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.015) * (t >= at) * 0.8
    return finish(x, peak=0.6, drive=1.1)


def clack(t, at, freqs, tau, amp, rng):
    tt = np.clip(t - at, 0, None)
    on = (t >= at)
    x = sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt / tau) for f in freqs) * on * amp
    x += rng.standard_normal(len(t)) * np.exp(-tt / 0.003) * on * amp * 0.9
    return x


def pump(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.45 * SR)) / SR
    # Slide back: a rough scrape ending in a clack; forward: a heavier clack.
    x = hp(rng.standard_normal(len(t)), 1500.0) * np.exp(-((t - 0.05) / 0.035) ** 2) * 0.25
    x += clack(t, 0.09, [1400.0, 2300.0, 3900.0], 0.012, 0.7, rng)
    x += hp(rng.standard_normal(len(t)), 1500.0) * np.exp(-((t - 0.2) / 0.03) ** 2) * 0.2
    x += clack(t, 0.24, [900.0, 1700.0, 3100.0], 0.018, 1.0, rng)
    return finish(x, peak=0.75, drive=1.3)


def shell_in(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.22 * SR)) / SR
    x = hp(rng.standard_normal(len(t)), 2500.0) * np.exp(-((t - 0.03) / 0.02) ** 2) * 0.3
    x += clack(t, 0.06, [2100.0, 3400.0], 0.01, 0.6, rng)
    return finish(x, peak=0.6, drive=1.2)


def write(name, x):
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.2f} s")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    write("explosion_close", explosion(11, False))
    write("explosion_far", explosion(12, True))
    write("grenade_bounce_1", knock(21))
    write("grenade_bounce_2", knock(22))
    write("pin_pull", pin_pull(31))
    write("pump", pump(41))
    write("shell_in", shell_in(42))


if __name__ == "__main__":
    main()
