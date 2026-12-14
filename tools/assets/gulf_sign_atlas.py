#!/usr/bin/env python3
"""Bur Dubai's and Deira's shop signs, drawn here (the project's own, no real business or brand
names): the lit panel boxes over the souk shops, Arabic over English, a trade and a made-up name,
"TRADING L.L.C" and the like as the old town's signs read. Packed into one 1k picture,
assets/ui/street/gulf_sign_atlas.jpg, so a street's signs are one draw call (CityMap._atlas_signs).
Prints GulfStyle.SIGN_UV and SIGN_ASPECT.

    python3 tools/assets/gulf_sign_atlas.py
"""
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "ui", "street", "gulf_sign_atlas.jpg")
AR = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Bold.ttf")
AR_REG = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Regular.ttf")
EN = os.path.join(ROOT, "assets", "fonts", "DejaVuSans.ttf")
SIZE = 1024
COLS, ROWS = 3, 8
GAP = 4
CELL_W = (SIZE - GAP * (COLS + 1)) // COLS
CELL_H = (SIZE - GAP * (ROWS + 1)) // ROWS
SCALE = 2

# [Arabic, English or "", background, text colour, accent (a band or the English line's colour)]
WHITE = (238, 236, 228)
RED = (178, 30, 34)
BLUE = (22, 66, 140)
GREEN = (16, 110, 62)
YELLOW = (240, 196, 40)
BLACK = (28, 28, 30)
NAVY = (18, 36, 72)
MAROON = (110, 22, 30)
ORANGE = (222, 108, 24)
TEAL = (14, 112, 118)
SIGNS = [
    ["بقالة الريان", "AL RAYYAN GROCERY", WHITE, GREEN, RED],
    ["الخور للأقمشة", "AL KHOR TEXTILES L.L.C", BLUE, WHITE, YELLOW],
    ["خياط النجمة للرجال", "NAJMA GENTS TAILORING", WHITE, NAVY, RED],
    ["عطور الواحة", "AL WAHA PERFUMES", MAROON, (236, 206, 130), (236, 206, 130)],
    ["مجوهرات المحار", "AL MAHAR JEWELLERS", BLACK, (226, 186, 92), (226, 186, 92)],
    ["الصفاء للإلكترونيات", "AL SAFA ELECTRONICS TRADING", RED, WHITE, WHITE],
    ["جوالات الفجر", "AL FAJR MOBILE PHONES", YELLOW, BLACK, RED],
    ["مطعم البحر", "AL BAHAR RESTAURANT", WHITE, RED, GREEN],
    ["كافتيريا السوق القديم", "OLD SOUK CAFETERIA", GREEN, WHITE, YELLOW],
    ["الفلك للصرافة", "AL FALAK EXCHANGE", NAVY, WHITE, (90, 170, 230)],
    ["بهارات ومكسرات الأمانة", "AL AMANA SPICES & NUTS", ORANGE, WHITE, WHITE],
    ["النخيل للأحذية", "AL NAKHEEL SHOES TRADING", WHITE, BLUE, BLUE],
    ["ساعات السلام", "AL SALAM WATCHES", BLACK, WHITE, (200, 200, 205)],
    ["الديرة للحقائب والسفر", "DEIRA BAGS & LUGGAGE", TEAL, WHITE, YELLOW],
    ["حلويات الخليج", "GULF SWEETS", (246, 236, 214), MAROON, MAROON],
    ["صيدلية الشفاء", "AL SHIFA PHARMACY", WHITE, GREEN, GREEN],
    ["صالون الوسام للحلاقة", "AL WISAM GENTS SALOON", BLUE, WHITE, YELLOW],
    ["مغسلة الندى", "AL NADA LAUNDRY", (120, 190, 230), NAVY, NAVY],
    ["الخور للأدوات الصحية", "AL KHOR SANITARY WARE", WHITE, RED, BLUE],
    ["سفريات الريم", "AL REEM TRAVEL & TOURS", (30, 120, 180), WHITE, YELLOW],
    ["سجاد الشرق", "AL SHARQ CARPETS", MAROON, WHITE, (226, 186, 92)],
    ["تمور الواحة", "AL WAHA DATES", (92, 58, 30), (240, 214, 150), (240, 214, 150)],
    ["مخبز الفرح", "AL FARAH BAKERY", YELLOW, MAROON, MAROON],
    ["أقمشة وملابس جاهزة", "READY MADE GARMENTS", WHITE, BLACK, RED],
]


def fit(draw, text, path, size, width, direction=None):
    while size > 10:
        f = ImageFont.truetype(path, size, layout_engine=ImageFont.Layout.RAQM)
        w = draw.textlength(text, font=f, direction=direction)
        if w <= width:
            return f, w
        size -= 2
    return f, w


def sign(spec, seed):
    ar, en, bg, fg, accent = spec
    rnd = random.Random(seed)
    w, h = CELL_W * SCALE, CELL_H * SCALE
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    # The lit panel: a little brighter in its middle, its plastic face fading at the ends.
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse((-w * 0.2, -h * 0.6, w * 1.2, h * 1.6), fill=40)
    glow = glow.filter(ImageFilter.GaussianBlur(h * 0.4))
    im = Image.composite(Image.new("RGB", (w, h), tuple(min(255, c + 30) for c in bg)), im, glow)
    d = ImageDraw.Draw(im)
    frame = 7 * SCALE
    # A band of the accent colour along the foot on some.
    if rnd.random() < 0.5 and accent != fg:
        band = h // 9
        y0 = h - frame - band
        d.rectangle((frame, y0, w - frame, y0 + band), fill=accent)
    inner = w - frame * 2 - 24 * SCALE
    if en:
        fa, wa = fit(d, ar, AR, int(h * 0.42), inner, "rtl")
        d.text(((w - wa) / 2, h * 0.08), ar, font=fa, fill=fg, direction="rtl")
        fe, we = fit(d, en, EN, int(h * 0.17), inner)
        d.text(((w - we) / 2, h * 0.63), en, font=fe, fill=accent if accent != bg else fg)
    else:
        fa, wa = fit(d, ar, AR, int(h * 0.5), inner, "rtl")
        d.text(((w - wa) / 2, h * 0.16), ar, font=fa, fill=fg, direction="rtl")
    # The aluminium box round it, lit on its top edge.
    d.rectangle((0, 0, w - 1, h - 1), outline=(150, 152, 156), width=frame)
    d.line((0, frame // 2, w, frame // 2), fill=(205, 207, 210), width=2 * SCALE)
    d.line((0, h - frame // 2, w, h - frame // 2), fill=(96, 98, 102), width=2 * SCALE)
    im = im.resize((CELL_W, CELL_H), Image.LANCZOS)
    # Years of sun and dust: a soft dirty wash, darker at the foot, a few streaks down from the top.
    dirt = Image.new("L", (CELL_W, CELL_H), 0)
    dd = ImageDraw.Draw(dirt)
    for _ in range(rnd.randint(2, 6)):
        x = rnd.randint(0, CELL_W)
        dd.line((x, 0, x + rnd.randint(-4, 4), rnd.randint(CELL_H // 3, CELL_H)), fill=rnd.randint(30, 70), width=rnd.randint(1, 3))
    dirt = dirt.filter(ImageFilter.GaussianBlur(1.5))
    foot = Image.linear_gradient("L").resize((CELL_W, CELL_H)).point(lambda v: int(v * 0.22))
    dirt = Image.composite(Image.new("L", dirt.size, 255), dirt, foot.point(lambda v: v))
    dust = Image.new("RGB", im.size, (120, 104, 82))
    im = Image.composite(dust, im, dirt.point(lambda v: int(v * 0.35)))
    return im


def main():
    atlas = Image.new("RGB", (SIZE, SIZE), (60, 58, 54))
    rects = []
    for i, spec in enumerate(SIGNS):
        c, r = i % COLS, i // COLS
        x = GAP + c * (CELL_W + GAP)
        y = GAP + r * (CELL_H + GAP)
        atlas.paste(sign(spec, i * 7919 + 3), (x, y))
        rects.append((x / SIZE, y / SIZE, CELL_W / SIZE, CELL_H / SIZE))
    atlas.save(OUT, quality=90)
    print("const SIGN_UV := [")
    for r in rects:
        print("\tRect2(%.4f, %.4f, %.4f, %.4f)," % r)
    print("]")
    print("const SIGN_ASPECT := %.3f" % (CELL_W / CELL_H))


if __name__ == "__main__":
    main()
