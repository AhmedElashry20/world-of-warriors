"""The boards over our shops, one for each of the sixteen rooms of make_shops.py and a second for eight
of them, so that what hangs over a shop is what it sells. Painted here: a sheet of old metal or wood,
its frame, a drawing, a made-up name and what it sells, then the years on it (dust, rust from its
screws, paint gone at the edges). IBM Plex Sans Arabic throughout. Needs Pillow with raqm.

    python3 tools/assets/blender/own/make_signs.py

assets/models/own/signs/shop_signs_2k.jpg and _1k.jpg: 3 across, 8 down, SIGNS' order; a white patch in
the bottom strip (Damascus's painted parts share the picture)."""
import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "own", "signs")
FB, FR = (os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-%s.ttf" % k) for k in ("Bold", "Regular"))
TW, TH, K = 682, 248, 3
# name, what it sells, drawing, board, letters, second colour, frame (metal / wood / box).
SIGNS = [
    ("بقالة الفجر", "مواد غذائية ومشروبات باردة", "basket", (36, 92, 140), (246, 240, 222), (240, 190, 60), "metal"),
    ("عطارة الواحة", "بهارات وأعشاب وبخور", "mortar", (58, 36, 24), (232, 184, 92), (190, 90, 40), "wood"),
    ("أقمشة النخيل", "أقمشة رجالية ونسائية", "bolt", (108, 26, 44), (246, 224, 176), (222, 160, 90), "wood"),
    ("خضار البستان", "خضار وفواكه طازجة كل يوم", "apple", (38, 104, 56), (250, 244, 220), (236, 172, 46), "metal"),
    ("مخبز السنابل", "خبز حار من الفرن", "wheat", (232, 214, 172), (110, 52, 22), (196, 130, 50), "wood"),
    ("جوالات المدار", "بيع وصيانة الجوالات", "phone", (238, 192, 40), (28, 28, 32), (190, 40, 36), "box"),
    ("صيدلية العافية", "أدوية ومستلزمات طبية", "cross", (240, 242, 236), (20, 110, 74), (20, 110, 74), "box"),
    ("حلويات الهناء", "كنافة وبقلاوة وبسبوسة", "sweet", (76, 34, 92), (244, 206, 112), (222, 120, 160), "metal"),
    ("نحاسيات القلعة", "نحاس وفوانيس وتحف", "lantern", (34, 44, 46), (224, 170, 82), (160, 96, 44), "wood"),
    ("أدوات الدار", "كل ما يلزم البيت", "bucket", (196, 58, 40), (250, 244, 230), (246, 200, 70), "metal"),
    ("مكتبة المعرفة", "كتب وقرطاسية", "book", (30, 58, 88), (240, 226, 190), (200, 150, 80), "wood"),
    ("عطور الياسمين", "دهن عود وعطور شرقية", "bottle", (22, 22, 26), (226, 186, 110), (150, 60, 90), "box"),
    ("أزياء الديرة", "ملابس جاهزة للجميع", "hanger", (18, 112, 120), (250, 246, 232), (244, 180, 80), "metal"),
    ("حلاق الأصدقاء", "حلاقة وتنظيف بشرة", "scissors", (206, 70, 78), (252, 246, 236), (40, 60, 110), "metal"),
    ("كهربائيات النور", "أدوات كهربائية وإنارة", "bulb", (240, 236, 224), (30, 62, 130), (230, 140, 30), "box"),
    ("قهوة الزمان", "شاي وقهوة وجلسة حلوة", "cup", (88, 50, 28), (244, 220, 170), (206, 120, 56), "wood"),
    # The second boards.
    ("بقالة السنبلة", "كل طلبات البيت", "basket", (226, 224, 212), (176, 40, 34), (32, 110, 70), "box"),
    ("بهارات القافلة", "مطحون طازج أمامك", "mortar", (206, 122, 34), (52, 26, 14), (120, 40, 20), "metal"),
    ("بيت القماش", "حرير وقطن وصوف", "bolt", (28, 74, 92), (246, 234, 206), (214, 120, 70), "metal"),
    ("فواكه الريف", "من المزرعة إليك", "apple", (238, 226, 188), (34, 98, 48), (206, 60, 40), "wood"),
    ("فرن الحارة", "خبز ومعجنات", "wheat", (160, 60, 30), (250, 232, 190), (240, 190, 90), "metal"),
    ("تحف الحارة", "نحاس قديم وأصيل", "lantern", (104, 28, 26), (236, 190, 104), (222, 150, 60), "metal"),
    ("ملابس الهلال", "أحدث الموديلات", "hanger", (238, 232, 222), (120, 30, 60), (40, 90, 110), "box"),
    ("مقهى السمر", "شيشة وشاي بالنعناع", "cup", (26, 78, 62), (246, 226, 170), (214, 150, 60), "metal"),
]


def noise(w, h, cells, seed, octaves=5):
    r = np.random.default_rng(seed)
    out, amp, tot = np.zeros((h, w), np.float32), 1.0, 0.0
    for o in range(octaves):
        c = max(2, int(cells * 2 ** o))
        n = r.random((max(2, round(c * h / w)) + 1, c + 1)).astype(np.float32)
        out += amp * np.asarray(Image.fromarray(n).resize((w, h), Image.BICUBIC))
        tot += amp
        amp *= 0.55
    return np.clip(out / tot, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def icon(d, kind, cx, cy, s, a, b):
    """A flat drawing `s` high about (cx, cy) in colours `a` and `b`."""
    def P(pts, c):
        d.polygon([(cx + x * s, cy + y * s) for x, y in pts], fill=c)
    def E(x, y, rx, ry, c):
        d.ellipse([cx + (x - rx) * s, cy + (y - ry) * s, cx + (x + rx) * s, cy + (y + ry) * s], fill=c)
    def L(pts, w, c):
        d.line([(cx + x * s, cy + y * s) for x, y in pts], fill=c, width=int(w * s), joint="curve")
    def arc(x, y, r, a0, a1, w, c):
        d.arc([cx + (x - r) * s, cy + (y - r) * s, cx + (x + r) * s, cy + (y + r) * s], a0, a1, fill=c, width=int(w * s))
    if kind == "basket":
        arc(0, 0, 0.34, 180, 360, 0.06, a); P([(-0.46, -0.02), (0.46, -0.02), (0.34, 0.42), (-0.34, 0.42)], a)
        for x in (-0.2, 0, 0.2):
            L([(x, 0.06), (x * 0.8, 0.36)], 0.05, b)
    elif kind == "mortar":
        P([(-0.36, -0.10), (0.36, -0.10), (0.24, 0.28), (-0.24, 0.28)], a); P([(-0.26, 0.32), (0.26, 0.32), (0.30, 0.42), (-0.30, 0.42)], a); L([(0.02, -0.12), (0.30, -0.48)], 0.11, b)
    elif kind == "bolt":
        for i, y in enumerate((0.26, 0.0, -0.26)):
            d.rounded_rectangle([cx - 0.44 * s, cy + (y - 0.11) * s, cx + 0.44 * s, cy + (y + 0.11) * s], int(0.1 * s), fill=a if i % 2 == 0 else b); E(0.34, y, 0.09, 0.11, b if i % 2 == 0 else a)
    elif kind == "apple":
        E(-0.13, 0.08, 0.25, 0.32, a); E(0.13, 0.08, 0.25, 0.32, a); L([(0, -0.18), (0.05, -0.42)], 0.06, b); P([(0.05, -0.30), (0.20, -0.46), (0.36, -0.40), (0.22, -0.26)], b)
    elif kind == "wheat":
        L([(0, 0.46), (0, -0.30)], 0.04, a)
        for i in range(4):
            for q in (-1, 1):
                y = 0.10 - i * 0.15
                P([(0, y + 0.10), (q * 0.16, y - 0.02), (q * 0.17, y - 0.17), (0, y - 0.03)], a if i % 2 else b)
        P([(0, -0.30), (0.07, -0.40), (0, -0.52), (-0.07, -0.40)], a)
    elif kind == "phone":
        d.rounded_rectangle([cx - 0.24 * s, cy - 0.46 * s, cx + 0.24 * s, cy + 0.46 * s], int(0.07 * s), fill=a); d.rectangle([cx - 0.18 * s, cy - 0.34 * s, cx + 0.18 * s, cy + 0.28 * s], fill=b); E(0, 0.37, 0.04, 0.04, b)
    elif kind == "cross":
        d.rectangle([cx - 0.14 * s, cy - 0.42 * s, cx + 0.14 * s, cy + 0.42 * s], fill=a); d.rectangle([cx - 0.42 * s, cy - 0.14 * s, cx + 0.42 * s, cy + 0.14 * s], fill=a)
    elif kind == "sweet":
        for i in range(3):
            for j in range(3 - i):
                x, y = (j - (2 - i) / 2) * 0.34, 0.30 - i * 0.28
                P([(x - 0.17, y), (x, y - 0.15), (x + 0.17, y), (x, y + 0.15)], a if (i + j) % 2 == 0 else b); E(x, y, 0.035, 0.035, b if (i + j) % 2 == 0 else a)
    elif kind == "lantern":
        arc(0, -0.40, 0.07, 0, 360, 0.035, a); P([(-0.22, -0.18), (0.22, -0.18), (0.05, -0.36), (-0.05, -0.36)], a); P([(-0.22, -0.14), (0.22, -0.14), (0.28, 0.08), (0.16, 0.30), (-0.16, 0.30), (-0.28, 0.08)], a)
        P([(-0.06, -0.08), (0.06, -0.08), (0.09, 0.08), (0.05, 0.24), (-0.05, 0.24), (-0.09, 0.08)], b); P([(-0.20, 0.34), (0.20, 0.34), (0.26, 0.44), (-0.26, 0.44)], a)
    elif kind == "bucket":
        arc(0, -0.12, 0.33, 180, 360, 0.05, b); P([(-0.38, -0.12), (0.38, -0.12), (0.26, 0.44), (-0.26, 0.44)], a); d.rectangle([cx - 0.35 * s, cy + 0.02 * s, cx + 0.35 * s, cy + 0.10 * s], fill=b)
    elif kind == "book":
        P([(0, -0.24), (-0.46, -0.34), (-0.46, 0.26), (0, 0.38)], a); P([(0, -0.24), (0.46, -0.34), (0.46, 0.26), (0, 0.38)], b)
        for y in (-0.16, -0.02, 0.12):
            L([(-0.38, y - 0.02), (-0.08, y + 0.05)], 0.035, b); L([(0.38, y - 0.02), (0.08, y + 0.05)], 0.035, a)
    elif kind == "bottle":
        d.rounded_rectangle([cx - 0.28 * s, cy - 0.10 * s, cx + 0.28 * s, cy + 0.44 * s], int(0.10 * s), fill=a); d.rectangle([cx - 0.07 * s, cy - 0.24 * s, cx + 0.07 * s, cy - 0.08 * s], fill=a); E(0, -0.34, 0.12, 0.12, b); P([(0, 0.02), (0.13, 0.18), (0, 0.34), (-0.13, 0.18)], b)
    elif kind == "hanger":
        arc(0, -0.34, 0.10, 150, 400, 0.05, a); L([(0, -0.24), (0, -0.12), (-0.46, 0.18), (0.46, 0.18), (0, -0.12)], 0.06, a); P([(-0.20, 0.20), (0.20, 0.20), (0.26, 0.48), (-0.26, 0.48)], b)
    elif kind == "scissors":
        L([(-0.16, -0.46), (0.14, 0.16)], 0.09, a); L([(0.16, -0.46), (-0.14, 0.16)], 0.09, a); arc(-0.20, 0.30, 0.16, 0, 360, 0.07, b); arc(0.20, 0.30, 0.16, 0, 360, 0.07, b)
    elif kind == "bulb":
        E(0, -0.12, 0.28, 0.30, b); P([(-0.14, 0.14), (0.14, 0.14), (0.11, 0.26), (-0.11, 0.26)], b)
        for y in (0.29, 0.37):
            d.rounded_rectangle([cx - 0.12 * s, cy + (y - 0.025) * s, cx + 0.12 * s, cy + (y + 0.03) * s], 3, fill=a)
        for q in range(5):
            t = math.pi + q * math.pi / 4
            L([(0.36 * math.cos(t), -0.12 + 0.36 * math.sin(t)), (0.47 * math.cos(t), -0.12 + 0.47 * math.sin(t))], 0.045, a)
    elif kind == "cup":
        P([(-0.32, -0.08), (0.24, -0.08), (0.16, 0.32), (-0.24, 0.32)], a); arc(0.26, 0.08, 0.13, 270, 90, 0.05, a); d.rounded_rectangle([cx - 0.42 * s, cy + 0.36 * s, cx + 0.34 * s, cy + 0.42 * s], 4, fill=b)
        for x in (-0.16, 0.0, 0.16):
            L([(x - 0.04 + 0.05 * math.sin(k * 1.3), -0.16 - k * 0.055) for k in range(6)], 0.04, b)


def board(i):
    name, sells, kind, col, ink, two, frame = SIGNS[i]
    w, h = TW * K, TH * K
    rng = np.random.default_rng(40 + i)
    im = Image.new("RGB", (w, h), col)
    d = ImageDraw.Draw(im)
    m = 13 * K
    if frame == "wood":
        for k in range(4):
            v = rng.uniform(0.86, 1.1)
            d.rectangle([0, k * h // 4, w, (k + 1) * h // 4 - 2 * K], fill=tuple(int(min(255, c * v)) for c in col))
            d.rectangle([0, (k + 1) * h // 4 - 2 * K, w, (k + 1) * h // 4], fill=tuple(int(c * 0.45) for c in col))
    if frame == "box":
        d.rectangle([0, h - 56 * K, w, h], fill=two)
    # A line of the second colour inside the frame, doubled at the corners.
    if frame != "box":
        d.rounded_rectangle([m + 7 * K, m + 7 * K, w - m - 7 * K, h - m - 7 * K], 12 * K, outline=two, width=3 * K)
    ic = h * (0.56 if frame != "box" else 0.48)
    left = i % 2 == 1
    cx = (m + 22 * K + ic * 0.5) if left else (w - m - 22 * K - ic * 0.5)
    icon(d, kind, cx, h * (0.5 if frame != "box" else 0.41), ic, ink, two if frame != "box" or two != ink else tuple(int(c * 0.75) for c in ink))
    x0, x1 = (cx + ic * 0.56, w - m - 16 * K) if left else (m + 16 * K, cx - ic * 0.56)
    def fit(text, font, size, room):
        while True:
            f = ImageFont.truetype(font, int(size), layout_engine=ImageFont.Layout.RAQM)
            b = f.getbbox(text, direction="rtl", language="ar", anchor="mm")
            if b[2] - b[0] <= room or size < 20:
                return f
            size *= 0.96
    mid = (x0 + x1) / 2
    f = fit(name, FB, 104 * K, x1 - x0)
    y = h * (0.42 if frame != "box" else 0.36)
    dark = sum(col) < 380
    d.text((mid + 2.5 * K, y + 2.5 * K), name, font=f, fill=tuple(int(c * (0.45 if dark else 0.8)) for c in col), anchor="mm", direction="rtl", language="ar")
    d.text((mid, y), name, font=f, fill=ink, anchor="mm", direction="rtl", language="ar")
    f2 = fit(sells, FR if frame != "metal" else FB, 40 * K, (x1 - x0) * 0.92)
    d.text((mid, h * 0.765) if frame != "box" else (w / 2, h - 35 * K), sells, font=f2 if frame != "box" else fit(sells, FB, 30 * K, w * 0.7), fill=ink if frame != "box" else ((250, 246, 236) if sum(two) < 420 else (30, 28, 26)), anchor="mm", direction="rtl", language="ar")
    im = im.resize((TW * 2, TH * 2), Image.LANCZOS)
    w, h = im.size
    a = np.asarray(im).astype(np.float32) / 255
    u, v = np.meshgrid(np.linspace(0, 1, w), np.linspace(0, 1, h))
    edge = np.minimum(np.minimum(u, 1 - u) * w, np.minimum(v, 1 - v) * h)
    cloud, fine = noise(w, h, 4, 100 + i), noise(w, h, 50, 200 + i)
    # The sheet is not flat, the sun has faded it, the paint is off in flakes near the edge.
    a = a * (0.88 + 0.22 * cloud[..., None]) * (0.95 + 0.10 * fine[..., None])
    a = a * 0.93 + a.mean(-1, keepdims=True) * 0.07
    worn = step(0.60, 0.68, fine * 0.62 + cloud * 0.30 + 0.20 * np.exp(-edge / 26)) * (0.85 if frame != "box" else 0.35)
    under = np.array((0.46, 0.33, 0.22) if frame == "wood" else (0.50, 0.42, 0.36))
    a = a * (1 - worn[..., None]) + under * (0.7 + 0.5 * fine[..., None]) * worn[..., None]
    # The frame, its light from above; screws and the rust that has run from them.
    fw = 24
    fcol = np.array({"metal": (0.42, 0.40, 0.38), "wood": (0.30, 0.20, 0.13), "box": (0.62, 0.63, 0.64)}[frame])
    fr = 1 - step(fw - 2, fw, edge)
    lit = np.where(v * h < fw, 1.25, np.where((1 - v) * h < fw, 0.62, 0.92))
    a = a * (1 - fr[..., None]) + (fcol * (0.75 + 0.5 * fine[..., None]) * lit[..., None]) * fr[..., None]
    a *= (1 - 0.35 * np.exp(-((edge - fw) / 7) ** 2) * (edge > fw))[..., None]
    if frame != "box":
        rust = np.zeros((h, w), np.float32)
        for sx, sy in ((0.03, 0.09), (0.97, 0.09), (0.03, 0.91), (0.97, 0.91), (0.5, 0.05), (0.5, 0.95)):
            dx, dy = u * w - sx * w, v * h - sy * h
            rust += np.exp(-(dx / 16) ** 2 - (dy / 16) ** 2) * 0.9
            run = rng.uniform(40, 130)
            rust += np.where(dy > 0, np.exp(-(dx / 9) ** 2) * np.exp(-dy / run), 0) * 0.65
        rust = np.clip(rust * (0.55 + 0.8 * fine), 0, 0.9)[..., None]
        a = a * (1 - rust) + np.array((0.36, 0.18, 0.09)) * (0.6 + 0.7 * fine[..., None]) * rust
        for sx, sy in ((0.03, 0.09), (0.97, 0.09), (0.03, 0.91), (0.97, 0.91)):
            r2 = np.hypot(u * w - sx * w, v * h - sy * h)
            a = np.where((r2 < 8)[..., None], np.array((0.30, 0.27, 0.24)) * (1.4 - r2[..., None] / 10), a)
    # Dust along the top of the lower rail and down the face.
    dust = np.clip(step(0.55, 1.05, v) * (0.35 + 0.5 * cloud) * 0.55, 0, 1)[..., None]
    a = a * (1 - dust) + np.array((0.62, 0.53, 0.40)) * dust
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((TW, TH), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    im = Image.new("RGB", (2048, 2048), (70, 64, 56))
    for i in range(len(SIGNS)):
        im.paste(board(i), ((i % 3) * TW, (i // 3) * TH))
    im.paste((255, 255, 255), (0, 8 * TH + 8, 128, 2048))
    im.save(os.path.join(OUT, "shop_signs_2k.jpg"), quality=93)
    im.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "shop_signs_1k.jpg"), quality=93)


if __name__ == "__main__":
    main()
