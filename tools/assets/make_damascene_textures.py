#!/usr/bin/env python3
"""Makes the Levant cities' own texture sets (Damascus, Amman, Beirut), 1k jpg:

    python3 -I tools/assets/make_damascene_textures.py

  damascus_ablaq   Damascus's "ablaq": courses of white limestone and black basalt in turn, as on the
                   Umayyad Mosque's gates, the Azm Palace and the old houses' lower walls. Made from
                   large_sandstone_blocks_01 (Poly Haven, CC0): every other course of its blocks turned
                   to basalt (dark, cool grey, smoother), the others whitened to limestone. Its maps
                   tile as the source's do (4 courses a tile).
  clay_roof_tiles  Beirut's red Marseille-tile roofs (the French mandate's and the old Ottoman houses').
                   Drawn from nothing here (a height field of overlapping clay tiles, each a little
                   different in colour, with tileable soft noise for weathering): 8 tiles across and
                   4 courses down a tile; the courses run down the picture's V (down the roof's slope).

Needs numpy and Pillow. Writes into assets/textures/<set>/ (then import the project).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
TEX = ROOT / "assets" / "textures"
N = 1024


def save(arr, path, quality=90):
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)).save(path, quality=quality)
    print("wrote", path.relative_to(ROOT))


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64) / 255.0


def tile_noise(n, scale, seed):
    """Seamless soft noise in [0, 1] (white noise low-passed in the frequency domain)."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((n, n)))
    k = np.fft.fftfreq(n)[:, None] ** 2 + np.fft.fftfreq(n)[None, :] ** 2
    f *= np.exp(-k * (scale ** 2) * 40.0)
    out = np.real(np.fft.ifft2(f))
    return (out - out.min()) / (out.max() - out.min())


def normal_from_height(h, strength):
    """OpenGL-style (Y up) normal map from a tiling height field (pixels)."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


# --- Damascus ablaq -------------------------------------------------------------------------------

# The source's horizontal joints (rows of 1024, measured as the darkest rows): four courses a tile.
JOINTS = [80, 324, 588, 852]


def joint_rows(lum, nominal, reach=22):
    """For each column the row of this joint (the darkest within reach of the nominal), smoothed."""
    ys = np.arange(nominal - reach, nominal + reach) % N
    band = lum[ys, :]
    # (A little blur across, so one dark pebble does not pull the joint up or down.)
    k = np.ones(9) / 9.0
    band = np.stack([np.convolve(np.pad(r, 4, mode="wrap"), k, mode="valid") for r in band])
    rows = ys[np.argmin(band, axis=0)].astype(np.float64)
    rows = np.where(rows < nominal - reach, rows + N, rows)
    sm = np.convolve(np.pad(rows, 30, mode="wrap"), np.ones(61) / 61.0, mode="valid")
    return sm


def ablaq():
    src = TEX / "large_sandstone_blocks_01"
    diff = load(src / "large_sandstone_blocks_01_diff_1k.jpg")
    lum = diff @ np.array([0.3, 0.59, 0.11])
    joints = [joint_rows(lum, j) for j in JOINTS]
    yy = np.arange(N)[:, None].astype(np.float64)
    # Which course a pixel is in: past joint k (counted round the tile from the first).
    dark = np.zeros((N, N))
    for k in range(4):
        a = joints[k][None, :]
        b = joints[(k + 1) % 4][None, :] + (N if k == 3 else 0)
        y = np.where(yy < a, yy + N, yy) if k == 3 else yy
        inside = np.clip((y - a) / 3.0, 0, 1) * np.clip((b - y) / 3.0, 0, 1)
        if k % 2 == 1:
            dark = np.maximum(dark, inside)
    dark = dark[..., None]
    grey = lum[..., None]
    mean = float(lum.mean())
    # Basalt: dark cool grey, the stone's grain and its blocks' joints kept, mottled.
    basalt = np.array([0.3, 0.295, 0.3]) * (1.0 + (grey / mean - 1.0) * 0.6)
    basalt = basalt * (0.92 + 0.16 * tile_noise(N, 6.0, 11)[..., None])
    # Limestone: the sandstone whitened and a little less yellow.
    lime = (diff * 0.55 + grey * 0.45) * 0.8 + mean * 0.2
    lime = lime * (0.74 / mean) * np.array([1.0, 0.98, 0.93])
    lime = np.minimum(lime, 0.95)
    out = lime * (1 - dark) + basalt * dark
    # The joints between courses stay dark (the mortar line read through both).
    jline = np.zeros((N, N))
    for j in joints:
        d = np.abs(yy - j[None, :])
        d = np.minimum(d, np.abs(yy + N - j[None, :]))
        jline = np.maximum(jline, np.clip(1.0 - d / 3.0, 0, 1))
    out = out * (1.0 - 0.3 * jline[..., None])
    dst = TEX / "damascus_ablaq"
    save(out, dst / "damascus_ablaq_diff_1k.jpg")
    nor = load(src / "large_sandstone_blocks_01_nor_gl_1k.jpg")
    # Basalt is dressed smoother: its relief flattened toward straight up.
    flat = np.array([0.5, 0.5, 1.0])
    nor = nor * (1 - dark * 0.5) + flat * dark * 0.5
    save(nor, dst / "damascus_ablaq_nor_gl_1k.jpg")
    rough = load(src / "large_sandstone_blocks_01_rough_1k.jpg")
    rough = rough * (1 - dark * 0.25)
    save(rough, dst / "damascus_ablaq_rough_1k.jpg")
    ao = load(src / "large_sandstone_blocks_01_ao_1k.jpg")
    save(ao, dst / "damascus_ablaq_ao_1k.jpg")
    lin = np.power(out, 2.2).reshape(-1, 3).mean(0)
    print("damascus_ablaq linear mean: Color(%.3f, %.3f, %.3f)" % tuple(lin))


# --- Beirut's clay roof tiles ---------------------------------------------------------------------

COLS = 8
ROWS = 4


def roof_tiles():
    u = (np.arange(N)[None, :] + 0.5) / N * COLS
    v = (np.arange(N)[:, None] + 0.5) / N * ROWS
    col = np.floor(u).astype(int) % COLS
    row = np.floor(v).astype(int) % ROWS
    fu = u - np.floor(u)
    fv = v - np.floor(v)
    rng = np.random.default_rng(7)
    shade = rng.uniform(-1, 1, (ROWS, COLS))
    hue = rng.uniform(-1, 1, (ROWS, COLS))
    # A Marseille tile: two rounded ribs along it (down the slope), the overlap a step at its lower end.
    rib = 0.5 + 0.5 * np.cos((fu * 2.0 - 0.5) * 2 * np.pi)
    edge = np.clip(np.minimum(fu, 1 - fu) / 0.05, 0, 1)
    # Each tile rises from its head (under the course above) to its nose, where it laps the next.
    rise = 0.35 + 0.65 * fv
    nose = np.clip((1.0 - fv) / 0.06, 0, 1)
    h = (0.55 * rib + 0.45) * edge * rise * nose
    # The shadow of the course above on a tile's head.
    under = np.clip(fv / 0.12, 0, 1)
    h = h * (0.6 + 0.4 * under)
    weather = tile_noise(N, 18.0, 3)
    fine = tile_noise(N, 3.0, 4)
    base = np.array([0.62, 0.27, 0.15])
    tint = base[None, None, :] * (1.0 + 0.16 * shade[row, col][..., None])
    tint = tint + np.stack([0.05 * hue[row, col], 0.03 * hue[row, col], -0.01 * hue[row, col]], -1)
    # Old roofs: dark lichen and soot in soft patches, paler where the sun has bleached them.
    lichen = np.clip((weather - 0.55) * 3.0, 0, 1)[..., None]
    out = tint * (0.55 + 0.45 * h[..., None]) * (0.9 + 0.2 * fine[..., None])
    out = out * (1 - 0.45 * lichen) + np.array([0.18, 0.16, 0.12]) * 0.45 * lichen
    out = out * (0.55 + 0.45 * under[..., None] ** 0.5) * (0.45 + 0.55 * nose[..., None] ** 0.4)
    out = out * np.clip(0.4 + 1.2 * edge[..., None], 0, 1)
    dst = TEX / "clay_roof_tiles"
    save(out, dst / "clay_roof_tiles_diff_1k.jpg")
    save(normal_from_height(h + fine * 0.05, 9.0), dst / "clay_roof_tiles_nor_gl_1k.jpg")
    rough = 0.72 + 0.18 * lichen[..., 0] - 0.08 * h
    save(np.repeat(rough[..., None], 3, -1), dst / "clay_roof_tiles_rough_1k.jpg")


if __name__ == "__main__":
    which = sys.argv[1:] or ["ablaq", "roof"]
    if "ablaq" in which:
        ablaq()
    if "roof" in which:
        roof_tiles()
