"""Godot's import settings for our own models' picture sheets: compressed for the graphics chip with
smaller copies (mipmaps), normals marked as normals. Run after new pictures are made, before --import."""
import glob
import os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
for d in ("assets/vehicles/own", "assets/models/own"):
    for f in [p for e in ("png", "jpg") for p in glob.glob(os.path.join(ROOT, d, "**", "*." + e), recursive=True)]:
        if os.path.exists(f + ".import"):
            continue
        nor = "_nor_" in f
        with open(f + ".import", "w", newline="\n") as o:
            o.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\n'
                    'compress/mode=2\ncompress/high_quality=false\ncompress/normal_map=%d\nmipmaps/generate=true\n'
                    'roughness/mode=%d\nprocess/fix_alpha_border=false\ndetect_3d/compress_to=0\n' % (os.path.relpath(f, ROOT), 1 if nor else 2, 1 if nor else 0))
