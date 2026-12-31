"""The shops seen behind the city's glass (Tools/streets/indoors.py), before and after Unreal takes their picture:

    python3 Tools/make_indoors.py                the shapes and the sheet of labels, into unreal/Import/Indoors (not in git)
    Tools/indoors.sh                             ... then the pictures themselves, by Unreal (Tools/import_indoors.py)
    python3 Tools/make_indoors.py sheet          the sixteen pictures as one, the same without what stands free in the rooms
                                                 (what one sees past its edges), and how far in everything stands:
                                                 Tools/streets/pictures/shop_rooms.jpg, shop_bare.jpg, shop_depth.png (in git)

The shapes are plain Python; the sheets want numpy, scipy and Pillow; the labels macOS's own `swift`."""

import json
import math
import os
import pickle
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(REPO, "unreal", "Import", "Indoors")
KEPT = os.path.join(HERE, "streets", "pictures")
sys.path.insert(0, os.path.join(HERE, "streets"))

import indoors  # noqa: E402

EYE = 3.6                       # how far before the glass the picture is taken from (Shaders/WowCity.ush, WowShopAt: EYE / D)
WIDE, HIGH = 2048, 1024         # one shop's picture; the sheet is two across, eight down
FAR = (1024, 512)               # ... and its depths, and the picture of the bare shop


def shapes(only):
    from kit import write
    os.makedirs(OUT, exist_ok=True)
    shops = indoors.make(only)
    bare = [(g, g.bare(g.s.name.replace("indoors", "bare"))) for g in shops if g.loose]
    write([g.s for g in shops] + [s for _, s in bare], os.path.join(OUT, "indoors"))
    with open(os.path.join(OUT, "lamps.json"), "w", encoding="utf-8") as f:
        json.dump({"eye": EYE, "room": [indoors.W, indoors.D, indoors.H], "picture": [WIDE, HIGH], "shops": dict({g.s.name: g.lamps for g in shops}, **{s.name: g.lamps for g, s in bare})}, f)
    with open(os.path.join(OUT, "corners.pickle"), "wb") as f:
        pickle.dump({g.s.name: dict(bare=[(k.v, k.i) for k in g.bare("").sections.values()],
                                    loose=[[(g.s.sections[k].v, g.s.sections[k].i[lo:hi]) for k, (lo, hi) in o.items()] for o in g.loose]) for g in shops}, f)
    print("%d shops, %d triangles; %d things stand free in them" % (len(shops), sum(len(x.i) // 3 for g in shops for x in g.s.sections.values()), sum(len(g.loose) for g in shops)))


def labels():
    with open(os.path.join(HERE, "streets", "print_sheet.swift"), encoding="utf-8") as f:
        hand = f.read().split("// ---- Shop boards:")[0]
    with open(os.path.join(HERE, "streets", "goods_sheet.swift"), encoding="utf-8") as f:
        hand += f.read()
    with tempfile.TemporaryDirectory() as d:
        with open(os.path.join(d, "goods.swift"), "w", encoding="utf-8") as f:
            f.write(hand)
        subprocess.check_call(["swift", os.path.join(d, "goods.swift"), os.path.join(REPO, "assets", "fonts"), os.path.join(HERE, "streets", "fonts"),
                               os.path.join(HERE, "streets", "photos"), os.path.join(OUT, "goods.png")])


def dots(sections, w, h):
    """How far in the first and the last of `sections` stands at each point of a picture `w` by `h` (metres), by dots laid
    all over every triangle; 9 and -9 where there is nothing."""
    import numpy as np
    near, last = np.full(w * h, 9.0, "f4"), np.full(w * h, -9.0, "f4")

    def lay(p):
        """Dots at `p`, (n, 3), in the shop's own shape."""
        far = -p[:, 2]
        k = EYE / (EYE + far)
        x = ((p[:, 0] / indoors.W * k + 0.5) * w).astype(int)
        y = ((0.5 - (p[:, 1] - indoors.H / 2) / indoors.H * k) * h).astype(int)
        ok = (x >= 0) & (x < w) & (y >= 0) & (y < h) & (far > -0.001)
        np.minimum.at(near, y[ok] * w + x[ok], far[ok].astype("f4"))
        np.maximum.at(last, y[ok] * w + x[ok], far[ok].astype("f4"))
    for v, i in sections:
        v, i = np.array(v, "f4"), np.array(i, int).reshape(-1, 3)
        t = v[i]
        k = EYE / (EYE - np.minimum(t[..., 2], 0.0))
        s = np.stack((t[..., 0] / indoors.W * k * w, t[..., 1] / indoors.H * k * h), -1)
        long_ = np.linalg.norm(s - np.roll(s, 1, 1), axis=2).max(1)
        steps = np.clip(np.ceil(long_ * 1.7).astype(int), 1, 4096)
        steps = 2 ** np.ceil(np.log2(steps)).astype(int)
        for n in np.unique(steps):
            these = t[steps == n]
            a, b = np.meshgrid(np.arange(n + 1), np.arange(n + 1))
            ok = a + b <= n
            a, b = a[ok] / n, b[ok] / n
            c = 1 - a - b
            m = max(1, 4000000 // len(a))
            for j in range(0, len(these), m):
                q = these[j:j + m]
                lay((q[:, None, 0] * a[None, :, None] + q[:, None, 1] * b[None, :, None] + q[:, None, 2] * c[None, :, None]).reshape(-1, 3))
    return near.reshape(h, w), last.reshape(h, w)


def depth(sections):
    """How far in the first thing stands at each point of the picture (0 the glass, 1 the back wall)."""
    import numpy as np
    from scipy import ndimage
    d, _ = dots(sections, *FAR)
    # (A point no dot fell on has what is round it.)
    holes = d > 8
    if holes.any():
        d = np.where(holes, ndimage.minimum_filter(d, 3), d)
        d = np.where(d > 8, indoors.D, d)
    return np.clip(d / indoors.D, 0, 1), float(holes.mean())


def free(things):
    """What stands free: how far in its face is and how far its back, of the nearest where one hides another, both drawn on
    past its edge; and how much of each point it covers."""
    import numpy as np
    from scipy import ndimage
    w, h = FAR[0] * 2, FAR[1] * 2          # (twice as fine, for a smooth edge)
    face, rear = np.full((h, w), 9.0, "f4"), np.full((h, w), -9.0, "f4")
    for sections in things:
        near, last = dots(sections, w, h)
        full = ndimage.binary_closing(near < 8, iterations=2)          # (no dot fell there, but it is the thing's)
        where = ndimage.distance_transform_edt(near > 8, return_distances=False, return_indices=True)
        near, last = near[tuple(where)], last[tuple(where)]
        first = full & (near < face)
        face, rear = np.where(first, near, face), np.where(first, last, rear)
    on = face < 8
    if not on.any():
        return np.ones((FAR[1], FAR[0]), "f4"), np.ones((FAR[1], FAR[0]), "f4"), np.zeros((FAR[1], FAR[0]), "f4")
    where = ndimage.distance_transform_edt(~on, return_distances=False, return_indices=True)
    face, rear = face[tuple(where)], rear[tuple(where)]
    half = lambda a: a.reshape(FAR[1], 2, FAR[0], 2).mean((1, 3))  # noqa: E731
    # (Never thinner than the depths' own steps can tell.)
    return np.clip(half(face) / indoors.D, 0, 1), np.clip(half(np.maximum(rear, face + 0.03)) / indoors.D, 0, 1), half(on.astype("f4"))


def sheet():
    import numpy as np
    from PIL import Image
    os.makedirs(KEPT, exist_ok=True)
    with open(os.path.join(OUT, "corners.pickle"), "rb") as f:
        corners = pickle.load(f)
    im = Image.new("RGB", (WIDE * 2, HIGH * 8))
    bare = Image.new("RGB", (FAR[0] * 2, FAR[1] * 8))
    far = np.zeros((FAR[1] * 8, FAR[0] * 2, 4), "u1")
    for k in range(16):
        name = "indoors_%02d" % k
        t = Image.open(os.path.join(OUT, name + ".png")).convert("RGB").resize((WIDE, HIGH), Image.LANCZOS)
        # (A white room under tubes is no brighter in a street at noon than a panelled one.)
        mean = np.asarray(t.convert("L")).mean() / 255
        even = lambda q, g=max(0.75, min(1.6, 0.43 / mean)): q.point(lambda v: min(255, int(v * g + 0.5)))  # noqa: E731
        im.paste(even(t), (k % 2 * WIDE, k // 2 * HIGH))
        b = os.path.join(OUT, "bare_%02d.png" % k)
        t = Image.open(b).convert("RGB") if os.path.exists(b) else t
        bare.paste(even(t.resize(FAR, Image.LANCZOS)), (k % 2 * FAR[0], k // 2 * FAR[1]))
        d, holes = depth(corners[name]["bare"])
        face, rear, on = free(corners[name]["loose"])
        y, x = k // 2 * FAR[1], k % 2 * FAR[0]
        far[y:y + FAR[1], x:x + FAR[0]] = np.stack([(v * 255 + 0.5).astype("u1") for v in (face, d, rear, on)], -1)
        print("%s: %.2f bright, %.2f%% of its depths guessed, %d things free over %.0f%% of it" % (name, mean, holes * 100, len(corners[name]["loose"]), on.mean() * 100))
    if "bare" not in sys.argv:
        im.save(os.path.join(KEPT, "shop_rooms.jpg"), quality=92)
    bare.save(os.path.join(KEPT, "shop_bare.jpg"), quality=90)
    Image.fromarray(far, "RGBA").save(os.path.join(KEPT, "shop_depth.png"), optimize=True)


if __name__ == "__main__":
    if "sheet" in sys.argv:
        sheet()
    else:
        shapes([int(v) for v in sys.argv[1].split(",")] if len(sys.argv) > 1 else None)
        labels()
