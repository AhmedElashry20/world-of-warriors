"""Draws everything the effects are made of (Tools/import_fx.py brings it in): the sheets of smoke, dust
and fire from a simulation of our own (fx/smoke_sim.cpp), chips and splinters, bullet holes, blood,
scorch marks, the spent cases, the rain, and the thunder and the sandstorm's roar.
    python3 unreal/Tools/make_fx.py [only what is named: sheets fire bits holes blood gush struck scorch flash screen noise meshes sounds]
Plain Python 3 with numpy, scipy and Pillow, and a C++ compiler (clang++); some ten minutes in all.
Writes to unreal/Import/Fx. All of it is our own work: nothing drawn or recorded by others is used."""

import json
import math
import os
import struct
import subprocess
import sys
import wave

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "Import", "Fx")
rng = np.random.default_rng(1932)


def save(name, picture):
    """`picture`: 0 to 1, rows from the top; one, three or four channels."""
    a = (np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a).save(os.path.join(OUT, name + ".png"))
    print(name, a.shape)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def clouds(shape, power, seed, low=1.0):
    """Noise that repeats at its edges, 0 to 1, its waves the weaker the finer (`power`)."""
    r = np.random.default_rng(seed)
    f = np.meshgrid(*[np.fft.fftfreq(n) * n for n in shape], indexing="ij")
    k = np.sqrt(sum(x * x for x in f))
    k[(0,) * len(shape)] = 1
    a = np.where(k < low, 0, k ** -power) * np.exp(2j * np.pi * r.random(shape))
    a[(0,) * len(shape)] = 0
    n = np.real(np.fft.ifftn(a))
    n = (n - n.mean()) / n.std()
    return np.clip(0.5 + n * 0.2, 0, 1)


def slopes(height, strength):
    """A height's normal as a picture's red and green (green up, as OpenGL's)."""
    gy, gx = np.gradient(height)
    x, y = -gx * strength, gy * strength
    n = np.sqrt(x * x + y * y + 1)
    return 0.5 + 0.5 * x / n, 0.5 + 0.5 * y / n


def square(n):
    """x right and y up over a cell, -1 to 1."""
    t = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(t, -t)
    return x, y


def sheet(cells, columns):
    rows = [np.concatenate(cells[i:i + columns], 1) for i in range(0, len(cells), columns)]
    return np.concatenate(rows, 0)


# ---- Smoke, dust and fire

def sheets():
    tool = os.path.join(OUT, "smoke_sim")
    subprocess.check_call(["clang++", "-std=c++17", "-O3", "-ffast-math", "-march=native", "-o", tool, os.path.join(HERE, "fx", "smoke_sim.cpp")])
    for name, what, seed, cells, pixels in (("T_FxBlast", "blast", 1, 192, 256), ("T_FxPuff", "puff", 3, 176, 256), ("T_FxWisp", "wisp", 1, 128, 128)):
        raw = os.path.join(OUT, what + ".raw")
        subprocess.check_call([tool, what, str(seed), str(cells), str(pixels), raw], stderr=subprocess.DEVNULL)
        a = np.fromfile(raw, np.uint8).reshape(64, pixels, pixels, 6) / 255.0
        os.remove(raw)
        # (Under nothing, the light's colour is carried out from the smoke's edge: no dark fringe.)
        for f in a:
            solid = f[..., 3] > 0.02
            if solid.any():
                near = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
                for k in (0, 1, 2, 4, 5):
                    f[..., k] = f[..., k][tuple(near)]
        save(name, sheet([f[..., :4] for f in a], 8))
        if what == "blast":
            # (As fine as the smoke, and well kept: it is made sixty times brighter, and every square of a poor packing with it.)
            save(name + "Heat", sheet([np.dstack([f[..., 4], f[..., 5], f[..., 4] * 0]) for f in a], 8))


def fire():
    """One that stands and burns (fx/smoke_sim.cpp): how bright it is, how hot, how much smoke is before it."""
    tool = os.path.join(OUT, "smoke_sim")
    subprocess.check_call(["clang++", "-std=c++17", "-O3", "-ffast-math", "-march=native", "-o", tool, os.path.join(HERE, "fx", "smoke_sim.cpp")])
    raw, pixels = os.path.join(OUT, "fire.raw"), 256
    subprocess.check_call([tool, "fire", "3", "192", str(pixels), raw], stderr=subprocess.DEVNULL)
    a = np.fromfile(raw, np.uint8).reshape(64, pixels, pixels, 6)[..., :3] / 255.0
    os.remove(raw)
    # (Where nothing burns the heat is its neighbour's: no cold rim when the picture is made smaller.)
    for f in a:
        burns = f[..., 0] > 0.02
        if burns.any():
            near = ndimage.distance_transform_edt(~burns, return_distances=False, return_indices=True)
            f[..., 1] = f[..., 1][tuple(near)]
    save("T_FxFire", sheet(list(a), 8))


# ---- What flies: stones, splinters, shards, drops

def bits():
    n, out = 128, []
    x, y = square(n)
    for kind in ["stone"] * 7 + ["splinter"] * 4 + ["shard"] * 2 + ["drop"] * 3:
        if kind == "drop":
            # A drop pulled out behind itself as it flies (along the card's up).
            tail = [0.0, 0.35, 0.8][len(out) % 3]
            wide = 0.42 * np.where(y > -0.2, 1, np.clip(1 - (-0.2 - y) * (1.1 - 0.5 * tail), 0, 1))
            u, v = x / np.maximum(wide, 1e-3), np.where(y > -0.2, (y + 0.2) / 0.5, 0)
            r2 = u * u + v * v
            nz = np.sqrt(np.clip(1 - r2, 0, 1))
            out.append(np.dstack([0.5 + 0.45 * u, 0.5 + 0.45 * v, 0.55 + 0.45 * nz, smooth(1.0, 0.75, r2) * (wide > 0.02)]))
            continue
        faces = 16 if kind == "stone" else 8
        d = rng.normal(size=(faces, 3))
        d /= np.linalg.norm(d, axis=1)[:, None]
        far = 0.55 + 0.3 * rng.random(faces)
        sx, sy = {"stone": (1.15, 1.15), "splinter": (7.5, 1.25), "shard": (1.5, 1.2)}[kind]
        px, py = x * sx, y * sy
        if kind == "splinter":
            px = px + 1.2 * np.sin(y * 3 + len(out))
        front, back, nx, ny, nz = np.full((n, n), 9.0), np.full((n, n), -9.0), np.zeros((n, n)), np.zeros((n, n)), np.ones((n, n))
        for (a, b, c), f in zip(d, far):
            z = (f - a * px - b * py) / (c if abs(c) > 0.02 else math.copysign(0.02, c))
            if c > 0:
                here = z < front
                front = np.where(here, z, front)
                nx, ny, nz = np.where(here, a, nx), np.where(here, b, ny), np.where(here, c, nz)
            else:
                back = np.maximum(back, z)
        inside = ((front - back) > 0) & (np.maximum(np.abs(x), np.abs(y)) < 0.95)
        inside = ndimage.gaussian_filter(inside.astype(float), 0.8)
        grain = clouds((n, n), 1.2, 50 + len(out))
        out.append(np.dstack([0.5 + 0.5 * nx, 0.5 + 0.5 * ny, 0.45 + 0.5 * nz + 0.35 * (grain - 0.5), smooth(0.3, 0.7, inside)]))
    save("T_FxBits", sheet(out, 4))


# ---- Bullet holes: what is there (its tone, how much of it), and its shape

def chips(n, count, seed, spread=0.33, stretch=1.0):
    """A patch broken out in flakes: how near its middle a place is, along the flakes' own edges."""
    r = np.random.default_rng(seed)
    x, y = square(n)
    p = r.normal(size=(count, 2)) * spread
    q = np.column_stack([(x * stretch).ravel(), y.ravel()])
    d, i = cKDTree(p).query(q, 2)
    size = np.linalg.norm(p, axis=1)
    return size[i[:, 0]].reshape(n, n), (d[:, 1] - d[:, 0]).reshape(n, n), i[:, 0].reshape(n, n)


def holes():
    n = 512
    x, y = square(n)
    r, turn = np.hypot(x, y), np.arctan2(y, x)
    colour, shape = [], []

    def ragged(seed, by, power=1.6):
        """The distance from the middle, its edge uneven."""
        return r * (1 + by * (clouds((n, n), power, seed) - 0.5) * 4)

    def add(tone, cover, height, rough, deep=30.0, ao=None):
        rgb = tone if tone.ndim == 3 else np.dstack([tone] * 3)
        colour.append(np.dstack([rgb, cover]))
        nx, ny = slopes(ndimage.gaussian_filter(height, 1.2) * n / 512, deep)
        shape.append(np.dstack([nx, ny, rough, np.ones((n, n)) if ao is None else ao]))

    def crater(seed, pit, broken, flakes, pale, dirt):
        """A pit where the round went in, the skin broken off round it in flakes, dust on what is left."""
        size, edge, which = chips(n, flakes, seed, broken * 0.62)
        d = ragged(seed + 1, 0.16)
        lost = smooth(broken * 1.02, broken * 0.9, size + 0.35 * (d - size)) * smooth(broken * 1.7, broken * 1.35, d)
        level = np.random.default_rng(seed + 2).random(flakes)[which]
        grain = clouds((n, n), 0.9, seed + 3)
        hole = smooth(pit * 1.15, pit * 0.75, ragged(seed + 4, 0.1))
        bowl = smooth(broken, pit, d)
        height = -lost * (0.25 + 0.35 * level + 0.75 * bowl) - hole * 0.6 + 0.12 * grain * lost
        tone = pale * (0.82 + 0.3 * level) * (0.8 + 0.4 * grain) * (1 - 0.35 * bowl * lost)
        crack = smooth(0.03, 0.0, edge) * lost
        tone = tone * (1 - 0.35 * crack)
        # Grey dust and lead round the pit, thinning outwards.
        smear = smooth(broken * 1.9, pit, d) * dirt
        tone = np.where(lost > 0.5, tone, 0.5)
        tone = tone * (1 - hole * 0.96) * (1 - 0.5 * smooth(pit * 2.4, pit, d) * dirt)
        cover = np.clip(np.maximum(lost * 0.97, hole) + 0.35 * smear * (1 - lost) * (0.4 + grain), 0, 1)
        add(tone, cover, height, 0.92 * np.ones((n, n)), 34.0, 1 - 0.75 * smooth(pit * 2.0, pit * 0.7, d))

    crater(100, 0.10, 0.44, 60, 0.92, 0.5)     # 0, 1 plaster: thin, white under its paint
    crater(110, 0.11, 0.36, 44, 0.9, 0.55)
    crater(120, 0.12, 0.33, 26, 0.86, 0.45)    # 2 limestone: bigger flakes, pale inside
    crater(130, 0.10, 0.25, 40, 0.7, 0.6)      # 3 concrete and asphalt: a tight, grey pock

    # 4 mud brick: soft, a deep crumbling funnel.
    d = ragged(141, 0.2)
    g = clouds((n, n), 0.8, 142)
    bowl = smooth(0.42, 0.06, d)
    add((0.62 + 0.5 * (g - 0.5)) * (1 - 0.8 * smooth(0.2, 0.04, d)), smooth(0.46, 0.36, d + 0.2 * (g - 0.5)), -bowl * 1.2 + g * 0.18, np.ones((n, n)) * 0.97, 30.0, 1 - 0.7 * smooth(0.3, 0.05, d))
    # 5 sand and dirt: a scoop with a thrown rim.
    d = ragged(151, 0.12)
    g = clouds((n, n), 0.8, 152)
    rim = np.exp(-((d - 0.42) / 0.09) ** 2)
    add(0.72 + 0.25 * rim - 0.3 * smooth(0.4, 0.05, d) + 0.3 * (g - 0.5), smooth(0.72, 0.42, d + 0.25 * (g - 0.5)) * 0.85, -smooth(0.42, 0.0, d) + 0.5 * rim + 0.1 * g, np.ones((n, n)), 26.0)
    # 6, 7 sheet metal: a round hole, its lip bent and bright, paint flaked off round it.
    for seed, torn in ((160, 0.05), (170, 0.16)):
        petals = 1 + torn * np.sin(turn * 5 + 1.3) + torn * 0.7 * np.sin(turn * 9 + seed)
        d = r / petals
        hole = smooth(0.155, 0.14, d)
        lip = np.exp(-((d - 0.19) / 0.045) ** 2)
        g = clouds((n, n), 1.1, seed)
        bare = smooth(0.36, 0.3, ragged(seed + 1, 0.25))
        scratch = clouds((n, n), 0.5, seed + 2)
        tone = 0.62 + 0.3 * lip + 0.25 * (scratch - 0.5)
        ring = smooth(0.44, 0.36, ragged(seed + 3, 0.25)) * (1 - bare)
        tone = tone * (1 - ring) + 0.09 * ring
        add(tone * (1 - hole), np.maximum(np.maximum(bare, hole), ring * 0.9), -smooth(0.44, 0.12, d) * 0.8 + lip * 0.35 - hole * 0.6, np.where(bare > 0.5, 0.38, 0.8), 34.0, 1 - hole)
    # 8, 9 wood: a small hole, long fibres torn up along the grain (the picture's up).
    for seed in (180, 190):
        fibre = ndimage.gaussian_filter1d(np.random.default_rng(seed).random((n, n)), 46, axis=0, mode="wrap")
        fibre = ndimage.gaussian_filter1d(fibre, 2.0, axis=1, mode="wrap")
        fibre = (fibre - fibre.mean()) / fibre.std()
        d = np.hypot(x * 2.6 + 0.10 * fibre, y * 0.95)
        torn = smooth(0.46, 0.38, d + 0.09 * fibre)
        hole = smooth(0.115, 0.09, np.hypot(x * 1.2, y) + 0.012 * fibre)
        tone = 0.86 + 0.13 * fibre
        add(tone * (1 - 0.6 * smooth(0.26, 0.08, np.hypot(x * 1.6, y))) * (1 - 0.96 * hole), np.maximum(torn * 0.95, hole), -torn * 0.5 + 0.2 * fibre * torn - hole * 0.8, np.full((n, n), 0.9), 26.0, 1 - 0.8 * hole)
    # 10, 11 glass: a hole, a frosted cone, cracks out and short ones across between them.
    for seed, rays in ((200, 15), (210, 11)):
        q = np.random.default_rng(seed)
        crack = np.zeros((n, n))

        def split(ax, ay, bx, by, wide, high):
            """A crack from a to b, straight as glass breaks, thinner to its end."""
            nonlocal crack
            dx, dy = bx - ax, by - ay
            t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
            off = np.hypot(x - ax - t * dx, y - ay - t * dy)
            crack = np.maximum(crack, smooth(wide * (1 - 0.6 * t) + 0.002, 0.001, off) * high)

        ways = np.sort((np.arange(rays) + 0.75 * q.random(rays)) / rays) * 2 * np.pi
        spokes = []
        for a in ways:
            # (Out in two or three straight runs, each a little off the last.)
            at, way, line = 0.05, a, [(math.cos(a) * 0.05, math.sin(a) * 0.05)]
            reach = 0.34 + 0.58 * q.random() ** 1.3
            for step in np.diff(np.concatenate([[0.05], np.sort(0.12 + (reach - 0.12) * q.random(2)), [reach]])):
                way += q.normal() * 0.13
                line.append((line[-1][0] + math.cos(way) * step, line[-1][1] + math.sin(way) * step))
            for k in range(3):
                split(*line[k], *line[k + 1], 0.0075 - 0.0016 * k, 0.95 - 0.2 * k)
            spokes.append((line, reach))
        for k in range(rays):
            (one, r1), (two, r2) = spokes[k], spokes[(k + 1) % rays]
            for far in (0.17, 0.30, 0.47):
                far *= 0.85 + 0.3 * q.random()
                if far < min(r1, r2) * 0.95 and q.random() < 0.95 - far:
                    ends = []
                    for line in (one, two):
                        d = [math.hypot(*w) for w in line]
                        i = min(np.searchsorted(d, far), 3)
                        t = (far - d[i - 1]) / max(d[i] - d[i - 1], 1e-3)
                        ends += [line[i - 1][0] + (line[i][0] - line[i - 1][0]) * t, line[i - 1][1] + (line[i][1] - line[i - 1][1]) * t]
                    split(*ends, 0.0045, 0.7)
        # What is broken near the hole is white; the rest of the pane is only cut.
        frost = smooth(0.26, 0.09, ragged(seed + 4, 0.22)) * (0.55 + 0.9 * (clouds((n, n), 0.5, seed + 5) - 0.3))
        hole = smooth(0.085, 0.065, ragged(seed + 6, 0.12))
        white = np.clip(np.maximum(crack * (0.55 + 0.45 * smooth(0.9, 0.1, r)), frost), 0, 1)
        add(0.9 * (1 - hole), np.maximum(white * 0.9, hole), white * 0.4 - hole, np.full((n, n), 0.35), 20.0)
    # 12 tile and glaze: a star of flakes; 13 cloth: a burnt slit; 14, 15 a glancing round's gouge.
    crater(220, 0.08, 0.40, 16, 0.95, 0.2)
    d = np.hypot(x * 1.8 + 0.1 * (clouds((n, n), 1.4, 231) - 0.5), y)
    add(np.full((n, n), 0.08), smooth(0.30, 0.16, d) * 0.95, -smooth(0.3, 0.1, d), np.ones((n, n)), 16.0)
    for seed in (240, 250):
        d = np.hypot(x * 4.2, np.where(y > 0, y * 1.05, y * 1.6)) * (1 + 0.6 * (clouds((n, n), 1.3, seed) - 0.5))
        g = clouds((n, n), 0.8, seed + 1)
        cut = smooth(0.8, 0.5, d)
        add((0.85 + 0.4 * (g - 0.5)) * (1 - 0.45 * smooth(0.3, 0.0, d)), cut, -smooth(0.8, 0.1, d) * 0.9 + 0.1 * g, np.full((n, n), 0.9), 24.0)
    save("T_FxHoles", sheet(colour, 4))
    save("T_FxHolesShape", sheet(shape, 4))


# ---- Blood: how thick it lies (what is under a level is bare: a pool grows as the level falls)

def blood():
    n, out = 512, []
    x, y = square(n)

    def drop(h, cx, cy, r, high=1.0, long=0.0, way=(0.0, 1.0)):
        """One drop where it struck: round, or drawn out along `way` with a thinning tail."""
        w, l = max(r, 0.003), max(r, 0.003) * (1 + long)
        reach = int((l * 2.5) * n / 2) + 3
        ci, cj = int((1 - cy) * n / 2), int((cx + 1) * n / 2)
        a, b, c, d = max(ci - reach, 0), min(ci + reach, n), max(cj - reach, 0), min(cj + reach, n)
        if a >= b or c >= d:
            return
        dx, dy = x[a:b, c:d] - cx, y[a:b, c:d] - cy
        along, across = dx * way[0] + dy * way[1], dx * way[1] - dy * way[0]
        t = np.clip(along / l, -1, 1)
        # (Fat where it lands, thin where it stops.)
        thick = w * np.where(along > 0, 1 - 0.75 * np.clip(along / l, 0, 1), 1)
        q = np.where(along > 0, (across / np.maximum(thick, 1e-4)) ** 2 + np.maximum(np.abs(along / l) - 0.75, 0) ** 2 * 16, (along ** 2 + across ** 2) / w ** 2)
        # A bead: domed, a little rim where it dries.
        dome = np.clip(1.25 - q, 0, 1) ** 0.6 * high
        h[a:b, c:d] = np.maximum(h[a:b, c:d], dome)

    def spatter(seed, count, fan, runs, core):
        """What is thrown on a wall behind: a torn blot, and drops flung out the further the smaller."""
        r = np.random.default_rng(seed)
        h = np.zeros((n, n))
        for _ in range(core):
            a, d = r.random() * 6.283, abs(r.normal()) * 0.10
            drop(h, math.cos(a) * d, math.sin(a) * d, 0.02 + 0.06 * r.random(), 0.75 + 0.25 * r.random())
        for _ in range(count):
            a = r.normal() * fan + math.pi / 2 if r.random() < 0.75 else r.random() * 6.283
            d = min(0.93, 0.08 + abs(r.normal()) * 0.36)
            size = 0.026 * math.exp(-d * 1.7) * (0.25 + r.random() ** 2.2 * 1.7)
            drop(h, math.cos(a) * d, math.sin(a) * d, size, 0.55 + 0.4 * r.random(), min(5.0, d * 5.5 * r.random()), (math.cos(a), math.sin(a)))
        # It runs down where it lies thick.
        for _ in range(runs):
            cx, cy, long = r.normal() * 0.09, -0.02 - 0.05 * r.random(), 0.2 + 0.5 * r.random()
            for t in np.linspace(0, 1, 60):
                drop(h, cx + 0.008 * math.sin(t * 7 + cx * 90), cy - t * long, 0.0085 + 0.004 * (t > 0.95), 0.62 + 0.3 * (t > 0.94))
        return np.clip(ndimage.gaussian_filter(h, 0.7), 0, 1)

    out += [spatter(301, 420, 0.75, 3, 26), spatter(302, 300, 1.2, 0, 14), spatter(303, 520, 0.5, 5, 34), spatter(304, 240, 3.0, 0, 6)]
    # Fallen drops: a round stain with a scalloped edge and a few flung beads.
    for seed in range(305, 309):
        r = np.random.default_rng(seed)
        h = np.zeros((n, n))
        for _ in range(1 + seed % 3):
            cx, cy, size = r.normal() * 0.28 * (seed % 3 > 0), r.normal() * 0.28 * (seed % 3 > 0), 0.12 + 0.14 * r.random()
            about = np.arctan2(y - cy, x - cx)
            edge = 1 + 0.022 * np.cos(about * (11 + seed % 5) + seed) + 0.03 * np.cos(about * 3 + cx * 40) + 0.025 * np.cos(about * 7 + cy * 60)
            d = np.hypot(x - cx, y - cy) / (size * edge)
            h = np.maximum(h, smooth(1.0, 0.86, d) * (0.6 + 0.35 * np.exp(-((d - 0.9) / 0.1) ** 2) + 0.1 * (1 - np.clip(d, 0, 1))))
            for _ in range(9):
                a, d2 = r.random() * 6.283, size * (1.2 + 1.3 * r.random())
                drop(h, cx + math.cos(a) * d2, cy + math.sin(a) * d2, 0.008 + 0.02 * r.random() ** 2, 0.8, 1.5 * r.random(), (math.cos(a), math.sin(a)))
        out.append(np.clip(h, 0, 1))
    # Pools: how soon each place is reached as it spreads, along the ground's own unevenness.
    for seed in (309, 310):
        ground = clouds((n, n), 1.9, seed, 1.5)
        fine = clouds((n, n), 1.3, seed + 40, 6)
        d = np.hypot(x * (1.0 + 0.1 * (seed % 2)), y * 1.12)
        out.append(np.clip(1.02 - d * (1 + 0.75 * (ground - 0.5)) * 1.12 + 0.05 * (fine - 0.5), 0, 1) * smooth(0.99, 0.9, np.maximum(np.abs(x), np.abs(y))))
    # Soaked into cloth: no edge to speak of, drawn out along the threads, darkest in the middle.
    for seed in (311, 312):
        weave = 0.5 + 0.25 * np.sin(x * 210) + 0.25 * np.sin(y * 210)
        d = np.hypot(x, y * (0.9 if seed == 311 else 0.62)) * (1 + 1.1 * (clouds((n, n), 1.7, seed, 2) - 0.5)) + 0.2 * (clouds((n, n), 1.3, seed + 60, 5) - 0.5)
        out.append(smooth(0.98, 0.85, np.maximum(np.abs(x), np.abs(y))) * np.clip(smooth(0.80, 0.2, d) + 0.18 * (weave - 0.5) * smooth(0.9, 0.5, d) * (d > 0.4), 0, 1))
    # Dragged along the ground (up the picture).
    for seed in (313, 314):
        r = np.random.default_rng(seed)
        streak = ndimage.gaussian_filter1d(r.random((n, n)), 70, axis=0, mode="wrap")
        streak = ndimage.gaussian_filter1d(streak, 3, axis=1)
        streak = (streak - streak.mean()) / streak.std()
        body = smooth(0.62, 0.2, np.abs(x) * (1 + 0.4 * (clouds((n, n), 1.8, seed) - 0.5))) * smooth(1.0, 0.75, np.abs(y))
        out.append(np.clip(body * (0.45 + 0.27 * streak), 0, 1))
    # A fine mist that settled.
    for seed in (315, 316):
        r = np.random.default_rng(seed)
        h = np.zeros((n, n))
        for _ in range(900):
            a, d = r.random() * 6.283, min(0.95, abs(r.normal()) * 0.42)
            drop(h, math.cos(a) * d, math.sin(a) * d, 0.0025 + 0.011 * r.random() ** 4, 0.5 + 0.4 * r.random())
        out.append(np.clip(h, 0, 1))
    save("T_FxBlood", sheet(out, 4))


# ---- Blood as it leaves a man: thrown out of the hole in a cone, each drop slowed by the air the more
# the smaller it is, so that the fine ones hang as a red breath and the heavy ones fly on. A film of
# half a second, seen from the side (the first 32 pictures, leaving from the foot of the picture up)
# and from before (the other 32). Red the drops, green the mist.

def gush():
    n, pictures, long = 256, 32, 1.25       # (a picture is `long` metres high)
    r = np.random.default_rng(1401)
    many = 52000
    # Sheets of blood tear into threads, and these into drops: most fly together in a few dozen of them.
    threads = 64
    lean = np.abs(r.normal(size=threads)) * 0.30
    turn = r.random(threads) * 6.283
    pace = 0.35 + 0.65 * r.random(threads) ** 0.8
    share = r.random(threads) ** 2.2
    of = r.choice(threads, many, p=share / share.sum())
    loose = r.random(many) < 0.34
    tilt = np.where(loose, np.abs(r.normal(size=many)) * 0.52, lean[of] + r.normal(size=many) * 0.03)
    about = np.where(loose, r.random(many) * 6.283, turn[of] + r.normal(size=many) * 0.10)
    size = np.exp(r.normal(size=many) * 0.74) * 0.00027                       # metres
    size = np.where(loose, size * 0.6, size)
    speed = np.where(loose, 3.0 + 15.0 * r.random(many), 15.0 * pace[of] * (0.45 + 0.6 * r.random(many)))
    way = np.stack([np.sin(tilt) * np.cos(about), np.sin(tilt) * np.sin(about), np.cos(tilt)], 1)
    slow = np.clip(8.0 * (0.0004 / size) ** 1.3, 2.2, 70.0)                   # 1/s: how the air holds it
    born = 0.018 * r.random(many) ** 1.5
    foot = r.normal(size=(many, 2)) * 0.009
    # The mist is stirred by what flew through it.
    k = [r.normal(size=(3, 9)) * f for f in (9.0, 21.0)]
    ph = [r.random((3, 9)) * 6.283 for _ in k]
    out = []
    times = 0.5 * (np.arange(pictures) / (pictures - 1)) ** 1.55 + 0.004

    def where(t):
        a = np.maximum(t - born, 0)
        far = speed * (1 - np.exp(-slow * a)) / slow
        p = way * far[:, None]
        p[:, :2] += foot
        if t > 0.02:
            light = np.clip(slow / 45.0, 0, 1)[:, None] * min(t, 0.4)
            for f, h in zip(k, ph):
                wave = np.stack([np.sin(p @ f + h[c] * 1.0).mean(1) for c in range(3)], 1)
                p = p + wave * light * 0.55
        return p, a > 0

    for front in (False, True):
        for t in times:
            sharp, soft = np.zeros((n, n)), np.zeros((n, n))
            for back in np.linspace(0, 0.0045, 6):                            # (as an eye sees it: drawn out)
                p, on = where(max(t - back, 0.0))
                x = p[:, 0]
                y = p[:, 1] if front else p[:, 2]
                j = (x / long + 0.5) * n
                i = (0.5 - y / long) * n if front else (1 - y / long) * n - 2.5
                area = 3.14 * size ** 2 / (long / n) ** 2 * 5.0
                gone = np.exp(-np.maximum(t - 0.05, 0) * np.clip(slow / 9.0, 0, 6.0))   # (the finest dry in the air)
                for heavy, to in ((slow < 21.0, sharp), (slow >= 21.0, soft)):
                    m = on & heavy & (i > 1) & (i < n - 2) & (j > 1) & (j < n - 2)
                    a, b = np.floor(i[m] - 0.5).astype(int), np.floor(j[m] - 0.5).astype(int)
                    u, v = i[m] - 0.5 - a, j[m] - 0.5 - b
                    w = area[m] * gone[m] / 6
                    for da, db, q in ((0, 0, (1 - u) * (1 - v)), (0, 1, (1 - u) * v), (1, 0, u * (1 - v)), (1, 1, u * v)):
                        np.add.at(to, (a + da, b + db), w * q)
            wide = 1.3 + 9.0 * t
            soft = 0.65 * ndimage.gaussian_filter(soft, wide) + 0.35 * ndimage.gaussian_filter(soft, wide * 2.6)
            sharp = 0.8 * ndimage.gaussian_filter(sharp, 0.55) + 0.2 * ndimage.gaussian_filter(sharp, 1.6)
            x, y = square(n)
            rim = smooth(1.0, 0.86, np.abs(x)) * smooth(1.0, 0.86, y) * smooth(1.0, 0.86 if front else 0.95, -y)
            out.append(np.dstack([1 - np.exp(-sharp * 1.9), 1 - np.exp(-soft * 11.0), np.zeros((n, n))]) * rim[..., None])
    save("T_FxGush", sheet(out, 8))


# ---- Dust and grit struck out of a wall or the ground: beaten out in a wide fan of streaks, held by
# the air within half a metre, then torn by its own whirls. A film as the blood's: the first 32
# pictures from the side, the other 32 from before. Red the dust, green the grit.

def struck():
    n, pictures, long = 256, 32, 1.0
    r = np.random.default_rng(1502)
    many = 230000
    # The whirls: the curl of three smooth noises, so that nothing gathers or thins.
    side = 48
    a = [clouds((side,) * 3, 2.1, 1510 + k, 1.5) - 0.5 for k in range(3)]
    step = lambda f, axis: np.roll(f, -1, axis) - np.roll(f, 1, axis)
    curl = [step(a[2], 1) - step(a[1], 2), step(a[0], 2) - step(a[2], 0), step(a[1], 0) - step(a[0], 1)]
    curl = [c / np.sqrt(np.mean(c * c)) for c in curl]

    def whirl(p, scale):
        q = (p / scale * side).T
        return np.stack([ndimage.map_coordinates(c, q, order=1, mode="grid-wrap") for c in curl], 1)

    # Rays: where the stone gave, more is thrown.
    rays = 46
    lean = np.arccos(1 - r.random(rays) ** 1.2 * (1 - math.cos(0.92)))
    turn = r.random(rays) * 6.283
    push = 0.35 + 0.65 * r.random(rays)
    share = r.random(rays) ** 1.6
    of = r.choice(rays, many, p=share / share.sum())
    loose = r.random(many) < 0.38
    tilt = np.where(loose, np.arccos(1 - r.random(many) * (1 - math.cos(1.12))), np.abs(lean[of] + r.normal(size=many) * 0.055))
    about = np.where(loose, r.random(many) * 6.283, turn[of] + r.normal(size=many) * 0.09)
    way = np.stack([np.sin(tilt) * np.cos(about), np.sin(tilt) * np.sin(about), np.cos(tilt)], 1)
    grit = r.random(many) < 0.05
    slow = np.where(grit, 1.5 + 3.5 * r.random(many), 13.0 + 26.0 * r.random(many))
    reach = np.where(loose, 0.16 + 0.40 * r.random(many) ** 0.8, (0.22 + 0.62 * r.random(many) ** 0.7) * push[of]) * (1.0 - 0.35 * np.sin(tilt) ** 2)
    speed = np.where(grit, 2.5 + 4.5 * r.random(many) ** 2, reach * slow)
    born = 0.012 * r.random(many) ** 2
    foot = r.normal(size=(many, 2)) * 0.012
    times = 1.0 * (np.arange(pictures) / (pictures - 1)) ** 1.9 + 0.006
    out = []

    def where(t):
        since = np.maximum(t - born, 0)
        p = way * (speed * (1 - np.exp(-slow * since)) / slow)[:, None]
        p[:, :2] += foot
        return p

    def splat(i, j, w):
        a, b = np.floor(i - 0.5).astype(int), np.floor(j - 0.5).astype(int)
        u, v = i - 0.5 - a, j - 0.5 - b
        to = np.zeros(n * n)
        for da, db, q in ((0, 0, (1 - u) * (1 - v)), (0, 1, (1 - u) * v), (1, 0, u * (1 - v)), (1, 1, u * v)):
            to += np.bincount((a + da) * n + b + db, w * q, n * n)
        return to.reshape(n, n)

    x, y = square(n)
    for front in (False, True):
        for t in times:
            dust, grain = np.zeros((n, n)), np.zeros((n, n))
            stir = 0.085 * (1 - math.exp(-t * 4.0)) + 0.05 * t
            late = where(t)
            moved = (whirl(late, 0.95) + 0.6 * whirl(late + 0.3, 0.42) + 0.28 * whirl(late + 0.7, 0.19)) * stir if t > 0.02 else 0.0
            for back in np.linspace(0, 0.006, 4):
                p = where(max(t - back, 0.0)) + np.where(grit[:, None], 0.0, moved)
                i = (0.5 - p[:, 1] / long) * n if front else (1 - p[:, 2] / long) * n - 3.0
                j = (p[:, 0] / long + 0.5) * n
                inside = (i > 1) & (i < n - 2) & (j > 1) & (j < n - 2) & (t - back > born)
                m = inside & ~grit
                dust += splat(i[m], j[m], np.full(m.sum(), 0.25))
                m = inside & grit
                grain += splat(i[m], j[m], np.full(m.sum(), 0.25))
            wide = 0.9 + 2.0 * t
            dust = 0.75 * ndimage.gaussian_filter(dust, wide) + 0.25 * ndimage.gaussian_filter(dust, wide * 3)
            grain = ndimage.gaussian_filter(grain, 0.6)
            rim = smooth(1.0, 0.8, np.abs(x)) * smooth(1.0, 0.8, y) * smooth(1.0, 0.8 if front else 0.97, -y)
            out.append(np.dstack([1 - np.exp(-dust * 0.085), 1 - np.exp(-grain * 0.55 * math.exp(-t * 2.0)), np.zeros((n, n))]) * rim[..., None])
    save("T_FxDust", sheet(out, 8))


def scorch():
    n = 1024
    x, y = square(n)
    r, turn = np.hypot(x, y), np.arctan2(y, x)
    cloudy, mid, fine = clouds((n, n), 1.6, 403), clouds((n, n), 1.2, 406, 5), clouds((n, n), 0.9, 404)
    # Soot thrown out over the ground: black in the middle, broken up as it thins, in a few broad tongues
    # (noise that hardly changes on the way out), and earth flung over it in specks.
    q = np.random.default_rng(402)
    lobe = np.zeros_like(r)
    for k in range(2, 15):
        lobe += np.cos(turn * k + 6.283 * q.random()) * q.random() / k ** 0.45
    lobe = (lobe - lobe.mean()) / lobe.std()
    warp = r * (1 + 0.55 * (cloudy - 0.5) + 0.25 * (mid - 0.5))
    reach = np.clip(0.50 + 0.08 * lobe, 0.34, 0.8)
    soot = smooth(1.35, 0.15, warp / reach) ** 1.3
    soot = np.clip(soot * (1 + 1.5 * (mid - 0.5) * (1 - soot)) * (0.86 + 0.28 * fine), 0, 1)
    soot = np.clip(soot + 0.4 * smooth(1.9, 0.6, warp / reach) * smooth(0.52, 0.7, mid) * (1 - soot), 0, 1)
    specks = np.zeros((n, n))
    for _ in range(900):
        a, d, s = q.random() * 6.283, 0.12 + abs(q.normal()) * 0.34, 1 + int(q.random() ** 4 * 5)
        i, j = int((1 - math.sin(a) * d) * n / 2), int((1 + math.cos(a) * d) * n / 2)
        if s < i < n - s and s < j < n - s:
            u, v = np.meshgrid(np.arange(-s, s + 1), np.arange(-s, s + 1))
            clod = (np.hypot(u * (0.7 + 0.6 * q.random()), v) < s + 0.3) * (0.5 + 0.5 * q.random())
            specks[i - s:i + s + 1, j - s:j + s + 1] = np.maximum(specks[i - s:i + s + 1, j - s:j + s + 1], clod)
    specks = np.clip(ndimage.gaussian_filter(specks, 0.9) * 1.3, 0, 1)
    cover = np.maximum(soot, specks * 0.7) * smooth(1.0, 0.82, r)
    # Turned-over earth shows through in the pit, dark, never pale.
    tone = 0.022 + 0.05 * fine * (1 - 0.8 * soot) + 0.05 * specks * mid + 0.02 * smooth(0.2, 0.05, warp) * smooth(0.45, 0.65, mid)
    pit = -smooth(0.24, 0.0, warp) + 0.16 * fine + 0.25 * specks
    nx, ny = slopes(ndimage.gaussian_filter(pit, 1.5), 26)
    save("T_FxScorch", np.dstack([tone / 0.4, nx, ny, np.clip(cover * 1.1, 0, 1)]))


# ---- The muzzle's flash: how hot it is, seen from the front (four) and from the side (four)

def flash():
    """Hot gas as what it is: a great many bits of it thrown out of the hider's slots and the bore, each as fast as it
    left, slowed by the air and torn by its whirls. Where many lie one over another it is bright."""
    n, many, out = 512, 260000, []
    x, y = square(n)
    r = np.hypot(x, y)

    def whirls(seed, largest):
        """Which way the air carries what is at a place: the curl of a noise, in four sizes."""
        u, v = np.zeros((n, n)), np.zeros((n, n))
        for k, (size, much) in enumerate(((90, 1.0), (38, 0.62), (15, 0.34), (6, 0.15))):
            if size > largest:
                continue
            f = ndimage.gaussian_filter(np.random.default_rng(seed * 31 + k).standard_normal((n, n)), size / 2.4, mode="wrap")
            a, b = np.gradient(f)
            top = math.sqrt((a * a + b * b).mean()) + 1e-9
            u, v = u + much * a / top, v - much * b / top
        return u, v

    def thrown(seed, mouth, jets, torn, largest=90):
        """`jets`: (angle, how far, how wide, how much of the gas)."""
        q = np.random.default_rng(seed)
        u, v = whirls(seed, largest)
        h = np.zeros((n, n))
        for angle, far, wide, share in jets:
            m = int(many * share)
            went = far * q.random(m) ** 1.15
            a = angle + wide * q.standard_normal(m) * (0.45 + 0.55 * went / far)
            across = 0.012 * q.standard_normal(m)
            px, py = mouth[0] + went * np.cos(a) - across * np.sin(a), mouth[1] + went * np.sin(a) + across * np.cos(a)
            for _ in range(3):      # (the further it has come, the more of them have had hold of it)
                i, j = np.clip(((1 - py) / 2 * n).astype(int), 0, n - 1), np.clip(((px + 1) / 2 * n).astype(int), 0, n - 1)
                k = torn * (0.10 + went) * (0.5 + 0.5 * went / far)
                px, py = px + k * u[i, j], py + k * v[i, j]
            heat = np.clip(1.06 - went / far, 0, 1) ** 0.75
            got, _, _ = np.histogram2d(1 - py, px + 1, bins=n, range=((0, 2), (0, 2)), weights=heat)
            h += got
        # (A little soft, and softer where it has thinned.)
        h = 0.62 * ndimage.gaussian_filter(h, 1.3) + 0.38 * ndimage.gaussian_filter(h, 4.5)
        return h / (many / n / n * 12.0)

    for seed, slots in ((501, 5), (511, 4), (521, 6), (531, 3)):
        q = np.random.default_rng(seed)
        jets = [(2 * np.pi * (k + 0.45 * q.random()) / slots + seed, 0.45 + 0.42 * q.random(), 0.10 + 0.10 * q.random(), 0.55 / slots) for k in range(slots)]
        jets.append((0.0, 0.34, 3.0, 0.45))           # what comes straight at the eye
        h = 1.0 - np.exp(-1.25 * thrown(seed, (0.0, 0.0), jets, 0.030))
        h += 0.9 * np.exp(-(r / 0.10) ** 2)
        out.append(np.clip(h, 0, 1) * smooth(1.0, 0.86, r))
    for seed, long, fat in ((541, 1.62, 0.085), (551, 1.35, 0.12), (561, 1.75, 0.065), (571, 1.15, 0.15)):
        # The gas leaves at the left's middle and goes to the right; some of it through the slots, aslant.
        q = np.random.default_rng(seed)
        jets = [(0.0, long, fat, 0.56), (0.05 * q.standard_normal(), long * 0.55, fat * 2.2, 0.20)]
        for side in (1, -1):
            jets.append((side * (0.62 + 0.45 * q.random()), 0.26 + 0.34 * q.random(), 0.24, 0.10))
        h = 1.0 - np.exp(-1.5 * thrown(seed, (-0.93, 0.0), jets, 0.019, 40))
        h += 0.9 * np.exp(-((x + 0.90) / 0.05) ** 2 - (y / 0.045) ** 2)
        out.append(np.clip(h, 0, 1) * smooth(0.99, 0.8, np.abs(y)) * smooth(1.0, 0.9, x) * smooth(-1.0, -0.96, x))
    save("T_FxFlash", sheet(out, 4))


# ---- Blood at the edges of the eye: drops (red), a wash (green), each place's turn to show (blue)

def screen():
    n = 1024
    x, y = square(n)
    side = np.maximum(np.abs(x), np.abs(y))
    q = np.random.default_rng(601)
    near, far = np.zeros((n, n)), np.zeros((n, n))

    def drop(to, cx, cy, size, long, way):
        """One fleck, drawn out along `way`, fat at its head."""
        k = int(size * (1 + long) * n / 2) + 3
        ci, cj = int((1 - cy) * n / 2), int((cx + 1) * n / 2)
        a, b, c, d = max(ci - k, 0), min(ci + k, n), max(cj - k, 0), min(cj + k, n)
        if a >= b or c >= d:
            return
        dx, dy = x[a:b, c:d] - cx, y[a:b, c:d] - cy
        along, across = (dx * math.cos(way) + dy * math.sin(way)) / size, (dy * math.cos(way) - dx * math.sin(way)) / size
        along = np.where(along > 0, along / (1 + long), along)
        fat = np.where(along > 0, 1 - 0.7 * np.clip(along, 0, 1), 1)
        to[a:b, c:d] = np.maximum(to[a:b, c:d], np.clip(1.1 - along ** 2 - (across / fat) ** 2, 0, 1) ** 0.6)

    # Spatters: each a throw from the rim inward, a clot and what flew on from it, the farther the finer.
    for _ in range(46):
        a = q.random() * 6.283
        out = 1.02 + 0.30 * q.random()
        cx, cy = np.clip(math.cos(a) * out * 1.3, -1.02, 1.02), np.clip(math.sin(a) * out * 1.3, -1.02, 1.02)
        way = math.atan2(-cy, -cx) + q.normal() * 0.5
        big = q.random() ** 2
        for _ in range(int(3 + 7 * big)):
            drop(near, cx + q.normal() * 0.035, cy + q.normal() * 0.035, 0.007 + 0.022 * big * q.random(), 0.8 * q.random(), q.random() * 6.283)
        for _ in range(int(26 + 60 * big)):
            w, d = way + q.normal() * 0.42, 0.02 + abs(q.normal()) * (0.12 + 0.15 * big)
            drop(near, cx + math.cos(w) * d, cy + math.sin(w) * d, 0.0011 + 0.0075 * math.exp(-d * 5) * q.random() ** 2.5, 3.5 * q.random() * min(1, d * 6), w)
    # And a few so near the eye that they are only shadows.
    for _ in range(26):
        a = q.random() * 6.283
        drop(far, np.clip(math.cos(a) * 1.36, -1, 1) * (1 - 0.16 * q.random()), np.clip(math.sin(a) * 1.36, -1, 1) * (1 - 0.16 * q.random()), 0.02 + 0.05 * q.random(), 0.6 * q.random(), q.random() * 6.283)
    ragged, fine = clouds((n, n), 1.7, 602), clouds((n, n), 1.0, 603, 3)
    drops = np.clip(np.maximum(ndimage.gaussian_filter(near, 1.0), 0.42 * ndimage.gaussian_filter(far, 13)), 0, 1)
    wash = smooth(0.66, 1.16, side + 0.34 * (ragged - 0.5) + 0.05 * (fine - 0.5))
    turn = np.clip((1.0 - side) * 1.6 + 0.8 * (ragged - 0.5) + 0.2, 0, 1)
    save("T_FxScreen", np.dstack([drops, wash, turn]))


# ---- Noise that fills space and repeats: heaps (red), finer ones (green, blue), and loose clouds

def noise():
    n = 64
    g = (np.stack(np.meshgrid(*[np.arange(n)] * 3, indexing="ij"), -1).reshape(-1, 3) + 0.5) / n

    def heaps(cells, seed):
        r = np.random.default_rng(seed)
        c = np.stack(np.meshgrid(*[np.arange(cells)] * 3, indexing="ij"), -1).reshape(-1, 3)
        p = ((c + r.random(c.shape)) / cells) % 1.0
        d, _ = cKDTree(p, boxsize=1.0).query(g, 1)
        return np.clip(1 - d * cells / 1.05, 0, 1).reshape(n, n, n)

    low = 0.62 * heaps(4, 701) + 0.26 * heaps(8, 702) + 0.12 * heaps(16, 703)
    mid = 0.62 * heaps(8, 704) + 0.26 * heaps(16, 705) + 0.12 * heaps(24, 706)
    high = 0.65 * heaps(16, 707) + 0.35 * heaps(28, 708)
    loose = clouds((n, n, n), 1.9, 709)
    base = np.clip(loose + (low - 0.5) * 0.9, 0, 1)
    all_ = np.stack([base, mid, high, loose], -1)
    save("T_FxNoiseFlat", sheet([all_[k] for k in range(n)], 8))


# ---- Shapes: glTF, as make_desert.py writes it

def mesh(name, v, faces, n, uv, uv1=None, colour=None):
    """`v` in Unreal's own axes, centimetres."""
    v, n = np.asarray(v, np.float32), np.asarray(n, np.float32)
    # (Unreal reads glTF's metres (x, y, z) as (x, z, y).)
    flip = lambda a: a[:, [0, 2, 1]]   # noqa: E731
    parts = [("POSITION", (flip(v) / 100).astype(np.float32), "VEC3", 5126), ("NORMAL", flip(n).astype(np.float32), "VEC3", 5126), ("TEXCOORD_0", np.asarray(uv, np.float32), "VEC2", 5126)]
    if uv1 is not None:
        parts.append(("TEXCOORD_1", np.asarray(uv1, np.float32), "VEC2", 5126))
    if colour is not None:
        parts.append(("COLOR_0", np.asarray(colour, np.float32), "VEC4", 5126))
    index = np.asarray(faces, np.uint32)[:, [0, 2, 1]].ravel()
    data, views, access, where = b"", [], [], {}
    for k, (what, a, kind, comp) in enumerate(parts):
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes, "target": 34962})
        access.append({"bufferView": k, "componentType": comp, "count": len(a), "type": kind})
        where[what] = k
        data += a.tobytes()
    access[0]["min"], access[0]["max"] = [float(q) for q in parts[0][1].min(0)], [float(q) for q in parts[0][1].max(0)]
    views.append({"buffer": 0, "byteOffset": len(data), "byteLength": index.nbytes, "target": 34963})
    access.append({"bufferView": len(parts), "componentType": 5125, "count": len(index), "type": "SCALAR"})
    data += index.tobytes()
    with open(os.path.join(OUT, name + ".bin"), "wb") as f:
        f.write(data)
    with open(os.path.join(OUT, name + ".gltf"), "w") as f:
        json.dump({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
                   "meshes": [{"name": name, "primitives": [{"attributes": where, "indices": len(parts)}]}],
                   "buffers": [{"uri": name + ".bin", "byteLength": len(data)}], "bufferViews": views, "accessors": access}, f)
    print(name, len(faces), "triangles")


def turned(name, outline, sides=16):
    """A spent case: an outline (along, from the axis, in millimetres; which part it is) turned about X."""
    v, n, uv, faces = [], [], [], []
    for (x0, r0, p0), (x1, r1, p1) in zip(outline, outline[1:]):
        if p0 != p1:
            continue
        s = math.hypot(x1 - x0, r1 - r0) or 1
        nx, nr = -(r1 - r0) / s, (x1 - x0) / s
        at = len(v)
        for k in range(sides + 1):
            a = 2 * math.pi * k / sides
            for x_, r_ in ((x0, r0), (x1, r1)):
                v.append((x_ / 10, math.cos(a) * r_ / 10, math.sin(a) * r_ / 10))
                n.append((nx, math.cos(a) * nr, math.sin(a) * nr))
                uv.append((p0, k / sides))
        for k in range(sides):
            a = at + 2 * k
            faces += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    mesh(name, v, faces, n, uv)


def meshes():
    # (Parts: 0 brass, 1 the inside, dark, 2 a shotgun shell's red plastic.)
    turned("SM_FxCaseRifle", [(0, 0, 0), (0, 4.8, 0), (1.1, 4.8, 0), (1.6, 4.2, 0), (2.4, 4.2, 0), (3.2, 4.75, 0), (36.0, 4.45, 0), (39.5, 3.2, 0), (44.7, 3.1, 0), (44.7, 2.8, 0), (44.7, 2.8, 1), (36, 2.6, 1), (30, 0, 1)])
    turned("SM_FxCasePistol", [(0, 0, 0), (0, 4.95, 0), (1.1, 4.95, 0), (1.5, 4.4, 0), (2.2, 4.4, 0), (2.8, 4.9, 0), (19.1, 4.75, 0), (19.1, 4.45, 0), (19.1, 4.45, 1), (6, 4.2, 1), (5, 0, 1)])
    turned("SM_FxCaseShotgun", [(0, 0, 0), (0, 11.1, 0), (1.6, 11.1, 0), (2.0, 10.2, 0), (16, 10.2, 0), (16, 10.0, 0), (16, 10.0, 2), (68, 10.0, 2), (69, 9.4, 2), (69, 9.4, 1), (60, 9.0, 1), (40, 0, 1)])
    # The rain: thin cards, each with its own place in the box about the eye (UV1 and the colour); the
    # material moves them (Shaders/WowFx.ush).
    count = 9000
    r = np.random.default_rng(801)
    own = r.random((count, 4))
    corner = np.array([(0, 0), (1, 0), (1, 1), (0, 1)], float)
    # (They lie apart in the mesh too: thousands on one spot take the engine's mesh builder for ever.)
    v = np.tile(np.column_stack([np.zeros(4), corner[:, 0] - 0.5, corner[:, 1] - 0.5]) * 20, (count, 1)) + np.repeat((own[:, :3] - 0.5) * (2400, 2400, 1600), 4, 0)
    uv = np.tile(corner, (count, 1))
    own4 = np.repeat(own, 4, 0)
    at = np.arange(count)[:, None] * 4
    faces = np.concatenate([at + np.array([0, 1, 2]), at + np.array([0, 2, 3])])
    mesh("SM_FxRain", v, faces, np.tile([1.0, 0, 0], (count * 4, 1)), uv, own4[:, :2] * 0.999, np.column_stack([own4[:, 2], own4[:, 3], np.repeat(np.arange(count) / count, 4), np.ones(count * 4)]))
    # A box seen from inside: what is marched through (the smoke's cloud, the dust wall) is drawn on its
    # far faces, so it is there from without and from within.
    v, n, uv, faces = [], [], [], []
    for axis in range(3):
        for side in (-1, 1):
            at = len(v)
            a, b = np.eye(3)[(axis + 1) % 3], np.eye(3)[(axis + 2) % 3]
            out = np.eye(3)[axis] * side
            for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                v.append((out + a * p + b * q) * 50)
                n.append(-out)
                uv.append(((p + 1) / 2, (q + 1) / 2))
            faces += [(at, at + 1, at + 2), (at, at + 2, at + 3)] if side < 0 else [(at, at + 2, at + 1), (at, at + 3, at + 2)]
    mesh("SM_FxBox", v, faces, n, uv)


# ---- Sounds

def sound(name, a, rate=44100):
    a = np.clip(a / max(1e-6, np.abs(a).max()) * 0.92, -1, 1)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes((a * 32767).astype("<i2").tobytes())
    print(name, "%.1f s" % (len(a) / rate))


def coloured(n, rate, low, high, tilt, r):
    """Noise between two pitches, falling by `tilt` (a power) as it rises."""
    f = np.fft.rfftfreq(n, 1 / rate)
    f[0] = 1
    a = f ** -tilt * smooth(low * 0.6, low * 1.2, f) * (1 - smooth(high * 0.7, high * 1.4, f))
    x = np.fft.irfft(a * np.exp(2j * np.pi * r.random(len(f))), n)
    return x / x.std()


def sounds():
    rate = 44100
    for k, (near, long) in enumerate(((1.0, 9.0), (0.45, 11.0), (0.12, 12.0))):
        # Thunder: the bolt is kilometres long, so its bang arrives from its nearest part first and goes
        # on arriving from the rest: many claps, later and duller, over a rolling floor.
        r = np.random.default_rng(900 + k)
        n = int(rate * long)
        t = np.arange(n) / rate
        out = np.zeros(n)
        claps = 60
        when = np.sort(0.02 + (r.random(claps) ** 1.7) * long * 0.55)
        for w in when:
            size = math.exp(-w * 0.55) * (0.3 + 0.9 * r.random())
            m = int(rate * (0.25 + 1.1 * r.random()))
            top = 250 + 5200 * near * math.exp(-w * 1.1)
            b = coloured(m, rate, 28, top, 0.75, r) * np.exp(-np.arange(m) / rate * (3 + 14 * near * math.exp(-w)))
            b[: int(rate * 0.004)] *= np.linspace(0, 1, int(rate * 0.004))
            at = int(w * rate)
            m = min(m, n - at)
            out[at:at + m] += b[:m] * size
        if near > 0.5:
            m = int(rate * 0.22)
            out[:m] += 2.6 * coloured(m, rate, 60, 11000, 0.35, r) * np.exp(-np.arange(m) / rate * 26)
        roll = coloured(n, rate, 22, 130, 0.9, r) * (np.convolve(np.abs(r.normal(size=n // 4000 + 1)), np.ones(5) / 5, "same").repeat(4000)[:n])
        out += 0.9 * ndimage.uniform_filter1d(roll, 3) * np.exp(-t * 0.42) * smooth(0, 0.3, t)
        out *= smooth(long, long * 0.7, t)
        sound("thunder_%d" % (k + 1), np.tanh(out / out.std() * 0.45))
    # The sandstorm: a low roar with gusts in it, sand hissing; its end runs into its start (the noise
    # is made of whole waves of the loop's length, the gusts too).
    long = 14
    n = rate * long
    t = np.arange(n) / rate
    r = np.random.default_rng(950)
    gust = 0.62 + 0.24 * np.sin(2 * np.pi * t * 3 / long) + 0.14 * np.sin(2 * np.pi * t * 7 / long + 1.0)
    whistle = coloured(n, rate, 420, 760, 0.2, r) * np.clip(gust - 0.6, 0, 1) ** 1.5
    out = coloured(n, rate, 30, 420, 1.0, r) * gust + 0.16 * coloured(n, rate, 2200, 9000, 0.4, r) * gust ** 2 + 0.35 * whistle
    sound("sandstorm", np.tanh(out * 0.5))
    # Rain on leaves, awnings and iron, near: single drops over the recording's even hiss.
    n = rate * 8
    r = np.random.default_rng(960)
    out = np.zeros(n)
    for _ in range(900):
        m = int(rate * (0.012 + 0.05 * r.random()))
        at = r.integers(0, n - 1)
        s = np.arange(m) / rate
        pitch = 500 + 3200 * r.random() ** 2
        b = (np.sin(2 * np.pi * pitch * s * (1 + 2.5 * s)) * 0.5 + r.normal(size=m) * 0.5) * np.exp(-s * (60 + 200 * r.random())) * r.random() ** 3
        out[(at + np.arange(m)) % n] += b
    sound("drips", np.tanh(out * 2.0))
    # A city train going by on its raised line: air, steel on steel, the motors' thin song, the joints under each
    # bogie in pairs. Its end runs into its start.
    long = 8
    n = rate * long
    t = np.arange(n) / rate
    r = np.random.default_rng(970)
    hum = sum(np.sin(2 * np.pi * f * t + p) * a for f, p, a in ((118, 0.3, 1.0), (236, 1.1, 0.5), (411, 2.0, 0.20), (822, 0.7, 0.10), (1233, 0.2, 0.04)))
    out = 1.0 * coloured(n, rate, 40, 520, 0.8, r) + 0.42 * coloured(n, rate, 700, 5200, 0.7, r) + 0.20 * hum * (0.8 + 0.2 * np.sin(2 * np.pi * t * 2 / long))
    for k in range(16):
        for lag in (0.0, 0.11):
            m = int(rate * 0.09)
            at = int((k * long / 16 + lag) * rate)
            b = (coloured(m, rate, 90, 1500, 0.6, r) * 1.3) * np.exp(-np.arange(m) / rate * 55)
            out[(at + np.arange(m)) % n] += b
    sound("train", np.tanh(out * 0.42))


ALL = dict(sheets=sheets, fire=fire, bits=bits, holes=holes, blood=blood, gush=gush, struck=struck, scorch=scorch, flash=flash, screen=screen, noise=noise, meshes=meshes, sounds=sounds)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for what in sys.argv[1:] or ALL:
        ALL[what]()
