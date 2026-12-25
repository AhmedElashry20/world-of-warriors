"""What people put on a street corner's bare wall, drawn here from nothing: four painted murals, six paper
posters for things that never were, four panels of glazed tiles, an open window with its leaves folded back, an
electricity meter, a rug hung out. They fill the lower half of the fronts' sheet (make_fronts.py makes the
upper), so they cost no draw call of their own.

    python3 tools/assets/blender/own/make_walls.py [--look out.png]

assets/models/own/fronts/fronts_2k.png and _1k.png, 2048 x 4096 and half."""
import math
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "own", "fronts")
FONT = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-%s.ttf")
K = 3   # drawn three times as large, for smooth edges
# name: (x, y, w, h) in the lower half
T = {"mural_%d" % i: (8 + (i % 2) * 1020, 8 + (i // 2) * 616, 1004, 600) for i in range(4)}
T.update({"poster_%d" % i: (8 + i * 340, 1240, 324, 460) for i in range(6)})
T.update({"tiles_%d" % i: (8 + i * 332, 1716, 316, 316) for i in range(4)})
T.update({"window": (1340, 1716, 380, 316), "meter": (1736, 1716, 140, 316), "rug": (1892, 1716, 148, 316)})
rng = np.random.default_rng(11)


class Art:
    """A picture w x h with its origin at the top left, drawn K times as large."""

    def __init__(self, w, h, back=None):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w * K, h * K), (0, 0, 0, 0) if back is None else tuple(back) + (255,))
        self.d = ImageDraw.Draw(self.im)

    def p(self, pts):
        return [(x * K, y * K) for x, y in pts]

    def poly(self, pts, c):
        self.d.polygon(self.p(pts), fill=c)

    def line(self, pts, c, w):
        self.d.line(self.p(pts), fill=c, width=max(1, int(w * K)), joint="curve")
        for x, y in (pts[0], pts[-1]):
            self.disc(x, y, w / 2, c)

    def disc(self, x, y, r, c, ry=None):
        ry = r if ry is None else ry
        self.d.ellipse([(x - r) * K, (y - ry) * K, (x + r) * K, (y + ry) * K], fill=c)

    def ring(self, x, y, r, c, w):
        self.d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], outline=c, width=int(w * K))

    def rect(self, x0, y0, x1, y1, c, r=0):
        self.d.rounded_rectangle([x0 * K, y0 * K, x1 * K, y1 * K], r * K, fill=c)

    def word(self, x, y, s, size, c, bold="Bold", anchor="mm"):
        f = ImageFont.truetype(FONT % bold, int(size * K))
        self.d.text((x * K, y * K), s, font=f, fill=c, anchor=anchor, direction="rtl", language="ar")

    def done(self):
        return self.im.resize((self.w, self.h), Image.LANCZOS)


def curve(pts, n=16):
    """A smooth line through `pts` (Catmull-Rom)."""
    p = [np.array(q, float) for q in [pts[0]] + list(pts) + [pts[-1]]]
    out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(tuple(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3)))
    return out + [tuple(p[-2])]


def noise(w, h, cells, seed):
    r = np.random.default_rng(seed)
    a = np.zeros((h, w), np.float32)
    k, s = 1.0, 0.0
    for o in range(4):
        n = max(2, cells * 2 ** o)
        g = r.random((max(2, n * h // w + 2), n + 2)).astype(np.float32)
        a += k * np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC))
        s += k
        k *= 0.5
    return a / s


def worn(im, seed, lost=0.0, dirt=0.22, edge=26):
    """The paint gone dull and dusty, off here and there and ragged at its edges."""
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    n, m = noise(w, h, 5, seed), noise(w, h, 60, seed + 1)
    y = np.linspace(0, 1, h)[:, None]
    k = 1.0 - dirt * (0.55 * n + 0.45 * m) - 0.12 * y ** 3
    a[..., :3] = a[..., :3] * k[..., None] + np.array([150, 128, 98]) * (0.10 + 0.10 * y ** 2)[..., None] * (n[..., None])
    if lost > 0:
        d = np.minimum(np.minimum(np.arange(w)[None, :], w - 1 - np.arange(w)[None, :]), np.minimum(np.arange(h)[:, None], h - 1 - np.arange(h)[:, None]))
        gone = (0.62 * n + 0.38 * m) > (1.0 - lost) - 0.55 * np.clip(1.0 - d / edge, 0, 1) * (0.4 + m)
        a[..., 3] = np.where(gone | (d < 2), 0, a[..., 3])
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")


def sadu(a, y, h, cols=((178, 36, 36), (24, 22, 24), (238, 226, 204))):
    """A woven band across the picture, as the tents' sides have."""
    red, dark, pale = cols
    a.rect(0, y, a.w, y + h, red)
    a.rect(0, y, a.w, y + h * 0.10, dark)
    a.rect(0, y + h * 0.90, a.w, y + h, dark)
    n = round(a.w / (h * 0.9))
    s = a.w / n
    for i in range(n):
        x = i * s
        a.poly([(x, y + h * 0.82), (x + s / 2, y + h * 0.18), (x + s, y + h * 0.82)], dark)
        a.poly([(x + s * 0.2, y + h * 0.82), (x + s / 2, y + h * 0.40), (x + s * 0.8, y + h * 0.82)], pale)
        a.poly([(x + s * 0.36, y + h * 0.82), (x + s / 2, y + h * 0.60), (x + s * 0.64, y + h * 0.82)], red)


def palm(a, x, y, h, c, lean=0.0, fr=None):
    top = (x + lean * h, y - h)
    a.poly([(x - h * 0.045, y), (x + h * 0.045, y), (top[0] + h * 0.025, top[1]), (top[0] - h * 0.025, top[1])], c)
    for k in range(13):
        g = math.pi * (-0.10 + 1.20 * k / 12)
        r = h * (0.50 + 0.05 * (k % 2))
        e = (top[0] + math.cos(g) * r, top[1] - math.sin(g) * r * 0.62 + r * 0.30 * abs(math.cos(g)))
        m = (top[0] + math.cos(g) * r * 0.55, top[1] - math.sin(g) * r * 0.62 - r * 0.10)
        spine = curve([top, m, e], 10)
        n = len(spine)
        up, dn = [], []
        for i, q in enumerate(spine):
            w = h * 0.030 * math.sin(math.pi * min(1, (i + 0.6) / n)) ** 0.7
            up.append((q[0], q[1] - w))
            dn.append((q[0], q[1] + w * 1.5))
        a.poly(up + dn[::-1], fr or c)


def star(a, x, y, r, n, c, inner=0.5, turn=0.0):
    a.poly([(x + math.cos(turn + math.pi * k / n) * (r if k % 2 == 0 else r * inner), y + math.sin(turn + math.pi * k / n) * (r if k % 2 == 0 else r * inner)) for k in range(2 * n)], c)


def mural_0():
    # A falcon over the dunes at sundown, a woven band above and below.
    a = Art(1004, 600, (240, 168, 84))
    for i, c in enumerate([(98, 52, 88), (150, 66, 88), (200, 88, 76), (228, 122, 72), (242, 160, 84), (248, 196, 118)]):
        a.rect(0, 60 + i * 58, 1004, 600, c)
    a.disc(700, 330, 128, (252, 222, 150))
    a.disc(700, 330, 104, (254, 238, 190))
    for c, pts in [((178, 92, 62), [(0, 400), (160, 350), (330, 396), (520, 352), (740, 402), (900, 356), (1004, 380)]),
                   ((146, 70, 52), [(0, 440), (200, 470), (420, 402), (640, 462), (820, 420), (1004, 452)]),
                   ((104, 48, 44), [(0, 520), (180, 476), (380, 520), (600, 482), (800, 530), (1004, 486)])]:
        a.poly(curve(pts) + [(1004, 600), (0, 600)], c)
    palm(a, 868, 470, 190, (62, 30, 36), 0.06)
    palm(a, 938, 486, 138, (62, 30, 36), -0.08)
    # The falcon, wings up: feathers from the leading edge.
    dark, mid, pale = (58, 40, 40), (122, 84, 62), (240, 222, 190)
    for s, tip in ((-1, (88, 96)), (1, (560, 104))):
        sh = (322 + 26 * s, 300)
        lead = curve([sh, (322 + s * 104, 206), (322 + s * 176, 138), tip], 12)
        for k in range(9):
            t = k / 8
            i = int(t * (len(lead) - 1))
            q = lead[i]
            ln = 190 * (1 - 0.35 * t) * (0.62 + 0.5 * t)
            g = math.radians(78 - 58 * t) if s < 0 else math.radians(102 + 58 * t)
            e = (q[0] - math.cos(g) * ln * 0.55 * (1 if s > 0 else 1), q[1] + math.sin(g) * ln)
            w = 26
            a.poly(curve([(q[0] - w * 0.6, q[1]), (e[0] - w * 0.55, e[1] - 40), e, (e[0] + w * 0.65, e[1] - 34), (q[0] + w * 0.8, q[1])], 8), dark if k % 2 else mid)
        inner = [(x, y + 58 * (1 - i / len(lead)) + 12) for i, (x, y) in enumerate(lead)]
        a.poly(lead + inner[::-1], dark)
        for k in range(3, len(lead) - 4, 4):
            a.line([(lead[k][0], lead[k][1] + 14), (inner[k][0], inner[k][1] - 4)], pale, 3)
    a.poly(curve([(286, 304), (292, 380), (322, 446), (352, 380), (358, 304), (322, 262)], 10), pale)
    for r in range(5):
        for k in range(3 - r % 2):
            x = 322 + (k - (2 - r % 2) / 2) * 20
            a.poly([(x - 6, 318 + r * 22), (x + 6, 318 + r * 22), (x, 332 + r * 22)], mid)
    for k in range(-2, 3):
        a.poly([(322 + k * 8 - 8, 424), (322 + k * 8 + 8, 424), (322 + k * 22 + 9, 512 - abs(k) * 8), (322 + k * 22 - 9, 512 - abs(k) * 8)], dark if k % 2 else mid)
    a.disc(322, 262, 34, dark)
    a.poly([(300, 268), (344, 268), (338, 296), (306, 296)], pale)
    a.poly(curve([(340, 248), (368, 258), (366, 282), (348, 272)], 8), (236, 178, 60))
    a.disc(334, 256, 7, (250, 206, 72))
    a.disc(335, 256, 3.5, (20, 16, 20))
    sadu(a, 0, 58)
    sadu(a, 542, 58)
    return a.done()


def mural_1():
    # The coffee pot and its cups before a great twelve-pointed star.
    a = Art(1004, 600, (18, 84, 92))
    cx, cy = 502, 300
    for r, n, c, i in [(470, 24, (24, 104, 110), 0.82), (400, 12, (226, 170, 74), 0.70), (376, 12, (18, 84, 92), 0.70), (318, 12, (196, 74, 52), 0.62), (296, 12, (244, 226, 190), 0.62), (270, 12, (18, 84, 92), 0.62)]:
        star(a, cx, cy, r, n, c, i, 0.0)
    for k in range(12):
        g = math.pi * (k + 0.5) / 6
        for x in (cx + math.cos(g) * 430, ):
            star(a, x, cy + math.sin(g) * 430, 34, 8, (244, 226, 190), 0.6)
    for x in (92, 912):
        for y in (90, 300, 510):
            star(a, x, y, 64, 8, (226, 170, 74), 0.62)
            star(a, x, y, 46, 8, (196, 74, 52), 0.62)
            star(a, x, y, 24, 8, (244, 226, 190), 0.62)
    br, hi, lo = (222, 164, 62), (250, 216, 130), (150, 96, 30)
    # Its spout, body, neck, lid and handle.
    a.poly(curve([(430, 292), (352, 252), (296, 176), (270, 150), (262, 176), (300, 262), (372, 356), (430, 372)], 10), br)
    a.line(curve([(566, 232), (654, 214), (676, 296), (640, 392), (570, 420)], 14), lo, 24)
    a.line(curve([(566, 232), (654, 214), (676, 296), (640, 392), (570, 420)], 14), br, 14)
    a.poly(curve([(470, 206), (452, 270), (412, 380), (404, 470), (440, 516), (572, 516), (606, 470), (600, 380), (560, 270), (542, 206)], 12), br)
    a.poly(curve([(478, 214), (462, 280), (430, 384), (424, 462), (452, 500), (462, 480), (448, 420), (474, 300), (490, 220)], 12), hi)
    a.poly(curve([(552, 270), (590, 380), (596, 466), (566, 510), (548, 512), (572, 460), (566, 380), (540, 280)], 12), lo)
    a.poly(curve([(452, 206), (468, 150), (506, 104), (544, 150), (560, 206)], 12), br)
    a.poly(curve([(470, 198), (482, 152), (504, 118), (498, 160), (490, 200)], 10), hi)
    a.rect(446, 198, 566, 214, lo, 6)
    a.line([(506, 104), (506, 66)], br, 8)
    a.disc(506, 60, 12, hi)
    for y, w in ((300, 100), (404, 178)):
        a.rect(506 - w / 2, y, 506 + w / 2, y + 9, lo, 4)
    for k in range(7):
        star(a, 506 + (k - 3) * 23, 358, 9, 4, lo, 0.4)
    a.rect(424, 512, 588, 528, lo, 7)
    for x, f in ((228, 1), (768, -1), (846, -1)):
        a.poly([(x - 34, 440), (x + 34, 440), (x + 21, 508), (x - 21, 508)], (246, 236, 214))
        a.disc(x, 440, 34, (60, 32, 20), 9)
        a.rect(x - 32, 456, x + 32, 466, (196, 74, 52))
        for k in range(5):
            a.disc(x + (k - 2) * 11, 480, 3.2, (24, 104, 110))
        for q in (-8, 10):
            a.line(curve([(x + q, 424), (x + q + 10 * f, 398), (x + q - 8 * f, 372), (x + q + 6 * f, 344)], 10), (244, 236, 220), 5)
    a.rect(0, 0, 1004, 16, (226, 170, 74))
    a.rect(0, 584, 1004, 600, (226, 170, 74))
    return a.done()


def mural_2():
    # A hill of houses by night, their windows lit, a big moon.
    a = Art(1004, 600, (28, 44, 92))
    for i in range(6):
        a.disc(724, 150, 330 - i * 44, (28 + i * 9, 44 + i * 12, 92 + i * 13))
    a.disc(724, 150, 86, (252, 236, 190))
    a.disc(700, 134, 16, (240, 218, 164))
    a.disc(752, 176, 11, (240, 218, 164))
    r = np.random.default_rng(5)
    for _ in range(46):
        x, y = r.integers(10, 990), r.integers(10, 230)
        if math.hypot(x - 724, y - 150) > 120:
            star(a, x, y, r.integers(4, 11), 4, (250, 238, 200), 0.32)
    cols = [(226, 118, 78), (240, 186, 96), (72, 140, 150), (236, 212, 170), (190, 82, 84), (108, 160, 130), (150, 110, 160), (232, 148, 124)]
    for row in range(4):
        y0 = 262 + row * 86
        x = -30 - row * 22
        k = row * 3
        while x < 1004:
            w = int(r.integers(78, 142))
            mid = x + w / 2
            top = y0 + abs(mid - 430) * 0.12 - int(r.integers(0, 46))
            c = cols[(k * 5 + row) % 8]
            sh = tuple(int(v * 0.72) for v in c)
            a.rect(x, top, x + w, 600, c)
            a.rect(x + w - 14, top, x + w, 600, sh)
            kind = int(r.integers(0, 4))
            if kind == 0:
                a.d.pieslice([(x + 12) * K, (top - w * 0.36) * K, (x + w - 12) * K, (top + w * 0.36) * K], 180, 360, fill=cols[(k + 3) % 8])
                a.line([(mid, top - w * 0.36), (mid, top - w * 0.36 - 18)], (252, 236, 190), 3)
            elif kind == 1:
                a.poly([(x - 6, top), (x + w + 6, top), (mid, top - 34)], (176, 72, 52))
            elif kind == 2:
                for q in range(int(w // 18)):
                    a.rect(x + 3 + q * 18, top - 9, x + 13 + q * 18, top + 1, c)
            else:
                a.line([(x + 12, top), (x + 12, top - 30), (x + w - 12, top - 30), (x + w - 12, top)], sh, 3)
                for q in range(3):
                    a.rect(x + 18 + q * (w - 36) / 3, top - 28, x + 34 + q * (w - 36) / 3, top - 10, cols[(k + q * 2 + 1) % 8])
            n = max(1, w // 46)
            for q in range(n):
                wx = x + w * (q + 0.5) / n - 4
                lit = r.random() < 0.6
                g = (254, 218, 120) if lit else (30, 44, 84)
                a.rect(wx - 10, top + 28, wx + 10, top + 58, g)
                a.disc(wx, top + 28, 10, g)
                a.line([(wx, top + 18), (wx, top + 58)], sh, 2)
                a.rect(wx - 14, top + 58, wx + 14, top + 62, sh)
            x += w
            k += 1
    for x, h in ((66, 214), (120, 168), (946, 226)):
        a.poly(curve([(x - 20, 600), (x - 24, 600 - h * 0.45), (x, 600 - h), (x + 24, 600 - h * 0.45), (x + 20, 600)], 10), (24, 70, 62))
    a.rect(0, 0, 1004, 14, (240, 186, 96))
    a.rect(0, 586, 1004, 600, (240, 186, 96))
    return a.done()


def mural_3():
    # Sailing boats on a river of waves, palms on its bank, the sun with its rays.
    a = Art(1004, 600, (246, 206, 122))
    for k in range(32):
        g = math.pi * k / 16
        if k % 2 == 0:
            a.poly([(300, 236), (300 + math.cos(g) * 900, 236 + math.sin(g) * 900), (300 + math.cos(g + math.pi / 16) * 900, 236 + math.sin(g + math.pi / 16) * 900)], (250, 222, 154))
    a.disc(300, 236, 104, (226, 98, 54))
    a.disc(300, 236, 84, (240, 134, 62))
    a.poly(curve([(0, 330), (170, 306), (360, 336), (560, 300), (780, 330), (1004, 300)]) + [(1004, 420), (0, 420)], (118, 142, 74))
    for x, h, l in ((60, 190, 0.05), (128, 150, -0.06), (600, 140, 0.05), (890, 210, 0.04), (956, 160, -0.05)):
        palm(a, x, 344, h, (92, 58, 40), l, (46, 102, 66))
    for i, c in enumerate([(26, 118, 140), (20, 96, 126), (40, 144, 156), (16, 80, 112), (30, 122, 144), (14, 66, 98)]):
        y = 344 + i * 42
        top = []
        for k in range(0, 1005, 8):
            top.append((k, y + 9 * math.sin(k / 34 + i * 1.7)))
        a.poly(top + [(1004, 600), (0, 600)], c)
        a.line([(x, y + 7) for x, y in top], (226, 240, 232), 2.5)
        if i in (1, 3):
            for (bx, s, sail) in (((420, 1.0, (250, 246, 232)), (780, 0.8, (226, 98, 54))) if i == 1 else ((640, 1.45, (252, 248, 236)), (188, 1.2, (240, 186, 96)))):
                by = y + 26
                a.poly(curve([(bx - 96 * s, by - 20 * s), (bx - 60 * s, by + 14 * s), (bx + 60 * s, by + 14 * s), (bx + 104 * s, by - 26 * s), (bx, by - 10 * s)], 10), (110, 52, 38))
                a.line([(bx - 84 * s, by - 13 * s), (bx + 90 * s, by - 17 * s)], (244, 214, 140), 4 * s)
                a.line([(bx - 6 * s, by - 8 * s), (bx - 6 * s, by - 150 * s)], (84, 44, 34), 5 * s)
                a.poly(curve([(bx - 84 * s, by - 62 * s), (bx + 60 * s, by - 214 * s), (bx + 74 * s, by - 120 * s), (bx + 46 * s, by - 34 * s), (bx - 30 * s, by - 40 * s)], 8), sail)
                a.line([(bx - 88 * s, by - 58 * s), (bx + 64 * s, by - 218 * s)], (84, 44, 34), 4 * s)
                for q in (0.35, 0.62):
                    a.line([(bx - 84 * s + 146 * s * q, by - 62 * s - 150 * s * q), (bx - 26 * s + 80 * s * q, by - 38 * s)], tuple(int(v * 0.86) for v in sail), 2.5 * s)
    for i in range(26):
        x = i * 40
        for y, s in ((0, 1), (600, -1)):
            a.poly([(x, y), (x + 40, y), (x + 20, y + 34 * s)], (190, 62, 46) if i % 2 else (22, 92, 116))
    return a.done()


POSTERS = [("سباق الهجن", "الجمعة بعد العصر", (196, 92, 40), "camel"), ("معرض الكتاب", "القراءة حياة", (24, 92, 104), "book"), ("دوري الحي", "المباراة النهائية", (30, 118, 66), "ball"),
    ("ليلة طرب", "عود وقانون", (108, 34, 70), "oud"), ("موسم التمور", "من النخلة إلى بيتك", (150, 98, 30), "palm"), ("سوق الجمعة", "كل شيء تحت الشمس", (206, 58, 48), "sun")]


def poster(i):
    title, line, c, what = POSTERS[i]
    pale, dark = (246, 236, 212), tuple(int(v * 0.42) for v in c)
    a = Art(324, 460, pale)
    a.rect(12, 12, 312, 448, c)
    a.rect(20, 20, 304, 440, pale)
    a.rect(26, 26, 298, 306, c)
    for k in range(14):
        g = math.pi * k / 7
        a.poly([(162, 180), (162 + math.cos(g) * 122, 180 + math.sin(g) * 122), (162 + math.cos(g + 0.224) * 122, 180 + math.sin(g + 0.224) * 122)], tuple(min(255, int(v * 1.22 + 12)) for v in c))
    if what == "camel":
        a.disc(214, 110, 40, (250, 214, 120))
        a.poly(curve([(70, 250), (76, 200), (100, 176), (128, 178), (150, 128), (178, 176), (204, 184), (226, 170), (232, 128), (252, 112), (272, 122), (270, 136), (250, 138), (246, 190), (214, 222), (208, 214), (110, 214), (92, 222)], 8), dark)
        for x, k in ((96, -16), (122, 10), (190, -8), (212, 18)):
            a.line([(x, 206), (x + k * 0.6, 248), (x + k, 290)], dark, 10)
        a.rect(122, 158, 178, 190, (222, 60, 46), 5)
        for k in range(5):
            a.poly([(124 + k * 11, 186), (129.5 + k * 11, 168), (135 + k * 11, 186)], (246, 220, 170))
    elif what == "book":
        for s in (-1, 1):
            a.poly(curve([(162, 152), (162 + s * 60, 130), (162 + s * 116, 146)], 8) + [(162 + s * 116, 262)] + curve([(162 + s * 116, 262), (162 + s * 60, 246), (162, 270)], 8), pale)
            for q in range(5):
                a.line([(162 + s * 18, 168 + q * 18), (162 + s * 100, 160 + q * 18)], dark, 4)
        a.line([(162, 152), (162, 270)], dark, 5)
        for k in range(5):
            star(a, 84 + k * 39, 78 + (k % 2) * 24, 12, 8, (250, 214, 120), 0.5)
    elif what == "ball":
        a.disc(162, 170, 92, pale)
        star_pts = [(162 + math.sin(math.tau * k / 5) * 36, 170 - math.cos(math.tau * k / 5) * 36) for k in range(5)]
        a.poly(star_pts, dark)
        for k, q in enumerate(star_pts):
            g = math.tau * k / 5
            e = (162 + math.sin(g) * 70, 170 - math.cos(g) * 70)
            a.line([q, e], dark, 5)
            a.poly([(162 + math.sin(g + v) * r, 170 - math.cos(g + v) * r) for v, r in ((-0.26, 78), (0, 66), (0.26, 78), (0.22, 91), (-0.22, 91))], dark)
        a.rect(26, 284, 298, 306, dark)
    elif what == "oud":
        a.disc(142, 208, 66, (206, 140, 66))
        a.poly([(86, 174), (198, 174), (170, 128), (118, 128)], (206, 140, 66))
        a.disc(142, 208, 24, dark)
        star(a, 142, 208, 22, 8, (250, 214, 120), 0.5)
        a.poly([(130, 134), (154, 134), (150, 60), (134, 60)], dark)
        a.poly([(132, 62), (152, 62), (204, 40), (196, 28)], dark)
        a.rect(112, 250, 172, 258, dark)
        for k in range(4):
            a.line([(136 + k * 4, 64), (130 + k * 8, 252)], pale, 1.6)
        for x, y in ((232, 120), (256, 170), (226, 220)):
            a.disc(x, y, 9, pale, 7)
            a.line([(x + 8, y), (x + 8, y - 34)], pale, 4)
    elif what == "palm":
        palm(a, 162, 300, 176, dark, 0.02, (36, 88, 52))
        for x in (138, 186):
            for k in range(9):
                a.disc(x + (k % 3 - 1) * 9, 150 + (k // 3) * 13, 7, (190, 70, 30), 9)
    else:
        a.disc(162, 170, 62, (252, 206, 92))
        for k in range(12):
            g = math.tau * k / 12
            a.poly([(162 + math.cos(g - 0.12) * 72, 170 + math.sin(g - 0.12) * 72), (162 + math.cos(g + 0.12) * 72, 170 + math.sin(g + 0.12) * 72), (162 + math.cos(g) * 108, 170 + math.sin(g) * 108)], (252, 206, 92))
        for k in range(6):
            a.poly([(26 + k * 45.3, 252), (71.3 + k * 45.3, 252), (71.3 + k * 45.3, 288), (26 + k * 45.3, 288)], pale if k % 2 else dark)
            a.disc(48.6 + k * 45.3, 288, 22.6, pale if k % 2 else dark, 14)
    a.word(162, 346, title, 48, dark)
    a.word(162, 402, line, 25, c, "Medium" if os.path.exists(FONT % "Medium") else "Regular")
    im = worn(a.done(), 60 + i, 0.0, 0.18)
    # (Torn at a corner, creased where it was folded.)
    b = np.asarray(im).copy()
    n = noise(324, 460, 7, 80 + i)
    yy, xx = np.mgrid[0:460, 0:324]
    cx, cy = [(0, 0), (323, 459), (323, 0), (0, 459), (323, 459), (0, 0)][i]
    tear = np.abs(xx - cx) + np.abs(yy - cy) < 40 + 90 * n
    b[tear, 3] = 0
    for y in (153, 306):
        b[y:y + 2, :, :3] = (b[y:y + 2, :, :3] * 0.86).astype(np.uint8)
    return Image.fromarray(b, "RGBA")


def tiles(i):
    """Eight-pointed stars and crosses in glaze, a border round them, joints between the tiles."""
    ground, one, two, line, rim = [((238, 232, 214), (24, 92, 148), (46, 150, 160), (20, 40, 72), (24, 92, 148)),
        ((232, 224, 200), (30, 112, 80), (196, 140, 50), (30, 44, 40), (30, 112, 80)), ((236, 226, 204), (176, 66, 44), (30, 96, 120), (54, 32, 30), (30, 96, 120)),
        ((222, 236, 232), (18, 128, 142), (232, 186, 80), (12, 62, 78), (18, 128, 142))][i]
    a = Art(316, 316, ground)
    s = (316 - 52) / 4
    for r in range(5):
        for c in range(5):
            x, y = 26 + c * s, 26 + r * s
            star(a, x, y, s * 0.545, 8, line, 0.765, math.pi / 8 * 0)
            star(a, x, y, s * 0.50, 8, one if (r + c) % 2 == 0 else two, 0.765)
            star(a, x, y, s * 0.32, 8, ground, 0.62)
            star(a, x, y, s * 0.20, 8, two if (r + c) % 2 == 0 else one, 0.5)
    for r in range(4):
        for c in range(4):
            x, y = 26 + (c + 0.5) * s, 26 + (r + 0.5) * s
            star(a, x, y, s * 0.23, 4, line, 0.45, 0)
            star(a, x, y, s * 0.17, 4, two if (r + c) % 2 else one, 0.45, 0)
    for x0, y0, x1, y1 in ((0, 0, 316, 26), (0, 290, 316, 316), (0, 0, 26, 316), (290, 0, 316, 316)):
        a.rect(x0, y0, x1, y1, rim)
    for k in range(12):
        t = 26 + (k + 0.5) * 22
        for x, y in ((t, 13), (t, 303), (13, t), (303, t)):
            star(a, x, y, 9, 4, ground, 0.5)
    for k in range(5):
        a.line([(k * 79, 0), (k * 79, 316)], tuple(int(v * 0.72) for v in ground), 1.2)
        a.line([(0, k * 79), (316, k * 79)], tuple(int(v * 0.72) for v in ground), 1.2)
    return worn(a.done(), 30 + i, 0.0, 0.16)


def window():
    """A real window's surround: its frame and two louvred leaves folded back on the wall, clear in the middle (it
    can be seen and shot through). The hole is the middle half of it across, all but the sill's height."""
    a = Art(380, 316)
    wood, lo, hi = (118, 78, 48), (78, 50, 32), (150, 104, 66)
    green, gl, gd = (86, 126, 104), (112, 152, 126), (52, 82, 68)
    for x0 in (2, 292):
        a.rect(x0, 8, x0 + 86, 300, gd)
        a.rect(x0 + 3, 10, x0 + 83, 297, green)
        for y0, y1 in ((22, 146), (160, 286)):
            a.rect(x0 + 13, y0, x0 + 73, y1, gd)
            for k in range(int((y1 - y0) // 11)):
                a.rect(x0 + 14, y0 + 2 + k * 11, x0 + 72, y0 + 9 + k * 11, gl)
        for y in (40, 262):
            a.rect((x0 + 80) if x0 < 100 else x0 - 4, y, (x0 + 92) if x0 < 100 else x0 + 8, y + 9, (40, 38, 38))
    for x0, y0, x1, y1 in ((88, 0, 292, 13), (88, 0, 102, 304), (278, 0, 292, 304)):
        a.rect(x0, y0, x1, y1, wood)
        a.rect(x0, y0, x1, y0 + 3, hi)
    a.rect(100, 13, 104, 296, lo)
    a.rect(276, 13, 280, 296, lo)
    a.rect(80, 294, 300, 316, (168, 156, 136))
    a.rect(80, 310, 300, 316, (116, 104, 88))
    return a.done()


def meter():
    """A grey meter box, its dial, the pipe its wires come down in."""
    a = Art(140, 316)
    a.rect(62, 0, 78, 316, (120, 118, 112))
    a.rect(64, 0, 68, 316, (158, 156, 150))
    for y in (24, 292):
        a.rect(54, y, 86, y + 8, (84, 82, 80))
    a.rect(10, 96, 130, 256, (96, 98, 96), 6)
    a.rect(14, 99, 126, 252, (166, 170, 166), 5)
    a.rect(30, 116, 110, 176, (40, 46, 48), 6)
    a.rect(35, 121, 105, 171, (206, 214, 206), 4)
    a.disc(70, 154, 13, (232, 232, 224))
    a.line([(70, 154), (78, 146)], (180, 40, 30), 2.5)
    a.rect(44, 126, 96, 138, (24, 26, 28))
    for k in range(5):
        a.rect(46 + k * 10, 128, 53 + k * 10, 136, (230, 230, 222))
    a.poly([(70, 192), (92, 230), (48, 230)], (238, 194, 40))
    a.poly([(72, 202), (62, 217), (69, 217), (66, 227), (78, 212), (71, 212)], (30, 28, 26))
    a.disc(118, 176, 4, (70, 70, 70))
    im = np.asarray(worn(a.done(), 91, 0.0, 0.25)).copy()
    im[..., 3] = np.asarray(a.done())[..., 3]
    return Image.fromarray(im, "RGBA")


def rug():
    a = Art(148, 316)
    red, dark, pale, gold = (160, 38, 36), (34, 28, 48), (236, 220, 188), (214, 150, 58)
    for k in range(18):
        a.line([(10 + k * 7.5, 292), (10 + k * 7.5, 312)], pale, 2.6)
    a.rect(4, 4, 144, 296, dark)
    a.rect(10, 10, 138, 290, gold)
    a.rect(14, 14, 134, 286, red)
    for k in range(14):
        for x in (22, 126):
            star(a, x, 26 + k * 19, 7, 4, pale if k % 2 else gold, 0.5)
    a.rect(34, 26, 114, 274, dark)
    a.rect(38, 30, 110, 270, red)
    for y, c in ((86, gold), (150, pale), (214, gold)):
        a.poly([(74, y - 48), (108, y), (74, y + 48), (40, y)], dark)
        a.poly([(74, y - 36), (99, y), (74, y + 36), (49, y)], c)
        a.poly([(74, y - 22), (90, y), (74, y + 22), (58, y)], red)
        star(a, 74, y, 10, 8, dark, 0.5)
    im = np.asarray(worn(a.done(), 95, 0.0, 0.22)).copy()
    im[..., 3] = np.asarray(a.done())[..., 3]
    return Image.fromarray(im, "RGBA")


def bleed(im, solid):
    """8 px of its edge carried out all round, its colour run into the clear parts."""
    a = np.pad(np.asarray(im.convert("RGBA")).astype(np.float32), ((8, 8), (8, 8), (0, 0)), "edge")
    al = np.ones_like(a[..., 3:]) if solid else a[..., 3:] / 255
    cur, ca = a[..., :3] * al, al.copy()
    for rad in (2, 6, 20, 80):
        f = np.asarray(Image.fromarray(np.concatenate([cur, ca * 255], -1).clip(0, 255).astype(np.uint8), "RGBA").filter(ImageFilter.BoxBlur(rad))).astype(np.float32)
        m = (ca < 0.99) & (f[..., 3:] / 255 > 0.012)
        cur = np.where(m, cur + f[..., :3] / np.maximum(f[..., 3:] / 255, 0.012) * (1 - ca), cur)
        ca = np.where(m, 1.0, ca)
    return Image.fromarray(np.concatenate([cur, al * 255], -1).clip(0, 255).astype(np.uint8), "RGBA")


def main():
    made = {"mural_0": worn(mural_0(), 1, 0.20), "mural_1": worn(mural_1(), 3, 0.18), "mural_2": worn(mural_2(), 5, 0.20), "mural_3": worn(mural_3(), 7, 0.18),
        "window": window(), "meter": meter(), "rug": rug()}
    made.update({"poster_%d" % i: poster(i) for i in range(6)})
    made.update({"tiles_%d" % i: tiles(i) for i in range(4)})
    half = Image.new("RGBA", (2048, 2048))
    for n, (x, y, w, h) in T.items():
        assert made[n].size == (w, h), n
        half.paste(bleed(made[n], n.startswith("tiles")), (x - 8, y - 8))
    p = os.path.join(OUT, "fronts_2k.png")
    old = Image.open(p).convert("RGBA").crop((0, 0, 2048, 2048))
    im = Image.new("RGBA", (2048, 4096))
    im.paste(old, (0, 0))
    im.paste(half, (0, 2048))
    if "--look" in sys.argv:
        b = Image.new("RGB", half.size, (196, 170, 130))
        b.paste(half, (0, 0), half.split()[-1])
        b.save(sys.argv[sys.argv.index("--look") + 1])
        return
    im.save(p, optimize=True)
    im.resize((1024, 2048), Image.LANCZOS).save(p.replace("_2k", "_1k"), optimize=True)


if __name__ == "__main__":
    main()
