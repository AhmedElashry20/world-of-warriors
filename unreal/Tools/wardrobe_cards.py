"""Draws what the wardrobe needs as pictures, into Import/Wardrobe: the cloths' prints cut out of
assets/textures/city/cloth_prints.png, the cities' weapon patterns, and a card for every thing in the store (each
garment cut out of its own cloth, with its folds; the weapons; the parachutes as they fill). All of it from
Content/Data/Store/wardrobe.json and store.json. Needs numpy and Pillow:
    python3 Tools/wardrobe_cards.py            all of it drawn
    python3 Tools/wardrobe_cards.py photos     the cards again from the photographs of the soldier wearing each
                                               thing (Saved/Cards: sh Tools/store_test.sh Cards)"""

import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = HERE.parent / "Import" / "Wardrobe"
CITY = ROOT / "assets" / "textures" / "city"
GUN_PICTURE = HERE.parent / "Import" / "Ui" / "Guns" / "gun_ar_09.png"   # (Tools/draw_ui.py)
LAYERS = ["riyadh", "jeddah", "cairo", "damascus", "dubai", "abudhabi", "amman", "baghdad", "tripoli", "algiers", "beirut", "khartoum", "woven"]
W, H, BIG = 416, 272, 2   # a card, and how much larger it is drawn
CELLS, ROWS = 9, 6        # a parachute's (Shaders/WowWear.ush)
rng = np.random.default_rng(7)


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


def noise(w, h, cell):
    small = Image.fromarray((rng.random((max(2, h // cell + 2), max(2, w // cell + 2))) * 255).astype(np.uint8))
    return np.asarray(small.resize((w, h), Image.BICUBIC), dtype=float) / 255.0


FOLDS = None


def folds(w, h):
    """The light and dark of a cloth that hangs: long soft folds down it, creases across, a light from the left."""
    global FOLDS
    if FOLDS is None or FOLDS.shape != (h, w):
        y, x = np.mgrid[0:h, 0:w] / float(h)
        bend = noise(w, h, 90) * 0.35
        long_ = np.sin((x + bend) * 21 + y * 2.0) * 0.5 + np.sin((x - bend) * 37 + 1.3) * 0.25
        across = (noise(w, h, 34) - 0.5) * 0.9 + (noise(w, h, 12) - 0.5) * 0.3
        FOLDS = 1.0 + 0.16 * long_ + 0.22 * across + 0.10 * (0.6 - x / (w / h))
    return FOLDS


def cloth(choice, w, h, print_px):
    """A piece of it, flat: its print or its one colour, and its weave."""
    s = [rgb(c) for c in choice["stops"]]
    kind = choice.get("print", "plain")
    if kind == "plain":
        out = np.ones((h, w, 3)) * (s[1] + s[2]) / 2
    else:
        name = "Blobs" if kind == "blobs" else "Cloth_" + (choice["city"] if kind == "city" else "woven")
        p = Image.open(OUT / (name + ".png")).convert("L").resize((print_px, print_px), Image.LANCZOS)
        p = np.asarray(p, dtype=float) / 255.0
        p = np.tile(p, (h // print_px + 1, w // print_px + 1))[:h, :w]
        if kind == "woven":
            out = s[3] + (s[0] - s[3]) * (1 - p)[..., None]
        else:
            x = np.clip(p, 0, 0.9999) * 4
            i = x.astype(int)
            f = np.clip((x - i - 0.88) / 0.12, 0, 1)
            pal = np.array(s + [s[3]])
            out = pal[i] + (pal[i + 1] - pal[i]) * f[..., None]
    yy, xx = np.mgrid[0:h, 0:w]
    weave = 1.0 + 0.035 * np.where((xx // 2 + yy // 2) % 2 == 0, 1, -1)
    return out * weave[..., None]


def soft(shape, size, blur):
    m = Image.new("L", size, 0)
    shape(ImageDraw.Draw(m))
    return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m


def curve(points, steps=14):
    """A closed smooth line through `points` (Catmull-Rom)."""
    n, out = len(points), []
    for i in range(n):
        a, b, c, d = (np.array(points[(i + k) % n], dtype=float) for k in (-1, 0, 1, 2))
        for t in np.linspace(0, 1, steps, endpoint=False):
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out


# ---- The garments' outlines, in shares of a square (0 .. 1): what is cut, and the seams and pockets drawn on it.
SHIRT = [(.36, .10), (.44, .15), (.56, .15), (.64, .10), (.80, .17), (.93, .55), (.95, .78), (.83, .80), (.76, .50), (.745, .93), (.255, .93), (.24, .50), (.17, .80), (.05, .78), (.07, .55), (.20, .17)]
TROUSERS = [(.29, .06), (.71, .06), (.75, .40), (.74, .95), (.56, .95), (.515, .40), (.485, .40), (.44, .95), (.26, .95), (.25, .40)]
BOOT = [(.30, .08), (.60, .08), (.61, .46), (.70, .60), (.90, .70), (.93, .86), (.30, .87), (.27, .60)]
HELMET = [(.12, .60), (.14, .36), (.28, .17), (.50, .11), (.72, .17), (.86, .36), (.88, .60), (.84, .72), (.77, .66), (.74, .54), (.26, .54), (.23, .66), (.16, .72)]
SCARF = [(.16, .30), (.34, .18), (.66, .18), (.84, .30), (.88, .52), (.74, .66), (.62, .90), (.50, .97), (.38, .90), (.26, .66), (.12, .52)]
SEAMS = {
    "top": [[(.50, .16), (.50, .92)], [(.245, .24), (.265, .50)], [(.755, .24), (.735, .50)], [(.31, .38), (.45, .38), (.45, .54), (.31, .54), (.31, .38)], [(.55, .38), (.69, .38), (.69, .54), (.55, .54), (.55, .38)],
            [(.31, .42), (.45, .42)], [(.55, .42), (.69, .42)], [(.26, .88), (.74, .88)], [(.06, .73), (.165, .75)], [(.94, .73), (.835, .75)]],
    "pants": [[(.29, .11), (.71, .11)], [(.50, .11), (.50, .38)], [(.27, .46), (.38, .46), (.38, .62), (.265, .62)], [(.73, .46), (.62, .46), (.62, .62), (.735, .62)], [(.27, .50), (.38, .50)], [(.73, .50), (.62, .50)],
              [(.255, .90), (.445, .90)], [(.745, .90), (.555, .90)]],
    "shoes": [[(.29, .78), (.92, .79)], [(.60, .20), (.52, .22)], [(.60, .28), (.52, .30)], [(.61, .36), (.52, .38)], [(.62, .45), (.54, .48)], [(.68, .56), (.58, .60)], [(.50, .10), (.50, .50), (.62, .66)]],
    "head": [[(.15, .46), (.50, .40), (.85, .46)], [(.36, .15), (.33, .42)], [(.64, .15), (.67, .42)], [(.44, .24), (.56, .24), (.56, .33), (.44, .33), (.44, .24)]],
    "face": [[(.16, .36), (.50, .46), (.84, .36)], [(.20, .52), (.48, .62), (.60, .88)], [(.80, .52), (.54, .64), (.42, .86)]],
}
SHAPES = {"top": SHIRT, "pants": TROUSERS, "shoes": BOOT, "head": HELMET, "face": SCARF}
PRINTS = {"top": 150, "pants": 150, "shoes": 120, "head": 80, "face": 52}


def garment(slot, choice, side):
    """It, cut out of its cloth and lit, `side` pixels square, with its alpha."""
    n = side * BIG
    corner = slot in ("shoes",)
    line = [(x * n, y * n) for x, y in (SHAPES[slot] if corner else SHAPES[slot])]
    line = curve(line, 10) if slot in ("head", "face") else line
    cut = soft(lambda d: d.polygon(line, fill=255), (n, n), 1.2 * BIG)
    a = np.clip((np.asarray(cut, dtype=float) / 255.0 - 0.35) / 0.3, 0, 1)
    c = cloth(choice, n, n, int(PRINTS[slot] * BIG * side / 256))
    light = folds(n, n) if slot != "head" else 1.0 + 0.06 * (noise(n, n, 40) - 0.5)
    if slot == "head":      # (a shell: a round light on it)
        y, x = np.mgrid[0:n, 0:n] / float(n)
        light = light * (0.62 + 0.75 * np.exp(-((x - 0.40) ** 2 / 0.07 + (y - 0.27) ** 2 / 0.05)))
    # Darker toward its edges, as what is round turns from the light.
    deep = np.asarray(cut.filter(ImageFilter.GaussianBlur(n * 0.035)), dtype=float) / 255.0
    light = light * (0.50 + 0.50 * np.clip((deep - 0.45) / 0.5, 0, 1))
    seams = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(seams)
    for s in SEAMS[slot]:
        d.line([(x * n, y * n) for x, y in s], fill=255, width=max(2, n // 190), joint="curve")
    dark = np.asarray(seams.filter(ImageFilter.GaussianBlur(n / 300)), dtype=float) / 255.0
    lit = np.roll(dark, (n // 130, n // 200), (0, 1))
    c = c * light[..., None] * (1 - 0.55 * dark[..., None]) + 0.05 * lit[..., None]
    if slot == "shoes":     # (its sole)
        y = np.mgrid[0:n, 0:n][0] / float(n)
        c = np.where((y > 0.79)[..., None], c * 0.45, c)
    out = Image.fromarray((np.clip(np.dstack([c, a]), 0, 1) * 255).astype(np.uint8), "RGBA")
    return out.resize((side, side), Image.LANCZOS)


def sheet():
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def lay(card, piece, x, y):
    """With a soft shadow under it."""
    shade = Image.new("RGBA", card.size, (0, 0, 0, 0))
    a = piece.getchannel("A").point(lambda v: int(v * 0.55))
    shade.paste(Image.merge("RGBA", [Image.new("L", piece.size, 0)] * 3 + [a]), (int(x + 5), int(y + 8)))
    card.alpha_composite(shade.filter(ImageFilter.GaussianBlur(7)))
    card.alpha_composite(piece, (int(x), int(y)))


def single(slot, choice):
    card = sheet()
    lay(card, garment(slot, choice, 256), (W - 256) / 2, 8)
    return card


def outfit(pieces, find):
    """The whole of it side by side: the shirt in the middle, the trousers and the boots by it, the helmet and the scarf."""
    card = sheet()
    for slot, side, x, y in (("pants", 196, 206, 66), ("top", 224, 78, 40), ("head", 124, 6, 6), ("face", 112, 300, 2), ("shoes", 104, 14, 158)):
        c = find(slot, pieces.get(slot, "default"))
        if c is None:
            c = {"top": {"stops": ["3b3e2a", "56593c", "6c6e4c", "85865f"], "print": "blobs"}, "pants": {"stops": ["3b3e2a", "56593c", "6c6e4c", "85865f"], "print": "blobs"},
                 "shoes": {"stops": ["1f1c18", "332f29", "433e36", "575046"]}, "head": {"stops": ["33362e", "464a3f", "54584b", "6a6e60"]}, "face": {"stops": ["34332a", "45442f", "53523c", "6a684e"]}}[slot]
        lay(card, garment(slot, c, side), x, y)
    return card


GUN = None


def gun(choice):
    """The rifle in its paint: the menu's own picture of it is the light and dark."""
    global GUN
    if GUN is None:
        GUN = Image.open(GUN_PICTURE).convert("RGBA")
        GUN = GUN.crop(GUN.getbbox())
        k = min((W - 16) / GUN.width, 200 / GUN.height)
        GUN = GUN.resize((int(GUN.width * k), int(GUN.height * k)), Image.LANCZOS)
    w, h = GUN.size
    own = np.asarray(GUN, dtype=float) / 255.0
    bright = (own[..., :3] @ [0.2126, 0.7152, 0.0722])
    lo, hi = np.percentile(bright[own[..., 3] > 0.5], [4, 96])
    bright = np.clip((bright - lo) / max(hi - lo, 0.01), 0, 1)
    if choice.get("city"):
        p = Image.open(CITY / ("gun_%s.png" % choice["city"])).convert("RGB").resize((64, 64), Image.LANCZOS)
        coat = np.tile(np.asarray(p, dtype=float) / 255.0, (h // 64 + 1, w // 64 + 1, 1))[:h, :w]
    else:
        coat = np.ones((h, w, 3)) * rgb(choice["stops"][2])
    c = coat * (0.34 + 0.86 * bright)[..., None] + 0.10 * np.clip(bright - 0.8, 0, 1)[..., None]
    card = sheet()
    lay(card, Image.fromarray((np.clip(np.dstack([c, own[..., 3]]), 0, 1) * 255).astype(np.uint8), "RGBA"), (W - w) / 2, (H - h) / 2)
    return card


def cell(choice, across, along):
    """Wow::Store::CellOf."""
    turns = choice.get("turns", "")
    if not turns:
        return 0 if across % 2 == 0 else 3
    aside = abs(across - CELLS // 2)
    i = {"chevron": along + aside * choice.get("slope", 0), "diamond": int(abs(along - (ROWS - 1) * 0.5)) + aside, "check": (along // 2 + aside) % 2 * 2 + along % 2,
         "arcade": 0 if along == 0 else 1 + aside % 2 + (2 if along > ROWS / 2 else 0)}[choice["figure"]]
    return int(turns[i % len(turns)])


def chute(choice):
    """The canopy as it fills, seen from before and below, its lines drawn together under it."""
    w, h = W * BIG, H * BIG
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    mid, under = w / 2, h * 0.94

    def at(s, t):
        # `s` 0 .. 1 across, `t` 0 .. 1 from the front edge back.
        a = (s - 0.5) * 2.1
        r = h * (0.98 - 0.30 * t)
        return mid + np.sin(a) * r * 0.66 * (1 + 0.10 * (1 - t)), h * 1.02 - np.cos(a) * r * 0.93
    for s in np.linspace(0, 1, CELLS + 1):
        x, y = at(s, 0.9)
        d.line([(x, y), (mid + (s - 0.5) * 26 * BIG, under)], fill=(225, 220, 205, 150), width=BIG)
    for across in range(CELLS):
        for along in range(ROWS):
            a, b = across / CELLS, (across + 1) / CELLS
            t, u = along / ROWS, (along + 1) / ROWS
            # (Each cell a tube: light in its middle.)
            for k in range(8):
                s0, s1 = a + (b - a) * k / 8, a + (b - a) * (k + 1) / 8
                light = (0.62 + 0.46 * np.sin(np.pi * (k + 0.5) / 8)) * (1.08 - 0.30 * t) * (1.06 - 0.35 * abs(s0 - 0.42))
                c = np.clip(rgb(choice["stops"][cell(choice, across, along)]) * light, 0, 1) * 255
                d.polygon([at(s0, t), at(s1, t), at(s1, u), at(s0, u)], fill=tuple(int(v) for v in c) + (255,))
    im = im.resize((W, H), Image.LANCZOS)
    card = sheet()
    lay(card, im, 0, 0)
    return card


def photos():
    """Each photograph a card: a soft shadow under it, and its own black no darker than the page."""
    n = 0
    for f in sorted((HERE.parent / "Saved" / "Cards").glob("*.png")):
        im = np.asarray(Image.open(f).convert("RGBA"), dtype=float) / 255.0
        a = im[..., 3]
        if (a > 0.5).sum() < 2000:
            print("empty: " + f.name)
            continue
        # (The picture is halved with its colour weighed by what is there, so that no dark line runs round it.)
        im[..., :3] *= a[..., None]
        small = im.reshape(H, 2, W, 2, 4).mean(axis=(1, 3))
        small[..., :3] /= np.maximum(small[..., 3:], 1e-3)
        if f.name.startswith("chute_"):
            # (The small pilot parachute and its line, trailing far off, are left out; the wing stands in the middle.)
            full = (small[..., 3] > 0.3).sum(axis=1)
            top = np.nonzero(full > W * 0.05)[0][0]
            none = np.nonzero(full[top:] == 0)[0]
            foot = top + (none[0] if len(none) else H - top) - 1
            small[:max(0, top - 2)] = 0.0
            small[foot + 3:] = 0.0
            small = np.roll(small, (H - top - foot) // 2, axis=0)
        elif f.name.startswith("gun_"):
            small[..., :3] **= 1.4   # (its paint is paler under the lamps than in the street)
        card = sheet()
        lay(card, Image.fromarray((np.clip(small, 0, 1) * 255).astype(np.uint8), "RGBA"), 0, 0)
        card.save(OUT / "Cards" / f.name)
        n += 1
    print("%d cards from photographs in %s" % (n, OUT))


def main():
    (OUT / "Cards").mkdir(parents=True, exist_ok=True)
    prints = Image.open(CITY / "cloth_prints.png").convert("L")
    for i, name in enumerate(LAYERS):
        prints.crop((0, 256 * i, 256, 256 * (i + 1))).save(OUT / ("Cloth_%s.png" % name))
        if name != "woven":
            Image.open(CITY / ("gun_%s.png" % name)).convert("RGB").save(OUT / ("Gun_%s.png" % name))
    Image.open(ROOT / "assets" / "characters" / "nimr" / "textures" / "print_blobs.png").convert("L").save(OUT / "Blobs.png")

    data = HERE.parent / "Content" / "Data" / "Store"
    wear = json.loads((data / "wardrobe.json").read_text(encoding="utf-8"))
    shop = json.loads((data / "store.json").read_text(encoding="utf-8"))
    choices = {(s["slot"], c["name"]): c for s in wear["slots"] for c in s["choices"]}
    sets = {s["name"]: s["pieces"] for s in wear["sets"]}

    def find(slot, name):
        c = choices.get((slot, name))
        return c if c and c["stops"] else None
    grants = {i["grant"] for i in shop["items"]} | {r["grant"] for t in ("free", "paid") for r in shop["season"][t] if "grant" in r} | set(shop["levels"]["grants"].values())
    n = 0
    for g in sorted(grants):
        slot, name = g.split(":")
        if slot == "set":
            card = outfit(sets[name], find)
        else:
            c = find(slot, name)
            if c is None or c.get("body"):
                continue
            card = gun(c) if slot == "gun" else chute(c) if slot == "chute" else single(slot, c)
        card.save(OUT / "Cards" / ("%s_%s.png" % (slot, name)))
        n += 1
    print("%d prints, %d cards in %s" % (len(LAYERS) * 2, n, OUT))


if __name__ == "__main__":
    photos() if "photos" in sys.argv[1:] else main()
