"""The game's logo with a clear background (the owner, Dec 14: "the game's name as a good logo,
cut out"): his emblem (falcon, shield, crossed swords, WORLD OF WARRIORS) lifted off its dark
backdrop, with the Arabic name under it in gold.

python3 -I tools/textures/make_logo.py <emblem.png> <arabic font .ttf> <out dir>
Writes logo_game.png (emblem and Arabic name), logo_emblem_cut.png and logo_name_ar.png.
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

src, font_path, out = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(src).convert("RGB")
w, h = im.size
lum = im.convert("L")

# The backdrop: dark, joined to the border. Pixels darker than T joined to the corners are backdrop
# (the dark parts inside the shield are not joined, and stay).
T = 50
dark = lum.point(lambda v: 255 if v < T else 0)
for c in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 2), (w // 2, h - 3), (2, h // 2), (w - 3, h // 2)]:
    if dark.getpixel(c) == 255:
        ImageDraw.floodfill(dark, c, 128)
backdrop = dark.point(lambda v: 255 if v == 128 else 0)
# A soft edge: on the backdrop side, alpha ramps up with brightness (keeps the anti-aliasing).
# The dark inside the shield reaches the backdrop through thin gaps along its rim: closed first (the
# emblem grown by 8 px, the outside filled from the border, shrunk back), so all inside the outline
# stays.
CLOSE = 9
grown = ImageChops.invert(backdrop).filter(ImageFilter.MaxFilter(CLOSE))
outside = grown.copy()
ImageDraw.floodfill(outside, (0, 0), 128)
inside = outside.point(lambda v: 0 if v == 128 else 255).filter(ImageFilter.MinFilter(CLOSE))
backdrop = ImageChops.multiply(backdrop, ImageChops.invert(inside))
# (The backdrop's own grain reaches 38: below 41 is backdrop for sure; and only next to the emblem.)
hard = ImageChops.invert(backdrop)
near = hard.filter(ImageFilter.MaxFilter(5))
ramp = lum.point(lambda v: max(0, min(255, int((v - 41) * 255 / (T - 41)))))
alpha = ImageChops.lighter(hard, ImageChops.multiply(ImageChops.multiply(backdrop, near), ramp))
alpha = alpha.filter(ImageFilter.GaussianBlur(0.6))
# The stray shard under the right sword's tip (not part of the emblem).
ImageDraw.Draw(alpha).rectangle([840, 830, 920, 900], fill=0)
emblem = im.convert("RGBA")
emblem.putalpha(alpha)
emblem = emblem.crop(alpha.point(lambda v: 255 if v > 24 else 0).getbbox())
emblem.save(f"{out}/logo_emblem_cut.png", optimize=True)

# The Arabic name: gold from light to deep, a dark rim, a thin light edge on top.
TEXT = "عالم المحاربين"
size = 210
font = ImageFont.truetype(font_path, size, layout_engine=ImageFont.Layout.RAQM)
try:
    font.set_variation_by_axes([700])
except Exception:
    pass
pad = 40
box = ImageDraw.Draw(Image.new("L", (1, 1))).textbbox((0, 0), TEXT, font=font, direction="rtl", language="ar")
tw, th = box[2] - box[0] + pad * 2, box[3] - box[1] + pad * 2
org = (pad - box[0], pad - box[1])
mask = Image.new("L", (tw, th))
ImageDraw.Draw(mask).text(org, TEXT, font=font, fill=255, direction="rtl", language="ar")
grad = Image.new("RGB", (1, th))
top, mid, bot = (255, 236, 160), (226, 176, 70), (140, 88, 26)
for y in range(th):
    t = (y - pad) / max(1, th - 2 * pad)
    t = min(1.0, max(0.0, t))
    a, b, k = (top, mid, t / 0.5) if t < 0.5 else (mid, bot, (t - 0.5) / 0.5)
    grad.putpixel((0, y), tuple(int(a[i] + (b[i] - a[i]) * k) for i in range(3)))
grad = grad.resize((tw, th))
rim = mask.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(1.2))
shadow = mask.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(8))
name = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
name.paste((0, 0, 0, 255), (0, 0), shadow.point(lambda v: v * 6 // 10))
name.paste((32, 22, 10, 255), (0, 0), rim)
name.paste(grad, (0, 0), mask)
# A light edge along the letters' tops (the mask minus itself moved down).
hi = ImageChops.subtract(mask, ImageChops.offset(mask, 0, 4)).filter(ImageFilter.GaussianBlur(0.8))
name.paste((255, 248, 214), (0, 0), hi.point(lambda v: v * 7 // 10))
name = name.crop(name.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox())
name.save(f"{out}/logo_name_ar.png", optimize=True)

# The two together: the emblem, the Arabic name under it (as wide as its WARRIORS line).
nw = int(emblem.width * 0.78)
name_s = name.resize((nw, int(name.height * nw / name.width)), Image.LANCZOS)
gap = -int(emblem.height * 0.02)
full = Image.new("RGBA", (emblem.width, emblem.height + gap + name_s.height), (0, 0, 0, 0))
full.alpha_composite(emblem, (0, 0))
full.alpha_composite(name_s, ((emblem.width - nw) // 2, emblem.height + gap))
full.save(f"{out}/logo_game.png", optimize=True)
print("emblem", emblem.size, "name", name.size, "logo", full.size)
