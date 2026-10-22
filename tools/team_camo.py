#!/usr/bin/env python3
"""Team uniforms: recolours the soldier's grey digital camo into one camo per team.

    python3 tools/team_camo.py

Reads assets/characters/military_male_01/{body,helmet,equipment}_albedo.jpg and writes
*_albedo_team0.jpg (desert) and *_albedo_team1.jpg (woodland) next to them. Only the
near-grey cloth is recoloured, through a gradient map on its brightness, so the weave,
folds and print of the camo stay; skin-coloured, tan and red parts keep their colour.
"""
import os

import numpy as np
from PIL import Image

DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "characters", "military_male_01")
PARTS = ["body", "helmet", "equipment"]
# Dark to light, sRGB.
PALETTES = {
    "team0": ["#4a3b2a", "#7a6446", "#a98f68", "#d2bf98"],
    "team1": ["#1f2318", "#353d26", "#525a37", "#757650"],
}


def hex_rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32) / 255.0


def gradient(stops, t):
    cols = np.stack([hex_rgb(s) for s in stops])
    x = t * (len(stops) - 1)
    i = np.clip(np.floor(x).astype(int), 0, len(stops) - 2)
    f = (x - i)[..., None]
    return cols[i] * (1.0 - f) + cols[i + 1] * f


def recolour(rgb, stops):
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    hi = rgb.max(axis=-1)
    sat = (hi - rgb.min(axis=-1)) / np.maximum(hi, 1e-4)
    # Cloth: grey (low saturation) and not black (unused texture space, shadows in the helmet).
    cloth = np.clip((0.32 - sat) / 0.12, 0.0, 1.0) * np.clip((lum - 0.06) / 0.06, 0.0, 1.0)
    picked = lum[cloth > 0.9]
    lo, top = np.percentile(picked, 2), np.percentile(picked, 98)
    t = np.clip((lum - lo) / max(top - lo, 1e-3), 0.0, 1.0)
    out = gradient(stops, t)
    return rgb * (1.0 - cloth[..., None]) + out * cloth[..., None]


def main():
    for part in PARTS:
        src = os.path.join(DIR, part + "_albedo.jpg")
        rgb = np.asarray(Image.open(src).convert("RGB"), dtype=np.float32) / 255.0
        for team, stops in PALETTES.items():
            out = (np.clip(recolour(rgb, stops), 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
            dst = os.path.join(DIR, "%s_albedo_%s.jpg" % (part, team))
            Image.fromarray(out).save(dst, quality=90)
            print("wrote", os.path.normpath(dst))


if __name__ == "__main__":
    main()
