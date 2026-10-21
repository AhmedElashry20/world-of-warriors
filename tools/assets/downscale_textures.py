"""Downscale a downloaded model's textures in place (names unchanged, so the glTF still points at them).

    python3 tools/assets/downscale_textures.py <textures_dir> <max_px> [<hero_name_part> <hero_max_px>]
"""
import sys
from pathlib import Path

from PIL import Image


def main():
    folder, limit = Path(sys.argv[1]), int(sys.argv[2])
    hero, hero_limit = (sys.argv[3], int(sys.argv[4])) if len(sys.argv) > 4 else ("", limit)
    for p in sorted(folder.iterdir()):
        if p.suffix.lower() not in (".png", ".jpg", ".jpeg"):
            continue
        im = Image.open(p)
        cap = hero_limit if hero and hero in p.name else limit
        if max(im.size) > cap:
            s = cap / max(im.size)
            im = im.resize((int(im.size[0] * s), int(im.size[1] * s)), Image.LANCZOS)
            if p.suffix.lower() in (".jpg", ".jpeg"):
                im.convert("RGB").save(p, quality=90)
            else:
                im.save(p, optimize=True)
        print(p.name, Image.open(p).size)


if __name__ == "__main__":
    main()
