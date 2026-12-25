#!/usr/bin/env python3
"""The cities' neon (scenes/maps/neon.gd): eight words and eight drawings in glass tube, our own work.

One sheet, 1024 x 1024. Top half: words, 512 x 128 each, 2 across and 4 down (WORDS' order). Bottom
half: drawings, 256 x 256 each, 4 across and 2 down. Red: the tube itself; green: the light about it.
Needs Pillow with raqm (Arabic shaping); the font is the game's own IBM Plex Sans Arabic (OFL)."""
import math
import os
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets/textures/neon/neon_signs.png")
FONT = os.path.join(ROOT, "assets/fonts/IBMPlexSansArabic-Bold.ttf")
WORDS = ["مقهى", "عصير", "شاورما", "حلاق", "فندق", "مطعم", "حلويات", "هدايا"]
S = 4  # drawn four times as big


def word(text):
    w, h = 512 * S, 128 * S
    size = 92 * S
    while True:
        font = ImageFont.truetype(FONT, size, layout_engine=ImageFont.Layout.RAQM)
        box = font.getbbox(text, direction="rtl", language="ar")
        if box[2] - box[0] < w - 60 * S and box[3] - box[1] < h - 26 * S:
            break
        size -= 2 * S
    im = Image.new("L", (w, h), 0)
    at = ((w - box[2] - box[0]) / 2, (h - box[3] - box[1]) / 2)
    ImageDraw.Draw(im).text(at, text, 255, font=font, direction="rtl", language="ar")
    # The letters' outline as one bent tube.
    fat = im.filter(ImageFilter.GaussianBlur(2.4 * S)).point(lambda v: 255 if v > 60 else 0)
    thin = im.filter(ImageFilter.GaussianBlur(2.4 * S)).point(lambda v: 255 if v > 168 else 0)
    return ImageChops.subtract(fat, thin)


def draw(kind):
    n = 256 * S
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    t = 6 * S

    def line(points, closed=False):
        p = [(x * S, y * S) for x, y in points]
        if closed:
            p.append(p[0])
        d.line(p, 255, t, joint="curve")
        for x, y in p:
            d.ellipse((x - t / 2, y - t / 2, x + t / 2, y + t / 2), 255)

    def curve(f, a, b, steps=40):
        line([f(a + (b - a) * i / steps) for i in range(steps + 1)])

    if kind == "cup":
        line([(62, 118), (72, 196), (90, 212), (146, 212), (164, 196), (174, 118)], True)
        curve(lambda a: (174 + 26 * math.cos(a), 150 + 24 * math.sin(a)), -1.35, 1.5)
        line([(48, 226), (188, 226)])
        for x in (92, 118, 144):
            curve(lambda a, x=x: (x + 8 * math.sin(a * 6.3), 98 - 56 * a), 0, 1)
    elif kind == "palm":
        curve(lambda a: (118 + 18 * a * a, 224 - 118 * a), 0, 1)
        for ang, ln in ((-2.9, 74), (-2.35, 70), (-1.75, 58), (-1.2, 60), (-0.65, 70), (-0.1, 74)):
            curve(lambda a, g=ang, l=ln: (136 + math.cos(g) * l * a, 106 + math.sin(g) * l * a + 46 * a * a), 0, 1)
        line([(78, 226), (164, 226)])
    elif kind == "glass":
        line([(78, 92), (94, 220), (158, 220), (174, 92)], True)
        line([(84, 134), (168, 134)])
        line([(132, 134), (160, 44), (186, 38)])
        curve(lambda a: (78 + 22 * math.cos(a), 84 + 22 * math.sin(a)), 0, 6.3)
    elif kind == "star":
        for turn in (0, math.pi / 4):
            line([(128 + 84 * math.cos(turn + k * math.pi / 2 + math.pi / 4), 128 + 84 * math.sin(turn + k * math.pi / 2 + math.pi / 4)) for k in range(4)], True)
        curve(lambda a: (128 + 28 * math.cos(a), 128 + 28 * math.sin(a)), 0, 6.3)
    elif kind == "lantern":
        curve(lambda a: (128 + 14 * math.cos(a), 36 + 14 * math.sin(a)), 0, 6.3)
        line([(98, 84), (128, 52), (158, 84)], True)
        line([(98, 84), (78, 128), (98, 188), (158, 188), (178, 128), (158, 84)])
        line([(128, 84), (112, 128), (128, 188), (144, 128)], True)
        line([(98, 188), (86, 218), (170, 218), (158, 188)])
    elif kind == "fish":
        curve(lambda a: (40 + 134 * a, 128 - 48 * math.sin(a * math.pi)), 0, 1)
        curve(lambda a: (40 + 134 * a, 128 + 48 * math.sin(a * math.pi)), 0, 1)
        line([(174, 128), (222, 86), (208, 128), (222, 170)], True)
        curve(lambda a: (74 + 7 * math.cos(a), 118 + 7 * math.sin(a)), 0, 6.3, 12)
        curve(lambda a: (92 + 12 * math.cos(a), 128 + 34 * math.sin(a)), -1.1, 1.1)
    elif kind == "scissors":
        line([(88, 40), (150, 168)])
        line([(168, 40), (106, 168)])
        for x in (86, 170):
            curve(lambda a, x=x: (x + 24 * math.cos(a), 190 + 24 * math.sin(a)), 0, 6.3)
    elif kind == "moon":
        curve(lambda a: (112 + 80 * math.cos(a), 132 + 80 * math.sin(a)), 0.95, 5.33, 60)
        curve(lambda a: (146 + 66 * math.cos(a), 132 + 66 * math.sin(a)), 1.35, 4.93, 60)
        line([(190 + (26 if k % 2 == 0 else 11) * math.sin(k * math.pi / 5), 128 - (26 if k % 2 == 0 else 11) * math.cos(k * math.pi / 5)) for k in range(10)], True)
    return im


def main():
    tube = Image.new("L", (1024, 1024), 0)
    glow = Image.new("L", (1024, 1024), 0)

    def put(big, w, h, at):
        core = big.filter(ImageFilter.GaussianBlur(0.9 * S)).resize((w, h), Image.LANCZOS)
        soft = Image.new("L", (w, h), 0)
        for r, k in ((3.5, 0.75), (9.0, 0.95), (20.0, 1.0)):
            b = big.filter(ImageFilter.GaussianBlur(r * S)).resize((w, h), Image.LANCZOS)
            top = max(b.getextrema()[1], 1)
            soft = ImageChops.lighter(soft, b.point(lambda v, k=k, r=r: int(min(255, v / top * 255 * k * (0.9 if r < 5 else 0.55 if r < 12 else 0.3)))))
        # (Nothing reaches the cell's edge: no line of the neighbour's.)
        fade = Image.new("L", (w, h), 0)
        ImageDraw.Draw(fade).rectangle((9, 9, w - 10, h - 10), 255)
        fade = fade.filter(ImageFilter.GaussianBlur(4))
        tube.paste(ImageChops.multiply(core.point(lambda v: min(255, int(v * 1.25))), fade), at)
        glow.paste(ImageChops.multiply(soft, fade), at)

    for i, text in enumerate(WORDS):
        put(word(text), 512, 128, (i % 2 * 512, i // 2 * 128))
    for i, kind in enumerate(["cup", "palm", "glass", "star", "lantern", "fish", "scissors", "moon"]):
        put(draw(kind), 256, 256, (i % 4 * 256, 512 + i // 4 * 256))
    Image.merge("RGB", (tube, glow, Image.new("L", tube.size, 0))).save(OUT, optimize=True)


main()
