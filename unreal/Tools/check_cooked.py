"""What the packed game asks for by name and did not get.

    python3 Tools/check_cooked.py <unreal folder> [the packing log]

The cook follows references from asset to asset; what the code or a setting names in words is a
reference it cannot see. This reads every /Game/... name in Source/, Config/ and the data tables'
.csv files, every map, and the files the code reads by path (Content/Localization, Content/Data),
and looks for each in the cook's list (Saved/Cooked/.../ReferencedSet.txt). It also lists
what the cook itself complained about: a material that did not compile is drawn grey in the game.
Ends with 1 when anything is missing.
"""

from __future__ import annotations

import pathlib
import re
import sys

NAME = re.compile(r"/Game/[A-Za-z0-9_/]+")
ASSET = (".uasset", ".umap")


def named(root: pathlib.Path) -> dict[str, set[str]]:
    """/Game/... names -> where they are written."""
    out: dict[str, set[str]] = {}
    files = [f for d in ("Source", "Config", "Content/Data", "Content/Localization") for f in (root / d).rglob("*")
             if f.suffix in (".cpp", ".h", ".ini", ".csv", ".story", ".txt") and "Tests" not in f.parts]
    for f in files:
        for line in f.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.lstrip().startswith(("//", ";", "#")) or "NeverCook" in line:
                continue
            for n in NAME.findall(line):
                # (/Game/Build is Xcode's word for the project's own folder; a name that ends in "_" is
                # finished by the code.)
                if n.startswith("/Game/Build/") or n.endswith("_"):
                    continue
                out.setdefault(n.rstrip("/"), set()).add(str(f.relative_to(root)))
    for m in (root / "Content" / "Maps").rglob("*.umap"):
        out.setdefault("/Game/" + str(m.relative_to(root / "Content").with_suffix("")), set()).add("Content/Maps")
    return out


def main() -> int:
    root = pathlib.Path(sys.argv[1]).resolve()
    # (The cook's own list, in small letters; the assets themselves go into the engine's store, not into a folder.)
    cooked = root / "Saved" / "Cooked" / "Mac" / "WorldOfWarriors" / "Metadata" / "ReferencedSet.txt"
    have = {n for n in cooked.read_text(encoding="utf-8", errors="replace").split() if n.startswith("/game/")} if cooked.is_file() else set()
    if not have:
        print("nothing cooked in", cooked)
        return 1
    missing = 0
    for name, where in sorted(named(root).items()):
        source = root / "Content" / name[len("/Game/"):]
        low = name.lower()
        if low in have or any(h.startswith(low + "/") for h in have):
            continue
        exists = source.is_dir() or any(source.with_suffix(e).exists() for e in ASSET)
        # Not in this copy of the project at all: another part of the work makes it, or nobody does.
        print(("MISSED BY THE COOK  " if exists else "not in the project  ") + name, "  named in", ", ".join(sorted(where)))
        missing += exists
    for folder in ("Localization", "Data/Story"):
        # Staged as plain files: named in Config, in the pak by that name.
        if not (root / "Content" / folder).is_dir():
            print("no folder", folder)
            missing += 1
    print(f"{len(have)} assets cooked, {sum(h.startswith('/game/maps/') and '/materials/' not in h for h in have)} maps; {missing} missed")
    if len(sys.argv) > 2:
        log = pathlib.Path(sys.argv[2]).read_text(encoding="utf-8", errors="replace")
        lines = {m.group(0) for m in re.finditer(r"Failed to compile Material (\S+)|LogCook: (Error|Warning): .*|Failed to load '[^']*'[^\n]*|"
                                                 r"Can't find file [^\n]*|LoadErrors: [^\n]*", log)}
        for line in sorted({re.sub(r" for platform.*", "", x) for x in lines}):
            print("the cook:", line[:240])
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
