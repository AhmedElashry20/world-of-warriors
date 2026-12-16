"""NIMR's body maps packed into one atlas, for the body drawn as one surface (NimrModel.ATLAS).

The eight body materials' maps, each in its cell of a 4 x 2 grid (parts in NimrModel.ATLAS_PARTS
order, left to right, top row first). In a cell of n pixels the part's own map repeats with a
period of 992/1024 n, starting 16/1024 n in, so its UVs (-0.016 .. 1.004 in the file) land inside
the cell and a texel past an edge is the map's own wrap, as its repeat sampler gave (the layout
ChatGPT's tools/soldier_atlas trial used). tools/nimr_atlas_bake.gd moves the UVs to match.

  python3 tools/nimr_atlas_pack.py

Writes assets/characters/nimr/atlas/: body_color (the albedo, 4096 x 2048), body_normal (4096 x
2048), body_orm (AO, roughness, metallic, 2048 x 1024) and body_camo (the two team prints of the
shirt and the trousers, 4096 x 1024: team 0 shirt, team 0 trousers, team 1 shirt, team 1
trousers), each with its import settings (VRAM compressed, mipmaps).
"""
import pathlib
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "assets/characters/nimr/textures"
OUT = ROOT / "assets/characters/nimr/atlas"
PARTS = ["Mark_Kitel_1", "Mark_Pants_1", "Mark_HeadMasked", "Mark_Helmet1",
         "Mark_Plate_1", "Mark_Gloves_1", "Mark_Pouches_1", "Mark_Boots_2"]
MAPS = {"Mark_HeadMasked": "Mark_Head"}
# Roughness where a part has no map (NimrModel.material: the mask 1.0, the boots 0.75, else 0.8).
ROUGH = {"Mark_HeadMasked": 1.0, "Mark_Boots_2": 0.75}


def source(stem, kind):
    for name in (f"{stem}_{kind}_2k.jpg", f"{stem}_{kind}.jpg"):
        p = SRC / name
        if p.is_file() and p.stat().st_size > 512:
            return Image.open(p)
    return None


def cell(image, n):
    side = n * 992 // 1024
    off = n * 16 // 1024
    px = np.asarray(image.resize((side, side), Image.Resampling.LANCZOS))
    idx = (np.arange(n) - off) % side
    return Image.fromarray(px[idx[:, None], idx[None, :]])


def sheet(kind, n, mode="RGB"):
    out = Image.new(mode, (4 * n, 2 * n))
    for i, part in enumerate(PARTS):
        stem = MAPS.get(part, part)
        if kind == "orm":
            ao = source(stem, "ao")
            rough = source(stem, "roughness")
            metal = source(stem, "metallic") if part == "Mark_Pouches_1" else None
            size = (n, n)
            bands = [
                ao.convert("RGB").getchannel(0).resize(size) if ao else Image.new("L", size, 255),
                rough.convert("RGB").getchannel(0).resize(size) if rough else Image.new("L", size, round(ROUGH.get(part, 0.8) * 255)),
                metal.convert("RGB").getchannel(0).resize(size) if metal else Image.new("L", size, 0),
            ]
            img = Image.merge("RGB", bands)
        else:
            img = source(stem, kind)
            if img is None:
                img = Image.new("RGB", (4, 4), (128, 128, 255))
            img = img.convert("RGB")
        out.paste(cell(img, n), ((i % 4) * n, (i // 4) * n))
    return out


def camo(n):
    out = Image.new("RGB", (4 * n, n))
    for team in (0, 1):
        for k, part in enumerate(PARTS[:2]):
            img = source(part, f"albedo_team{team}").convert("RGB")
            out.paste(cell(img, n), ((team * 2 + k) * n, 0))
    return out


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/normal_map={normal}
mipmaps/generate=true
mipmaps/limit=-1
detect_3d/compress_to=0
"""


def save(img, name, normal=0):
    path = OUT / f"{name}.png"
    img.save(path, optimize=True)
    imp = path.with_suffix(".png.import")
    if not imp.exists():
        imp.write_text(IMPORT.format(normal=normal))
    print(name, img.size, path.stat().st_size)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    save(sheet("albedo", 1024), "body_color")
    save(sheet("normal", 1024), "body_normal", 1)
    save(sheet("orm", 512), "body_orm")
    save(camo(1024), "body_camo")
