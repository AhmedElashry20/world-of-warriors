"""Looks at a style without Unreal: a sheet of its pieces, a street of made-up houses, or a real place.
    python3 Tools/kit/see.py cairene [piece,piece...] [--street SEED] [--city cairo X Z TX TZ [Y TY]] [--size W H]
    [--from yaw,pitch,metres] [--open file]
Writes Saved/kit/<style>.bmp (or the file `--out` names). The drawing is Tools/kit/tool.cpp, built on first use."""

import array
import math
import os
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import kit                                    # noqa: E402
from kit import store                         # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Saved", "kit")


def draw(where, scene, out, size, eye, to, fov=45, sun=(0.42, 0.62, 0.66)):
    """`scene`: [(piece's number, (three columns, place), wall, paint, trim)...]."""
    b = bytearray(struct.pack("<i", len(scene)))
    for piece, place, wall, paint, trim in scene:
        b += struct.pack("<i12f9f", piece, *(tuple(place) + tuple(wall) + tuple(paint) + tuple(trim)))
    with open(where + ".scene", "wb") as f:
        f.write(b)
    subprocess.check_call([store.tool(), "draw", where + ".bin", where + ".txt", where + ".scene", out, str(size[0]), str(size[1])] + [str(k) for k in tuple(eye) + tuple(to) + (fov,) + tuple(sun)])


WALL_TINT, PAINT_TINT, TRIM_TINT = (0.30, 0.216, 0.128), (0.10, 0.17, 0.13), (0.45, 0.37, 0.26)


def wall_round(p, w, h):
    """A bare wall with the piece's hole in it, for the sheet."""
    m = kit.Mesh(3)
    x0, x1, y0, y1 = -p.w * 0.5, p.w * 0.5, 0.0, p.h
    X, lo, hi = w * 0.5, -h[0], h[1]
    if not p.cut:
        m.quad(-X, lo, X, hi, 0, kit.WALL)
    else:
        for a in ((-X, lo, x0, hi), (x1, lo, X, hi), (x0, lo, x1, y0), (x0, y1, x1, hi)):
            if a[2] > a[0] and a[3] > a[1]:
                m.quad(*a, 0, kit.WALL)
    m.box(-X, lo - 0.05, -0.6, X, lo, 0.8, kit.CONCRETE, bevel=0.0)
    return m


def sheet(style, names, size, turn):
    chosen = [p for p in style.pieces.values() if not names or p.name in names]
    made, scene = [], []
    x = 0.0
    top, low = 0.0, 0.0
    for p in chosen:
        for state in p.states:
            m = p.model(state)
            b = m.box_of()
            w = max(p.w if p.cut else 0, b[3] - b[0]) + 0.6
            lo, hi = max(0.3, -b[1] + 0.25), max(p.h if p.cut else 0, b[4]) + 0.35
            back = wall_round(p, w, (lo, hi))
            for q in (back, m):
                made.append(("%s-%s-%d" % (p.name, state, len(made)), q))
                scene.append([len(made) - 1, x + w * 0.5, lo, 0.0])
            print("%-26s %7d triangles  %.2f..%.2f across, %.2f..%.2f up, %.2f out" % (p.name + ("-" + state if state else ""), m.triangles(), b[0], b[3], b[1], b[4], b[5]))
            x += w
            top = max(top, lo + hi)
    where = os.path.join(OUT, style.name)
    store.write(where, made)
    # Laid out in rows as wide as the picture likes.
    total = x
    aspect = size[0] / size[1]
    rows = max(1, round(math.sqrt(total / (top * aspect))))
    wide = total / rows
    rowed = []
    cx, row, widest = 0.0, 0, 0.0
    start = 0.0
    k = 0
    while k < len(scene):
        x0 = scene[k][1]
        if x0 - start > wide and row < rows - 1:
            row += 1
            start = scene[k][1] - (made_w(made[scene[k][0]][1]) * 0.5)
        for j in (k, k + 1):
            i, X, Y, Z = scene[j]
            rowed.append((i, (1, 0, 0, 0, 1, 0, 0, 0, 1, X - start, Y - row * (top + 0.15), Z), WALL_TINT, PAINT_TINT, TRIM_TINT))
        widest = max(widest, scene[k][1] - start + made_w(made[scene[k][0]][1]) * 0.5)
        k += 2
    high = (row + 1) * (top + 0.15)
    mid = (widest * 0.5, top - high * 0.5, 0.0)
    far = max(widest / aspect, high) * 0.5 / math.tan(math.radians(14)) * 1.03
    yaw, pitch = math.radians(turn[0]), math.radians(turn[1])
    far *= turn[2]
    eye = (mid[0] + far * math.sin(yaw) * math.cos(pitch), mid[1] + far * math.sin(pitch), far * math.cos(yaw) * math.cos(pitch))
    fov = 2 * math.degrees(math.atan(math.tan(math.radians(14)) * aspect))
    return where, rowed, eye, mid, fov


def made_w(m):
    b = m.box_of()
    return b[3] - b[0]


def main(args):
    size, turn, out, seed, city, names = (1800, 1100), (24.0, -6.0, 1.0), None, None, None, []
    style = kit.style(args[0])
    k = 1
    while k < len(args):
        if args[k] == "--size":
            size = (int(args[k + 1]), int(args[k + 2]))
            k += 3
        elif args[k] == "--from":
            turn = tuple(float(x) for x in args[k + 1].split(","))
            k += 2
        elif args[k] == "--out":
            out = args[k + 1]
            k += 2
        elif args[k] == "--street":
            seed = int(args[k + 1])
            k += 2
        elif args[k] == "--city":
            city = (args[k + 1], [])
            k += 2
            while k < len(args) and not args[k].startswith("--"):
                city[1].append(float(args[k]))
                k += 1
        else:
            names = args[k].split(",")
            k += 1
    os.makedirs(OUT, exist_ok=True)
    out = out or os.path.join(OUT, style.name + ".bmp")
    if city or seed is not None:
        from kit import place
        where, scene, eye, to, fov = place.scene(style, OUT, seed, city)
    else:
        where, scene, eye, to, fov = sheet(style, names, size, turn)
    draw(where, scene, out, size, eye, to, fov)
    print(out)


if __name__ == "__main__":
    main(sys.argv[1:])
