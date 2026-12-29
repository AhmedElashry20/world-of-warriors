"""Makes the picture every weathered surface of the cities reads: four masks in one, so that one look at
it serves dust, damp, streaks and cracks at once. Drawn from nothing: our own work.
    python3 unreal/Tools/make_look_textures.py          (plain Python, about half a minute)
Writes unreal/Import/Look/weather.png; Tools/import_look.py brings it in.

  red    broad clouds                green  finer clouds, of their own
  blue   cracks: 0 on one, 1 away    alpha  grain
Red, green and alpha are spread evenly from 0 to 1, so that `x > 0.9` is a tenth of any wall."""

import math
import os
import random
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "Import", "Look")
SIDE = 512


class Noise:
    """Perlin's, that meets itself at the picture's edges."""

    def __init__(self, seed):
        r = random.Random(seed)
        self.p = list(range(256))
        r.shuffle(self.p)
        self.p += self.p
        self.g = [(math.cos(k * math.pi / 16), math.sin(k * math.pi / 16)) for k in range(32)]

    def at(self, x, y, wrap):
        i, j = int(x), int(y)
        fx, fy = x - i, y - j
        i, j = i % wrap, j % wrap
        i1, j1 = (i + 1) % wrap, (j + 1) % wrap
        p, g = self.p, self.g
        a, b = g[p[p[i] + j] & 31], g[p[p[i1] + j] & 31]
        c, d = g[p[p[i] + j1] & 31], g[p[p[i1] + j1] & 31]
        u, v = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)
        n0 = (a[0] * fx + a[1] * fy) * (1 - u) + (b[0] * (fx - 1) + b[1] * fy) * u
        n1 = (c[0] * fx + c[1] * (fy - 1)) * (1 - u) + (d[0] * (fx - 1) + d[1] * (fy - 1)) * u
        return n0 * (1 - v) + n1 * v


def clouds(seed, first, octaves, gain=0.5):
    out = [0.0] * (SIDE * SIDE)
    high = 1.0
    for o in range(octaves):
        n, wrap = Noise(seed * 31 + o), first << o
        k = wrap / SIDE
        for y in range(SIDE):
            fy = y * k
            row = y * SIDE
            for x in range(SIDE):
                out[row + x] += high * n.at(x * k, fy, wrap)
        high *= gain
    return out


def even(values):
    """Each value's place among all of them, 0 to 1."""
    order = sorted(range(len(values)), key=values.__getitem__)
    out = [0.0] * len(values)
    last = len(values) - 1
    for i, k in enumerate(order):
        out[k] = i / last
    return out


def cracks(seed, cells):
    """The edges between cells (Worley), their lines bent by the clouds: how far a spot is from one."""
    r = random.Random(seed)
    spots = {(i, j): ((i + r.random()), (j + r.random())) for i in range(cells) for j in range(cells)}
    bx, by = clouds(seed + 1, 8, 4), clouds(seed + 2, 8, 4)
    keep = clouds(seed + 3, 5, 3)
    out = [1.0] * (SIDE * SIDE)
    for y in range(SIDE):
        for x in range(SIDE):
            k = y * SIDE + x
            px, py = x * cells / SIDE + bx[k] * 0.55, y * cells / SIDE + by[k] * 0.55
            ci, cj = math.floor(px), math.floor(py)
            near = []
            for i in (-1, 0, 1):
                for j in (-1, 0, 1):
                    sx, sy = spots[(ci + i) % cells, (cj + j) % cells]
                    sx, sy = sx + (ci + i - (ci + i) % cells), sy + (cj + j - (cj + j) % cells)
                    near.append((math.hypot(sx - px, sy - py), sx, sy))
            near.sort()
            (d0, ax, ay), (d1, qx, qy) = near[0], near[1]
            # (To the line half way between the two nearest spots.)
            off = (d1 * d1 - d0 * d0) / (2 * max(math.hypot(ax - qx, ay - qy), 1e-6))
            # (Not a net: a line runs out where the clouds say so.)
            out[k] = min(1.0, off * 6.0 + max(0.0, keep[k] * 2.2 + 0.15))
    return out


def png(path, w, h, rows):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + r for r in rows), 9)) + chunk(b"IEND", b""))


def main():
    os.makedirs(OUT, exist_ok=True)
    red, green = even(clouds(11, 4, 7, 0.55)), even(clouds(23, 8, 6, 0.6))
    blue, alpha = cracks(37, 7), even(clouds(41, 48, 3, 0.7))
    rows = []
    for y in range(SIDE):
        row = bytearray()
        for x in range(SIDE):
            k = y * SIDE + x
            row += bytes(int(c[k] * 255 + 0.5) for c in (red, green, blue, alpha))
        rows.append(bytes(row))
    png(os.path.join(OUT, "weather.png"), SIDE, SIDE, rows)
    print("weather.png")


if __name__ == "__main__":
    main()
