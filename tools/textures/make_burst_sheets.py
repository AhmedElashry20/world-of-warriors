#!/usr/bin/env python3
"""The fight's smoke and fire, drawn from nothing (our own work: numpy, no pictures read):

    python3 tools/textures/make_burst_sheets.py [out_dir]

smoke_puffs.png  512 px, 2 x 2: four different billows of smoke, each a ball of folded noise marched
                 through with the light coming from above, so its top is lit and its folds are dark.
                 White (the particle gives the colour), the thickness in the alpha.
smoke_screen.png 512 px, 2 x 2: the smoke grenade's puffs, a round fade with a billow's shade on it.
dust_puffs.png   256 px, 2 x 2: thin blown dust, wisps with no outline, for what a round or a foot raises.
fireball.png     512 px, 4 x 4: one ball of fire over its life, from a white-hot burst through tearing
                 orange to soot with embers in its folds.
muzzle_flash.png 512 px, 2 x 2: four flashes seen from behind the gun, torn tongues round a hot core.
chips.png        128 px, 2 x 2: broken corners of stone, a lit face and a dark one (white: the particle
                 colours them).
scorch.png       256 px: a blast's burn on the ground: soot thrown outwards in rays.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "assets" / "textures" / "fx"


def turn(rng):
    """A random rotation, so that no octave's grid lies along the picture's edges."""
    q, r = np.linalg.qr(rng.standard_normal((3, 3)))
    return q * np.sign(np.diag(r))


def gradient_noise(rng, p, cells):
    """Perlin's noise at the points `p` (3 x N in -1..1), `cells` cells across the cube."""
    m = 32
    g = rng.standard_normal((m, m, m, 3)).astype(np.float32)
    g /= np.linalg.norm(g, axis=3, keepdims=True)
    q = ((turn(rng) @ p.reshape(3, -1)) * 0.5 * cells + 16.37).astype(np.float32)
    i = np.floor(q).astype(np.int32)
    f = q - i
    w = f * f * f * (f * (f * 6 - 15) + 10)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c = g[(i[0] + dx) % m, (i[1] + dy) % m, (i[2] + dz) % m]
                dot = c[:, 0] * (f[0] - dx) + c[:, 1] * (f[1] - dy) + c[:, 2] * (f[2] - dz)
                k = (w[0] if dx else 1 - w[0]) * (w[1] if dy else 1 - w[1]) * (w[2] if dz else 1 - w[2])
                out = out + dot * k
    return out.reshape(p.shape[1:])


def billow(rng, n, octaves, first):
    """Folded noise: round lobes with sharp valleys between them (0..1)."""
    x, y, z = cube(n)
    p = np.stack([x, y, z])
    total, amp, out = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * np.minimum(np.abs(gradient_noise(rng, p, first * 2.03 ** o)) * 2.4, 1.0)
        total += amp
        amp *= 0.52
    return out / total


def cube(n):
    a = (np.arange(n) + 0.5) / n * 2 - 1
    y, x, z = np.meshgrid(a, a, a, indexing="ij")  # (y down the picture, z away from the eye)
    return x, y, z


def march(density, light_step, absorb, shade):
    """The picture of a cloud seen along z: its thickness, and how lit it is (light from above)."""
    n = density.shape[0]
    over = np.cumsum(density, axis=0) - density
    # (Some of the light comes from the eye's side too, or the front would be all shade.)
    front = np.cumsum(density, axis=2) - density
    lit = shade + (1 - shade) * (0.62 * np.exp(-over * light_step) + 0.38 * np.exp(-front * light_step * 0.8))
    a = 1 - np.exp(-density * absorb)
    seen = np.cumprod(1 - a, axis=2)
    seen = np.concatenate([np.ones((n, n, 1)), seen[:, :, :-1]], axis=2)
    alpha = (seen * a).sum(axis=2)
    tone = (seen * a * lit).sum(axis=2) / np.maximum(alpha, 1e-4)
    return alpha, tone, seen, a


def smoke(seed, n=160):
    rng = np.random.default_rng(seed)
    x, y, z = cube(n)
    r = np.sqrt((x * 1.02) ** 2 + (y * 1.06) ** 2 + z ** 2)
    f = billow(rng, n, 5, 3)
    d = np.clip((0.42 + 0.72 * f - r) * 9.0, 0, 1) * (0.5 + 0.5 * f)
    d *= np.clip((0.985 - np.maximum(np.abs(x), np.abs(y))) * 12, 0, 1)
    alpha, tone, _, _ = march(d, 16.0 / n * 1.7, 26.0 / n * 1.6, 0.16)
    lo, hi = np.percentile(tone[alpha > 0.5], [2, 99])
    tone = np.clip((tone - lo) / (hi - lo), 0, 1) * 0.72 + 0.28
    return np.dstack([tone, tone, tone, np.clip(alpha * 1.04, 0, 1)])


def screen(seed, n=160):
    """A smoke grenade's puff: a billow's light and shade on a sheet whose thickness is the plain
    round fade SmokeCloud reckons with (what the cloud hides must not hang on the picture)."""
    c = smoke(seed, n)
    tone, k = c[:, :, 0], c[:, :, 3] ** 2
    # The shade runs on past the billow's own edge.
    w = np.exp(-(np.fft.fftfreq(n) * n) ** 2 / (2 * 14.0 ** 2))
    def blur(a):
        kernel = np.fft.fft(w / w.sum())
        return np.real(np.fft.ifft2(np.fft.fft2(a) * kernel[None, :] * kernel[:, None]))
    wide = blur(tone * k) / np.maximum(blur(k), 1e-3)
    tone = np.clip(tone * k + wide * (1 - k), 0, 1)
    tone = 0.55 + 0.45 * (tone - 0.28) / 0.72
    x, y = plane(n)
    r = np.hypot(x, y)
    a = np.interp(r, [0.0, 0.45, 0.72, 1.0], [1.0, 0.94, 0.5, 0.0])
    return np.dstack([tone, tone, tone, a])


def dust(seed, n=128):
    """Thin dust, blown: wisps with holes in them and no outline."""
    rng = np.random.default_rng(seed)
    x, y, z = cube(n)
    p = np.stack([x, y, z])
    bend = np.stack([gradient_noise(rng, p, 2.5) for _ in range(3)])
    q = p + 0.45 * bend
    f = 0.0
    for o, amp in enumerate((1.0, 0.55, 0.32, 0.18)):
        f = f + amp * gradient_noise(rng, q, 2.6 * 2.1 ** o)
    r = np.sqrt((p ** 2).sum(axis=0))
    d = np.clip(0.95 - r * 1.25 + 1.15 * f, 0, 1) ** 1.3 * np.clip((1.0 - np.maximum(np.abs(x), np.abs(y))) * 4, 0, 1)
    alpha, tone, _, _ = march(d, 0.05, 0.05, 0.3)
    lo, hi = np.percentile(tone[alpha > 0.3], [2, 98])
    tone = np.clip((tone - lo) / (hi - lo), 0, 1) * 0.42 + 0.58
    return np.dstack([tone, tone, tone, np.clip(alpha * 1.1 - 0.03, 0, 1)])


def fire(seed, frames=16, n=128):
    rng = np.random.default_rng(seed)
    x, y, z = cube(n)
    a, b = billow(rng, n, 4, 3), billow(rng, n, 4, 4)
    out = []
    for k in range(frames):
        t = k / (frames - 1)
        f = a * (1 - t) + b * t
        size = 0.34 + 0.34 * t ** 0.45
        yy = y + 0.1 * t
        r = np.sqrt(x ** 2 + yy ** 2 + z ** 2)
        d = np.clip((size * 0.72 + (0.36 + 0.5 * t ** 0.5) * f - r) * 8.0, 0, 1)
        d *= np.clip((0.97 - np.maximum(np.abs(x), np.abs(y))) * 12, 0, 1)
        d *= 1 - np.clip(t * 1.5 - 0.35, 0, 0.75) * np.clip((0.62 - f) * 3, 0, 1)
        # Heat: greatest inside and in the valleys between the lobes, cooling from the skin in.
        inside = np.clip((size * 0.9 + 0.32 * f - r) * 2.4, 0, 1)
        heat = np.clip(1.45 - 1.35 * t - (1 - inside) * (0.5 + 0.55 * t) + (0.36 - f) * (0.7 + 2.0 * t), 0, 1.3)
        _, tone, seen, al = march(d, 0.12, 0.34, 0.2)
        w = seen * al
        alpha = w.sum(axis=2)
        h = (w * heat).sum(axis=2) / np.maximum(alpha, 1e-4)
        ramp = np.array([[0.0, 0.17, 0.155, 0.14], [0.14, 0.22, 0.13, 0.09], [0.3, 0.62, 0.13, 0.025], [0.5, 1.0, 0.42, 0.06],
                         [0.75, 1.0, 0.76, 0.27], [1.0, 1.0, 0.95, 0.72]])
        rgb = np.dstack([np.interp(h, ramp[:, 0], ramp[:, c]) for c in (1, 2, 3)])
        lit = np.clip(tone / max(np.percentile(tone[alpha > 0.4], 98), 1e-3), 0, 1)
        cool = np.clip(1 - h * 3.0, 0, 1)
        rgb *= (1 + cool * (0.35 + 1.5 * lit ** 1.5 - 1))[..., None]
        gone = 1 - np.clip((t - 0.55) / 0.45, 0, 1)
        # (It tears apart as it goes: the thin parts first.)
        alpha = np.clip(alpha - (1 - gone) * (1.15 - tone / tone.max()), 0, 1)
        out.append(np.dstack([rgb, np.clip(alpha * 1.05, 0, 1) * gone]))
    return out


def plane(n):
    a = (np.arange(n) + 0.5) / n * 2 - 1
    y, x = np.meshgrid(a, a, indexing="ij")
    return x, y


def folds(rng, x, y, cells, octaves=4):
    """Smooth noise over a picture, about -1..1."""
    out, amp = 0.0, 1.0
    for o in range(octaves):
        out = out + amp * gradient_noise(rng, np.stack([x, y, np.full_like(x, 0.137)]), cells * 2.03 ** o)
        amp *= 0.55
    return out


def flash(seed, tongues, n=256):
    rng = np.random.default_rng(seed)
    x, y = plane(n)
    x, y = x * 0.86, y * 0.86
    # The gas curls: the picture's own coordinates bent before the tongues are drawn on them.
    r0 = np.hypot(x, y)
    bx = x + 0.34 * r0 * folds(rng, x, y, 5)
    by = y + 0.34 * r0 * folds(rng, x, y, 5)
    r, a = np.hypot(bx, by), np.arctan2(by, bx)
    start = rng.uniform(0, 2 * np.pi)
    v = np.exp(-(r / 0.24) ** 2) * 1.6
    for i in range(tongues):
        at = start + 2 * np.pi * (i + rng.uniform(-0.2, 0.2)) / tongues
        length, wide = rng.uniform(0.5, 1.0), rng.uniform(0.13, 0.24)
        d = np.angle(np.exp(1j * (a - at)))
        across = np.abs(np.sin(d)) * r + (np.cos(d) < 0) * 9
        k = np.clip(r / length, 0, 1)
        body = wide * np.sqrt(np.clip(k * 1.6 + 0.12, 0, 1)) * (1 - k) ** 0.7
        v += np.clip(1 - across / np.maximum(body, 1e-3), 0, 1) ** 0.8 * (1 - k) ** 0.6 * 1.25
    v *= 0.8 + 0.5 * folds(rng, x, y, 9, 3)
    v *= np.clip((0.83 - np.maximum(np.abs(x), np.abs(y))) * 9, 0, 1)
    h = np.clip(v, 0, 1.4) / 1.4
    ramp = np.array([[0.0, 0.85, 0.2, 0.03], [0.2, 1.0, 0.38, 0.07], [0.45, 1.0, 0.68, 0.25], [0.75, 1.0, 0.93, 0.62], [1.0, 1.0, 0.99, 0.9]])
    rgb = np.dstack([np.interp(h, ramp[:, 0], ramp[:, c]) for c in (1, 2, 3)])
    return np.dstack([rgb, np.clip((v - 0.03) * 2.1, 0, 1)])


def chip(seed, n=256):
    """A broken corner of stone: a few flat faces, each with its own light."""
    rng = np.random.default_rng(seed)
    x, y = plane(n)
    count = rng.integers(5, 8)
    ang = np.sort((np.arange(count) + rng.uniform(-0.3, 0.3, count)) / count * 2 * np.pi)
    rad = rng.uniform(0.5, 0.9, count)
    px, py = np.cos(ang) * rad, np.sin(ang) * rad
    mx, my = rng.uniform(-0.2, 0.2, 2)
    tone, inside = np.zeros((n, n)), np.zeros((n, n), bool)
    for i in range(count):
        j = (i + 1) % count
        def side(ax, ay, bx, by):
            return (bx - ax) * (y - ay) - (by - ay) * (x - ax)
        tri = (side(mx, my, px[i], py[i]) >= 0) & (side(px[i], py[i], px[j], py[j]) >= 0) & (side(px[j], py[j], mx, my) >= 0)
        up = -(py[i] + py[j]) / 2
        tone[tri] = np.clip(0.62 + 0.45 * up + rng.uniform(-0.1, 0.1), 0.25, 1)
        inside |= tri
    tone += 0.05 * folds(rng, x, y, 8, 2)
    return np.dstack([tone, tone, tone, inside.astype(float)])


def scorch(seed, n=256):
    rng = np.random.default_rng(seed)
    x, y = plane(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    # Rays: noise that depends on the direction, stretched along it.
    ray = folds(rng, np.cos(a) * 0.9, np.sin(a) * 0.9, 9, 4)
    grain = folds(rng, x, y, 10, 4)
    reach = 0.62 + 0.42 * ray
    v = np.clip(1 - r / np.maximum(reach, 0.2), 0, 1) ** 0.6
    v = np.maximum(v, np.exp(-(r / 0.42) ** 2) * 0.95)
    v = np.clip(v * (0.95 + 0.55 * grain) * 1.15, 0, 1) * np.clip((0.97 - r) * 5, 0, 1)
    # Ash, paler, in the middle, where it burnt hottest.
    ash = np.exp(-(r / 0.17) ** 2) * np.clip(0.5 + grain, 0, 1)
    tone = 0.05 + 0.2 * ash + 0.05 * np.clip(grain, 0, 1)
    return np.dstack([tone * 1.05, tone * 0.95, tone * 0.84, v])


def sheet(tiles, across, px):
    cell = px // across
    im = Image.new("RGBA", (px, px))
    for i, t in enumerate(tiles):
        # (The colour runs on under the clear part, so no dark line shows round a scaled edge.)
        tile = Image.fromarray((np.clip(t, 0, 1) * 255).astype("uint8"), "RGBA").resize((cell, cell), Image.LANCZOS)
        im.paste(tile, ((i % across) * cell, (i // across) * cell))
    return im


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sheet([smoke(s) for s in (3, 8, 14, 21)], 2, 512).save(OUT / "smoke_puffs.png", optimize=True)
    sheet([screen(s) for s in (3, 8, 14, 21)], 2, 512).save(OUT / "smoke_screen.png", optimize=True)
    sheet(fire(5), 4, 512).save(OUT / "fireball.png", optimize=True)
    small()


def small():
    sheet([flash(s, k) for s, k in ((2, 5), (6, 6), (11, 4), (17, 7))], 2, 512).save(OUT / "muzzle_flash.png", optimize=True)
    sheet([dust(s) for s in (2, 5, 7, 13)], 2, 256).save(OUT / "dust_puffs.png", optimize=True)
    sheet([chip(s) for s in (1, 4, 9, 12)], 2, 128).save(OUT / "chips.png", optimize=True)
    sheet([scorch(3)], 1, 256).save(OUT / "scorch.png", optimize=True)


if __name__ == "__main__":
    main()
