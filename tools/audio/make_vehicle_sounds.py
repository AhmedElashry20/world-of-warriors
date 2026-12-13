#!/usr/bin/env python3
"""Synthesised car and fist sounds (our own work, no samples):

    python3 tools/audio/make_vehicle_sounds.py [car] [fists]

car:
  car_start      the starter cranking the engine over (a whining motor, the compression strokes
                 slowing it), then the engine catching: firings coming quickly, a short rev, and
                 settling towards the idle of engine_loop (make_engine_sound.py), fading out as
                 the loop takes over.
  car_skid       tyres sliding on asphalt: a squeal (a few tones near 1 kHz wavering together) over
                 a band of rough noise. A loop: every wobble has a whole number of cycles in it and
                 the noise is shaped round the circle, so it runs on without a seam.
  car_crash_1..3 a car into a wall: the thud of the body, the crunch of its panels (noise through
                 the ringing of sheet metal, in several quick blows), and a few bits of glass and
                 trim falling after.
fists:
  punch_swish_1..3  a fist through the air: rough noise whose pitch rises and falls with the arm.
  punch_hit_1..4    a fist on a body: a dull low thump, the slap of the knuckles on cloth, a rustle.

44.1 kHz mono 16-bit WAV: car_* into assets/audio/world/, punch_* into assets/audio/weapons/.
Needs numpy. Seeded: the same files every run.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
WORLD = ROOT / "assets" / "audio" / "world"
WEAPONS = ROOT / "assets" / "audio" / "weapons"


def write(path, y, db=-1.0):
    y = y * (10 ** (db / 20) / max(np.abs(y).max(), 1e-9))
    pcm = (np.clip(y, -1.0, 1.0) * 32767).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{path.relative_to(ROOT)}: {len(y) / SR:.2f} s")


def shape(x, modes, floor=0.0):
    """`x` through resonances (freq Hz, bandwidth Hz, gain), in the frequency domain (circular)."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = floor + sum(gn / (1.0 + ((f - fr) / bw) ** 2) for fr, bw, gn in modes)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = ((f >= lo) & (f <= hi)).astype(float)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def fade(y, a=0.004, b=0.03):
    n = len(y)
    y = y.copy()
    y[: int(a * SR)] *= np.linspace(0.0, 1.0, int(a * SR))
    y[n - int(b * SR):] *= np.linspace(1.0, 0.0, int(b * SR)) ** 2
    return y


def firing(n_len, t0, strength, rng):
    """One engine firing: a short pulse through the exhaust (as make_engine_sound.py)."""
    pt = np.arange(int(0.014 * SR)) / SR
    p = np.exp(-pt / 0.004) * np.sin(2 * np.pi * 95.0 * pt) * strength
    p += np.exp(-pt / 0.002) * rng.standard_normal(len(pt)) * 0.25 * strength
    out = np.zeros(n_len)
    a = int(t0 * SR)
    b = min(a + len(p), n_len)
    if a < n_len:
        out[a:b] += p[: b - a]
    return out


def car_start():
    rng = np.random.default_rng(20261213)
    dur = 1.9
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    # The starter: 0 to 0.62 s, a motor whine near 170 Hz, slowed at each compression stroke
    # (about 7 a second) and rough with its brushes.
    crank_end = 0.62
    crank = t < crank_end
    stroke = 0.5 + 0.5 * np.cos(2 * np.pi * 7.0 * t)
    f = 165.0 * (1.0 - 0.18 * stroke)
    phase = 2 * np.pi * np.cumsum(f) / SR
    whine = (np.sin(phase) + 0.5 * np.sin(2 * phase + 0.4) + 0.3 * np.sign(np.sin(3 * phase))) * 0.25
    chug = shape(rng.standard_normal(n), [(120.0, 60.0, 1.0), (420.0, 150.0, 0.4)]) * (stroke ** 3) * 0.9
    env = np.minimum(t / 0.03, 1.0) * crank
    y += (whine + chug) * env
    # The catch: firings from 0.55 s, quickly closer (a rev to about 1600 rpm), then easing back
    # towards the idle's 30 a second.
    k = 0
    tt = 0.55
    while tt < dur - 0.02:
        u = tt - 0.55
        rate = 30.0 + 50.0 * np.exp(-((u - 0.28) / 0.2) ** 2) + 12.0 * np.exp(-u / 0.08)
        strength = (1.0 if k % 4 else 1.15) * (0.6 + 0.4 * min(u / 0.12, 1.0)) * (1.0 + 0.5 * np.exp(-((u - 0.25) / 0.18) ** 2))
        y += firing(n, tt, strength, rng) * 1.6
        tt += 1.0 / rate * rng.uniform(0.94, 1.06)
        k += 1
    y = shape(y, [(90.0, 50.0, 1.0), (260.0, 120.0, 0.6), (900.0, 600.0, 0.25)], floor=0.05)
    # Fading out from 1.3 s, as the loop (playing from the start) is heard over it.
    y *= np.where(t > 1.3, np.clip(1.0 - (t - 1.3) / (dur - 1.3), 0.0, 1.0) ** 1.5, 1.0)
    write(WORLD / "car_start.wav", fade(y, 0.004, 0.05), -2.0)


def car_skid():
    rng = np.random.default_rng(20261214)
    dur = 1.5
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    # The squeal: three tones near 1 kHz, each wavering slowly (whole cycles in the loop) and
    # chattering (the tread catching and slipping).
    for f0, g, wob, chat in [(980.0, 1.0, 2.0, 46.0), (1310.0, 0.6, 3.0, 52.0), (1720.0, 0.35, 4.0, 60.0)]:
        wob_hz = wob / dur
        chat_hz = round(chat * dur) / dur
        f = f0 * (1.0 + 0.045 * np.sin(2 * np.pi * wob_hz * t + rng.uniform(0, 6.28))) * (1.0 + 0.012 * np.sin(2 * np.pi * chat_hz * t))
        # (The phase made to come round whole at the loop's end.)
        ph = np.cumsum(f) / SR
        cycles = round(ph[-1])
        ph *= cycles / ph[-1]
        amp = 0.75 + 0.25 * np.sin(2 * np.pi * (round(9 * dur) / dur) * t + rng.uniform(0, 6.28))
        y += np.sin(2 * np.pi * ph) * g * amp
    rough = band(rng.standard_normal(n), 500.0, 4500.0)
    rough = shape(rough, [(1000.0, 500.0, 1.0), (2500.0, 900.0, 0.5)], floor=0.1)
    y = y * 0.5 + rough / np.abs(rough).max() * 0.55
    write(WORLD / "car_skid.wav", y, -3.0)


def car_crash(i):
    rng = np.random.default_rng(20261220 + i)
    dur = 1.4
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    # The body's thud.
    f = rng.uniform(48.0, 66.0) * (1.0 + 0.6 * np.exp(-t / 0.03))
    y += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.16) * 1.4
    # The crunch: several blows in the first quarter second, each a burst of noise through the
    # sheet metal's ringing.
    metal = [(rng.uniform(320, 420), 40.0, 1.0), (rng.uniform(780, 900), 60.0, 0.8),
             (rng.uniform(1450, 1650), 90.0, 0.6), (rng.uniform(2500, 2800), 140.0, 0.45),
             (rng.uniform(3900, 4400), 220.0, 0.3)]
    blows = np.zeros(n)
    for b in range(rng.integers(5, 8)):
        t0 = 0.0 if b == 0 else rng.uniform(0.01, 0.26)
        a = int(t0 * SR)
        m = n - a
        bt = np.arange(m) / SR
        blows[a:] += rng.standard_normal(m) * np.exp(-bt / rng.uniform(0.02, 0.06)) * (1.0 if b == 0 else rng.uniform(0.3, 0.8))
    crunch = band(shape(blows, metal, floor=0.04), 60.0, 6500.0)
    y += crunch / np.abs(crunch).max() * 1.1
    # The panels ringing on a little.
    ring = shape(rng.standard_normal(n), [(m[0], 6.0, m[2]) for m in metal[:3]]) * np.exp(-t / 0.35)
    y += ring / np.abs(ring).max() * 0.25
    # Bits falling after: glass and trim, a few bright pings.
    for k in range(rng.integers(6, 11)):
        t0 = rng.uniform(0.15, 0.9)
        a = int(t0 * SR)
        m = min(int(0.08 * SR), n - a)
        bt = np.arange(m) / SR
        fr = rng.uniform(2800, 7200)
        y[a:a + m] += np.sin(2 * np.pi * fr * bt) * np.exp(-bt / rng.uniform(0.01, 0.03)) * rng.uniform(0.08, 0.2)
    write(WORLD / f"car_crash_{i}.wav", fade(y, 0.001, 0.15), -1.0)


def punch_swish(i):
    rng = np.random.default_rng(20261230 + i)
    dur = rng.uniform(0.2, 0.28)
    n = int(dur * SR)
    t = np.arange(n) / SR
    u = t / dur
    x = rng.standard_normal(n)
    # The arm's speed: up and down over the swing; the noise's pitch with it (a sliding band,
    # made by mixing three fixed bands by how fast the arm moves).
    speed = np.sin(np.pi * u) ** 1.5
    low = band(x, 250.0, 800.0)
    mid = band(x, 700.0, 1800.0)
    high = band(x, 1600.0, 3600.0)
    y = low * (1.0 - speed) * 0.6 + mid * speed + high * speed ** 2 * 0.6
    y *= speed
    write(WEAPONS / f"punch_swish_{i}.wav", fade(y, 0.002, 0.02), -6.0)


def punch_hit(i):
    rng = np.random.default_rng(20261240 + i)
    dur = 0.3
    n = int(dur * SR)
    t = np.arange(n) / SR
    # The thump in the body.
    f = rng.uniform(85.0, 120.0) * (1.0 + 0.5 * np.exp(-t / 0.01))
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / rng.uniform(0.04, 0.06))
    # The knuckles' slap on cloth: a short dull crack.
    slap = shape(rng.standard_normal(n), [(rng.uniform(600, 900), 400.0, 1.0), (2000.0, 1200.0, 0.4)], floor=0.02)
    slap *= np.exp(-t / 0.012)
    slap /= np.abs(slap).max()
    # The cloth after it.
    rustle = band(rng.standard_normal(n), 1500.0, 6000.0) * np.exp(-((t - 0.05) / 0.05) ** 2) * 0.08
    y = thump * 1.2 + slap * 0.7 + rustle
    write(WEAPONS / f"punch_hit_{i}.wav", fade(y, 0.0005, 0.06), -2.0)


def main():
    parts = sys.argv[1:] or ["car", "fists"]
    if "car" in parts:
        car_start()
        car_skid()
        for i in (1, 2, 3):
            car_crash(i)
    if "fists" in parts:
        for i in (1, 2, 3):
            punch_swish(i)
        for i in (1, 2, 3, 4):
            punch_hit(i)


if __name__ == "__main__":
    main()
