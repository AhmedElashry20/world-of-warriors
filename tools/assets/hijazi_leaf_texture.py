"""Neem leaves seen from a few metres, drawn for World of Warriors: a tileable 1k diffuse and normal
map of small lance-shaped leaflets at all angles over the crown's shadowed depth.

Writes assets/textures/neem_leaves/neem_leaves_{diff,nor_gl}_1k.jpg (used by
tools/assets/blender/props_hijazi.py for the neem tree before Nassif House).
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "neem_leaves")
GREENS = [(58, 86, 34), (70, 100, 40), (48, 74, 30), (84, 112, 46), (62, 92, 30), (96, 120, 54)]


def leaf(cx, cy, length, width, angle):
    pts = []
    for k in range(13):
        t = k / 12.0
        w = math.sin(math.pi * t) ** 0.8 * width
        pts.append((t * length - length / 2, w))
    pts += [(x, -y) for x, y in reversed(pts)]
    c, s = math.cos(angle), math.sin(angle)
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in pts]


def main():
    rnd = random.Random(11)
    diff = Image.new("RGB", (SIZE, SIZE), (26, 40, 16))
    height = Image.new("L", (SIZE, SIZE), 30)
    dd = ImageDraw.Draw(diff)
    hd = ImageDraw.Draw(height)
    for layer in range(4):
        shade = 0.6 + 0.14 * layer
        for _ in range(1500):
            x, y = rnd.uniform(0, SIZE), rnd.uniform(0, SIZE)
            ln, wd = rnd.uniform(38, 70), rnd.uniform(7, 12)
            a = rnd.uniform(0, math.tau)
            g = rnd.choice(GREENS)
            col = tuple(int(min(255, c * shade * rnd.uniform(0.9, 1.1))) for c in g)
            h = int(60 + 45 * layer + rnd.uniform(0, 20))
            # Drawn nine times so the texture tiles.
            for ox in (-SIZE, 0, SIZE):
                for oy in (-SIZE, 0, SIZE):
                    if -80 < x + ox < SIZE + 80 and -80 < y + oy < SIZE + 80:
                        p = leaf(x + ox, y + oy, ln, wd, a)
                        dd.polygon(p, fill=col)
                        hd.polygon(p, fill=h)
                        # The midrib, a little lighter.
                        c, s = math.cos(a), math.sin(a)
                        dd.line([(x + ox - c * ln * 0.45, y + oy - s * ln * 0.45), (x + ox + c * ln * 0.45, y + oy + s * ln * 0.45)],
                                fill=tuple(min(255, int(v * 1.25)) for v in col), width=1)
    height = height.filter(ImageFilter.GaussianBlur(1.5))
    # Normal map (OpenGL, green up) from the height.
    px = height.load()
    nor = Image.new("RGB", (SIZE, SIZE))
    npx = nor.load()
    for y in range(SIZE):
        for x in range(SIZE):
            dx = (px[(x + 1) % SIZE, y] - px[(x - 1) % SIZE, y]) / 255.0 * 3.0
            dy = (px[x, (y + 1) % SIZE] - px[x, (y - 1) % SIZE]) / 255.0 * 3.0
            nx, ny, nz = -dx, dy, 1.0
            l = math.sqrt(nx * nx + ny * ny + nz * nz)
            npx[x, y] = (int((nx / l * 0.5 + 0.5) * 255), int((ny / l * 0.5 + 0.5) * 255), int((nz / l * 0.5 + 0.5) * 255))
    os.makedirs(OUT, exist_ok=True)
    diff.save(os.path.join(OUT, "neem_leaves_diff_1k.jpg"), quality=88)
    nor.save(os.path.join(OUT, "neem_leaves_nor_gl_1k.jpg"), quality=90)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
