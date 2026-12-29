"""The pictures the kit's surfaces are drawn with (Shaders/WowFronts.ush): eight of the repository's own CC0
scans, each as one picture of colour with its roughness in the alpha and one of its relief, all of one size, for
import_fronts.py to lay on each other in two texture arrays.
    python3 Tools/make_front_textures.py        -> Import/Fronts/{colour,normal}_<k>.tga
Needs only macOS's own `sips` (to open the JPEGs)."""

import os
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, "unreal", "Import", "Fronts")
SIZE = 1024
# In the order WowFronts.ush knows them by.
LAYERS = ["old_planks_02", "white_rough_plaster", "rusty_metal_02", "beige_wall_002", "grey_plaster_03", "concrete_wall_008", "hessian_230", "brick_wall_12"]


def picture(name, kind):
    folder = os.path.join(REPO, "assets", "textures", name)
    for size in ("1k", "2k"):
        path = os.path.join(folder, "%s_%s_%s.jpg" % (name, kind, size))
        if os.path.exists(path):
            return path
    raise SystemExit("no %s of %s" % (kind, name))


def channels(path, where):
    """The picture's blue, green and red bytes, from the bottom row up."""
    bmp = os.path.join(where, "a.bmp")
    subprocess.check_call(["sips", "-s", "format", "bmp", "-z", str(SIZE), str(SIZE), path, "--out", bmp], stdout=subprocess.DEVNULL)
    with open(bmp, "rb") as f:
        b = f.read()
    at, (w, h), bits = struct.unpack("<I", b[10:14])[0], struct.unpack("<ii", b[18:26]), struct.unpack("<H", b[28:30])[0]
    n = bits // 8
    row = (w * n + 3) // 4 * 4
    rows = [b[at + y * row:at + y * row + w * n] for y in range(abs(h))]
    if h < 0:
        rows.reverse()
    flat = b"".join(rows)
    return [flat[c::n] for c in range(3)]


def tga(path, planes):
    n = len(planes)
    px = bytearray(SIZE * SIZE * n)
    for c, p in enumerate(planes):
        px[c::n] = p
    with open(path, "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 8 * n, 8 if n == 4 else 0) + px)


def main():
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as where:
        for k, name in enumerate(LAYERS):
            colour = channels(picture(name, "diff"), where)
            rough = channels(picture(name, "rough"), where)[1]
            tga(os.path.join(OUT, "colour_%d.tga" % k), colour + [rough])
            tga(os.path.join(OUT, "normal_%d.tga" % k), channels(picture(name, "nor_gl"), where))
    print("%d surfaces in %s" % (len(LAYERS), OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
