"""The guest house's pictures (scenes/maps/haven_view.gd), drawn from nothing: a carved two-leaf door with
brass studs, and a woven band in the desert's own patterns (rows of triangles, combs, eyes and
lozenges in red, black, white and orange), which also lies on the floor inside.
    python3 tools/textures/make_haven.py"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/textures/haven"
rng = np.random.default_rng(7)


def noise(w, h, cells_x, cells_y):
    small = rng.random((cells_y + 1, cells_x + 1)).astype(np.float32)
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255.0


def wood(w, h, base):
    grain = noise(w, h, w // 6, 7) * 0.6 + noise(w, h, w // 2, 12) * 0.4
    wide = noise(w, h, 5, 4)
    k = 0.72 + 0.34 * grain + 0.22 * (wide - 0.5)
    return np.clip(np.array(base, np.float32)[None, None] * k[..., None], 0, 255)


def door():
    s = 2
    w, h = 512 * s, 1024 * s
    im = Image.fromarray(wood(w, h, (112, 70, 40)).astype(np.uint8))
    cut = Image.new("L", (w, h), 128)     # the carving's height: 128 the plain wood
    d = ImageDraw.Draw(cut)
    u = 8 * s

    def panel(x0, y0, x1, y1):
        d.rectangle((x0, y0, x1, y1), fill=88)
        d.rectangle((x0 + u, y0 + u, x1 - u, y1 - u), fill=150)
        d.rectangle((x0 + 2 * u, y0 + 2 * u, x1 - 2 * u, y1 - 2 * u), fill=104)

    def star(cx, cy, r, n=8, k=0.62):
        pts = []
        for i in range(n * 2):
            a = math.pi * i / n
            q = r if i % 2 == 0 else r * k
            pts.append((cx + math.cos(a) * q, cy + math.sin(a) * q))
        return pts

    m = w // 2
    frame = 34 * s
    d.rectangle((0, 0, w, h), fill=150)
    # The frame's own row of small lozenges.
    for y in range(frame // 2, h, 30 * s):
        for x in (frame // 2, w - frame // 2):
            d.polygon([(x, y - 11 * s), (x + 9 * s, y), (x, y + 11 * s), (x - 9 * s, y)], fill=80)
    for x in range(frame, w - frame // 2, 30 * s):
        d.polygon([(x, frame // 2 - 9 * s), (x + 11 * s, frame // 2), (x, frame // 2 + 9 * s), (x - 11 * s, frame // 2)], fill=80)
    d.rectangle((frame, frame, w - frame, h), fill=128)
    for leaf in (0, 1):
        x0 = frame + 8 * s if leaf == 0 else m + 8 * s
        x1 = m - 8 * s if leaf == 0 else w - frame - 8 * s
        cx = (x0 + x1) // 2
        rows = [(frame + 14 * s, 300 * s), (314 * s, 610 * s), (624 * s, 1000 * s)]
        for i, (y0, y1) in enumerate(rows):
            panel(x0, y0, x1, y1)
            cy = (y0 + y1) // 2
            r = (x1 - x0) // 2 - 3 * u
            if i == 1:
                for k in range(-2, 3):
                    yy = cy + k * 52 * s
                    d.polygon([(cx, yy - 26 * s), (cx + r, yy), (cx, yy + 26 * s), (cx - r, yy)], fill=150)
                    d.polygon([(cx, yy - 14 * s), (cx + r // 2, yy), (cx, yy + 14 * s), (cx - r // 2, yy)], fill=80)
            else:
                d.polygon(star(cx, cy, r), fill=160)
                d.polygon(star(cx, cy, r * 0.74), fill=92)
                d.polygon(star(cx, cy, r * 0.5), fill=160)
                d.ellipse((cx - r * 0.2, cy - r * 0.2, cx + r * 0.2, cy + r * 0.2), fill=80)
    d.rectangle((m - 5 * s, frame, m + 5 * s, h), fill=176)
    d.line((m, frame, m, h), fill=30, width=2 * s)
    cut = cut.filter(ImageFilter.GaussianBlur(1.6 * s))
    e = np.asarray(cut, np.float32)
    # Lit from above and the left, dark in the cuts.
    dy = np.roll(e, 2 * s, 0) - e
    dx = np.roll(e, 2 * s, 1) - e
    lit = 1.0 - (dy * 0.010 + dx * 0.006) + (e - 128) * 0.0022
    a = np.asarray(im, np.float32) * np.clip(lit, 0.35, 1.6)[..., None]
    # Worn and dusty at the foot.
    foot = np.clip((np.linspace(0, 1, h) - 0.86) / 0.14, 0, 1)[:, None, None]
    dust = noise(w, h, 40, 60)[..., None]
    a = a * (1 - foot * 0.45 * dust) + np.array((150, 125, 95), np.float32) * foot * 0.45 * dust
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    brass = (196, 150, 70)
    for leaf in (0, 1):
        x0 = frame + 22 * s if leaf == 0 else m + 22 * s
        x1 = m - 22 * s if leaf == 0 else w - frame - 22 * s
        for y in (307 * s, 617 * s):
            for k in range(5):
                x = x0 + (x1 - x0) * k / 4
                r = 6.5 * s
                d.ellipse((x - r, y - r + 2 * s, x + r, y + r + 2 * s), fill=(40, 24, 14))
                d.ellipse((x - r, y - r, x + r, y + r), fill=brass)
                d.ellipse((x - r * 0.5, y - r * 0.7, x + r * 0.2, y), fill=(250, 222, 150))
        # The ring.
        x = m + (-30 if leaf == 0 else 30) * s
        y = 575 * s
        d.ellipse((x - 9 * s, y - 9 * s, x + 9 * s, y + 9 * s), fill=brass)
        d.ellipse((x - 16 * s, y, x + 16 * s, y + 34 * s), outline=(52, 32, 18), width=8 * s)
        d.ellipse((x - 15 * s, y - s, x + 15 * s, y + 32 * s), outline=brass, width=5 * s)
    im.resize((512, 1024), Image.LANCZOS).save(OUT / "door.png")


RED = (150, 28, 30)
BLACK = (28, 24, 26)
WHITE = (232, 222, 200)
ORANGE = (206, 104, 36)


def band():
    # One picture point a thread's crossing, drawn large after: a woven thing has steps, not curves.
    w, h = 64, 256
    a = np.zeros((h, w, 3), np.uint8)
    a[:] = RED

    def row(y0, y1, c):
        a[y0:y1, :] = c

    # Down both edges: a black and a white cord.
    def edges():
        a[:, 0:5] = BLACK
        a[:, w - 5:] = BLACK
        for y in range(h):
            c = WHITE if (y // 2) % 2 == 0 else BLACK
            a[y, 5:7] = c
            a[y, w - 7:w - 5] = c

    def triangles(y0, c, up, tall=8, n=6):
        inner = w - 14
        step = inner / n
        for y in range(tall):
            k = (y + 1) / tall if up else 1 - y / tall
            for i in range(n):
                mid = 7 + step * (i + 0.5)
                half = step * 0.5 * k
                a[y0 + y, int(round(mid - half)):int(round(mid + half))] = c

    def lozenges(y0, c, eye, tall=24, n=3):
        inner = w - 14
        step = inner / n
        for y in range(tall):
            k = 1 - abs(y - (tall - 1) / 2) / (tall / 2)
            for i in range(n):
                mid = 7 + step * (i + 0.5)
                for q, col in ((1.0, c), (0.66, eye), (0.33, c)):
                    half = step * 0.5 * (k - (1 - q))
                    if half > 0:
                        a[y0 + y, int(round(mid - half)):int(round(mid + half))] = col

    def comb(y0, c, tall=6):
        a[y0:y0 + 2, 7:w - 7] = c
        for x in range(7, w - 7, 4):
            a[y0:y0 + tall, x:x + 2] = c

    for half in (0, 128):
        row(half + 0, half + 4, BLACK)
        row(half + 4, half + 6, WHITE)
        triangles(half + 8, WHITE, True)
        row(half + 17, half + 19, BLACK)
        comb(half + 22, ORANGE if half else WHITE)
        row(half + 30, half + 56, BLACK)
        lozenges(half + 31, WHITE, RED)
        row(half + 58, half + 60, ORANGE)
        triangles(half + 62, BLACK, False)
        triangles(half + 70, BLACK, True)
        row(half + 80, half + 82, WHITE)
        row(half + 84, half + 110, ORANGE if half else RED)
        lozenges(half + 85, BLACK, WHITE, n=4)
        row(half + 112, half + 114, BLACK)
        comb(half + 117, WHITE)
    edges()
    big = np.asarray(Image.fromarray(a).resize((256, 1024), Image.NEAREST), np.float32)
    # The weave: threads across, their light and dark.
    y, x = np.mgrid[0:1024, 0:256]
    weave = 0.86 + 0.14 * np.sin(y * math.pi / 2 + (x // 4) * math.pi) * 0.6 + 0.08 * np.sin(x * math.pi / 2)
    fade = 0.88 + 0.2 * noise(256, 1024, 5, 18)
    big = big * (weave * fade)[..., None] + rng.normal(0, 5, big.shape)
    Image.fromarray(np.clip(big, 0, 255).astype(np.uint8)).save(OUT / "band.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    door()
    band()
