"""Flatten the sight maker's mark out of the carbine sight's normal map.

    python3 tools/textures/flatten_sight_mark.py

The assault rifle (assets/weapons/rifle_carbine, CC-BY, bobeer) carries a holographic sight whose
maker's name and emblem are embossed on its back plate. The colour map had them painted out on
2026-10-28; the normal map still carried the relief, so the mark showed in the light (PROJECT_NOTES.md
rule 7: no real brand names or logos). This writes the plate's own flat normal over the mark's box,
feathered at its edge. Safe to run again: a flat box stays flat.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
NORMAL = ROOT / "assets/weapons/rifle_carbine/textures/material_normal.jpg"
# The mark on the 1024 px map: the name (x 393..445, y 862..869) and the emblem under it
# (x 393..446, y 873..911), with a margin. The plate round it is flat (its two screws are at
# x 342..365 and 477..500, outside the box).
BOX = (386, 854, 453, 918)
FEATHER = 4


def main() -> None:
    img = Image.open(NORMAL).convert("RGB")
    a = np.asarray(img).astype(np.float32)
    size = a.shape[0]
    k = size / 1024.0
    x0, y0, x1, y1 = [int(round(v * k)) for v in BOX]
    f = max(1, int(round(FEATHER * k)))
    # The plate's flat normal: the median of a frame just outside the box.
    frame = np.concatenate([
        a[y0 - 3 * f:y0 - f, x0:x1].reshape(-1, 3),
        a[y1 + f:y1 + 3 * f, x0:x1].reshape(-1, 3),
        a[y0:y1, x0 - 3 * f:x0 - f].reshape(-1, 3),
        a[y0:y1, x1 + f:x1 + 3 * f].reshape(-1, 3),
    ])
    flat = np.median(frame, axis=0)
    before = float(np.abs(a[y0:y1, x0:x1] - flat).mean())
    ys, xs = np.mgrid[y0 - f:y1 + f, x0 - f:x1 + f]
    # 1 inside the box, falling to 0 over the feather outside it.
    dx = np.maximum(np.maximum(x0 - xs, xs - (x1 - 1)), 0)
    dy = np.maximum(np.maximum(y0 - ys, ys - (y1 - 1)), 0)
    w = np.clip(1.0 - np.sqrt(dx * dx + dy * dy) / f, 0.0, 1.0)[..., None]
    region = a[y0 - f:y1 + f, x0 - f:x1 + f]
    a[y0 - f:y1 + f, x0 - f:x1 + f] = region * (1.0 - w) + flat * w
    after = float(np.abs(a[y0:y1, x0:x1] - flat).mean())
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(NORMAL, quality=92)
    print(f"{NORMAL.relative_to(ROOT)}: flat normal {flat.round(1).tolist()}, "
          f"mean difference in the box {before:.2f} -> {after:.2f}")


if __name__ == "__main__":
    main()
