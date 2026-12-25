"""What feet and wheels leave in sand (scenes/range/trail_view.gd), as heights drawn from nothing: 128 is the
sand as it lay, darker pressed in, lighter pushed up round the edge. Four side by side, their way up:
a boot, the ball of a boot (someone stealing along), a body dragged on its belly, a tyre's tread.
    python3 tools/textures/make_prints.py"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets/textures/trail/prints.png"
S = 4
W, H = 128, 256
rng = np.random.default_rng(3)


def new():
    im = Image.new("L", (W * S, H * S), 0)
    return im, ImageDraw.Draw(im)


def blur(im, r):
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r * S)), np.float32) / 255


def noise(cx, cy):
    small = rng.random((cy, cx)).astype(np.float32)
    im = Image.fromarray((small * 255).astype(np.uint8)).resize((W * S, H * S), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255


def sole(d, fill, grow=0):
    g = grow
    P = lambda pts: [(x * S, y * S) for x, y in pts]
    # The forefoot, the waist and the heel, a right boot's (its inside on the left).
    d.polygon(P([(44 - g, 60), (47 - g, 40 - g), (56, 27 - g), (68, 24 - g), (80 + g, 32 - g), (88 + g, 50), (90 + g, 75), (86 + g, 104), (80 + g, 126),
                 (78 + g, 140), (54 - g, 140), (52 - g, 120), (46 - g, 92)]), fill=fill)
    d.polygon(P([(54 - g, 138), (78 + g, 138), (80 + g, 176), (52 - g, 176)]), fill=fill)
    d.rounded_rectangle((50 * S - g * S, 168 * S, 82 * S + g * S, 222 * S + g * S), radius=15 * S, fill=fill)


def finish(press, rim, depth=0.8, rise=0.4):
    h = 0.5 - press * depth * 0.5 + rim * rise * 0.5
    grain = (noise(W // 2, H // 2) - 0.5) * 0.10 + (noise(W // 8, H // 8) - 0.5) * 0.10
    h += grain * np.clip(press + rim, 0, 1)
    return np.clip(h, 0, 1)


def boot(ball_only=False):
    im, d = new()
    sole(d, 255)
    if ball_only:
        d.rectangle((0, 128 * S, W * S, H * S), fill=0)
    shape = im.copy()
    # The lugs stand less deep.
    lug, l = new()
    for k, y in enumerate(range(34, 216, 13)):
        l.polygon([(40 * S, (y + 5) * S), (67 * S, y * S), (94 * S, (y + 5) * S), (94 * S, (y + 10) * S), (67 * S, (y + 5) * S), (40 * S, (y + 10) * S)], fill=255)
    a = blur(shape, 1.6)
    lugs = blur(lug, 1.0)
    press = a * (0.72 + 0.28 * (1 - lugs))
    if not ball_only:
        # Under the arch the sand is hardly pressed.
        y = np.mgrid[0:H * S, 0:W * S][0] / S
        press *= 1 - 0.55 * np.exp(-((y - 155) / 13) ** 2)
    wide = blur(shape, 6.5)
    rim = np.clip(wide * 1.7 - a * 1.7, 0, 1)
    # Pushed back at the toe-off: a little heap behind the ball.
    return finish(press, rim)


def crawl():
    im, d = new()
    pts = []
    d.rounded_rectangle((22 * S, -20 * S, 106 * S, 276 * S), radius=8 * S, fill=255)
    a = blur(im, 9)
    x = np.mgrid[0:H * S, 0:W * S][1] / S
    furrows = noise(26, 3)
    press = a * (0.45 + 0.55 * furrows)
    rim = np.clip(blur(im, 14) * 1.5 - a * 1.5, 0, 1)
    return finish(press, rim, 0.6, 0.4)


def tyre():
    im, d = new()
    d.rectangle((22 * S, -8 * S, 106 * S, 264 * S), fill=255)
    a = blur(im, 1.8)
    lug, l = new()
    for y in range(-32, 288, 32):
        for x0, x1, dy in ((26, 46, 9), (50, 63, -6), (66, 79, 6), (83, 102, -9)):
            l.polygon([(x0 * S, (y + 4) * S), (x1 * S, (y + 4 + dy) * S), (x1 * S, (y + 22 + dy) * S), (x0 * S, (y + 22) * S)], fill=255)
    lugs = blur(lug, 1.2)
    press = a * (0.4 + 0.6 * lugs)
    rim = np.clip(blur(im, 6) * 1.6 - a * 1.6, 0, 1)
    return finish(press, rim, 0.75, 0.45)


OUT.parent.mkdir(parents=True, exist_ok=True)
strip = np.concatenate([boot(), boot(True), crawl(), tyre()], 1)
Image.fromarray((strip * 255).astype(np.uint8)).resize((W * 4, H), Image.LANCZOS).save(OUT)
