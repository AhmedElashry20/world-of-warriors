#!/usr/bin/env python3
"""Synthesised grenade sounds (our own work, no samples):

    python3 tools/audio/make_explosion_sounds.py

explosion_close: a hard front, a thump, a darkening roar, the walls' echoes and falling stones;
explosion_far: the same heard from afar (high end gone, softer front, late echoes, a long roll);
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


def shaped(x, lo, hi):
    """Band-pass by FFT with soft edges (one pole's slope, no phase shift)."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = 1.0 / np.sqrt(1.0 + (f / hi) ** 4)
    if lo > 0:
        g *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1.0)) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def darkening(x, start, end, tau, t):
    """Noise whose top falls from `start` to `end` Hz over `tau` seconds, as a fireball cools."""
    cut = end + (start - end) * np.exp(-t / tau)
    a = 1.0 - np.exp(-2.0 * np.pi * cut / SR)
    y = np.empty_like(x)
    p = q = 0.0
    for i in range(len(x)):
        p += a[i] * (x[i] - p)
        q += a[i] * (p - q)
        y[i] = q
    return y


def turbulence(n, rate, rng):
    """A slow random swell round 1, for the roll and crackle of the roar."""
    k = int(n / SR * rate) + 3
    v = np.interp(np.arange(n) / SR * rate, np.arange(k), rng.random(k))
    return 0.35 + 1.3 * v


def late(x, seconds, gain, top):
    """`x` heard again after `seconds` off a wall that keeps only what is under `top` Hz."""
    d = int(seconds * SR)
    y = np.zeros_like(x)
    y[d:] = x[:-d]
    return shaped(y, 0.0, top) * gain


def norm(x):
    return x / np.abs(x).max()


def explosion(seed, far):
    """(Made again Dec 24: the first was one block of noise at full scale for a second, 17 dB over
    the gunshots, that pushed the master limiter down on everything else and had no weight on a
    phone's speaker, which plays nothing under some 200 Hz.) A sharp front, a thump with its punch
    at 150 to 500 Hz, a roar that darkens and rolls, the street's walls sending it back, stones
    coming down."""
    rng = np.random.default_rng(seed)
    dur = 3.6 if far else 2.9
    n = int(dur * SR)
    t = np.arange(n) / SR
    noise = lambda: rng.standard_normal(n)
    # The front: a pressure step and a few ms of hard noise.
    front = shaped(noise(), 900.0, 14000.0)
    front = norm(front * (np.exp(-t / 0.004) + 0.22 * np.exp(-t / 0.03)))
    # The thump: a falling tone, and an octave and a half up the part a phone can play.
    fall = 2.0 * np.pi * np.cumsum(38.0 + 90.0 * np.exp(-t / 0.07)) / SR
    punch = 2.0 * np.pi * np.cumsum(120.0 + 260.0 * np.exp(-t / 0.05)) / SR
    rise = np.clip(t / 0.003, 0.0, 1.0)
    thump = np.sin(fall) * np.exp(-t / 0.32) + 0.75 * np.sin(punch) * np.exp(-t / 0.11)
    thump = norm(np.tanh(thump * 1.6) * rise)
    slap = norm(shaped(noise(), 160.0, 700.0) * np.exp(-t / 0.09) * rise)
    # The roar.
    roar = darkening(noise(), 5200.0, 170.0, 0.22, t) * turbulence(n, 14.0, rng)
    roar = norm(roar * (np.exp(-t / 0.28) + 0.3 * np.exp(-t / 0.9)) * np.clip(t / 0.012, 0.0, 1.0))
    if far:
        out = 0.25 * shaped(front, 0.0, 1800.0) + 0.9 * thump + 0.6 * slap + 0.8 * roar
        out = shaped(out, 0.0, 1300.0)
        roll = norm(shaped(noise(), 45.0, 260.0) * turbulence(n, 5.0, rng) * np.exp(-t / 1.0) * np.clip(t / 0.15, 0.0, 1.0))
        out = norm(out) + 0.28 * roll
        dry = out.copy()
        for at, gain, top in [(0.31, 0.32, 700.0), (0.74, 0.2, 480.0), (1.35, 0.11, 340.0)]:
            out += late(dry, at, gain, top)
    else:
        out = 0.95 * front + 0.95 * thump + 0.7 * slap + 0.75 * roar
        dry = out.copy()
        for at, gain, top in [(0.041, 0.26, 3200.0), (0.083, 0.2, 2400.0), (0.137, 0.15, 1700.0), (0.24, 0.1, 1100.0)]:
            out += late(dry, at, gain, top)
        # Stones and grit coming down: small dull knocks, thick at half a second, few by two.
        fall_down = np.zeros(n)
        for _ in range(90):
            i = int((0.28 + rng.gamma(2.2, 0.24)) * SR)
            k = int(rng.uniform(0.008, 0.035) * SR)
            if i + k >= n:
                continue
            tt = np.arange(k) / SR
            f0 = rng.uniform(500.0, 2600.0)
            hit = np.sin(2 * np.pi * f0 * tt) * 0.5 + rng.standard_normal(k) * 0.5
            fall_down[i:i + k] += hit * np.exp(-tt / (k / SR * 0.22)) * rng.lognormal(-1.1, 0.6)
        out += 0.16 * norm(shaped(fall_down, 350.0, 5000.0))
        out += 0.05 * norm(shaped(noise(), 1800.0, 7000.0) * np.exp(-((t - 0.75) / 0.4) ** 2))
    fade = int(0.5 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
    return finish(norm(out), drive=1.5 if not far else 1.2)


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
    import sys
    # (pin_pull, pump and shell_in are recordings since Oct 29: made here only when named.)
    makers = {"explosion_close": lambda: explosion(11, False), "explosion_far": lambda: explosion(12, True),
              "grenade_bounce_1": lambda: knock(21), "grenade_bounce_2": lambda: knock(22)}
    named = {"pin_pull": lambda: pin_pull(31), "pump": lambda: pump(41), "shell_in": lambda: shell_in(42)}
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or list(makers):
        write(name, {**makers, **named}[name]())


if __name__ == "__main__":
    main()
