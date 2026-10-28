#!/usr/bin/env python3
"""The first-person arms in the owner's look (his videos: multicam sleeves, full coyote gloves):

    python3 -I tools/textures/make_fp_arms_camo.py <original material_baseColor.png> <out.png>

(The original is the file as committed in 4137136 and before: git checkout 4137136 -- that path.)
- The sleeve cloth (dark, unsaturated) becomes our own multicam in the owner's palette: soft
  blotches of tan, olive, brown and dark over sand, at three sizes, with the cloth's own folds and
  shading kept (multiplied by its brightness).
- The gloves' leather and the bare finger tips become coyote tan, so the gloves are full ones; the
  stitching and creases kept the same way.
Needs numpy and Pillow.
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

PALETTE = {"sand": (0xC9, 0xBD, 0x9C), "tan": (0xA5, 0x8B, 0x63), "olive": (0x6F, 0x70, 0x48),
           "brown": (0x5A, 0x46, 0x32), "dark": (0x2F, 0x32, 0x20)}
COYOTE = np.array((0x9C, 0x82, 0x5E), float)


def blobs(size, scale, seed, cut):
    """A mask of soft round-edged blotches: smoothed noise thresholded at `cut`."""
    rng = np.random.default_rng(seed)
    small = rng.random((max(size // scale, 4), max(size // scale, 4)))
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
    im = im.filter(ImageFilter.GaussianBlur(scale / 6))
    a = np.asarray(im, float) / 255
    return np.clip((a - cut) * 12 + 0.5, 0, 1)[..., None]


def multicam(size):
    out = np.ones((size, size, 3)) * np.array(PALETTE["sand"], float)
    # (Sized for the sleeve: about 900 px of the map go round the forearm, so a blotch is a few cm.)
    for name, scale, seed, cut in [("tan", 150, 1, 0.5), ("olive", 120, 2, 0.56), ("brown", 96, 3, 0.6),
                                   ("olive", 64, 4, 0.64), ("dark", 48, 5, 0.7), ("tan", 36, 6, 0.7)]:
        m = blobs(size, scale, seed, cut)
        out = out * (1 - m) + np.array(PALETTE[name], float) * m
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB")
    a = np.asarray(im, float)
    h, w, _ = a.shape
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = a.mean(axis=2)
    mx, mn = a.max(axis=2), a.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1)
    skin = (r > 140) & (r - b > 35) & (r > g)
    # Sleeve or glove by the colour of the area round each pixel (blurred 24 px), not the pixel:
    # the sleeve's light wrinkles look like leather alone. The cloth is a dark olive-grey (red over
    # green by ~4), the leather brown (by ~12).
    soft = np.asarray(im.filter(ImageFilter.GaussianBlur(24)), float)
    warm = soft[..., 0] - soft[..., 1]
    cloth = (~skin) & (warm < 8) & (soft.mean(axis=2) > 20) & (soft.mean(axis=2) < 70)
    leather = (~skin) & (~cloth) & (lum > 12)
    # The cloth's folds: its brightness against its own average.
    shade = np.clip(lum / max(lum[cloth].mean(), 1), 0.45, 1.6)[..., None]
    camo = multicam(max(h, w))[:h, :w] * shade
    glove = COYOTE * np.clip(lum / max(lum[leather | skin].mean(), 1), 0.55, 1.4)[..., None]
    out = a.copy()
    out[cloth] = camo[cloth]
    out[leather | skin] = glove[leather | skin]
    Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(dst)
    print("cloth %.0f%%, gloves %.0f%%, skin to glove %.0f%%" % (cloth.mean() * 100, leather.mean() * 100, skin.mean() * 100))


if __name__ == "__main__":
    main()
