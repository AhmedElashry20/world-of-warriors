#!/usr/bin/env python3
"""The match's calls (our own work, synthesised, no samples):

    python3 tools/audio/make_match_calls.py

call_good.wav   our side did it: three plucked strings (an oud's, by Karplus and Strong) going up.
call_bad.wav    the other side did it: two low ones coming down a half step.
call_big.wav    the last minute, overtime, the last two squads: a big frame drum struck twice
                over a low horn that swells and goes.
call_tick.wav   each of the last ten seconds: the drum's dry edge.
drums_last.wav  8 s loop under the end of a close match: a frame drum and a goblet drum (dum and tek)
                in a slow maqsum, 90 beats a minute.
44.1 kHz mono 16-bit WAV into assets/audio/world/. numpy only.
"""
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "world"
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, hz):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(X / np.sqrt(1 + (f / hz) ** 4), len(x))


def highpass(x, hz):
    return x - lowpass(x, hz)


def pluck(hz, sec, bright=0.5):
    """A plucked gut string: a burst of noise going round a delay line that dulls it."""
    n = int(SR * sec)
    p = int(SR / hz)
    line = lowpass(rng.standard_normal(p * 4), 1500 + 4000 * bright)[:p]
    line -= line.mean()
    # (Plucked near the bridge: the picking point combs out some overtones.)
    line = line - 0.7 * np.roll(line, max(p // 7, 1))
    out = np.zeros(n)
    prev = 0.0
    for i in range(n):
        j = i % p
        v = line[j]
        out[i] = v
        line[j] = 0.996 * (0.62 * v + 0.38 * prev)
        prev = v
    body = lowpass(out, 380) * 0.9
    x = out + body
    return x / np.abs(x).max() * np.minimum(1, (n - np.arange(n)) / (0.05 * SR))


def dum(sec=0.9, hz=72.0, slap=0.25):
    """The drum's open stroke: a skin's first modes, falling a little in pitch as it settles."""
    x = t(sec)
    out = np.zeros(len(x))
    for ratio, amp, dec in [(1.0, 1.0, 4.5), (1.59, 0.45, 8.0), (2.14, 0.28, 11.0), (2.65, 0.15, 15.0)]:
        f = hz * ratio * (1 + 0.35 * np.exp(-x * 28))
        out += amp * np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-dec * x)
    out += slap * lowpass(rng.standard_normal(len(x)), 2500) * np.exp(-70 * x)
    return out


def tek(sec=0.25, hz=420.0, amp=1.0):
    """The rim stroke: high modes and a dry crack."""
    x = t(sec)
    out = np.zeros(len(x))
    for ratio, a, dec in [(1.0, 0.8, 32), (1.52, 0.6, 40), (2.31, 0.5, 48), (3.4, 0.3, 60)]:
        out += a * np.sin(2 * np.pi * hz * ratio * x) * np.exp(-dec * x)
    out += 0.7 * highpass(rng.standard_normal(len(x)), 1800) * np.exp(-85 * x)
    return out * amp


def horn(hz, sec):
    x = t(sec)
    env = np.interp(x, [0, 0.35, 0.8, sec], [0, 1, 0.8, 0]) ** 1.3
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.1 * x) * np.interp(x, [0, 0.6, sec], [0, 1, 1])
    ph = np.cumsum(hz * vib) / SR
    out = np.zeros(len(x))
    for h in range(1, 14):
        # Brighter as it swells, as a horn is.
        out += np.sin(2 * np.pi * h * ph) / h * env ** (1 + 0.22 * h)
    return out


def put(into, x, at):
    i = int(at * SR)
    n = min(len(x), len(into) - i)
    into[i:i + n] += x[:n]


def room(x, sec=0.9, wet=0.22):
    n = int(sec * SR)
    ir = lowpass(rng.standard_normal(n), 3800) * np.exp(-np.arange(n) / SR * 6.0 / sec)
    ir /= np.sqrt((ir ** 2).sum())
    size = len(x) + n
    w = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    out = np.zeros(size)
    out[:len(x)] += x
    return out + w * wet


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(name, "%.2f s" % (len(x) / SR), "rms %.1f dB" % (20 * np.log10(np.sqrt((x ** 2).mean()) + 1e-9)))


def fade(x, sec):
    n = int(sec * SR)
    x[-n:] *= np.linspace(1, 0, n)
    return x


D, EB, FS, G, A = 146.83, 155.56, 185.0, 196.0, 220.0

good = np.zeros(int(1.1 * SR))
for hz, at in [(D * 2, 0.0), (FS * 2, 0.09), (A * 2, 0.18)]:
    put(good, pluck(hz, 0.9, 0.7), at)
put(good, dum(0.6, 95, 0.15) * 0.6, 0.18)
save("call_good.wav", fade(room(good, 0.6), 0.2), 0.7)

bad = np.zeros(int(1.1 * SR))
put(bad, pluck(EB, 1.0, 0.35), 0.0)
put(bad, pluck(D * 0.5, 0.9, 0.3), 0.2)
put(bad, dum(0.7, 60, 0.1) * 0.8, 0.2)
save("call_bad.wav", fade(room(bad, 0.6), 0.2), 0.7)

big = np.zeros(int(2.3 * SR))
put(big, dum(1.2, 58, 0.35) * 1.2, 0.0)
put(big, dum(1.4, 52, 0.35) * 1.4, 0.32)
put(big, horn(D * 0.5, 2.0) * 0.45, 0.3)
put(big, horn(A * 0.5, 2.0) * 0.28, 0.3)
save("call_big.wav", fade(room(big, 1.4, 0.35), 0.5), 0.85)

tick = np.zeros(int(0.3 * SR))
put(tick, tek(0.25, 520), 0.0)
put(tick, dum(0.25, 110, 0.0) * 0.5, 0.0)
save("call_tick.wav", fade(room(tick, 0.25, 0.12), 0.05), 0.55)

BEAT = 60.0 / 90.0
BARS = 3
length = int(round(BARS * 4 * BEAT * SR))
loop = np.zeros(length * 2)
# Maqsum: dum tek - tek dum - tek - (eighths), and a low heart under the first beat.
for rep in range(2):
    for bar in range(BARS):
        b0 = rep * length / SR + bar * 4 * BEAT
        for eighth, kind, amp in [(0, "d", 1.0), (1, "t", 0.5), (3, "t", 0.6), (4, "d", 0.85), (6, "t", 0.55)]:
            hit = dum(0.8, 78, 0.12) if kind == "d" else tek(0.22, 380 + rng.uniform(-15, 15), 0.45)
            put(loop, hit * amp * rng.uniform(0.92, 1.05), b0 + eighth * BEAT / 2)
        put(loop, dum(1.4, 46, 0.05) * 0.9, b0)
        if bar == BARS - 1:
            for k in range(4):
                put(loop, tek(0.15, 450, 0.18 + 0.08 * k), b0 + (7 + k / 4) * BEAT / 2)
wet = room(loop, 0.8, 0.2)
# (The second time round, so the room's tail of the end is already under the start: no seam.)
save("drums_last.wav", wet[length:length * 2], 0.6)
