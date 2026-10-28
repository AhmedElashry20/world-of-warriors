#!/usr/bin/env python3
"""A wall or ground texture set from one colour picture (the owner's Gemini pictures):

    python3 -I tools/textures/make_texture_set.py <picture> <set name>

writes assets/textures/<set>/<set>_{diff,nor_gl,rough,ao}_{1k,2k}.jpg, named as the Poly Haven sets
(MapKit.building and MapKit.pbr read those names), so a set is used the same way as theirs:
- tiled without seams: the picture is blended with itself shifted by half, the seams of each
  hidden under the middle of the other (Gemini's "seamless" pictures do not quite tile);
- relief (an OpenGL normal map) from its brightness taken as height: dark hollows, light tops;
- roughness from the brightness turned over (the hollows dull, the tops a little less);
- occlusion: the hollows darkened.
Needs numpy and Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")


def tileable(a):
    """`a` blended with itself shifted by half: near each edge the shifted copy (whose middle is
    there) shows, in the middle the picture itself."""
    h, w, _ = a.shape
    shifted = np.roll(np.roll(a, h // 2, axis=0), w // 2, axis=1)
    y = np.abs(np.linspace(-1, 1, h))[:, None]
    x = np.abs(np.linspace(-1, 1, w))[None, :]
    edge = np.clip((np.maximum(y, x) - 0.55) / 0.4, 0, 1)[..., None]
    return a * (1 - edge) + shifted * edge


def normal_from_height(hgt, strength):
    """An OpenGL (green up) normal map from a height map 0..1 that tiles."""
    dx = (np.roll(hgt, -1, axis=1) - np.roll(hgt, 1, axis=1)) * strength
    dy = (np.roll(hgt, -1, axis=0) - np.roll(hgt, 1, axis=0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(hgt)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(img, name, kind):
    os.makedirs(os.path.join(OUT, name), exist_ok=True)
    for size, tag in ((2048, "2k"), (1024, "1k")):
        img.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name, "%s_%s_%s.jpg" % (name, kind, tag)), quality=90)


def main():
    src, name = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB")
    side = min(im.size)
    im = im.crop(((im.width - side) // 2, (im.height - side) // 2, (im.width + side) // 2, (im.height + side) // 2))
    im = im.resize((2048, 2048), Image.LANCZOS)
    a = tileable(np.asarray(im, float))
    diff = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    lum = a.mean(axis=2) / 255
    # Height: the brightness, its broad shading (lighting baked in) taken off, a little smoothed.
    broad = np.asarray(Image.fromarray((lum * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(40)), float) / 255
    hgt = np.clip(lum - broad + 0.5, 0, 1)
    hgt = np.asarray(Image.fromarray((hgt * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), float) / 255
    save(diff, name, "diff")
    save(Image.fromarray(normal_from_height(hgt, 6.0)), name, "nor_gl")
    save(Image.fromarray((np.clip(0.95 - (hgt - 0.5) * 0.6, 0, 1) * 255).astype(np.uint8)).convert("RGB"), name, "rough")
    save(Image.fromarray((np.clip(0.55 + hgt * 0.9, 0, 1) * 255).astype(np.uint8)).convert("RGB"), name, "ao")
    print("wrote", name)


if __name__ == "__main__":
    main()
