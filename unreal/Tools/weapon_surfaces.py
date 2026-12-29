"""Draws the small surfaces the weapons and the hands are given over their own maps, each a picture that
repeats: the wear of metal (smudges, scratches, grain), cloth's weave, leather's grain. Plain Python, the
same pictures every run; Tools/import_weapons.py calls it.
    python3 Tools/weapon_surfaces.py <folder>"""

import math
import os
import random
import struct
import sys
import zlib


def png(path, size, channels):
    """`channels`: three lists of size x size numbers, 0 .. 1."""
    rows = bytearray()
    r, g, b = channels
    for y in range(size):
        rows.append(0)
        for x in range(y * size, (y + 1) * size):
            for c in (r, g, b):
                rows.append(max(0, min(255, int(c[x] * 255.0 + 0.5))))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(rows), 7)) + chunk(b"IEND", b""))


def noise(size, cells, rng):
    """Smooth noise of `cells` cells across that meets itself at the edges."""
    grid = [[rng.random() for _ in range(cells)] for _ in range(cells)]
    step = cells / size
    ease = []
    for i in range(size):
        at = i * step
        k = int(at)
        t = at - k
        ease.append((k % cells, (k + 1) % cells, t * t * (3 - 2 * t)))
    out = []
    for y in range(size):
        a, b, v = ease[y]
        top, low = grid[a], grid[b]
        for x in range(size):
            c, d, u = ease[x]
            p = top[c] + (top[d] - top[c]) * u
            q = low[c] + (low[d] - low[c]) * u
            out.append(p + (q - p) * v)
    return out


def layered(size, cells, octaves, rng):
    out = [0.0] * (size * size)
    much, whole = 1.0, 0.0
    for _ in range(octaves):
        n = noise(size, cells, rng)
        out = [a + b * much for a, b in zip(out, n)]
        whole += much
        much *= 0.55
        cells *= 2
    return [a / whole for a in out]


def spread(a):
    low, high = min(a), max(a)
    return [(x - low) / (high - low) for x in a]


def normal(heights, size, deep):
    """A height picture as a normal map (green up)."""
    r, g, b = [], [], []
    for y in range(size):
        up, down = (y - 1) % size * size, (y + 1) % size * size
        row = y * size
        for x in range(size):
            dx = (heights[row + (x + 1) % size] - heights[row + (x - 1) % size]) * deep
            dy = (heights[down + x] - heights[up + x]) * deep
            k = 1.0 / math.sqrt(dx * dx + dy * dy + 1.0)
            r.append(0.5 - dx * k * 0.5)
            g.append(0.5 + dy * k * 0.5)
            b.append(0.5 + k * 0.5)
    return r, g, b


def wear(folder):
    """Red the smudges of handling, green fine scratches, blue the metal's grain."""
    size, rng = 512, random.Random(11)
    smudge = spread(layered(size, 5, 5, rng))
    lines = [0.0] * (size * size)
    for _ in range(420):
        x, y = rng.random() * size, rng.random() * size
        turn = rng.gauss(0.5, 0.55)
        bend = rng.uniform(-0.006, 0.006)
        long_ = int(rng.uniform(14, 120))
        deep = rng.uniform(0.25, 1.0) ** 2
        for i in range(long_):
            fade = math.sin(math.pi * (i + 0.5) / long_)
            fx, fy = x - math.floor(x), y - math.floor(y)
            for ox, oy, w in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
                k = (int(y) + oy) % size * size + (int(x) + ox) % size
                lines[k] = min(1.0, lines[k] + deep * fade * w)
            x += math.cos(turn)
            y += math.sin(turn)
            turn += bend
    grain = spread([a * 0.6 + b * 0.4 for a, b in zip(noise(size, 256, rng), noise(size, 128, rng))])
    png(os.path.join(folder, "wear.png"), size, (smudge, lines, grain))


def weave(folder):
    """A ripstop's plain weave: threads over and under, every eighth one thicker."""
    size, threads, rng = 256, 32, random.Random(5)
    rough = layered(size, 32, 3, rng)
    pitch = size / threads
    out = []
    for y in range(size):
        v = y / pitch
        for x in range(size):
            u = x / pitch
            a, b = int(u), int(v)
            fu, fv = u - a - 0.5, v - b - 0.5
            over = (a + b) % 2 == 0
            along, across = (fv, fu) if over else (fu, fv)
            thick = 1.25 if (a if over else b) % 8 == 0 else 1.0
            h = math.sqrt(max(0.0, 1.0 - (across * 2.0) ** 2)) * (0.62 + 0.38 * math.cos(along * math.pi)) * thick
            out.append(h + 0.25 * rough[y * size + x])
    png(os.path.join(folder, "weave_normal.png"), size, normal(spread(out), size, 2.2))


def leather(folder):
    """Leather's grain: small swells with creases between them."""
    size, cells, rng = 256, 26, random.Random(3)
    seeds = [[(rng.random(), rng.random(), rng.random()) for _ in range(cells)] for _ in range(cells)]
    fine = layered(size, 32, 3, rng)
    out = []
    for y in range(size):
        v = y * cells / size
        for x in range(size):
            u = x * cells / size
            first, second, tall = 9.0, 9.0, 0.0
            for j in range(int(v) - 1, int(v) + 2):
                for i in range(int(u) - 1, int(u) + 2):
                    s = seeds[j % cells][i % cells]
                    d = (i + s[0] - u) ** 2 + (j + s[1] - v) ** 2
                    if d < first:
                        first, second, tall = d, first, s[2]
                    elif d < second:
                        second = d
            edge = math.sqrt(second) - math.sqrt(first)
            out.append(min(1.0, edge * 2.6) * (0.75 + 0.25 * tall) + 0.35 * fine[y * size + x])
    png(os.path.join(folder, "leather_normal.png"), size, normal(spread(out), size, 2.6))


def draw(folder):
    os.makedirs(folder, exist_ok=True)
    for one in (wear, weave, leather):
        one(folder)


if __name__ == "__main__":
    draw(sys.argv[1])
