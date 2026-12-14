"""Louvred window shutters (persiennes) of the Maghreb, drawn for World of Warriors: Algiers' and
Tripoli's wooden shutters, each leaf a frame (two stiles, rails top, middle and bottom) round fixed
slanted slats, painted and sun-worn. Four paints in one 2 x 2 atlas, each cell one pair of leaves
(left leaf the cell's left half), drawn as seen 0.8 m wide by 1.2 m tall; each cell's edge is its
frame's paint so the small mipmaps do not bleed one paint into the next.

Writes assets/textures/maghrebi_shutter/maghrebi_shutter_{diff,rough}_1k.jpg (the occlusion is in
the diffuse). The paints are the style's shutter colours (CityMap.MAGHREBI_SHUTTERS) byte for byte:
the compatibility renderer (the phone's and the cloud's) reads a texture as stored, as it reads the
vertex colours (scenes/maps/vcol.gdshaderinc), so the leaves match the doors painted in them. (Taken
as sRGB and converted, the first try came out pale mint, three times too light.)

    python3 tools/assets/maghrebi_shutter_texture.py [out_dir]
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
CELL = SIZE // 2
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "maghrebi_shutter")
# CityMap.MAGHREBI_SHUTTERS: green, blue, teal, dark green.
PAINTS = [(0.12, 0.34, 0.22), (0.15, 0.3, 0.52), (0.14, 0.4, 0.42), (0.1, 0.27, 0.18)]
BARE = (117, 102, 84)        # old grey wood where the paint has gone
GAP = (10, 9, 8)           # the dark between the slats (the room behind)
# A cell is 0.8 m across and 1.2 m up: pixels a metre each way.
PX_X = CELL / 0.8
PX_Y = CELL / 1.2


def as_bytes(c):
    return tuple(round(255 * v) for v in c)


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def scale(c, k):
    return tuple(max(0, min(255, round(v * k))) for v in c)


def leaf(diff, rough, x0, paint, rnd):
    """One leaf, its left edge at x0 in the cell's pixels, 0.4 m wide."""
    w = round(0.4 * PX_X)
    stile = round(0.05 * PX_X)
    top, mid_h, bottom = round(0.06 * PX_Y), round(0.055 * PX_Y), round(0.1 * PX_Y)
    mid_y = round(0.48 * CELL)
    d = ImageDraw.Draw(diff)
    r = ImageDraw.Draw(rough)
    # The frame (stiles and rails), a touch lighter on its top edges.
    d.rectangle([x0, 0, x0 + w - 1, CELL - 1], fill=paint)
    r.rectangle([x0, 0, x0 + w - 1, CELL - 1], fill=140)
    # The louvred panels: above and below the middle rail.
    pitch = 0.045 * PX_Y
    for y_a, y_b in [(top, mid_y - mid_h // 2), (mid_y + mid_h // 2, CELL - bottom)]:
        x_a, x_b = x0 + stile, x0 + w - stile - 1
        # The recess inside the frame (the frame's shadow on the slats).
        d.rectangle([x_a, y_a, x_b, y_b], fill=scale(paint, 0.62))
        n = max(1, round((y_b - y_a) / pitch))
        step = (y_b - y_a) / n
        for k in range(n):
            ya, yb = round(y_a + k * step), round(y_a + (k + 1) * step)
            # A slat seen from a little below eye level, slanted down and out: lit along its
            # upper edge, darker down its face, then the dark slit to the room behind.
            for y in range(ya, yb):
                t = (y - ya) / max(1, yb - ya - 1)
                if y >= yb - 2:
                    c = mix(GAP, scale(paint, 0.35), 0.3)
                    r.line([x_a, y, x_b, y], fill=255)
                else:
                    c = scale(paint, 1.16 - 0.42 * t)
                d.line([x_a, y, x_b, y], fill=c)
        # The frame's own shadow inside the recess: down its left side and under the rail.
        for k in range(6):
            a = 0.55 + 0.075 * k
            box = diff.crop((x_a + k, y_a, x_a + k + 1, y_b + 1))
            diff.paste(box.point(lambda v, a=a: round(v * a)), (x_a + k, y_a))
            box = diff.crop((x_a, y_a + k, x_b + 1, y_a + k + 1))
            diff.paste(box.point(lambda v, a=a: round(v * a)), (x_a, y_a + k))
    # The leaf's edges: a fine dark line all round, and the lit top edges of the rails.
    d.rectangle([x0, 0, x0 + w - 1, CELL - 1], outline=scale(paint, 0.5))
    for y in [0, mid_y - mid_h // 2, CELL - bottom]:
        d.line([x0 + 1, y + 1, x0 + w - 2, y + 1], fill=scale(paint, 1.15))
    # Hinges: two small dark plates on the outer stile.
    hx = x0 + 2 if x0 == 0 or x0 % CELL == 0 else x0 + w - 8
    for hy in [round(0.1 * CELL), round(0.88 * CELL)]:
        d.rectangle([hx, hy, hx + 5, hy + 14], fill=(40, 38, 36))


def wear(diff, rough, ox, oy, rnd):
    """Sun and age over a cell: the paint faded toward its top, worn to grey wood at the edges and in
    flakes, and dirtier toward the foot."""
    px = diff.load()
    rp = rough.load()
    flakes = Image.new("L", (CELL, CELL), 0)
    fd = ImageDraw.Draw(flakes)
    for _ in range(45):
        x, y = rnd.uniform(0, CELL), rnd.uniform(0, CELL)
        s = rnd.uniform(1, 4)
        fd.ellipse([x - s * 1.6, y - s * 0.5, x + s * 1.6, y + s * 0.5], fill=rnd.randint(150, 255))
    # More along the edges a hand catches (the leaves' meeting edge, their sides) and at the foot.
    for _ in range(120):
        x = rnd.choice([rnd.uniform(0, 8), rnd.uniform(CELL / 2 - 8, CELL / 2 + 8), rnd.uniform(CELL - 8, CELL)])
        y = rnd.uniform(0, CELL)
        s = rnd.uniform(1, 3)
        fd.ellipse([x - s, y - s * 2, x + s, y + s * 2], fill=rnd.randint(150, 255))
    for _ in range(60):
        x, y = rnd.uniform(0, CELL), rnd.uniform(CELL * 0.88, CELL)
        s = rnd.uniform(1, 4)
        fd.ellipse([x - s * 1.5, y - s, x + s * 1.5, y + s], fill=rnd.randint(120, 255))
    flakes = flakes.filter(ImageFilter.GaussianBlur(1.2))
    fp = flakes.load()
    for y in range(CELL):
        fade = 1.0 + 0.1 * (1.0 - y / CELL)
        dirt = 1.0 - 0.12 * max(0.0, (y / CELL - 0.7) / 0.3)
        for x in range(CELL):
            c = px[ox + x, oy + y]
            if c == GAP:
                continue
            f = fp[x, y] / 255.0
            n = 1.0 + rnd.uniform(-0.035, 0.035)
            c = scale(c, fade * dirt * n)
            if f > 0.45:
                lum = sum(c) / (3 * 128)
                c = mix(c, scale(BARE, lum), min(1.0, (f - 0.45) * 2.5))
                rp[ox + x, oy + y] = min(255, rp[ox + x, oy + y] + round(80 * f))
            px[ox + x, oy + y] = c


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    os.makedirs(out, exist_ok=True)
    rnd = random.Random(7)
    diff = Image.new("RGB", (SIZE, SIZE), (0, 0, 0))
    rough = Image.new("L", (SIZE, SIZE), 140)
    for k, lin in enumerate(PAINTS):
        paint = as_bytes(lin)
        ox, oy = (k % 2) * CELL, (k // 2) * CELL
        cell = Image.new("RGB", (CELL, CELL), paint)
        cr = Image.new("L", (CELL, CELL), 140)
        leaf(cell, cr, 0, paint, rnd)
        leaf(cell, cr, CELL // 2, paint, rnd)
        diff.paste(cell, (ox, oy))
        rough.paste(cr, (ox, oy))
        wear(diff, rough, ox, oy, rnd)
    diff = diff.filter(ImageFilter.GaussianBlur(0.4))
    diff.save(os.path.join(out, "maghrebi_shutter_diff_1k.jpg"), quality=92)
    rough.save(os.path.join(out, "maghrebi_shutter_rough_1k.jpg"), quality=92)
    print("wrote", out)


if __name__ == "__main__":
    main()
