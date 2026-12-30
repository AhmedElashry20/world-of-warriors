"""Packs three scans of cloth into one picture each, as Tools/import_people.py takes them:
    python3 Tools/people/cloth/pack.py <folder with rough_linen, poly_wool_herringbone, crepe_georgette>
red and green: how the surface leans; blue: its light, half of it the mean; alpha: its roughness, spread to 0..1.
The scans (each diff, nor_gl and rough, 1k jpg) are Poly Haven's, CC0: docs/ASSETS.md. Needs numpy and Pillow."""

import os
import sys

import numpy
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OF = {"cotton": "rough_linen", "wool": "poly_wool_herringbone", "crepe": "crepe_georgette"}


def read(folder, name, mode):
    return numpy.asarray(Image.open(os.path.join(folder, name + ".jpg")).convert(mode), dtype=numpy.float32) / 255.0


def main(home):
    for name, scan in OF.items():
        folder = os.path.join(home, scan)
        light = read(folder, "diff", "L") ** 2.2
        lean, rough = read(folder, "nor_gl", "RGB"), read(folder, "rough", "L")
        # (Unreal's green looks down the picture.)
        x, y = lean[..., 0] * 2 - 1, -(lean[..., 1] * 2 - 1)
        light = numpy.clip(light / light.mean() * 0.5, 0, 1)
        rough = numpy.clip(0.5 + (rough - rough.mean()) / max(6 * rough.std(), 1e-3), 0, 1)
        out = numpy.stack([x * 0.5 + 0.5, y * 0.5 + 0.5, light, rough], axis=-1)
        Image.fromarray((out * 255 + 0.5).astype(numpy.uint8), "RGBA").save(os.path.join(HERE, "cloth_%s.png" % name), optimize=True)
        print(name, "lean", float(numpy.hypot(x, y).mean()), "light's spread", float(light.std()))


if __name__ == "__main__":
    main(sys.argv[1])
