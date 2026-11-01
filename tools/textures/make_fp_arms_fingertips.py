"""Covers the FP arms' bare finger tips with the gloves' leather (the owner, Nov 1: "the hand more
realistic"; the tips read as pale, flat sausages next to the worn leather).

The arms' colour map paints the finger tips (and the unused space) one flat colour, (218, 182, 131).
Every pixel of that colour is filled with the gloves' own leather, taken from a patch of the glove's
back with no seams in it, mirrored so it tiles without edges, blended at the borders, a shade darker
so the tips are worn leather like the rest. Run once on the committed map:

    python3 -I tools/textures/make_fp_arms_fingertips.py <material_baseColor.png> <out.png>
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

FLAT = np.array([218.0, 182.0, 131.0])
TOL = 7.0
# A patch of the glove's back (pixels, in the 2048 map) with leather and no stitching or edges.
PATCH = (1330, 380, 1458, 508)
DARKEN = 0.9


def main(src: str, out: str) -> None:
    img = Image.open(src).convert("RGB")
    a = np.asarray(img).astype(np.float32)
    h, w, _ = a.shape
    flat = np.abs(a - FLAT).max(axis=2) <= TOL
    x0, y0, x1, y1 = (int(v * w / 2048) for v in PATCH)
    patch = a[y0:y1, x0:x1]
    ph, pw, _ = patch.shape
    # Mirror the patch so it tiles without hard edges.
    tile = np.concatenate([patch, patch[:, ::-1]], axis=1)
    tile = np.concatenate([tile, tile[::-1]], axis=0)
    th, tw, _ = tile.shape
    ys = np.arange(h) % th
    xs = np.arange(w) % tw
    leather = tile[np.ix_(ys, xs)]
    # A little softer than the source (it is seen small), then darker.
    leather = np.asarray(Image.fromarray(leather.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32) * DARKEN
    # A soft mask so the leather meets the old edges smoothly.
    mask = Image.fromarray((flat * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.0))
    m = (np.asarray(mask).astype(np.float32) / 255.0)[..., None]
    res = a * (1.0 - m) + leather * m
    Image.fromarray(np.clip(res, 0, 255).astype(np.uint8)).save(out)
    print("filled %d px (%.1f%%)" % (flat.sum(), 100.0 * flat.mean()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
