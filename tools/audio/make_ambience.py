#!/usr/bin/env python3
"""Synthesised ambience loops for the town (our own work, no samples):

    python3 tools/audio/make_ambience.py [name ...]     (all four, or only those named)

wind.wav    24 s: desert wind, a broad low hiss whose brightness and loudness follow slow gusts,
            a faint whistle on the strong ones and a low rumble under it.
crowd.wav   20 s: a market crowd heard from across the street: a dozen voices talking in
            syllables (a pulse source through moving vowel formants), pausing and overlapping,
            softened by distance and a little room.
traffic.wav 24 s: a city's traffic heard from a few streets away: a broad low roar of tyres and
            engines that swells as cars pass (slow random swells), engine notes drifting under it,
            the high end gone with distance.
rain.wav    20 s: rain on a city street (the rain time presets, 2026-11-23): a broad hiss of drops on
            stone and asphalt that swells and eases a little, the near drops' own small ticks (a
            hundred and more a second), and now and then a heavier drip from a ledge or a gutter.
All loop without a seam (the tail is crossfaded into the head). 32 kHz mono 16-bit WAV into
assets/audio/ambience/. Filtering is done in the frequency domain with numpy (no scipy needed).
"""
import wave
from pathlib import Path

import numpy as np

SR = 32000
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "ambience"


def band(x, lo, hi, soft=0.15):
    """Band-pass by FFT with soft edges (lo/hi in Hz; 0 / SR/2 for low/high pass)."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    np.seterr(over="ignore")
    X = np.fft.rfft(x)
    lo_g = 1.0 / (1.0 + np.exp(-(f - lo) / max(lo * soft, 1.0))) if lo > 0 else 1.0
    hi_g = 1.0 / (1.0 + np.exp((f - hi) / max(hi * soft, 1.0)))
    return np.fft.irfft(X * lo_g * hi_g, len(x))


def smooth_random(n, rate, rng):
    """Random curve in 0..1 changing about `rate` times a second (cosine-interpolated)."""
    pts = int(n / SR * rate) + 3
    v = rng.random(pts)
    t = np.arange(n) / SR * rate
    i = t.astype(int)
    f = (1 - np.cos((t - i) * np.pi)) * 0.5
    return v[i] * (1 - f) + v[i + 1] * f


def seamless(x, length, fade):
    """The first `length` samples, with the `fade` samples after them crossfaded into the start."""
    out = x[:length].copy()
    k = np.linspace(0, np.pi / 2, fade)
    out[:fade] = x[:fade] * np.sin(k) + x[length:length + fade] * np.cos(k)
    return out


def wind(seed):
    rng = np.random.default_rng(seed)
    n = int(26 * SR)
    gust = 0.35 + 0.65 * smooth_random(n, 0.18, rng) ** 1.5
    gust = gust * (0.8 + 0.2 * smooth_random(n, 1.1, rng))
    noise = rng.standard_normal(n)
    # Brightness follows the gusts: mix a darker and a brighter band.
    dark = band(noise, 40, 380)
    bright = band(noise, 120, 1400)
    x = dark * (1.2 - gust * 0.4) + bright * gust * 0.9
    x *= gust
    # Whistle round edges and gaps on the strong gusts.
    whistle = band(rng.standard_normal(n), 640, 760, 0.03)
    x += whistle * np.clip(gust - 0.7, 0, None) * 6.0
    x += band(rng.standard_normal(n), 15, 70) * 1.5
    x = seamless(x, 24 * SR, 2 * SR)
    return x / np.abs(x).max() * 0.6


def voice(n, rng):
    """One talker: syllables of a pulse source through two vowel formants, with pauses."""
    out = np.zeros(n)
    t = 0
    f0 = rng.uniform(95, 230)
    while t < n:
        if rng.random() < 0.22:
            t += int(rng.uniform(0.25, 1.2) * SR)
            continue
        dur = int(rng.uniform(0.11, 0.28) * SR)
        if t + dur >= n:
            break
        tt = np.arange(dur) / SR
        f = f0 * (1 + 0.06 * np.sin(2 * np.pi * rng.uniform(3, 6) * tt) + rng.uniform(-0.08, 0.08))
        phase = np.cumsum(f) / SR
        src = (phase % 1.0) * 2 - 1 + rng.standard_normal(dur) * 0.08
        F1, F2 = rng.uniform(300, 800), rng.uniform(900, 2300)
        fr = np.fft.rfftfreq(dur, 1.0 / SR)
        shape = np.exp(-((fr - F1) / 90) ** 2) + 0.6 * np.exp(-((fr - F2) / 140) ** 2) + 0.15 * np.exp(-((fr - 2800) / 300) ** 2)
        syl = np.fft.irfft(np.fft.rfft(src) * shape, dur)
        env = np.sin(np.linspace(0, np.pi, dur)) ** 0.7
        out[t:t + dur] += syl * env * rng.uniform(0.5, 1.0)
        t += dur + int(rng.uniform(0.0, 0.06) * SR)
    return out


def crowd(seed):
    rng = np.random.default_rng(seed)
    n = int(22 * SR)
    x = np.zeros(n)
    for _ in range(12):
        v = voice(n, rng)
        x += v / max(np.abs(v).max(), 1e-6) * rng.uniform(0.25, 1.0)
    # Distance and a little room: high end down, a short diffuse tail.
    x = band(x, 120, 2600)
    ir_n = int(0.5 * SR)
    ir = rng.standard_normal(ir_n) * np.exp(-np.arange(ir_n) / (0.12 * SR))
    ir[0] = 6.0
    size = 1 << int(np.ceil(np.log2(n + ir_n)))
    x = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:n]
    x = seamless(x, 20 * SR, 2 * SR)
    return x / np.abs(x).max() * 0.6


def traffic(seed):
    rng = np.random.default_rng(seed)
    n = int(26 * SR)
    swell = 0.45 + 0.55 * smooth_random(n, 0.25, rng) ** 1.3
    roar = band(rng.standard_normal(n), 35, 420) * swell
    # Engine notes: a few low hums whose pitch drifts as they pass.
    t = np.arange(n) / SR
    for _ in range(6):
        f0 = rng.uniform(55, 120)
        drift = 1.0 + 0.12 * (smooth_random(n, 0.15, rng) - 0.5)
        phase = 2 * np.pi * np.cumsum(f0 * drift) / SR
        env = smooth_random(n, 0.2, rng) ** 3
        roar += np.sin(phase) * env * 0.08
    roar += band(rng.standard_normal(n), 400, 1200) * swell * 0.08
    x = seamless(roar, 24 * SR, 2 * SR)
    return x / np.abs(x).max() * 0.55


def rain(seed):
    rng = np.random.default_rng(seed)
    n = int(22 * SR)
    swell = 0.85 + 0.15 * smooth_random(n, 0.12, rng)
    noise = rng.standard_normal(n)
    # The hiss: drops far and near on hard ground (bright), and their patter on the paving (lower).
    x = band(noise, 1500, 9000) * 0.55 + band(rng.standard_normal(n), 300, 1500) * 0.22
    x *= swell
    # Near drops: short ticks of bright noise, a hundred and forty a second at random.
    ticks = np.zeros(n)
    count = int(n / SR * 140)
    at = rng.integers(0, n - 400, count)
    amp = rng.lognormal(-1.2, 0.6, count)
    for a, g in zip(at, amp):
        k = int(rng.integers(60, 200))
        ticks[a:a + k] += rng.standard_normal(k) * np.exp(-np.arange(k) / (k * 0.25)) * g
    x += band(ticks, 2000, 7000) * 0.5
    # Heavier drips from ledges and gutters: a short falling blip about every 0.7 s.
    t = np.arange(int(0.04 * SR)) / SR
    for a in rng.integers(0, n - len(t), int(n / SR / 0.7)):
        f0 = rng.uniform(700, 1500)
        blip = np.sin(2 * np.pi * f0 * t * (1 - 0.35 * t / t[-1])) * np.exp(-t / 0.008) * rng.uniform(0.15, 0.35)
        x[a:a + len(t)] += blip
    x = seamless(x, int(20 * SR), int(2 * SR))
    return x / np.max(np.abs(x)) * 0.8


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print(f"{name}: {len(x) / SR:.1f} s")


def main():
    import sys
    makers = {"wind": lambda: wind(51), "crowd": lambda: crowd(52), "traffic": lambda: traffic(53), "rain": lambda: rain(54)}
    for name in sys.argv[1:] or list(makers):
        write(name, makers[name]())


if __name__ == "__main__":
    main()
