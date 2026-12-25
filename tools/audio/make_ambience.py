#!/usr/bin/env python3
"""Synthesised ambience loops for the town (our own work, no samples):

    python3 tools/audio/make_ambience.py [name ...]     (all, or only those named)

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
birds.wav   24 s: a town's birds by day (2026-12-24): house sparrows' short chirps in twos and threes
            from several roofs, and now and then a laughing dove's soft five-note coo.
night.wav   16 s: a warm night (2026-12-24): two field crickets' steady trills, near and far, and the
            faint wash of a tree cricket under them.
dogs.wav    20 s: a dog or two barking streets away, with long quiet between (2026-12-24).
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


def add(x, at, y):
    """`y` laid on `x` from sample `at`, round the end into the start: the loop has no seam."""
    i = (at + np.arange(len(y))) % len(x)
    np.add.at(x, i, y)


def distance(x, top, wet, rng):
    """Heard across roofs: the top gone and a short diffuse tail, wrapped round the loop."""
    ir = rng.standard_normal(int(0.45 * SR)) * np.exp(-np.arange(int(0.45 * SR)) / (0.11 * SR))
    ir /= np.sqrt((ir ** 2).sum())
    tail = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, len(x)), len(x))
    return band(x + tail * wet, 0, top)


def chirp(rng, f0):
    """A sparrow's chirp: 60 to 110 ms, up a little and down, its second harmonic and a rasp."""
    n = int(rng.uniform(0.06, 0.11) * SR)
    u = np.linspace(0.0, 1.0, n)
    f = f0 * (1.0 + 0.16 * np.sin(np.pi * u ** 0.6) - rng.uniform(0.1, 0.32) * u ** 2)
    f *= 1.0 + 0.035 * np.sin(2 * np.pi * rng.uniform(70, 110) * u * n / SR)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) + 0.35 * np.sin(2 * ph + 0.6) + 0.12 * np.sin(3 * ph)
    return y * np.sin(np.pi * u ** 0.55) ** 1.6


def coo(rng):
    """A laughing dove: five soft low notes, the third the highest."""
    out = []
    base = rng.uniform(560, 640)
    for step, dur, gap in [(0.96, 0.13, 0.07), (1.02, 0.15, 0.05), (1.16, 0.19, 0.06), (1.05, 0.16, 0.08), (0.94, 0.24, 0.0)]:
        n = int(dur * SR)
        u = np.linspace(0.0, 1.0, n)
        ph = 2 * np.pi * np.cumsum(base * step * (1.0 + 0.05 * np.sin(np.pi * u))) / SR
        out += [(np.sin(ph) + 0.12 * np.sin(2 * ph)) * np.sin(np.pi * u) ** 0.8, np.zeros(int(gap * SR))]
    return np.concatenate(out)


def birds(seed):
    rng = np.random.default_rng(seed)
    n = 24 * SR
    out = np.zeros(n)
    for _ in range(7):  # sparrows, each its own voice, place and moments
        one = np.zeros(n)
        f0, near = rng.uniform(2900, 4300), rng.uniform(0.15, 1.0)
        at = rng.uniform(0.0, 5.0)
        while at < 24.0:
            t = at
            for _ in range(rng.integers(1, 5)):
                add(one, int(t * SR), chirp(rng, f0 * rng.uniform(0.94, 1.06)) * rng.uniform(0.5, 1.0))
                t += rng.uniform(0.14, 0.34)
            at = t + rng.exponential(3.2) + 0.6
        out += distance(one * near, 4500 + 5500 * near, 0.55 - 0.3 * near, rng)
    dove = np.zeros(n)
    for at in (3.4, 5.6, 15.1, 17.2):
        add(dove, int(at * SR), coo(rng) * rng.uniform(0.7, 1.0))
    out += distance(dove * 0.5, 2400, 0.5, rng)
    return out / np.abs(out).max() * 0.6


def cricket(n, f0, rate, rng):
    """A field cricket: chirps of three or four pulses, `rate` a second (a whole number in the loop)."""
    out = np.zeros(n)
    count = round(rate * n / SR)
    k = int(0.017 * SR)
    u = np.linspace(0.0, 1.0, k)
    for c in range(count):
        at = int((c + rng.uniform(-0.04, 0.04)) * n / count)
        for p in range(3 if rng.random() < 0.3 else 4):
            f = f0 * (1.0 - 0.025 * u) * rng.uniform(0.997, 1.003)
            add(out, at + int(p * 0.029 * SR), np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * u) ** 1.3 * (0.6 + 0.13 * p))
    return out


def night(seed):
    rng = np.random.default_rng(seed)
    n = 16 * SR
    swell = 1.0 - 0.25 * np.cos(2 * np.pi * np.arange(n) / n * 2.0)
    out = distance(cricket(n, 4350.0, 2.4, rng), 9000, 0.2, rng) * swell * 0.55
    out += distance(cricket(n, 4720.0, 2.9, rng), 6500, 0.5, rng) * 0.22
    # The tree cricket: one long soft tone, beating slowly (whole beats in the loop).
    t = np.arange(n) / SR
    out += np.sin(2 * np.pi * 3120.0 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 44.0 * t)) * 0.05 * swell
    return out / np.abs(out).max() * 0.5


def bark(rng, f0):
    """One bark: a rough falling voice through a muzzle's two resonances."""
    n = int(rng.uniform(0.14, 0.21) * SR)
    u = np.linspace(0.0, 1.0, n)
    f = f0 * (1.0 + 0.45 * np.exp(-((u - 0.22) / 0.18) ** 2) - 0.25 * u)
    ph = np.cumsum(f * (1.0 + 0.05 * rng.standard_normal(n))) / SR
    src = (ph % 1.0) * 2.0 - 1.0 + 0.5 * rng.standard_normal(n)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    shape = np.exp(-((fr - 720) / 260) ** 2) + 0.65 * np.exp(-((fr - 1650) / 420) ** 2) + 0.05
    y = np.fft.irfft(np.fft.rfft(src) * shape, n)
    return y / np.abs(y).max() * np.minimum(u / 0.06, 1.0) * (1.0 - u) ** 0.9


def dogs(seed):
    rng = np.random.default_rng(seed)
    n = 20 * SR
    out = np.zeros(n)
    for start, count, f0, near in [(1.2, 5, 330.0, 1.0), (4.1, 3, 330.0, 0.9), (9.6, 4, 430.0, 0.45), (13.8, 6, 330.0, 0.8), (14.9, 4, 430.0, 0.4)]:
        one, t = np.zeros(n), start
        for _ in range(count):
            add(one, int(t * SR), bark(rng, f0 * rng.uniform(0.94, 1.06)) * rng.uniform(0.7, 1.0))
            t += rng.uniform(0.3, 0.52)
        out += distance(one * near, 900 + 1300 * near, 1.1, rng)
    return out / np.abs(out).max() * 0.5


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
    makers = {"wind": lambda: wind(51), "crowd": lambda: crowd(52), "traffic": lambda: traffic(53), "rain": lambda: rain(54),
              "birds": lambda: birds(55), "night": lambda: night(56), "dogs": lambda: dogs(57)}
    for name in sys.argv[1:] or list(makers):
        write(name, makers[name]())


if __name__ == "__main__":
    main()
