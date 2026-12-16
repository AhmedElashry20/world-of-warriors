"""Pack the mobile body maps without changing source assets."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(sys.argv[1])
SRC = Path(__file__).resolve().parents[2] / "assets/characters/nimr/textures"
TILES = json.loads((OUT / "tiles.json").read_text())
PROJECT = OUT / "probe"
PROJECT.mkdir()
MANIFEST = {}


def imported(image, name, kind="color"):
    path = PROJECT / (name + ".png")
    image.save(path)
    normal = 1 if kind == "normal" else 0
    path.with_suffix(".png.import").write_text("""[remap]
importer="texture"
type="CompressedTexture2D"
[params]
compress/mode=2
compress/high_quality=false
compress/normal_map=%d
mipmaps/generate=true
detect_3d/compress_to=0
""" % normal)


def source(slot, kind):
    stem = slot.replace("HeadMasked", "Head")
    path = SRC / (stem + "_" + kind + ".jpg")
    if not path.exists():
        return None
    image = Image.open(path).convert("RGB")
    MANIFEST.setdefault(slot, {})[kind] = list(image.size)
    return image


def repeated(tile, side):
    off = (1024 - side) // 2
    x = (np.arange(1024) - off) % side
    y = (np.arange(1024) - (1024 - side - off)) % side
    pixels = np.asarray(tile.resize((side, side), Image.Resampling.LANCZOS))
    return Image.fromarray(pixels[y[:, None], x[None, :]])


for channel in ("color", "normal", "orm"):
    size = (4096, 2048) if channel != "orm" else (2048, 1024)
    atlas = Image.new("RGB", size)
    for index, (slot, side) in enumerate(TILES.items()):
        albedo = source(slot, "albedo")
        if channel == "color":
            tone = {"Mark_Boots_2": (.62, .52, .4),
                    "Mark_HeadMasked": (.74, .68, .66)}.get(slot, (1, 1, 1))
            tile = Image.fromarray(np.rint(np.asarray(albedo) * tone).clip(0, 255).astype("uint8"))
        elif channel == "normal":
            tile = source(slot, "normal") or Image.new("RGB", (4, 4), (128, 128, 255))
        else:
            maps = [source(slot, kind) for kind in ("ao", "roughness", "metallic")]
            native = max([image.size for image in maps if image] + [(4, 4)])
            rough = 255 if index == 2 else 191 if index == 7 else 204
            bands = [image.getchannel(0).resize(native) if image else Image.new("L", native, default)
                     for image, default in zip(maps, (255, rough, 0))]
            tile = Image.merge("RGB", bands)
        imported(tile, slot + "_" + channel, channel)
        cell = repeated(tile, side)
        if channel == "orm":
            cell = cell.resize((512, 512), Image.Resampling.BOX)
            atlas.paste(cell, (index % 4 * 512, (1 - index // 4) * 512))
        else:
            atlas.paste(cell, (index % 4 * 1024, (1 - index // 4) * 1024))
    imported(atlas, "packed_" + channel, channel)

# The original two camouflage prints remain available through one compact overlay.
camo = Image.new("RGB", (4096, 1024))
for team in (0, 1):
    for index, slot in enumerate(("Mark_Kitel_1", "Mark_Pants_1")):
        path = SRC / ("%s_albedo_team%d.jpg" % (slot, team))
        image = Image.open(path).convert("RGB")
        MANIFEST.setdefault(slot, {})["team%d" % team] = list(image.size)
        camo.paste(image.resize((1024, 1024), Image.Resampling.LANCZOS),
                   ((team * 2 + index) * 1024, 0))
imported(camo, "packed_camo")

# R selects the camo overlay. G selects the team's per-instance tint.
mask = Image.new("RGB", (4, 2))
for index in range(8):
    red = 255 if index in (0, 1) else 0
    green = 255 if index in (3, 4, 5, 6, 7) else 0
    mask.putpixel((index % 4, 1 - index // 4), (red, green, 0))
mask_path = PROJECT / "team_mask.png"
mask.save(mask_path)
mask_path.with_suffix(".png.import").write_text("""[remap]
importer="texture"
type="CompressedTexture2D"
[params]
compress/mode=0
mipmaps/generate=false
detect_3d/compress_to=0
""")

(OUT / "maps.json").write_text(json.dumps(MANIFEST, indent=2))
