"""A weapon's photographed picture made the two the game uses: the colour picture (cropped to the
weapon, 512 px across: assets/ui/weapons/color/<id>.png, the loadout's) and its light-grey shaded
copy for the HUD slots (assets/ui/weapons/<id>.png; the shading mapped to 0.27-1 of a warm white, as
the others were made).

    python3 tools/assets/weapon_icon_copies.py <render.png> <id>
"""
import sys

from PIL import Image

src, wid = sys.argv[1], sys.argv[2]
img = Image.open(src).convert("RGBA")
img = img.crop(img.getbbox())
w = 512
img = img.resize((w, max(1, round(img.height * w / img.width))), Image.LANCZOS)
img.save("assets/ui/weapons/color/%s.png" % wid)

px = img.load()
lums = sorted(0.2126 * px[x, y][0] + 0.7152 * px[x, y][1] + 0.0722 * px[x, y][2]
              for x in range(img.width) for y in range(img.height) if px[x, y][3] > 128)
lo, hi = lums[len(lums) // 50], lums[-len(lums) // 100 - 1]
grey = Image.new("RGBA", img.size)
gp = grey.load()
tint = (240, 236, 228)
for x in range(img.width):
    for y in range(img.height):
        r, g, b, a = px[x, y]
        n = min(max((0.2126 * r + 0.7152 * g + 0.0722 * b - lo) / max(hi - lo, 1.0), 0.0), 1.0)
        v = 0.27 + 0.73 * n
        gp[x, y] = (round(tint[0] * v), round(tint[1] * v), round(tint[2] * v), a)
grey.save("assets/ui/weapons/%s.png" % wid)
print("wrote", img.size)
