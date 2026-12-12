"""Draws the date-palm frond pictures used by tools/assets/blender/make_props.py: one pinnate frond
on a transparent background, the tip at the top and the stalk at the bottom, the rachis down the
middle. Leaflets stand in pairs along it, angled towards the tip, longest in the middle third; near
the stalk they turn into short pale spines, as on a real date palm. Two colourings: a live grey-green
frond and a dead straw-brown one (for the skirt of dry fronds under the crown).

    python3 tools/assets/make_frond_texture.py

Writes assets/textures/date_palm_frond/date_palm_frond_{live,dry}_1k.png (256 x 1024, RGBA).
Drawn here from code, so it is ours."""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

W, H, SS = 256, 1024, 3  # final size and supersampling
OUT = Path(__file__).resolve().parents[2] / "assets" / "textures" / "date_palm_frond"

LOOKS = {
    "live": {"leaf": (76, 94, 62), "jitter": 10, "tip": (150, 140, 88), "rib": (150, 160, 112),
             "rachis": (150, 140, 92), "spine": (190, 170, 110)},
    "dry": {"leaf": (150, 120, 80), "jitter": 6, "tip": (120, 92, 60), "rib": (186, 156, 106),
            "rachis": (160, 128, 84), "spine": (176, 146, 98)},
}


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def draw(look, seed):
    rng = random.Random(seed)
    L = LOOKS[look]
    w, h = W * SS, H * SS
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = w / 2
    y_base, y_tip = h - 6 * SS, 10 * SS
    span = y_base - y_tip
    # Leaflets from the base up, alternating sides, a little irregular as on a real palm.
    y = y_base - 40 * SS
    side = 1
    while y > y_tip + 6 * SS:
        t = (y_base - y) / span  # 0 at the stalk, 1 at the tip
        spine = t < 0.2
        if spine:
            length = (18 + 60 * t / 0.2) * SS
            width = 2.4 * SS
            ang = math.radians(rng.uniform(40, 55))
        else:
            k = (t - 0.2) / 0.8
            length = (118 * math.sin(math.pi * (0.22 + 0.74 * k)) + 8) * SS
            length = min(length, 122 * SS)
            width = (13.0 - 5.0 * k) * SS * rng.uniform(0.85, 1.15)
            ang = math.radians(rng.uniform(24, 36) + 18 * k)
        length *= rng.uniform(0.9, 1.05)
        dx, dy = side * math.cos(ang), -math.sin(ang)
        x0, y0 = cx + side * 2 * SS, y
        x1, y1 = x0 + dx * length, y0 + dy * length
        # A slight droop along the leaflet.
        bend = rng.uniform(0.02, 0.07) * length
        mx, my = (x0 + x1) / 2, (y0 + y1) / 2 + bend
        nx, ny = -dy, dx  # normal
        hw = width / 2
        if spine:
            col = L["spine"]
            d.polygon([(x0 + nx * hw, y0 + ny * hw), (x1, y1), (x0 - nx * hw, y0 - ny * hw)], fill=(*col, 255))
        else:
            lum = rng.uniform(0.82, 1.12)
            base = tuple(max(0, min(255, int(c * lum) + rng.randint(-L["jitter"], L["jitter"]) // 2)) for c in L["leaf"])
            pts_a = [(x0 + nx * hw * 0.6, y0 + ny * hw * 0.6), (mx + nx * hw, my + ny * hw), (x1, y1),
                     (mx - nx * hw, my - ny * hw), (x0 - nx * hw * 0.6, y0 - ny * hw * 0.6)]
            d.polygon(pts_a, fill=(*base, 255))
            # The far third goes paler towards the tip; the midrib is a light line.
            tip_pts = [(mx + (x1 - mx) * 0.35 + nx * hw * 0.75, my + (y1 - my) * 0.35 + ny * hw * 0.75), (x1, y1),
                       (mx + (x1 - mx) * 0.35 - nx * hw * 0.75, my + (y1 - my) * 0.35 - ny * hw * 0.75)]
            d.polygon(tip_pts, fill=(*mix(base, L["tip"], 0.45), 255))
            d.line([(x0, y0), (mx, my), (x1, y1)], fill=(*mix(base, L["rib"], 0.5), 255), width=max(1, SS))
        side = -side
        y -= (5.2 if spine else 6.4) * SS * rng.uniform(0.85, 1.2)
    # The rachis: wide and pale at the stalk, thin at the tip.
    for i in range(80):
        t0, t1 = i / 80, (i + 1) / 80
        ya, yb = y_base - t0 * span, y_base - t1 * span
        wdt = (13 - 10 * t0) * SS
        d.polygon([(cx - wdt / 2, ya), (cx + wdt / 2, ya), (cx + wdt * 0.45, yb), (cx - wdt * 0.45, yb)],
                  fill=(*mix(L["rachis"], L["leaf"], 0.25 * t0), 255))
        d.line([(cx - wdt * 0.15, ya), (cx - wdt * 0.15, yb)], fill=(*mix(L["rachis"], (230, 220, 180), 0.3), 255), width=SS)
    im = im.resize((W, H), Image.LANCZOS)
    # Bleed colour into transparent pixels so mipmaps don't darken the edges.
    px = im.load()
    rgb = Image.new("RGB", (W, H), L["leaf"])
    out = Image.composite(im.convert("RGB"), rgb, im.split()[3])
    out.putalpha(im.split()[3])
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for i, look in enumerate(LOOKS):
        p = OUT / f"date_palm_frond_{look}_1k.png"
        draw(look, 11 + i).save(p, optimize=True)
        print(p, p.stat().st_size)


main()
