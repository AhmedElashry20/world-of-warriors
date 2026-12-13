#!/usr/bin/env python3
"""Al-Rasheed Street's shop signs, cloth banners and street-name plates, the project's own, drawn
here in one 2k picture: assets/ui/street/baghdad_sign_atlas.png, for scenes/maps/styles/baghdadi.gd
(every sign of the street in one draw). Names of the street's kind of trade (bookshops, tailors,
watchmakers, photographers, tea houses, kebab), all made up: no real shop or brand. Lettering in
IBM Plex Sans Arabic (SIL Open Font License, assets/fonts). Weathered: faded paint, grime from the
top edge, rust spots and a rim.

    python3 tools/assets/baghdad_sign_atlas.py

The layout is fixed (CELL_W x CELL_H cells, COLS x ROWS): signs fill the first SIGNS cells, the
banners two cells each on the last row, the plates after them; baghdadi.gd reads the same numbers.
"""
import os
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONT = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Bold.ttf")
FONT_R = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Regular.ttf")
OUT = os.path.join(ROOT, "assets", "ui", "street", "baghdad_sign_atlas.png")
CELL_W, CELL_H = 512, 128
COLS, ROWS = 4, 8

# [name, line under it, background, letters]
SIGNS = [
    ["مكتبة الرشيد", "كتب وقرطاسية ومجلات", (28, 58, 104), (240, 232, 200)],
    ["خياطة بغداد الحديثة", "بدلات رجالية حسب الطلب", (236, 230, 214), (40, 40, 60)],
    ["كباب أبو علي", "كباب عراقي ومشويات وتكة", (150, 30, 26), (250, 236, 200)],
    ["مقهى الأصدقاء", "شاي وحامض ونارگيلة", (40, 74, 48), (240, 226, 170)],
    ["ستوديو دجلة للتصوير", "تصوير فوري وصور ملونة", (20, 20, 22), (230, 196, 90)],
    ["ساعات الأمانة", "تصليح جميع أنواع الساعات", (210, 180, 60), (40, 30, 20)],
    ["عطارة بغداد", "بهارات وأعشاب وحبة سوداء", (110, 66, 30), (246, 228, 180)],
    ["أقمشة الفرات", "أقمشة رجالية ونسائية", (30, 110, 118), (250, 246, 230)],
    ["صيدلية الرافدين", "أدوية ومستلزمات طبية", (240, 242, 238), (20, 110, 60)],
    ["صمون حجري", "مخبز الحارة - صمون طازج", (226, 206, 160), (110, 50, 20)],
    ["حلويات المأمون", "من السما وزلابية وبقلاوة", (96, 40, 90), (246, 220, 150)],
    ["جوالات النخيل", "بيع وتصليح وإكسسوارات", (240, 200, 30), (20, 20, 20)],
    ["عصائر الكرخ", "عصير طبيعي وشربت زبيب", (230, 110, 30), (255, 250, 236)],
    ["أحذية الشعب", "أحذية جلد صناعة محلية", (60, 60, 64), (236, 236, 236)],
    ["تسجيلات الرشيد", "أشرطة وأسطوانات قديمة", (130, 20, 40), (250, 234, 200)],
    ["أدوات منزلية", "كل ما يحتاجه البيت", (40, 90, 160), (255, 255, 255)],
    ["عطور الشرق", "عطور ودهن عود وبخور", (30, 30, 30), (214, 180, 100)],
    ["مطبعة الحرية", "طباعة كروت ودعوات وملصقات", (200, 200, 196), (120, 20, 20)],
    ["نظارات النور", "فحص نظر وعدسات", (20, 90, 140), (255, 255, 255)],
    ["كهربائيات الأمين", "مراوح ومبردات ومولدات", (24, 70, 40), (250, 240, 200)],
    ["فطور بغدادي", "كاهي وقيمر وشاي", (236, 222, 190), (120, 60, 20)],
    ["طرشي أبو حسن", "طرشي ومخللات منزلية", (90, 120, 40), (255, 250, 220)],
    ["قرطاسية المتنبي", "لوازم مدرسية ومكتبية", (180, 40, 40), (255, 255, 255)],
    ["مفروشات دار السلام", "سجاد وبطانيات وأغطية", (70, 40, 30), (230, 200, 140)],
]
# [line, under it, cloth, letters]: two cells wide each.
BANNERS = [
    ["أهلاً وسهلاً بكم في شارع الرشيد", "", (238, 234, 224), (20, 100, 50)],
    ["شارع الرشيد - تأسس عام ١٩١٦", "", (232, 220, 196), (130, 30, 30)],
]
# The street's own name plates, blue enamel.
PLATES = [
    ["شارع الرشيد", "AL-RASHEED ST.", (24, 62, 140), (255, 255, 255)],
    ["بغداد - الرصافة", "BAGHDAD - RUSAFA", (24, 62, 140), (255, 255, 255)],
]


def _fit(draw, text, path, size, width):
    while size > 10:
        f = ImageFont.truetype(path, size)
        box = draw.textbbox((0, 0), text, font=f, direction="rtl", language="ar")
        if box[2] - box[0] <= width:
            return f, box
        size -= 2
    f = ImageFont.truetype(path, size)
    return f, draw.textbbox((0, 0), text, font=f, direction="rtl", language="ar")


def _board(w, h, text, sub, bg, fg, rng, cloth=False):
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    if not cloth:
        # A painted rim and an inner line, as a sign-writer frames a board.
        d.rectangle([0, 0, w - 1, h - 1], outline=tuple(int(c * 0.55) for c in bg), width=6)
        d.rectangle([10, 10, w - 11, h - 11], outline=fg, width=2)
    main_h = h * (0.56 if sub else 0.7)
    f, box = _fit(d, text, FONT, int(main_h * 0.95), w - 60)
    tx = (w - (box[2] - box[0])) / 2 - box[0]
    ty = (h * (0.44 if sub else 0.5)) - (box[1] + box[3]) / 2
    d.text((tx, ty), text, font=f, fill=fg, direction="rtl", language="ar")
    if sub:
        f2, b2 = _fit(d, sub, FONT_R, int(h * 0.22), w - 80)
        d.text(((w - (b2[2] - b2[0])) / 2 - b2[0], h * 0.8 - (b2[1] + b2[3]) / 2), sub, font=f2, fill=fg,
               direction="rtl" if any("؀" <= c <= "ۿ" for c in sub) else None,
               language="ar" if any("؀" <= c <= "ۿ" for c in sub) else None)
    # Weather: paint faded unevenly, grime run down from the top, rust spots, cloth's folds.
    px = im.load()
    for y in range(h):
        fade = 0.9 + 0.1 * rng.random()
        grime = max(0.0, 1.0 - y / (h * 0.5)) * 0.18
        for x in range(w):
            n = rng.random()
            r, g, b = px[x, y]
            k = fade - grime - (0.06 if n < 0.05 else 0.0)
            if cloth:
                k -= 0.07 * abs(((x * 7) % 97) / 97.0 - 0.5)
            px[x, y] = (int(r * k + 18 * (1 - k)), int(g * k + 15 * (1 - k)), int(b * k + 12 * (1 - k)))
    if not cloth:
        for _ in range(rng.randint(3, 9)):
            x, y, r = rng.randint(0, w), rng.randint(0, h), rng.randint(2, 7)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(110 + rng.randint(0, 30), 60, 30))
    return im.filter(ImageFilter.GaussianBlur(0.6))


def main():
    rng = random.Random(1916)
    atlas = Image.new("RGB", (CELL_W * COLS, CELL_H * ROWS), (40, 36, 30))
    for k, (text, sub, bg, fg) in enumerate(SIGNS):
        atlas.paste(_board(CELL_W, CELL_H, text, sub, bg, fg, rng), ((k % COLS) * CELL_W, (k // COLS) * CELL_H))
    y = (ROWS - 2) * CELL_H
    for k, (text, sub, bg, fg) in enumerate(BANNERS):
        atlas.paste(_board(CELL_W * 2, CELL_H, text, sub, bg, fg, rng, cloth=True), (k * 2 * CELL_W, y))
    y = (ROWS - 1) * CELL_H
    for k, (text, sub, bg, fg) in enumerate(PLATES):
        atlas.paste(_board(CELL_W, CELL_H, text, sub, bg, fg, rng), (k * CELL_W, y))
    atlas.save(OUT, optimize=True)
    print(f"{OUT}: {len(SIGNS)} signs, {len(BANNERS)} banners, {len(PLATES)} plates")


if __name__ == "__main__":
    main()
