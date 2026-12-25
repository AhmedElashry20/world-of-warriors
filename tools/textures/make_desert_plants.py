#!/usr/bin/env python3
"""The open ground's plants, drawn from nothing (our own work: numpy, no pictures read):

    python3 tools/textures/make_desert_plants.py [out_dir]

desert_plants.png  1024 px, 2 x 2: a clump of dry grass, a grey-green saltbush, a camel-thorn half
                   dead, a low green rush. Each stands on the foot of its picture, about its middle.

The game draws them cut out, not blended: where a smaller copy of the picture loses thin blades,
MapKit.plant_texture keeps as much of it covered as the large one.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "assets" / "textures" / "plants"
N, S = 512, 3  # a cell's size, and how many times larger it is drawn


def cell():
    im = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def px(p):
    return ((p[0] * 0.5 + 0.5) * N * S, (1 - p[1]) * N * S)


def shade(col, k):
    return tuple(int(np.clip(c * k, 0, 1) * 255) for c in col) + (255,)


def blade(d, rng, foot, lean, height, width, col, steps=14):
    """A tapering, bending blade: lighter to its tip, one half of its width in shade."""
    t = np.linspace(0, 1, steps)
    x = foot + lean * t ** 1.8
    y = height * (t - 0.18 * abs(lean) * t ** 3)
    dx, dy = np.gradient(x), np.gradient(y)
    ln = np.hypot(dx, dy) + 1e-9
    nx, ny = -dy / ln, dx / ln
    w = width * (1 - t) ** 0.7 * (0.55 + 0.9 * t * (1 - t) * 2)
    for i in range(steps - 1):
        k = 0.5 + 0.6 * t[i]
        for side, tone in ((1, 1.0), (-1, 0.72)):
            quad = [(x[i], y[i]), (x[i] + side * nx[i] * w[i], y[i] + side * ny[i] * w[i]),
                    (x[i + 1] + side * nx[i + 1] * w[i + 1], y[i + 1] + side * ny[i + 1] * w[i + 1]), (x[i + 1], y[i + 1])]
            d.polygon([px(q) for q in quad], fill=shade(col, k * tone))


def grass(rng):
    im, d = cell()
    straw = [(0.86, 0.74, 0.47), (0.78, 0.66, 0.40), (0.70, 0.60, 0.36), (0.62, 0.58, 0.34), (0.90, 0.82, 0.60)]
    for layer, (count, dark) in enumerate(((70, 0.55), (70, 0.78), (60, 1.0))):
        for _ in range(count):
            foot = rng.normal(0, 0.12)
            lean = foot * 1.4 + rng.normal(0, 0.3)
            h = rng.uniform(0.35, 0.95) * (1 - 0.35 * abs(lean))
            c = np.array(straw[rng.integers(len(straw))]) * dark * rng.uniform(0.85, 1.1)
            blade(d, rng, foot, np.clip(lean, -0.82, 0.82), h, rng.uniform(0.008, 0.015), c)
            if layer == 2 and rng.random() < 0.25:
                # A seed head.
                for s in np.linspace(0.8, 1, 7):
                    p = (foot + lean * s ** 1.8, h * (s - 0.18 * abs(lean) * s ** 3))
                    for q in (-1, 1):
                        blade(d, rng, p[0], q * 0.018, 0.0, 0.001, c)
                        a, b = px(p), px((p[0] + q * 0.016, p[1] + 0.02))
                        d.line([a, b], fill=shade((0.92, 0.84, 0.62), 1.0), width=S * 3)
    return im


def bush(rng, wood, leaves, leaf, density, spread, height, depth=5, bare=0.0):
    """A shrub: woody stems forking out of one foot, leaves along the outer twigs, the ones behind
    and beneath in shade."""
    im, d = cell()
    twigs = []

    def grow(p, a, ln, w, level, light):
        q = (p[0] + np.sin(a) * ln, p[1] + np.cos(a) * ln)
        q = (float(np.clip(q[0], -0.93, 0.93)), float(np.clip(q[1], 0.02, 0.97)))
        d.line([px(p), px(q)], fill=shade(wood, 0.45 + 0.6 * light), width=max(int(w * N * S), S))
        if level >= depth - 2:
            twigs.append((p, q, light))
        if level < depth:
            for _ in range(rng.integers(2, 4)):
                grow(q, a + rng.normal(0, 0.42) + 0.04 * a, ln * rng.uniform(0.6, 0.88), w * 0.62, level + 1, light)

    for back, tall in ((0.55, 1.0), (0.75, 0.9), (0.9, 0.66), (1.05, 0.5)):
        for i in range(5):
            a = spread * ((i + 0.5) / 5 * 2 - 1) + rng.normal(0, 0.15)
            grow((rng.normal(0, 0.05), 0.0), a, height * tall * rng.uniform(0.75, 1.1), 0.011, 0, back)
        rng.shuffle(twigs)
        for p, q, light in twigs:
            if rng.random() < bare:
                continue
            for _ in range(density):
                t = rng.random()
                c = (p[0] + (q[0] - p[0]) * t + rng.normal(0, 0.012), p[1] + (q[1] - p[1]) * t + rng.normal(0, 0.012))
                a = rng.uniform(0, 2 * np.pi)
                ln, wd = leaf[0] * rng.uniform(0.7, 1.3), leaf[1]
                tip = (c[0] + np.cos(a) * ln, c[1] + np.sin(a) * ln)
                if max(abs(tip[0]), abs(c[0])) > 0.96 or not 0.01 < min(tip[1], c[1]) or max(tip[1], c[1]) > 0.985:
                    continue
                side = (-np.sin(a) * wd, np.cos(a) * wd)
                mid = ((c[0] + tip[0]) / 2, (c[1] + tip[1]) / 2)
                col = np.array(leaves[rng.integers(len(leaves))])
                # Lit from above: the crown bright, the heart and the foot dark.
                k = light * (0.45 + 0.65 * np.clip(c[1] / 0.75, 0, 1)) * rng.uniform(0.85, 1.15) + 0.08 * np.sin(a)
                d.polygon([px(c), px((mid[0] + side[0], mid[1] + side[1])), px(tip), px((mid[0] - side[0], mid[1] - side[1]))], fill=shade(col, k))
        twigs.clear()
    return im


def rush(rng):
    im, d = cell()
    green = [(0.50, 0.56, 0.34), (0.58, 0.62, 0.38), (0.43, 0.50, 0.31), (0.72, 0.68, 0.44)]
    for count, dark in ((60, 0.5), (60, 0.75), (50, 1.05)):
        for _ in range(count):
            foot = rng.normal(0, 0.1)
            lean = foot * 2.2 + rng.normal(0, 0.24)
            h = rng.uniform(0.3, 0.8) * (1 - 0.3 * abs(lean))
            c = np.array(green[rng.integers(len(green))]) * dark
            blade(d, rng, foot, np.clip(lean, -0.8, 0.8), h, rng.uniform(0.012, 0.022), c)
    return im


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    r = np.random.default_rng
    cells = [
        grass(r(4)),
        bush(r(9), (0.50, 0.42, 0.32), [(0.60, 0.66, 0.50), (0.52, 0.60, 0.44), (0.68, 0.71, 0.56)], (0.034, 0.010), 8, 1.2, 0.25),
        bush(r(12), (0.62, 0.52, 0.38), [(0.66, 0.62, 0.38), (0.52, 0.56, 0.32), (0.76, 0.66, 0.42)], (0.026, 0.007), 6, 1.1, 0.25, bare=0.35),
        rush(r(5)),
    ]
    out = Image.new("RGBA", (N * 2, N * 2))
    for i, c in enumerate(cells):
        a = np.asarray(c, dtype=np.float32) / 255
        # Smaller by S, the colour weighed by what is covered (no dark edge of the clear part).
        a = a.reshape(N, S, N, S, 4)
        cover = a[..., 3].mean(axis=(1, 3))
        rgb = (a[..., :3] * a[..., 3:]).sum(axis=(1, 3)) / np.maximum(a[..., 3:].sum(axis=(1, 3)), 1e-3)
        mean = (rgb * cover[..., None]).sum(axis=(0, 1)) / cover.sum()
        rgb = np.where(cover[..., None] > 0.02, rgb, mean)
        cover[:3] = 0
        cover[-1] = np.where(cover[-2] > 0.5, cover[-1], 0)
        cover[:, :3] = cover[:, -3:] = 0
        out.paste(Image.fromarray((np.dstack([rgb, cover]) * 255).astype("uint8"), "RGBA"), ((i % 2) * N, (i // 2) * N))
    out.save(OUT / "desert_plants.png", optimize=True)


if __name__ == "__main__":
    main()
