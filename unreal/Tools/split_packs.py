"""Takes the cities' packs out of a packed game and lays them out as the file server serves them.

    python3 Tools/split_packs.py <unreal folder> <WorldOfWarriors.app> <where to> [platform, default Mac]

Moves each city's three files (pakchunk<N>-<platform>.pak, .ucas, .utoc) to <where to>/<build>/<platform>/ and
writes packs.json beside them: sizes and SHA-256 sums, as Rules/WowPackList.cpp reads it. The whole of <where
to> is what goes up to the owner's file server; <Url> in Config/DefaultGame.ini is its address.
"""

import hashlib
import json
import pathlib
import shutil
import sys


def main(root: pathlib.Path, app: pathlib.Path, to: pathlib.Path, platform: str) -> int:
    told = json.loads((root / "Saved" / "Packs" / "chunks.json").read_text(encoding="utf-8"))
    if not told["chunks"]:
        print("Every city is in the game: no packs")
        return 0
    paks = next((p for p in app.rglob("Paks") if p.is_dir()), None)
    if paks is None:
        print(f"No Paks in {app}")
        return 1
    out = to / told["build"] / platform
    out.mkdir(parents=True, exist_ok=True)
    packs, whole = [], 0
    for city, chunk in told["chunks"].items():
        files = []
        for end in (".pak", ".ucas", ".utoc"):
            name = f"pakchunk{chunk}-{platform}{end}"
            if not (paks / name).is_file():
                print(f"{city}: {name} was not made")
                return 1
            shutil.move(paks / name, out / name)
            digest = hashlib.sha256()
            with open(out / name, "rb") as f:
                for block in iter(lambda: f.read(1 << 20), b""):
                    digest.update(block)
            files.append({"name": name, "bytes": (out / name).stat().st_size, "sha256": digest.hexdigest()})
        size = sum(f["bytes"] for f in files)
        whole += size
        print(f"{city}: {size / 1048576:.0f} MB")
        packs.append({"city": city, "files": files})
    left = [p.name for p in paks.glob("pakchunk*") if not p.name.startswith("pakchunk0")]
    (out / "packs.json").write_text(json.dumps({"build": told["build"], "packs": packs}, indent=1), encoding="utf-8")
    print(f"{len(packs)} packs, {whole / 1073741824:.1f} GB: {out}")
    if left:
        print(f"Left in the game, not known to be a city's: {left}")
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 4:
        raise SystemExit(__doc__)
    sys.exit(main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]), sys.argv[4] if len(sys.argv) > 4 else "Mac"))
