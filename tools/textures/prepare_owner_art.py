#!/usr/bin/env python3
"""The owner's Gemini pictures into the game:

    python3 -I tools/textures/prepare_owner_art.py <folder of his PNGs> assets/ui/art

- Pictures (screens, cards, missions, radio faces, ranks, swatches) into assets/ui/art/: each
  carries the maker's sparkle mark near its bottom-right corner, found and covered with the patch
  beside it (clean_corner). JPEG (smaller); the logo, the icon and the ranks stay PNG.
- The app icon: its middle, the helmet (the phone rounds an icon's corners itself; its own rounded
  frame would show twice, and the mark sits by that frame where it is not found).
- The gear icons (icon_*.png, black shapes on white) become white shapes on a clear ground, 256 px,
  into assets/ui/icons/: the darkness is the opacity (the maker's light-grey mark on the white falls
  under the cut and goes).
Needs Pillow and numpy.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

KEEP_PNG = {"logo_emblem", "app_icon"}


def clean_corner(im):
    """Covers the maker's mark, a small grey four-pointed star near the bottom-right corner (where
    it sits varies), with the patch beside it, its edges feathered so no seam shows. It is found as
    the brightest low-colour spot standing out of its surroundings in the bottom-right fifth."""
    a = np.asarray(im.convert("RGB"), float)
    h, w, _ = a.shape
    lum = a.mean(axis=2)
    sat = (a.max(axis=2) - a.min(axis=2)) / np.maximum(a.max(axis=2), 1)
    # A solid shape about 45 px across: thin lines (a swatch's ripstop grid) are blurred away first
    # (4 px), then it is compared with its surroundings (20 px).
    near = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.BoxBlur(4)), float)
    soft = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.BoxBlur(20)), float)
    y0, x0 = int(h * 0.78), int(w * 0.8)
    # (On a light swatch the mark stands out less: a lower bar, and more colour, if none is found.)
    region = np.zeros((1, 1))
    for bar, grey in ((18, 0.15), (7, 0.15), (6, 0.35)):
        spot = (near - soft > bar) & (sat < grey)
        region = spot[y0:, x0:].astype(float)
        if region.sum() >= 20:
            break
    if region.sum() < 20:
        return Image.fromarray(a.astype(np.uint8))
    dens = np.asarray(Image.fromarray((region * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(10)), float)
    cy, cx = np.unravel_index(dens.argmax(), dens.shape)
    cy, cx = cy + y0, cx + x0
    r = int(min(w, h) * 0.05)
    t, b, l, rr = max(cy - r, 0), min(cy + r, h), max(cx - r, 0), min(cx + r, w)
    bh, bw = b - t, rr - l
    src_l = max(l - bw - 4, 0)
    patch = a[t:b, src_l:src_l + bw].copy()
    yy, xx = np.mgrid[0:bh, 0:bw]
    edge = np.minimum(np.minimum(yy, bh - 1 - yy), np.minimum(xx, bw - 1 - xx))
    f = np.clip(edge / (r * 0.35), 0, 1)[..., None]
    a[t:b, l:rr] = a[t:b, l:rr] * (1 - f) + patch * f
    return Image.fromarray(a.astype(np.uint8))


def icon(im):
    """A black shape on white as a white shape on clear: opacity from darkness, faint greys cut."""
    g = np.asarray(im.convert("L").resize((256, 256), Image.LANCZOS), float) / 255
    alpha = np.clip(((1 - g) - 0.3) / 0.5, 0, 1)
    out = np.zeros((256, 256, 4), np.uint8)
    out[..., :3] = 255
    out[..., 3] = (alpha * 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    icons = os.path.join(os.path.dirname(out.rstrip("/")), "icons")
    for f in sorted(os.listdir(src)):
        if not f.endswith(".png"):
            continue
        name = f[:-4]
        if name.startswith("icon_"):
            os.makedirs(icons, exist_ok=True)
            icon(Image.open(os.path.join(src, f))).save(os.path.join(icons, name[5:] + ".png"))
            continue
        im = Image.open(os.path.join(src, f))
        if name == "app_icon":
            w, h = im.size
            im = im.crop((int(w * 0.08), int(h * 0.08), int(w * 0.84), int(h * 0.84))).resize((1024, 1024), Image.LANCZOS)
        else:
            im = clean_corner(im)
        if name in KEEP_PNG or name.startswith("rank_"):
            im.save(os.path.join(out, name + ".png"))
        else:
            im.save(os.path.join(out, name + ".jpg"), quality=88)
        print(name, im.size)


if __name__ == "__main__":
    main()
