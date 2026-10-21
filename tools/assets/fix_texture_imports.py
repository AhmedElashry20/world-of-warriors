"""Set VRAM compression and mipmaps on every texture under assets/textures/ and assets/characters/.

    python3 tools/assets/fix_texture_imports.py      (then: Godot --headless --path . --import)

A headless import never triggers Godot's "detect 3D" step, so textures stay lossless without
mipmaps: they shimmer in the distance and use about three times the video memory. Normal maps
are also flagged as such so their compression keeps the detail.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def main():
    changed = 0
    files = sorted((ROOT / "assets" / "textures").glob("*/*.import")) + sorted((ROOT / "assets" / "characters").glob("*/*.import"))
    for imp in files:
        text = imp.read_text()
        if 'importer="texture"' not in text:
            continue
        new = re.sub(r"compress/mode=\d", "compress/mode=2", text)
        new = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", new)
        new = re.sub(r"detect_3d/compress_to=\d", "detect_3d/compress_to=0", new)
        if "_nor_" in imp.name or "_normal." in imp.name:
            new = re.sub(r"compress/normal_map=\d", "compress/normal_map=1", new)
        if new != text:
            imp.write_text(new)
            changed += 1
    print(f"{changed} import files updated")


if __name__ == "__main__":
    main()
