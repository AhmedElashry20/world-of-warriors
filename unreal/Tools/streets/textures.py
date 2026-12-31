"""The streets' pictures: the array of grains every solid thing takes its surface from (looks.py, LAYERS), with its
normals, and the sheet of carpets. Scans are the repository's own (docs/ASSETS.md: Poly Haven, CC0, and the
game's); what no scan gives (one board's grain, worn metal, plain weave, glazed tiles, blots) is drawn here.
Needs numpy and Pillow."""

import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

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


def kilim(k, w, h):
    """Flat-woven: bands of stepped lozenges one in another, stars and mountains between them, a narrow band of teeth between."""
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
    along = np.where(np.minimum(x, w - 1 - x) < np.minimum(y, h - 1 - y), y, x)
    thread = 3                               # a step of the pattern, in knots: a slit-woven kilim cannot turn finer
    band, teeth = 60, 12
    b, v = y // (band + teeth), y % (band + teeth)
    wide = w / round(w / 64)
    p = np.abs((x + (b % 2) * wide / 2) % wide - wide / 2) // thread
    q = np.abs(v - band / 2) // thread
    d = p * 0.94 + q
    g = np.where(b % 2 == 0, 0, 1)
    for far, colour in ((10.5, 5), (9.6, 2), (8.4, 3), (6.2, 5), (5.4, 4), (3.6, 2), (2.4, 0), (1.0, 3)):
        g = np.where(d < far, colour, g)
    # Between two lozenges: a small one, and a mountain above and below it.
    a = np.floor(wide / 2 / thread - p + 0.5)
    out_ = d >= 11
    for far, colour in ((4.2, 2), (2.6, 3), (1.2, 5)):
        g = np.where((a + q < far) & out_, colour, g)
    for far, colour in ((5.2, 5), (4.2, 2), (2.6, 4)):
        g = np.where((a + (band / 2 // thread - q) < far) & out_, colour, g)
    t = v - band
    tooth = np.abs((x // thread) % 8 - 3.5) < (t // thread) + 0.6
    g = np.where(t >= 0, np.where(tooth, np.where((x // thread) // 8 % 2 == 0, 3, 4), 2), g)
    g = np.where((t == 0) | (t == teeth - 1) | (t == 1), 5, g)
    s = along // thread
    g = np.where(edge < 18, np.where(np.abs(s % 10 - 4.5) + np.abs((edge - 9) // thread) < 3.4, np.where(s // 10 % 2 == 0, 3, 2), 1), g)
    g = np.where((edge >= 18) & (edge < 21) | (edge < 3), 5, g)
    return np.where((edge >= 21) & (edge < 24), 2, g)


def rug(k, w, h):
    """A carpet as a grid of knots, `w` by `h`, each the number of a colour (a palette's five, then a dark one for the
    outlines and the first two paler): a medallion and its quarters in the corners on a field of winding stems, the borders
    round it. Drawn as a weaver's cartoon is, one quarter of it, and turned over."""
    if k % 3 == 2:
        return kilim(k, w, h)
    r = random.Random(500 + k)
    hw, hh = w // 2, h // 2
    FIELD, GROUND, IVORY, RUST, LEAF, DARK, PALE, SOFT = range(8)
    TAU = 2 * math.pi

    def ring(d, x, y, a, b, lobes, deep, colour, turn=0.0, n=220):
        d.polygon([(x + a * (1 + deep * math.cos(lobes * t + turn)) * math.cos(t), y + b * (1 + deep * math.cos(lobes * t + turn)) * math.sin(t)) for t in (TAU * i / n for i in range(n))], fill=colour)

    def flower(d, x, y, size, a=FIELD, b=IVORY, petals=None):
        petals = petals or r.choice((5, 6, 8))
        turn = r.uniform(0, TAU)
        for far, colour in ((1.0, DARK), (0.84, b), (0.55, a), (0.34, DARK), (0.24, IVORY)):
            if size * far > 0.8:
                ring(d, x, y, size * far, size * far, petals, 0.2 if far > 0.5 else 0.06, colour, turn, 60)

    def leaf(d, x, y, way, long_, colour):
        for grow, c in ((1.0, DARK), (0.0, colour)):
            side = [(t, (0.27 * long_ * math.sin(math.pi * t) ** 0.8 * (1.1 - 0.5 * t)) + grow) for t in (i / 9 for i in range(10))]
            pts = [(t, v) for t, v in side] + [(t, -v) for t, v in side[::-1]]
            bend = 0.35
            d.polygon([(x + long_ * t * math.cos(way + bend * t) - v * math.sin(way + bend * t), y + long_ * t * math.sin(way + bend * t) + v * math.cos(way + bend * t)) for t, v in pts], fill=c)

    def palmette(d, x, y, way, size, a=RUST, b=IVORY):
        """A flower cut through, seen from its side: a fan of petals in a fan."""
        for far, colour in ((1.0, DARK), (0.88, b), (0.68, DARK), (0.6, a), (0.36, DARK), (0.28, PALE)):
            fan = [(x - 0.35 * size * far * math.cos(way), y - 0.35 * size * far * math.sin(way))]
            for i in range(41):
                t = -1.9 + 3.8 * i / 40
                q = size * far * (0.8 + 0.2 * math.cos(t * 0.8)) * (1 + 0.1 * abs(math.cos(t * 5.0)))
                fan.append((x + q * math.cos(way + t), y + q * math.sin(way + t)))
            d.polygon(fan, fill=colour)

    def stem(d, pts, colour, leaves, every=11.0):
        d.line(pts, fill=colour, width=2)
        run, side = 0.0, 1
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            run += math.hypot(x1 - x0, y1 - y0)
            if run > every:
                run, side = 0.0, -side
                leaf(d, x1, y1, math.atan2(y1 - y0, x1 - x0) + side * 0.9, r.uniform(6.5, 9.0), r.choice(leaves))

    def scroll(d, x, y, size, start, sense, colour, leaves, heart):
        pts = [(x + size * (1 - 0.86 * t) * math.cos(start + sense * 1.55 * TAU * t), y + size * (1 - 0.86 * t) * math.sin(start + sense * 1.55 * TAU * t)) for t in (i / 70 for i in range(71))]
        stem(d, pts, colour, leaves)
        palmette(d, x, y, start + sense * 1.9, size * 0.24, *heart) if r.random() < 0.5 else flower(d, x, y, size * 0.24, *heart)
        for t in (0.22, 0.5):
            q = pts[int(t * 70)]
            flower(d, q[0], q[1], r.uniform(4.2, 5.4), r.choice((RUST, GROUND, LEAF)), IVORY)

    # (The quarter's own nought is the carpet's middle.)
    quarter = Image.new("L", (hw, hh), FIELD)
    d = ImageDraw.Draw(quarter)
    border = 50
    fw, fh = hw - border, hh - border
    step = 47.0
    for j in range(-1, int(fh / step) + 2):
        for i in range(-1, int(fw / step) + 2):
            scroll(d, (i + 0.5 + 0.5 * (j % 2)) * step, (j + 0.5) * step, step * 0.52, r.uniform(0, TAU), 1 if (i + j) % 2 else -1, SOFT if k % 2 else LEAF, (LEAF, PALE, SOFT), ((RUST, IVORY), (GROUND, PALE), (IVORY, RUST))[(i + 2 * j) % 3])
    lobes = r.choice((8, 12, 16))

    def shape(x, y, a, b, inner, heart):
        for far, colour in ((1.0, DARK), (0.985, IVORY), (0.955, DARK), (0.945, GROUND)):
            ring(d, x, y, a * far, b * far, lobes, 0.055, colour)
        n = lobes * 2
        for i in range(n):
            t = TAU * i / n
            for t0, t1, far0, far1 in ((t, t + TAU / n, 0.7, 0.86), (t, t + TAU / n, 0.86, 0.7)):
                d.line([(x + a * far * math.cos(q), y + b * far * math.sin(q)) for q, far in ((t0 + (t1 - t0) * v, far0 + (far1 - far0) * (0.5 - 0.5 * math.cos(math.pi * v))) for v in (e / 9 for e in range(10)))], fill=SOFT, width=2)
            palmette(d, x + a * 0.82 * math.cos(t), y + b * 0.82 * math.sin(t), t, 7.0, (RUST, FIELD)[i % 2], IVORY)
            flower(d, x + a * 0.7 * math.cos(t + math.pi / n), y + b * 0.7 * math.sin(t + math.pi / n), 4.6, LEAF, PALE)
        for far, colour in ((inner, DARK), (inner - 0.02, IVORY), (inner - 0.05, DARK), (inner - 0.065, heart)):
            ring(d, x, y, a * far, b * far, lobes, 0.08, colour, math.pi)
        for i in range(lobes):
            t = TAU * (i + 0.5) / lobes
            leaf(d, x + a * inner * 0.42 * math.cos(t), y + b * inner * 0.42 * math.sin(t), t, a * inner * 0.36, (IVORY, LEAF)[i % 2])
        ring(d, x, y, a * inner * 0.5, a * inner * 0.5, 8, 0.16, DARK)
        ring(d, x, y, a * inner * 0.46, a * inner * 0.46, 8, 0.16, IVORY)
        ring(d, x, y, a * inner * 0.32, a * inner * 0.32, 8, 0.2, GROUND, math.pi)
        ring(d, x, y, a * inner * 0.17, a * inner * 0.17, 8, 0.1, RUST)
    a, b = fw * 0.66, fh * 0.56
    palmette(d, 0, b * 1.13, math.pi / 2, 17.0, RUST, IVORY)
    palmette(d, 0, b * 1.13 + 19, math.pi / 2, 9.0, GROUND, PALE)
    shape(0, 0, a, b, 0.56, RUST if k % 2 else LEAF)
    shape(fw + 2, fh + 2, a * 0.92, b * 0.78, 0.5, RUST if k % 2 else LEAF)

    # The borders: a strip as long as the longer side, its rows the way in from the edge; the two sides meet at a slant.
    strip = Image.new("L", (hh, border), GROUND)
    d = ImageDraw.Draw(strip)
    for lo, hi, colour in ((0, 3, DARK), (3, 12, RUST), (12, 13, DARK), (13, 14, IVORY), (14, 15, DARK), (36, 37, DARK), (37, 38, IVORY), (38, 39, DARK), (39, 47, FIELD if k % 2 else LEAF), (47, 48, DARK), (48, 50, IVORY)):
        d.rectangle((0, lo, hh, hi - 1), fill=colour)
    for lo, hi, every, a, b in ((3, 12, 12.8, GROUND, IVORY), (39, 47, 12.8, RUST, IVORY)):
        for i in range(int(hh / every) + 1):
            m = (lo + hi - 1) / 2
            flower(d, (i + 0.5) * every, m, (hi - lo) * 0.46, a, b, 6)
            d.line([(i * every - 2, m + 1.5), (i * every, m - 1.5), (i * every + 2, m + 1.5)], fill=PALE)
    period = hh / 5.0
    d.line([(x, 25.5 + 7.5 * math.sin(TAU * x / period)) for x in range(hh)], fill=SOFT, width=2)
    for i in range(11):
        x, up = (i * 0.5 + 0.25) * period, 1 if i % 2 == 0 else -1
        palmette(d, x, 25.5 - up * 1.5, up * math.pi / 2, 9.6, (RUST, FIELD)[i % 2], IVORY)
        for side in (-1, 1):
            leaf(d, x + side * 12.5, 25.5 + up * side * 0.0, (0 if side > 0 else math.pi) - side * up * 0.7, 9.0, (LEAF, PALE)[i % 2])
    s = np.asarray(strip)
    q = np.asarray(quarter).copy()
    yy, xx = np.mgrid[0:hh, 0:hw]
    ex, ey = hw - 1 - xx, hh - 1 - yy
    edge = np.minimum(ex, ey)
    # (Counted from the corner, so that every corner is whole.)
    far = np.where(ex < ey, ey, ex)
    q = np.where(edge < border, s[np.clip(edge, 0, border - 1), np.clip(far, 0, hh - 1)], q)
    whole = np.concatenate((q[:, ::-1], q), 1)
    return np.concatenate((whole[::-1], whole), 0).astype(int)


def carpets(out):
    side, w0, h0 = 4096, 384, 512
    im = np.zeros((side, side, 3), "f4")
    rng = np.random.default_rng(77)
    for k, (u0, v0, u1, v1) in enumerate(CARPETS):
        x0, y0, x1, y1 = (int(round(v * side)) for v in (u0, v0, u1, v1))
        g = rug(k, w0, h0)
        pal = [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) for c in PALETTES[k % 6]]
        if k >= 6 and k % 3 != 2:
            pal[0], pal[1] = pal[1], pal[0]            # (the same dyer's wool, the field and its middle the other way about)
        darkest = min(pal, key=lambda c: c.sum())
        palest = max(pal, key=lambda c: c.sum())
        pal = np.array(pal + [darkest * 0.55, pal[0] * 0.45 + palest * 0.55, pal[1] * 0.6 + palest * 0.4])
        c = pal[g]
        # Each batch of wool took the dye a little otherwise (abrash: it changes from row to row), each knot too.
        rows = np.interp(np.arange(h0), np.linspace(0, h0, 24), rng.random(24))[:, None, None]
        c = c * (0.86 + 0.16 * rows + 0.1 * noise(rng, 512, 2, 9, 3)[:h0, :w0, None]) * (0.92 + 0.16 * rng.random((h0, w0, 1)))
        # Trodden for years: paler and duller where one walks.
        worn = np.clip(noise(rng, 512, 2, 2, 4)[:h0, :w0, None] * 1.6 - 0.75, 0, 1) * 0.3
        c = c * (1 - worn) + (c.mean(2, keepdims=True) * 0.5 + 0.22) * worn
        w, h = x1 - x0, y1 - y0
        big = np.asarray(Image.fromarray((np.clip(c, 0, 1) * 255).astype("u1")).resize((w, h), Image.BILINEAR)) / 255.0
        yy, xx = np.mgrid[0:h, 0:w]
        pile = 0.84 + 0.16 * np.abs(np.sin(np.pi * xx * w0 / w)) * np.abs(np.sin(np.pi * yy * h0 / h)) ** 0.6
        im[y0:y1, x0:x1] = big * pile[..., None]
    Image.fromarray((np.clip(im, 0, 1) * 255).astype("u1")).save(os.path.join(out, "carpet.png"))
