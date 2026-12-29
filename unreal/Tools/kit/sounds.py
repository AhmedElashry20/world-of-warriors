"""The sounds of dressing a wound and of picking a thing up, made out of noise and decay: cloth, gauze
drawn off a roll, a tear, a press stud, a strap run through its buckle, a rod turned tight.
    python3 sounds.py <out folder>      (sh Tools/make_kit.sh runs it)
Nobody's recordings. Mono, 48 kHz, 16 bit."""

import math
import os
import random
import struct
import sys
import wave

RATE = 48000


def noise(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def band(x, low, high):
    """What of `x` lies between two pitches (each edge two gentle slopes)."""
    for _ in range(2):
        a = 1.0 - math.exp(-2.0 * math.pi * high / RATE)
        y, out = 0.0, []
        for v in x:
            y += a * (v - y)
            out.append(y)
        x = out
        b = 1.0 - math.exp(-2.0 * math.pi * low / RATE)
        y, out = 0.0, []
        for v in x:
            y += b * (v - y)
            out.append(v - y)
        x = out
    return x


def ring(x, pitch, decay):
    """`x` heard through something that rings at `pitch` for `decay` seconds."""
    r = math.exp(-1.0 / (decay * RATE))
    c, k = 2.0 * r * math.cos(2.0 * math.pi * pitch / RATE), r * r
    y1 = y2 = 0.0
    out = []
    for v in x:
        y = v * (1.0 - r) + c * y1 - k * y2
        out.append(y)
        y1, y2 = y, y1
    return out


def shape(x, points):
    """Louder and softer: (second, loudness) one after another."""
    out, k = [], 0
    for i, v in enumerate(x):
        t = i / RATE
        while k + 1 < len(points) - 1 and t > points[k + 1][0]:
            k += 1
        (t0, a), (t1, b) = points[k], points[k + 1]
        s = min(1.0, max(0.0, (t - t0) / max(t1 - t0, 1e-6)))
        out.append(v * (a + (b - a) * s * s * (3.0 - 2.0 * s)))
    return out


def restless(n, rng, speed, least):
    """A loudness that wanders as a hand in cloth does."""
    out, a, b, left, step = [], rng.random(), rng.random(), 0, 1
    for _ in range(n):
        if left <= 0:
            a, b = b, rng.random() ** 1.6
            step = left = max(8, int(RATE / speed * rng.uniform(0.5, 1.5)))
        s = 1.0 - left / step
        out.append(least + (1.0 - least) * (a + (b - a) * s))
        left -= 1
    return out


def ticks(n, rng, rate, spread, power=2.0):
    """Threads letting go: `rate` a second, none like the last."""
    out, t = [0.0] * n, 0.0
    while True:
        t += rng.uniform(1.0 - spread, 1.0 + spread) / rate
        i = int(t * RATE)
        if i >= n:
            return out
        out[i] = rng.choice((-1.0, 1.0)) * rng.random() ** power


def mix(*parts):
    n = max(len(p) for p, _ in parts)
    out = [0.0] * n
    for p, k in parts:
        top = max(max(abs(v) for v in p), 1e-9)
        for i, v in enumerate(p):
            out[i] += v * k / top
    return out


def times(a, b):
    return [x * y for x, y in zip(a, b)]


def cloth(seconds, rng, low=900.0, high=6500.0, speed=16.0):
    n = int(seconds * RATE)
    return times(band(noise(n, rng), low, high), restless(n, rng, speed, 0.12))


def make():
    out = {}
    r = random.Random(11)
    out["med_cloth"] = shape(cloth(0.42, r), [(0.0, 0.0), (0.06, 1.0), (0.22, 0.55), (0.42, 0.0)]), 0.34
    for k in range(3):
        # Gauze off the roll: a long soft stroke, its threads catching, the hand coming round at the end.
        r = random.Random(20 + k)
        n = int(0.60 * RATE)
        stroke = shape(times(band(noise(n, r), 1400.0 + 200.0 * k, 9000.0), restless(n, r, 9.0, 0.45)), [(0.0, 0.0), (0.16, 1.0), (0.38, 0.65), (0.60, 0.0)])
        threads = shape(band(ticks(n, r, 210.0 + 30.0 * k, 0.8), 1200.0, 7000.0), [(0.0, 0.0), (0.2, 1.0), (0.6, 0.0)])
        out["med_wrap_%d" % (k + 1)] = mix((stroke, 1.0), (threads, 0.5)), 0.32
    r = random.Random(31)
    n = int(0.30 * RATE)
    tear = shape(band(ticks(n, r, 1500.0, 0.9, 1.2), 1100.0, 9000.0), [(0.0, 0.1), (0.05, 0.7), (0.20, 1.0), (0.24, 0.0), (0.30, 0.0)])
    out["med_tear"] = mix((tear, 1.0), (shape(cloth(0.30, r), [(0.0, 0.0), (0.05, 1.0), (0.22, 0.6), (0.30, 0.0)]), 0.35)), 0.5
    r = random.Random(37)
    n = int(0.34 * RATE)
    thud = [math.sin(2.0 * math.pi * (58.0 * i / RATE + 1.6 * (1.0 - math.exp(-i / RATE * 26.0)))) * math.exp(-i / RATE * 17.0) for i in range(n)]
    out["med_press"] = mix((thud, 0.8), (shape(cloth(0.34, r, 500.0, 4200.0), [(0.0, 0.2), (0.03, 1.0), (0.12, 0.3), (0.34, 0.0)]), 0.6)), 0.38
    r = random.Random(41)
    n = int(0.45 * RATE)
    down = [math.sin(2.0 * math.pi * 84.0 * i / RATE) * math.exp(-i / RATE * 30.0) for i in range(n)]
    rattle = shape(ring(ticks(n, r, 60.0, 0.9), 1900.0, 0.010), [(0.0, 0.3), (0.05, 1.0), (0.3, 0.0), (0.45, 0.0)])
    out["med_set_down"] = mix((down, 0.8), (rattle, 0.4), (shape(cloth(0.45, r, 500.0, 5000.0), [(0.0, 0.6), (0.04, 1.0), (0.45, 0.0)]), 0.6)), 0.42
    n = int(0.12 * RATE)
    hit = [0.0] * n
    hit[24], hit[24 + int(0.011 * RATE)] = 1.0, -0.7
    out["med_snap"] = mix((ring(hit, 2350.0, 0.006), 1.0), (ring(hit, 4100.0, 0.004), 0.7), (ring(hit, 780.0, 0.010), 0.5)), 0.5
    r = random.Random(47)
    n = int(0.50 * RATE)
    paper = times(band(ticks(n, r, 420.0, 0.95, 3.0), 2200.0, 11000.0), restless(n, r, 14.0, 0.0))
    out["med_rummage"] = mix((shape(paper, [(0.0, 0.0), (0.05, 1.0), (0.4, 0.8), (0.5, 0.0)]), 1.0), (shape(cloth(0.50, r, 600.0, 4500.0), [(0.0, 0.0), (0.08, 1.0), (0.5, 0.0)]), 0.7)), 0.36
    r = random.Random(53)
    n = int(0.46 * RATE)
    zip_, phase = [0.0] * n, 0.0
    for i in range(n):
        phase += (190.0 + 240.0 * math.sin(math.pi * i / n)) / RATE
        if phase >= 1.0:
            phase -= 1.0
            zip_[i] = r.uniform(0.6, 1.0)
    out["med_strap"] = mix((shape(band(zip_, 500.0, 6000.0), [(0.0, 0.0), (0.08, 0.8), (0.36, 1.0), (0.46, 0.0)]), 0.8), (shape(cloth(0.46, r, 900.0, 7000.0), [(0.0, 0.0), (0.1, 1.0), (0.46, 0.0)]), 0.7)), 0.40
    r = random.Random(59)
    n = int(0.36 * RATE)
    creak, phase = [0.0] * n, 0.0
    for i in range(n):
        phase += (26.0 + 40.0 * i / n) / RATE
        if phase >= 1.0:
            phase -= r.uniform(0.8, 1.2)
            creak[i] = r.uniform(0.5, 1.0)
    out["med_rod"] = mix((shape(ring(creak, 640.0, 0.012), [(0.0, 0.2), (0.2, 1.0), (0.36, 0.0)]), 0.9), (shape(ring(creak, 1330.0, 0.008), [(0.0, 0.2), (0.2, 1.0), (0.36, 0.0)]), 0.6), (shape(cloth(0.36, r), [(0.0, 0.0), (0.1, 1.0), (0.36, 0.0)]), 0.3)), 0.36
    r = random.Random(61)
    n = int(0.36 * RATE)
    grab = shape(ring(ticks(n, r, 40.0, 0.9), 1250.0, 0.012), [(0.0, 0.0), (0.05, 1.0), (0.2, 0.2), (0.36, 0.0)])
    out["med_take"] = mix((shape(cloth(0.36, r, 700.0, 6000.0), [(0.0, 0.0), (0.045, 1.0), (0.16, 0.4), (0.36, 0.0)]), 1.0), (grab, 0.45)), 0.42
    return out


def main():
    folder = sys.argv[1]
    for name, (x, loud) in make().items():
        top = max(abs(v) for v in x)
        data = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v / top * loud)) * 32767)) for v in x)
        with wave.open(os.path.join(folder, name + ".wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(data)
        print(name, "%.2f s" % (len(x) / RATE))


if __name__ == "__main__":
    main()
