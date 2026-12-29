"""The streets' pictures: the array of grains every solid thing takes its surface from (looks.py, LAYERS), with its
normals, and the sheet of carpets. Scans are the repository's own (docs/ASSETS.md: Poly Haven, CC0, and the
game's); what no scan gives (one board's grain, worn metal, plain weave, glazed tiles, blots) is drawn here.
Needs numpy and Pillow."""

import math
import os

import numpy as np
from PIL import Image, ImageFilter

from looks import LAYERS
from sheets import CARPETS

N = 1024
SCANS = {"rust": "rusty_metal_02", "hessian": "hessian_230", "plaster": "grey_plaster_03", "concrete": "concrete_wall_008", "stone": "beige_wall_002",
         "brick": "brick_wall_12", "bark": "palm_trunk_bark", "dirt": "dirt", "sand": "gravelly_sand"}


def noise(rng, n, cx, cy, octaves=5, fall=0.5):
    """Smooth noise that repeats: `cx` by `cy` waves across at its coarsest, about 0 to 1."""
    out, k, whole = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        ax, ay = min(n, cx << o), min(n, cy << o)
        g = rng.random((ay, ax))
        x, y = np.arange(n) * ax / n, np.arange(n) * ay / n
        x0, y0 = x.astype(int), y.astype(int)
        fx, fy = x - x0, y - y0
        fx, fy = fx * fx * (3 - 2 * fx), (fy * fy * (3 - 2 * fy))[:, None]
        a, b = g[np.ix_(y0 % ay, x0 % ax)], g[np.ix_(y0 % ay, (x0 + 1) % ax)]
        c, d = g[np.ix_((y0 + 1) % ay, x0 % ax)], g[np.ix_((y0 + 1) % ay, (x0 + 1) % ax)]
        out += k * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        whole += k
        k *= fall
    return out / whole


def normals(height, strength):
    """A height's normals, y down the picture as Unreal has them."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, -dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def grey(v, tint=(1, 1, 1)):
    return np.clip(v, 0, 1)[..., None] * np.array(tint)


def drawn(name, rng):
    """(colour, height, how strong its relief, roughness 0..1) of a layer no scan gives."""
    if name == "wood":
        # One board: fibres along the picture, drawn round a few knots.
        y, x = np.mgrid[0:N, 0:N] / N
        bend = np.zeros((N, N))
        for _ in range(5):
            kx, ky, q = rng.random(), rng.random(), rng.uniform(0.02, 0.05)
            dx, dy = (x - kx + 0.5) % 1 - 0.5, (y - ky + 0.5) % 1 - 0.5
            bend += np.sign(dy) * q * np.exp(-((dx / 0.13) ** 2) - (np.abs(dy) / 0.05))
        warp = noise(rng, N, 2, 3, 3) * 0.05
        rows = ((y + bend + warp) * N).astype(int) % N
        cols = np.broadcast_to(np.arange(N), (N, N))
        fine, broad = noise(rng, N, 3, 128, 3, 0.7), noise(rng, N, 2, 14, 4)
        v = 0.55 * fine[rows, cols] + 0.45 * broad[rows, cols]
        crack = noise(rng, N, 2, 90, 2)[rows, cols]
        crack = np.clip((crack - 0.8) * 9, 0, 1)
        v = 0.5 + (v - v.mean()) * 1.1
        return grey(v * (1 - 0.6 * crack), (1.0, 0.97, 0.92)), v - crack, 3.0, 0.5 + 0.5 * v
    if name == "metal":
        smudge, fine = noise(rng, N, 5, 5, 5), noise(rng, N, 256, 256, 1)
        lines = np.zeros((N, N))
        im = Image.new("L", (N, N), 0)
        from PIL import ImageDraw
        d = ImageDraw.Draw(im)
        for _ in range(420):
            px, py, a, L = rng.random() * N, rng.random() * N, rng.random() * math.pi, rng.exponential(60) + 12
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    d.line((px + ox, py + oy, px + ox + L * math.cos(a), py + oy + L * math.sin(a)), fill=int(rng.uniform(40, 200)), width=1)
        lines = np.asarray(im) / 255.0
        v = 0.5 + 0.55 * (smudge - 0.5) + 0.06 * (fine - 0.5) + 0.12 * lines
        return grey(v), v * 0.3 - lines * 0.5, 0.9, np.clip(0.5 + 1.3 * (smudge - 0.5) + 0.2 * lines, 0, 1)
    if name == "weave":
        # Over and under, thirty-two threads each way.
        y, x = np.mgrid[0:N, 0:N] / N * 32
        ix, iy = x.astype(int), y.astype(int)
        fx, fy = np.abs(x % 1 - 0.5) * 2, np.abs(y % 1 - 0.5) * 2
        over = (ix + iy) % 2 == 0
        h = np.where(over, np.sqrt(np.clip(1 - fx ** 2, 0, 1)) * (0.6 + 0.4 * np.sqrt(np.clip(1 - fy ** 2, 0, 1))), np.sqrt(np.clip(1 - fy ** 2, 0, 1)) * (0.6 + 0.4 * np.sqrt(np.clip(1 - fx ** 2, 0, 1))))
        slub = noise(rng, N, 4, 32, 2) * 0.5 + noise(rng, N, 32, 4, 2) * 0.5
        v = 0.3 + 0.35 * h + 0.25 * (slub - 0.5)
        return grey(v), h, 3.2, np.full((N, N), 0.6)
    if name in ("grains", "peel"):
        # Points strewn over the square, each corner's nearest found cell by cell: seeds, or pores.
        k = 72 if name == "grains" else 90
        px, py = (np.arange(k) + rng.random((k, k))) / k, (np.arange(k)[:, None] + rng.random((k, k))) / k
        tint = rng.random((k, k))
        y, x = np.mgrid[0:N, 0:N] / N
        cx, cy = (x * k).astype(int), (y * k).astype(int)
        best, who = np.full((N, N), 9.0), np.zeros((N, N))
        for oy in (-1, 0, 1):
            for ox in (-1, 0, 1):
                gx, gy = (cx + ox) % k, (cy + oy) % k
                dx, dy = (x - px[gy, gx] + 0.5) % 1 - 0.5, (y - py[gy, gx] + 0.5) % 1 - 0.5
                q = np.hypot(dx, dy) * k
                near = q < best
                best, who = np.where(near, q, best), np.where(near, tint[gy, gx], who)
        dome = np.sqrt(np.clip(1 - (best / 0.75) ** 2, 0, 1))
        if name == "grains":
            return grey(0.3 + 0.3 * dome + 0.22 * who), dome, 5.0, np.full((N, N), 0.6)
        pore = np.clip(best * 1.7, 0, 1)
        broad = noise(rng, N, 4, 4, 4)
        return grey(0.42 + 0.12 * pore + 0.4 * (broad - 0.5) + 0.08), pore, 2.0, 0.4 + 0.4 * broad
    if name == "tile":
        # Eight glazed tiles across, each fired a little otherwise, in pale grout.
        y, x = np.mgrid[0:N, 0:N] / N * 8
        ix, iy = x.astype(int), y.astype(int)
        edge = np.minimum(np.minimum(x % 1, 1 - x % 1), np.minimum(y % 1, 1 - y % 1))
        body = np.clip((edge - 0.022) * 40, 0, 1)
        fired = rng.random((8, 8))[iy, ix]
        v = (0.42 + 0.16 * fired + 0.1 * (noise(rng, N, 16, 16, 3) - 0.5)) * body + 0.75 * (1 - body)
        return grey(v), body, 4.0, 0.2 * body + (1 - body)
    if name == "paper":
        v = 0.5 + 0.18 * (noise(rng, N, 6, 6, 4) - 0.5) + 0.12 * (noise(rng, N, 160, 24, 2) - 0.5)
        return grey(v), noise(rng, N, 120, 40, 2), 0.8, np.full((N, N), 0.6)
    # blot: what is laid over everything: R where paint chips, G broad stains, B streaks that run down.
    a, b, c = noise(rng, N, 9, 9, 6, 0.62), noise(rng, N, 3, 3, 5), noise(rng, N, 40, 3, 3)
    even = lambda v: np.argsort(np.argsort(v.ravel())).reshape(v.shape) / v.size  # noqa: E731
    return np.stack([even(a), even(b), even(c)], -1), a, 1.0, a


def array(repo, out):
    """Writes grain_<layer>.png (colour about its own mean; alpha: roughness) and relief_<layer>.png."""
    lib = os.path.join(repo, "assets", "textures")
    for i, name in enumerate(LAYERS):
        rng = np.random.default_rng(20261229 + i)
        if name in SCANS:
            base = os.path.join(lib, SCANS[name], SCANS[name])
            read = lambda kind, mode: np.asarray(Image.open("%s_%s_1k.jpg" % (base, kind)).convert(mode).resize((N, N))) / 255.0  # noqa: E731
            colour = read("diff", "RGB")
            relief = read("nor_gl", "RGB").copy()
            relief[..., 1] = 1 - relief[..., 1]      # (Godot's green goes up, Unreal's down)
            rough = read("rough", "L")
        else:
            colour, height, strength, rough = drawn(name, rng)
            relief = normals(height, strength)
        if name != "blot":
            # Kept about one half: the shader multiplies by twice this, so the shape's own colour stays what it is.
            linear = np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4)
            colour = np.clip(linear / np.maximum(1e-4, linear.reshape(-1, 3).mean(0)) * 0.5, 0, 1)
        rough = np.clip(0.5 + (rough - rough.mean()), 0, 1)
        rgba = np.concatenate([colour, rough[..., None]], -1)
        Image.fromarray((rgba * 255 + 0.5).astype("u1"), "RGBA").save(os.path.join(out, "grain_%s.png" % name))
        Image.fromarray((np.clip(relief, 0, 1) * 255 + 0.5).astype("u1"), "RGB").save(os.path.join(out, "relief_%s.png" % name))


# ---- Carpets: drawn knot by knot, then given their pile

PALETTES = (("#7a1a1c", "#1a2444", "#d8c49a", "#b8662a", "#2a4a3a"), ("#1c2a4a", "#8a2020", "#e0d0a8", "#c08a3a", "#5a2030"), ("#8a3a1c", "#20201e", "#e4d8b8", "#a81c1c", "#2a5050"),
            ("#5a1420", "#c8a868", "#1a2030", "#a04a24", "#e0d4b4"), ("#24443c", "#a02a20", "#e0d0a4", "#1c2438", "#c08030"), ("#a02818", "#101418", "#f0e8d0", "#e0a030", "#2a5a7a"))


def rug(k, w, h):
    """A carpet as a grid of knots, `w` by `h`, each the number of a colour."""
    rng = np.random.default_rng(500 + k)
    y, x = np.mgrid[0:h, 0:w]
    ex, ey = np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)
    edge = np.minimum(ex, ey)
    along = np.where(ex < ey, y, x)
    g = np.zeros((h, w), int)
    kind = k % 3
    if kind == 2:
        # A kilim: bands of stepped lozenges.
        band = h // 9
        b, v = y // band, y % band
        step = np.abs((x + (b % 2) * band // 2) % band - band // 2)
        up = np.abs(v - band // 2)
        q = (step // 3 + up // 3)
        g = np.where(q < band // 12, 2, np.where(q < band // 7, 3, np.where(q < band // 5, 1, b % 2 * 4)))
        g = np.where(v < 2, 2, g)
        g = np.where(edge < 5, np.where((along // 4) % 2 == 0, 1, 2), g)
        return g
    # A field with a medallion and its quarters in the corners, small flowers strewn, borders round it.
    cx, cy = np.abs(x - w / 2 + 0.5), np.abs(y - h / 2 + 0.5)
    m = cx / (w * 0.3) + cy / (h * 0.27) + 0.09 * np.cos(np.arctan2(cy, cx) * 12)
    corner = (w / 2 - cx) / (w * 0.34) + (h / 2 - cy) / (h * 0.3)
    g = np.where(corner < 1.05, 1, g)
    g = np.where(np.abs(corner - 1.05) < 0.03, 2, g)
    g = np.where(m < 1.0, 1, g)
    g = np.where(np.abs(m - 1.0) < 0.03, 2, g)
    g = np.where(m < 0.62, 3 if kind else 4, g)
    g = np.where(np.abs(m - 0.62) < 0.03, 2, g)
    g = np.where(m < 0.25, 2, g)
    g = np.where(m < 0.14, 0, g)
    for sx in range(6, w // 2, 11):
        for sy in range(6, h // 2, 13):
            r = np.hypot(cx - sx - (sy // 13 % 2) * 5, cy - sy)
            a = np.arctan2(cy - sy, cx - sx)
            c = rng.integers(2, 5)
            here = g[int(h / 2 + sy) % h, int(w / 2 + sx) % w]
            g = np.where((r < 3.1 + 1.2 * np.cos(a * 4)) & (g == here), c if c != here else 2, g)
            g = np.where((r < 1.1) & (g != 2), 2, g)
    for lo, hi, ground, motif, step in ((0, 3, 1, 1, 8), (3, 8, 2, 3, 8), (8, 22, 1, 2, 14), (22, 27, 2, 0, 8)):
        inside = (edge >= lo) & (edge < hi)
        v = edge - (lo + hi - 1) / 2
        p = (along % step) - step / 2 + 0.5
        shape = np.abs(p) + np.abs(v) < (hi - lo) * 0.42
        heart = np.abs(p) + np.abs(v) < (hi - lo) * 0.18
        g = np.where(inside, np.where(heart, 3, np.where(shape, motif, ground)), g)
        g = np.where(edge == lo, 2 if ground != 2 else 1, g)
    return g


def carpets(out):
    side = 2048
    im = np.zeros((side, side, 3))
    rng = np.random.default_rng(77)
    for k, (u0, v0, u1, v1) in enumerate(CARPETS):
        x0, y0, x1, y1 = (int(round(v * side)) for v in (u0, v0, u1, v1))
        g = rug(k, 128, 170)
        pal = np.array([[int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)] for c in PALETTES[k % 6]])
        c = pal[g]
        # Each batch of wool took the dye a little otherwise (abrash), each knot too.
        c = c * (0.88 + 0.24 * noise(rng, 256, 1, 9, 3)[:170, :128, None]) * (0.93 + 0.14 * rng.random((170, 128, 1)))
        w, h = x1 - x0, y1 - y0
        big = np.asarray(Image.fromarray((np.clip(c, 0, 1) * 255).astype("u1")).resize((w, h), Image.NEAREST)) / 255.0
        yy, xx = np.mgrid[0:h, 0:w]
        pile = 0.8 + 0.2 * np.abs(np.sin(np.pi * xx * 128 / w)) * np.abs(np.sin(np.pi * yy * 170 / h)) ** 0.6
        wear = 1 + 0.16 * (noise(rng, 1024, 3, 3, 5)[:h, :w] - 0.5)
        im[y0:y1, x0:x1] = big * (pile * wear)[..., None]
    Image.fromarray((np.clip(im, 0, 1) * 255).astype("u1")).filter(ImageFilter.GaussianBlur(0.5)).save(os.path.join(out, "carpet.png"))
