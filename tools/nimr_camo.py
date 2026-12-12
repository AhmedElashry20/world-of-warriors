#!/usr/bin/env python3
"""NIMR's team uniforms: an original camouflage print on the shirt and trousers, one per team.

    python3 tools/nimr_camo.py <dir with the 2K Mark_Kitel_1_albedo.jpg and Mark_Pants_1_albedo.jpg>

The print is made here from noise (our own pattern, not a copy of a real army's): a base with
large soft blobs, smaller blobs and thin dark branches on top, and a few light spots. It goes
onto the cloth's own map through its brightness, so the folds, seams, stitching and pockets of
the original stay. Writes Mark_<part>_albedo_team<t>_2k.jpg (desktop) and Mark_<part>_albedo_team<t>.jpg (1K, phones) into
assets/characters/nimr/textures/.

Team 0 (our side, the owner's sand and tan): an arid pattern of sand, khaki, olive and brown.
Team 1 (the mercenaries, the owner's black-gear soldier): a black pattern of charcoal and greys.
"""
import os
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "characters", "nimr", "textures")
PARTS = ["Kitel_1", "Pants_1"]
SIZE = 2048
# Layers, bottom to top: (colour, blob size in px at 2K, how much of the cloth it covers, or
# "branch" for thin dark branches).
PALETTES = {
    0: {"base": "#8e7c58", "layers": [("#a8976f", 260, 0.35), ("#6c6545", 200, 0.30), ("#5c4d34", 130, 0.20),
        ("#3e3224", 30, "branch"), ("#c2b493", 40, 0.025)]},
    1: {"base": "#302f2d", "layers": [("#464441", 260, 0.33), ("#232221", 200, 0.30), ("#3b3a37", 130, 0.20),
        ("#171615", 30, "branch"), ("#57554f", 40, 0.02)]},
}


def hex_rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32) / 255.0


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def noise(rng, size, scale):
    """Tiling smooth noise, blobs about `scale` px across (white noise low-passed in frequency)."""
    f = np.fft.fft2(rng.standard_normal((size, size)))
    k = np.fft.fftfreq(size)
    r = np.sqrt(k[None, :] ** 2 + k[:, None] ** 2)
    f *= np.exp(-(r * scale) ** 2)
    n = np.real(np.fft.ifft2(f))
    return (n - n.mean()) / (n.std() + 1e-9)


def print_pattern(team, seed):
    rng = np.random.default_rng(seed)
    pal = PALETTES[team]
    img = np.ones((SIZE, SIZE, 3), np.float32) * to_lin(hex_rgb(pal["base"]))
    for colour, scale, cover in pal["layers"]:
        # Blob edges: a broad shape broken up by a finer noise, so they are ragged like a print.
        if cover == "branch":
            # Branches: thin bands along a noise's zero line, only in some places.
            mask = (np.abs(noise(rng, SIZE, scale * 4.0)) < 0.16) & (noise(rng, SIZE, 200) > 0.9)
        else:
            # Blob edges: a broad shape broken up by a finer noise, so they are ragged like a print.
            n = noise(rng, SIZE, scale) + 0.3 * noise(rng, SIZE, scale / 5.0)
            mask = n > np.quantile(n, 1.0 - cover)
        img[mask] = to_lin(hex_rgb(colour))
    return img


def apply(cloth_srgb, pattern_lin):
    """The print in the cloth's light and shade: the cloth's brightness against its usual
    brightness scales the print (folds, seams and pockets stay)."""
    lin = to_lin(cloth_srgb)
    lum = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    shade = lum / max(float(np.median(lum)), 1e-4)
    # The cloth's map is low in contrast; its shade is deepened so the folds still read on the print.
    shade = np.clip(shade, 0.15, 2.0) ** 1.6
    return to_srgb(pattern_lin * shade[..., None])


def main():
    src = sys.argv[1]
    for team in (0, 1):
        pattern = print_pattern(team, 7 + team)
        for part in PARTS:
            cloth = np.asarray(Image.open(os.path.join(src, "Mark_%s_albedo.jpg" % part)).convert("RGB"),
                np.float32) / 255.0
            out = Image.fromarray((apply(cloth, pattern) * 255.0 + 0.5).astype(np.uint8))
            base = os.path.join(OUT, "Mark_%s_albedo_team%d" % (part, team))
            out.save(base + "_2k.jpg", quality=90)
            out.resize((SIZE // 2, SIZE // 2), Image.LANCZOS).save(base + ".jpg", quality=88)
            print("wrote", base)


if __name__ == "__main__":
    main()
