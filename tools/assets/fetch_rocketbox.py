"""Download Microsoft Rocketbox avatars (MIT) and convert their textures for the game.

    python3 tools/assets/fetch_rocketbox.py 1024 Adults/Male_Adult_02 Adults/Female_Adult_04 ...
    python3 tools/assets/fetch_rocketbox.py --anims xy/f_walk_neutral_01 static/f_idle_neutral_01

Avatars go to assets/characters/<name>/ as <name>.fbx plus <part>_albedo.jpg, <part>_normal.png,
<part>_rough.jpg (inverted specular) and opacity.png (hair and lashes, with alpha). Animations go to
assets/characters/animations/. Raw TGAs are kept in a temporary folder only.
"""
import io
import json
import ssl
import sys
import tempfile
import urllib.request
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "characters"
RAW = "https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/master/Assets"
API = "https://api.github.com/repos/microsoft/Microsoft-Rocketbox/contents/Assets"
_CA = Path("/etc/ssl/cert.pem")
SSL = ssl.create_default_context(cafile=str(_CA)) if _CA.exists() else ssl.create_default_context()


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "WorldOfWarriors-asset-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=300, context=SSL) as r:
        return r.read()


def avatar(size, path):
    name = path.split("/")[-1]
    dst = OUT / name.lower()
    dst.mkdir(parents=True, exist_ok=True)
    (dst / f"{name.lower()}.fbx").write_bytes(get(f"{RAW}/Avatars/{path}/Export/{name}.fbx"))
    listing = json.loads(get(f"{API}/Avatars/{path}/Textures"))
    for entry in listing:
        fname = entry["name"]
        if not fname.endswith(".tga"):
            continue
        # m002_body_color.tga -> part "body", kind "color"
        stem = fname[:-4].split("_", 1)[1]
        part, _, kind = stem.rpartition("_")
        if kind not in ("color", "normal", "specular") or "wrinkle" in stem:
            continue
        im = Image.open(io.BytesIO(get(entry["download_url"])))
        s = size / max(im.size)
        target = (max(int(im.size[0] * s), 4), max(int(im.size[1] * s), 4))
        if part == "opacity":
            if kind == "color":
                im.convert("RGBA").resize(target, Image.LANCZOS).save(dst / "opacity.png", optimize=True)
            continue
        if kind == "color":
            im.convert("RGB").resize(target, Image.LANCZOS).save(dst / f"{part}_albedo.jpg", quality=90)
        elif kind == "normal":
            im.convert("RGB").resize(target, Image.LANCZOS).save(dst / f"{part}_normal.png", optimize=True)
        else:
            half = (max(target[0] // 2, 4), max(target[1] // 2, 4))
            ImageOps.invert(im.convert("L")).resize(half, Image.LANCZOS).save(dst / f"{part}_rough.jpg", quality=90)
    print(name, "->", dst.relative_to(ROOT), sorted(p.name for p in dst.iterdir()))


def animation(spec):
    kind, clip = spec.split("/")
    folder = "all_animations_max_motextr_" + kind
    dst = OUT / "animations" / f"{clip}.fbx"
    dst.write_bytes(get(f"{RAW}/Animations/{folder}/{clip}.max.fbx"))
    print(clip, "->", dst.relative_to(ROOT))


def main():
    if sys.argv[1] == "--anims":
        for spec in sys.argv[2:]:
            animation(spec)
        return
    size = int(sys.argv[1])
    for path in sys.argv[2:]:
        avatar(size, path)


if __name__ == "__main__":
    main()
    # Keep CREDITS.md in step with what was downloaded.
    sys.path.insert(0, str(Path(__file__).parent))
    import make_credits
    make_credits.main()
