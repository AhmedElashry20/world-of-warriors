#!/usr/bin/env python3
"""The city collection's patterns, drawn from nothing (our own work: numpy, no pictures read):

    python3 tools/textures/make_city_patterns.py [out_dir]

One repeating tile a city, geometry only, after the building and weaving crafts its streets are known
for (no writing, no flag, no emblem, no place of worship):

    riyadh    mud-brick triangles and stepped gables       jeddah    turned-wood window lattice
    cairo     tent-maker's applique rosettes               damascus  striped stone and an inlaid star
    dubai     dune ridges                                  abudhabi  woven palm leaf
    amman     mosaic chips and a braid                     baghdad   glazed bricks in stepped diamonds
    tripoli   courtyard tiles                              algiers   zigzags and lozenges
    beirut    arcades                                      khartoum  painted-house triangles, two rivers

cloth_prints.png   256 x 3328: the twelve tiles one under the other in CITIES' order (a texture
                   array, a layer a city), grey: four levels that pick a cloth's four stops
                   (outfit.gdshader's print, nimr_atlas.gdshader); the thirteenth layer the shemagh's
                   check (tools/shemagh_pattern.py), so the cloth shaders read one texture for both.
gun_<city>.png     256 px: the same tile in the city's own colours, laid over a gun (GunPaint).

Keep CITIES in step with CityLooks.CITIES and the colours with CityLooks.GUN_STOPS (the unit test
test_city_looks compares both).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ASSETS = Path(__file__).resolve().parents[2] / "assets"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ASSETS / "textures" / "city"
SIZE = 256
SS = 4  # each pixel from SS x SS samples
CITIES = ["riyadh", "jeddah", "cairo", "damascus", "dubai", "abudhabi", "amman", "baghdad", "tripoli",
          "algiers", "beirut", "khartoum"]
# The gun's four colours for the four levels, sRGB (the first the darkest).
GUN_STOPS = {
    "riyadh": ["2c1710", "6b3a22", "9c5f38", "ecd3a2"],
    "jeddah": ["10312f", "1f6a62", "7fb5a4", "f0e6d2"],
    "cairo": ["14233f", "1f4f8a", "c8742c", "f1dfb6"],
    "damascus": ["17171a", "4a4038", "a88c66", "ece2cf"],
    "dubai": ["10161f", "23384f", "b98a3a", "f0cf86"],
    "abudhabi": ["0e2a38", "c7a55a", "e8dfc4", "2f7486"],
    "amman": ["3c2420", "8e4a38", "b27f64", "cfa588"],
    "baghdad": ["0e2548", "1a6f8e", "c2955a", "eed9ad"],
    "tripoli": ["0f2b27", "d6a23f", "f3ead2", "2b7560"],
    "algiers": ["2a1a16", "a63d22", "e0a23a", "f2e4c8"],
    "beirut": ["23284a", "9c4338", "c9724f", "efd9bd"],
    "khartoum": ["1b2733", "e7b13f", "f3ecdc", "9c4328"],
}
# The grey that picks each stop: the middle of outfit.gdshader band()'s four steps.
LEVELS = np.array([0.11, 0.36, 0.61, 0.90])


def grid():
    n = SIZE * SS
    c = (np.arange(n) + 0.5) / n
    return np.meshgrid(c, c)  # x right, y down, 0..1


def rep(x, n):
    """x cut into n cells: (cell number, -0.5..0.5 inside it)."""
    v = x * n
    return np.floor(v).astype(int), v - np.floor(v) - 0.5


def riyadh(x, y):
    out = np.full(x.shape, 2)
    row, v = rep(y, 4)
    # Bands by turns: a row of tall triangles, a row of stepped gables; a dark thread between.
    _, u = rep(x, 6)
    tall = np.abs(u) < (v + 0.36) * 0.62
    small = (np.abs(u) < (v + 0.02) * 0.62) & (v > -0.02)
    even = row % 2 == 0
    out = np.where(even & tall & (v < 0.36), 1, out)
    out = np.where(even & small & (v < 0.36), 3, out)
    _, g = rep(x + 1 / 8, 4)
    step = np.floor((v + 0.40) / 0.19) * 0.115
    gable = (np.abs(g) < 0.02 + step) & (v > -0.40) & (v < 0.36)
    inner = (np.abs(g) < step - 0.15) & (v > -0.05) & (v < 0.36)
    out = np.where(~even & gable, 3, out)
    out = np.where(~even & inner, 0, out)
    return np.where(np.abs(v) > 0.44, 0, out)


def jeddah(x, y):
    # Beads where the turned bars cross, set on the slant, a little star of light between them.
    a, b = x + y, x - y
    _, u = rep(a, 4)
    _, v = rep(b, 4)
    r = np.hypot(u, v)
    out = np.full(x.shape, 0)
    out = np.where((np.abs(u) < 0.095) | (np.abs(v) < 0.095), 1, out)
    out = np.where(np.maximum(np.abs(np.abs(u) - 0.5), np.abs(np.abs(v) - 0.5)) < 0.13, 2, out)
    out = np.where(r < 0.27, 2, out)
    out = np.where(r < 0.17, 3, out)
    return np.where(r < 0.07, 1, out)


def petals(u, v, n, r0, amp, turn=0.0):
    t = np.arctan2(v, u) + turn
    return np.hypot(u, v) < r0 + amp * np.cos(n * t)


def cairo(x, y):
    _, u = rep(x, 2)
    _, v = rep(y, 2)
    out = np.full(x.shape, 1)
    out = np.where(petals(u, v, 8, 0.385, 0.065), 3, out)
    out = np.where(petals(u, v, 8, 0.325, 0.060), 0, out)
    out = np.where(petals(u, v, 8, 0.235, 0.075), 2, out)
    out = np.where(petals(u, v, 8, 0.125, 0.030, np.pi / 8), 3, out)
    out = np.where(np.hypot(u, v) < 0.055, 0, out)
    # The corners' smaller flowers.
    cu, cv = 0.5 - np.abs(u), 0.5 - np.abs(v)
    out = np.where(petals(cu, cv, 4, 0.150, 0.055), 2, out)
    return np.where(petals(cu, cv, 4, 0.075, 0.030), 3, out)


def star8(u, v, r):
    s = np.maximum(np.abs(u), np.abs(v))
    d = (np.abs(u) + np.abs(v)) / np.sqrt(2)
    return np.minimum(s, d) < r


def damascus(x, y):
    row, v = rep(y, 6)
    out = np.where(row % 2 == 0, 1, 2)
    # The courses' joints.
    _, j = rep(x + (row % 2) * 0.125, 4)
    out = np.where((np.abs(v) > 0.46) | (np.abs(j) > 0.488), 0, out)
    for cx, cy in ((0.25, 0.25), (0.75, 0.75)):
        u, w = x - cx, y - cy
        out = np.where(star8(u, w, 0.150), 0, out)
        out = np.where(star8(u, w, 0.132), 3, out)
        out = np.where(star8(u, w, 0.092), 1, out)
        out = np.where(star8(u, w, 0.060), 3, out)
        out = np.where(np.hypot(u, w) < 0.030, 0, out)
    return out


def dubai(x, y):
    # Ridges that swell and thin as they cross, a bright crest on each lee side.
    w = y * 5 + 0.42 * np.sin(2 * np.pi * x) + 0.16 * np.sin(4 * np.pi * x + 1.3 + 2 * np.pi * y)
    f = w - np.floor(w)
    k = np.floor(w).astype(int) % 5
    crest = 0.10 + 0.05 * np.sin(2 * np.pi * (x + k / 5.0))
    out = np.where(f < crest, 3, np.where(f < crest + 0.17, 2, np.where(f < 0.66, 1, 0)))
    return out


def abudhabi(x, y):
    # Palm leaf plaited on the slant, two over two; every fourth strand dyed.
    a, b = (x + y) * 8, (x - y) * 8
    i, j = np.floor(a).astype(int), np.floor(b).astype(int)
    u, v = a - i - 0.5, b - j - 0.5
    over = (i + j) % 4 < 2
    across = np.where(over, v, u)
    strand = np.where(over, j, i) % 8
    base = np.where(np.isin(strand, (2, 3)), 1, np.where(strand == 6, 2, 3))
    out = np.where(np.abs(across) > 0.41, 0, base)
    return np.where((np.abs(across) < 0.05) & (base == 3), 2, out)


def amman(x, y):
    # Stone chips, each one level, in a braid of two strands over a chequered ground.
    n = 32
    ci, u = rep(x, n)
    cj, v = rep(y, n)
    rng = np.random.default_rng(7)
    jit = rng.uniform(-0.09, 0.09, (n, n, 2))
    gap = np.maximum(np.abs(u - jit[cj % n, ci % n, 0]), np.abs(v - jit[cj % n, ci % n, 1])) > 0.42
    cx, cy = (ci + 0.5) / n, (cj + 0.5) / n
    row = np.floor(cy * 2).astype(int)
    d = cy * 2 - row - 0.5
    s1 = 0.25 * np.sin(2 * np.pi * cx * 2 + row * np.pi)
    a, b = np.abs(d - s1), np.abs(d + s1)
    out = np.where((ci + cj) % 4 == 0, 2, 3)
    front = np.cos(2 * np.pi * cx * 2 + row * np.pi) > 0
    sa = np.where(a < 0.055, 3, np.where(a < 0.12, 1, 9))
    sb = np.where(b < 0.055, 3, np.where(b < 0.12, 2, 9))
    first, second = np.where(front, sa, sb), np.where(front, sb, sa)
    out = np.where(second < 9, second, out)
    out = np.where(first < 9, first, out)
    out = np.where(np.abs(d) > 0.44, 1, out)
    return np.where(gap, 0, out)


def baghdad(x, y):
    # Bricks laid flat; the glazed ones step into diamonds, one inside the other.
    rows, cols = 24, 12
    r, v = rep(y, rows)
    shift = (r % 2) * 0.5
    c, u = rep(x + shift / cols, cols)
    bx = (c + 0.5 - shift) / cols
    dx = np.abs(((bx * 2 + 0.5) % 1.0) - 0.5)
    dy = np.abs((((r + 0.5) / rows * 2 + 0.5) % 1.0) - 0.5)
    d = dx + dy
    out = np.where(d < 0.10, 3, np.where(d < 0.24, 1, np.where(d < 0.36, 2, np.where(d < 0.52, 1, 2))))
    out = np.where(d > 0.88, 3, out)
    return np.where((np.abs(v) > 0.40) | (np.abs(u) > 0.455), 0, out)


def tripoli(x, y):
    i, u = rep(x, 2)
    j, v = rep(y, 2)
    out = np.full(x.shape, 3)
    # Four lobes round a square, a small tile set on each corner.
    lobes = np.zeros(x.shape, bool)
    core = np.zeros(x.shape, bool)
    for a, b in ((0.17, 0), (-0.17, 0), (0, 0.17), (0, -0.17)):
        lobes |= np.hypot(u - a, v - b) < 0.215
        core |= np.hypot(u - a, v - b) < 0.150
    out = np.where(lobes, 1, out)
    out = np.where(core, 2, out)
    out = np.where(np.abs(u) + np.abs(v) < 0.155, 0, out)
    out = np.where(np.abs(u) + np.abs(v) < 0.085, 3, out)
    corner = (0.5 - np.abs(u)) + (0.5 - np.abs(v))
    out = np.where(corner < 0.27, 0, out)
    out = np.where(corner < 0.20, 1, out)
    out = np.where(corner < 0.09, 2, out)
    return np.where((np.abs(u) > 0.492) | (np.abs(v) > 0.492), 0, out)


def algiers(x, y):
    _, u = rep(x, 4)
    row, v = rep(y, 3)
    tri = np.abs(u) * 2  # 0 at the point, 1 between
    # Nested zigzags above, a line of lozenges with a dot under them.
    z = v + 0.5 - tri * 0.22
    out = np.full(x.shape, 0)
    out = np.where((z > 0.00) & (z < 0.09), 2, out)
    out = np.where((z > 0.13) & (z < 0.25), 1, out)
    out = np.where((z > 0.29) & (z < 0.34), 3, out)
    lz = np.abs(u) * 1.0 + np.abs(v - 0.24) * 2.1
    out = np.where(lz < 0.46, 1, out)
    out = np.where(lz < 0.33, 3, out)
    out = np.where(lz < 0.17, 0, out)
    return np.where(v > 0.488, 3, out)


def beirut(x, y):
    # Arcades, each course half a bay on: a pale frame, a shaded reveal, a window's light.
    row, v = rep(y, 3)
    _, u = rep(x + (row % 2) * 0.125 + (row % 3 == 2) * 0.125, 4)
    top = v + 0.10

    def arch(w, lift):
        return (np.abs(u) < w) & (top > 0) | (np.hypot(u, top) < w) & (top <= 0) & (v > -0.46 + lift)

    out = np.full(x.shape, 1)
    out = np.where(arch(0.37, 0), 3, out)
    out = np.where(arch(0.31, 0), 2, out)
    out = np.where(arch(0.20, 0), 0, out)
    out = np.where(v > 0.43, 3, out)
    return np.where(v > 0.475, 0, out)


def khartoum(x, y):
    out = np.full(x.shape, 3)
    # Two rows of house-front triangles, points up and down, and the two rivers between them.
    row, v = rep(y, 2)
    _, u = rep(x, 4)
    up = (v > -0.48) & (v < -0.10)
    h = (v + 0.48) / 0.38
    out = np.where(up & (np.abs(u) < h * 0.5), 1, out)
    out = np.where(up & (np.abs(u) < h * 0.5 - 0.16), 2, out)
    out = np.where(up & (np.abs(u) < h * 0.5 - 0.33), 0, out)
    s = 0.075 * np.sin(2 * np.pi * x * 2 + row * np.pi)
    out = np.where(np.abs(v - 0.14 - s) < 0.055, 0, out)
    out = np.where(np.abs(v - 0.14 + s) < 0.040, 2, out)
    _, w = rep(x + 1 / 16, 8)
    dn = (v > 0.31) & (v < 0.47)
    out = np.where(dn & (np.abs(w) < (0.47 - v) / 0.16 * 0.5), 1, out)
    return np.where((np.abs(v) > 0.482) | (np.abs(v + 0.085) < 0.012), 0, out)


def shrink(a):
    """SS x SS samples to a pixel."""
    n = SIZE
    return a.reshape(n, SS, n, SS, -1).mean((1, 3))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    x, y = grid()
    strip = []
    for city in CITIES:
        k = np.clip(globals()[city](x, y), 0, 3)
        grey = shrink(LEVELS[k][..., None])[..., 0]
        # (Upside down: the garments' maps hold their cloth hem up.)
        strip.append(np.round(grey[::-1] * 255).astype(np.uint8))
        stops = np.array([[int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] for h in GUN_STOPS[city]])
        lin = np.where(stops <= 0.04045, stops / 12.92, ((stops + 0.055) / 1.055) ** 2.4)
        rgb = shrink(lin[k])
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - 0.055)
        Image.fromarray(np.round(rgb * 255).astype(np.uint8), "RGB").save(OUT / f"gun_{city}.png", optimize=True)
    check = Image.open(ASSETS / "characters" / "nimr" / "textures" / "shemagh_pattern.png").convert("L")
    strip.append(np.asarray(check.resize((SIZE, SIZE))))
    Image.fromarray(np.concatenate(strip, 0), "L").save(OUT / "cloth_prints.png", optimize=True)
    print("made", len(CITIES), "patterns in", OUT)


if __name__ == "__main__":
    main()
