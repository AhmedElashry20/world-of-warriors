"""Point the Blender props' glTF files at one shared copy of each photo texture.

    python3 tools/assets/share_model_textures.py
    godot --headless --path . --import
    python3 tools/assets/fix_texture_imports.py
    godot --headless --path . --import   (twice)

Blender's glTF export copies every texture a prop uses into that prop's own textures/ folder, so
the hessian, palm bark and plank sets ended up in the game five to seven times over, each copy
imported again (and imported lossless without mipmaps, since a headless import never runs
Godot's "detect 3D" step). This finds, for each texture a glTF names, an identical file under
assets/textures/ (or puts one there, in a folder named after the texture set), rewrites the
glTF's image uri to it and deletes the local copy. fix_texture_imports.py then gives the shared
copies VRAM compression and mipmaps. Small palette strips (under 20 KB) stay with their prop:
they are imported without compression on purpose.
"""
import hashlib
import json
import os
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "assets" / "models"
SHARED = ROOT / "assets" / "textures"
MIN_BYTES = 20_000


def _md5(path):
    return hashlib.md5(path.read_bytes()).hexdigest()


def _library():
    by_hash = {}
    for p in sorted(SHARED.glob("*/*")):
        if p.suffix.lower() in (".jpg", ".jpeg", ".png"):
            by_hash.setdefault(_md5(p), p)
    return by_hash


def _set_name(filename):
    stem = Path(filename).stem
    return re.sub(r"_(diff|nor_gl|nor_dx|rough|arm|ao|disp|spec)(_\d+k)?$", "", stem)


def blender_props():
    """The prop ids make_props.py builds; other models keep their own textures."""
    text = (ROOT / "tools" / "assets" / "blender" / "make_props.py").read_text()
    return set(re.findall(r'\("(\w+_\d\d)", (?:make_|lambda)', text))


def share(model_ids=None):
    model_ids = model_ids or blender_props()
    library = _library()
    moved = 0
    for gltf in sorted(MODELS.glob("*/*.gltf")):
        if gltf.parent.name not in model_ids:
            continue
        data = json.loads(gltf.read_text())
        changed = False
        for image in data.get("images", []):
            uri = image.get("uri", "")
            local = gltf.parent / uri
            if not uri.startswith("textures/") or not local.is_file() or local.stat().st_size < MIN_BYTES:
                continue
            digest = _md5(local)
            target = library.get(digest)
            if target is None:
                target = SHARED / _set_name(local.name) / local.name
                if target.exists():
                    # Blender rewrites roughness into the glTF's metal-rough layout (green
                    # channel), so its copy differs from the source map: keep it beside it.
                    target = target.with_name(target.stem + "_gltf" + target.suffix)
                if target.exists():
                    print(f"skip {gltf.parent.name}/{uri}: {target.relative_to(ROOT)} differs")
                    continue
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(local, target)
                library[digest] = target
            image["uri"] = os.path.relpath(target, gltf.parent).replace(os.sep, "/")
            local.unlink()
            Path(str(local) + ".import").unlink(missing_ok=True)
            changed = True
            moved += 1
        if changed:
            gltf.write_text(json.dumps(data, indent=1))
            tex = gltf.parent / "textures"
            if tex.is_dir() and not any(tex.iterdir()):
                tex.rmdir()
    print(f"{moved} texture copies replaced by shared ones")


if __name__ == "__main__":
    share()
