"""Reject blank close-ups, missing surface merging and invisible team differences."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(sys.argv[1])
STATS = json.loads((ROOT / "atlas.json").read_text())
ISSUES = []
DETAILS = {}


def image(name):
    return np.asarray(Image.open(ROOT / (name + ".png")).convert("RGB"), dtype=np.int16)


if STATS["before_still"]["surfaces"] != 8 or STATS["before_still"]["body_draw_calls"] != 8:
    ISSUES.append("before surface/draw count")
if STATS["body_still"]["surfaces"] != 1 or STATS["body_still"]["body_draw_calls"] != 1:
    ISSUES.append("packed surface/draw count")
if STATS["before_still"]["triangles"] != STATS["body_still"]["triangles"]:
    ISSUES.append("triangle count changed")
if STATS["teams"]["body_draw_calls"] != 2 or not STATS["teams"]["shared_material"]:
    ISSUES.append("shared team material")

for part in ("face", "vest", "boots"):
    before = image("before_still_" + part)
    after = image("body_still_" + part)
    background = before[0, 0]
    visible = (np.max(np.abs(before - background), axis=2) > 12)
    if visible.mean() < 0.05:
        ISSUES.append("blank " + part)
        continue
    mae = float(np.abs(before - after)[visible].mean())
    DETAILS[part] = {"visible_pixels": int(visible.sum()), "mae": mae}
    if mae > 7.0:
        ISSUES.append("shading " + part)

teams = image("teams")
red, green, blue = teams.transpose(2, 0, 1)
team_pixels = [
    int(((red - blue > 30) & (red - green > 18)).sum()),
    int(((blue - red > 27) & (blue - green > 12)).sum())
]
DETAILS["team_pixels"] = team_pixels
if min(team_pixels) < 300:
    ISSUES.append("team colors")

for name, data in STATS["textures"].items():
    if name == "team_mask":
        continue
    if not data["compressed"]:
        ISSUES.append("uncompressed " + name)

DETAILS["issues"] = ISSUES
(ROOT / "checks.json").write_text(json.dumps(DETAILS, indent=2))
print(json.dumps(DETAILS, indent=2))
if ISSUES:
    raise SystemExit(1)
