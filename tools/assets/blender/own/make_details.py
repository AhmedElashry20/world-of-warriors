"""What hangs on the walls, as one small sheet for openings.gdshader (its part 0.92): an air conditioner's
outdoor unit from the front and the side, and an awning's cloth (red: its light and folds, green: where
its second colour's stripes run).

    python3 tools/assets/blender/own/make_details.py

assets/models/own/details/details.png, 1024 x 512: front (0,0,512,352), side (512,0,176,352), cloth
(688,0,336,352); the row under them is spare."""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
import make_wares as mw
import goods as g
from goods import mat, box, obj, lathe

OUT = os.path.join(g.ROOT, "assets", "models", "own", "details")
mw.T.update({"ac_front": (0, 0, 512, 352), "ac_side": (512, 0, 176, 352)})
BODY = (0.80, 0.79, 0.74)


def grille():
    box((0, 0.14, 0), (0.85, 0.28, 0.58), mat(BODY, 0.5, bump=0.10, scale=5))
    # The panel's edges and the seam by the pipes' side.
    dark = mat((0.10, 0.10, 0.10), 0.8)
    for x in (-0.418, 0.418):
        box((x, -0.002, 0.01), (0.006, 0.004, 0.56), mat((0.55, 0.54, 0.50), 0.6))
    box((0.27, -0.002, 0.01), (0.005, 0.004, 0.56), mat((0.35, 0.34, 0.32), 0.6))
    # The fan behind its guard.
    c = (-0.10, 0, 0.29)
    obj(lathe("hole", [(0, 0), (1, 0)], 40), (c[0], -0.003, c[2]), dark, (math.pi / 2, 0, 0), (0.245, 0.245, 1))
    for k in range(3):
        a = k * 2.094 + 0.4
        box((c[0] + 0.12 * math.cos(a), -0.006, c[2] + 0.12 * math.sin(a) - 0.05), (0.20, 0.004, 0.10), mat((0.24, 0.24, 0.25), 0.5), (0, -a, 0))
    obj(g.ball(), (c[0], -0.01, c[2]), mat((0.30, 0.30, 0.31), 0.5), scale=(0.05, 0.02, 0.05))
    wire = mat((0.62, 0.61, 0.57), 0.5)
    for r in np.arange(0.035, 0.25, 0.021):
        obj(lathe("ring%d" % int(r * 1000), [(r - 0.0028, -0.004), (r + 0.0028, -0.004), (r + 0.0028, 0.004), (r - 0.0028, 0.004), (r - 0.0028, -0.004)], 44), (c[0], -0.022, c[2]), wire, (math.pi / 2, 0, 0))
    for k in range(8):
        a = k * math.pi / 8
        box((c[0], -0.028, c[2] - 0.0025), (0.49, 0.005, 0.005), wire, (0, a, 0))
    # Vents, the valve cover, the maker's plate with nothing on it, rust and streaks of dust.
    for k in range(9):
        box((0.345, -0.003, 0.32 + k * 0.024), (0.10, 0.004, 0.010), dark)
    box((0.345, -0.012, 0.08), (0.11, 0.02, 0.15), mat((0.72, 0.71, 0.66), 0.5))
    box((0.345, -0.004, 0.265), (0.09, 0.004, 0.028), mat((0.62, 0.62, 0.64), 0.4, 0.5))
    for x in (-0.40, 0.22, 0.40):
        obj(g.ball(), (x, -0.002, 0.03), mat((0.42, 0.24, 0.12), 0.9), scale=(0.010, 0.004, 0.010))
        obj(g.ball(), (x, -0.002, 0.55), mat((0.42, 0.24, 0.12), 0.9), scale=(0.008, 0.004, 0.008))


def side():
    box((0, 0.14, 0), (0.28, 0.28, 0.58), mat(BODY, 0.5, bump=0.12, scale=6))
    for k in range(14):
        box((0, -0.003, 0.12 + k * 0.026), (0.2, 0.004, 0.011), mat((0.14, 0.14, 0.14), 0.8))


if __name__ == "__main__":
    os.makedirs("/tmp/own_wares", exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    mw.shoot("ac_front", grille, (0, 0, 0.29), "front", 0.85, 0.58, 32, 0.95)
    mw.shoot("ac_side", side, (0, 0, 0.29), "front", 0.28, 0.58, 32, 0.9)
    im = Image.new("RGB", (1024, 512), (128, 128, 128))
    rng = np.random.default_rng(3)
    for n in ("ac_front", "ac_side"):
        x, y, w, h = mw.T[n]
        t = Image.open(f"/tmp/own_wares/{n}.png").convert("RGB").resize((w, h), Image.LANCZOS)
        a = np.asarray(t).astype(np.float32)
        # Dust run down from the top, a stain at the foot.
        col = np.asarray(Image.fromarray(rng.normal(0, 1, (1, w // 6)).astype(np.float32)).resize((w, 1), Image.BICUBIC))
        yy = np.linspace(0, 1, h)[:, None]
        d = np.clip(0.10 + 0.10 * col * (1 - yy) + 0.30 * np.clip(yy - 0.75, 0, 1), 0, 0.5)[..., None]
        a = a * (1 - d) + np.array([120, 98, 70]) * d
        im.paste(Image.fromarray(a.clip(0, 255).astype(np.uint8)), (x, y))
    # The cloth, wall edge at the top: sag folds, weave, sun-faded towards the front, dirt at the seams.
    w, h = 336, 352
    X, Y = np.meshgrid(np.linspace(0, 1, w), np.linspace(0, 1, h))
    weave = rng.normal(0, 1, (h, w)) * 0.025
    big = np.asarray(Image.fromarray(rng.normal(0, 1, (9, 9)).astype(np.float32)).resize((w, h), Image.BICUBIC))
    fold = 0.06 * np.sin(X * math.pi * 6) * (0.4 + 0.6 * Y) + 0.05 * np.sin(X * 23 + Y * 3)
    seam = 0.16 * np.exp(-((np.mod(X * 3, 1) - 0.5) / 0.012) ** 2)
    light = np.clip(0.80 + 0.10 * Y + fold + weave + 0.05 * big - seam - 0.22 * np.exp(-Y / 0.05) - 0.15 * np.exp(-(1 - Y) / 0.03), 0, 1)
    stripe = (np.mod(X * 9, 1) < 0.5).astype(float)
    c = np.stack([light, stripe, light * 0], -1)
    im.paste(Image.fromarray((c * 255).astype(np.uint8)), (688, 0))
    im.save(os.path.join(OUT, "details.png"))
