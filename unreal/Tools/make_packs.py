"""Which packages go into which city's pack. Run by the editor's Python before a cook (Tools/package_mac.sh):

    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/make_packs.py <build> <city>[+<city>...] | all" -nullrhi

The cities named are in the first download ("all": every one, no packs). For each other city a list of the
packages that it alone uses is written to Saved/Packs/<Level>.txt, which Config/DefaultGame.ini gives a chunk
of its own. What two cities share, or the game itself uses, is in no list and so stays in the first
download: nothing is ever packed twice. Also written: Content/Data/Packs/build.json (read by the game,
Online/WowPacks.cpp) and Saved/Packs/chunks.json (read by Tools/split_packs.py).
"""

import json
import pathlib
import re
import sys

import unreal

ROOT = pathlib.Path(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()))


def main(build: str, first: str) -> None:
    ini = (ROOT / "Config" / "DefaultGame.ini").read_text(encoding="utf-8")
    chunks = {m[1]: int(m[0]) for m in re.findall(r'PackageChunkListFiles=\(ChunkId=(\d+),File="Saved/Packs/(\w+)\.txt"\)', ini)}
    levels = {p.stem for p in (ROOT / "Content" / "Maps").glob("*.umap")}
    keep = set(levels) if first == "all" else set(first.split("+"))
    for what, odd in (("no level", keep - levels), ("no chunk", levels - keep - set(chunks))):
        if odd:
            raise SystemExit(f"{what}: {sorted(odd)}")
    out = {c for c in chunks if c in levels and c not in keep}

    registry = unreal.AssetRegistryHelpers.get_asset_registry()
    registry.search_all_assets(True)
    options = unreal.AssetRegistryDependencyOptions(include_soft_package_references=True, include_hard_package_references=True,
                                                    include_searchable_names=False, include_soft_management_references=False,
                                                    include_hard_management_references=False)

    known: dict[str, list[str]] = {}

    def needs(package: str) -> list[str]:
        if package not in known:
            known[package] = [str(d) for d in (registry.get_dependencies(package, options) or []) if str(d).startswith("/Game/")]
        return known[package]

    def reach(roots) -> set[str]:
        seen, todo = set(), list(roots)
        while todo:
            p = todo.pop()
            if p not in seen:
                seen.add(p)
                todo.extend(needs(p))
        return seen

    # What the first download holds whatever city is played: all that is not a city's own folder, a level or a
    # shared piece of the cities, and the cities that are in it.
    every = {str(a.package_name) for a in registry.get_assets_by_path("/Game", True)}
    always = {p for p in every if not p.startswith(("/Game/Maps/", "/Game/Cities/"))} | {p for p in every if p.startswith(("/Game/Cities/Materials/", "/Game/Maps/Materials/"))}
    base = reach(always | {f"/Game/Maps/{c}" for c in levels if c not in out})
    own = {c: reach([f"/Game/Maps/{c}"]) - base for c in sorted(out)}
    used: dict[str, int] = {}
    for packages in own.values():
        for p in packages:
            used[p] = used.get(p, 0) + 1

    lists = ROOT / "Saved" / "Packs"
    lists.mkdir(parents=True, exist_ok=True)
    for c in chunks:
        mine = sorted(p for p in own.get(c, ()) if used[p] == 1)
        (lists / f"{c}.txt").write_text("".join(f"{p}\n" for p in mine), encoding="utf-8")
        if mine:
            unreal.log(f"[packs] {c}: {len(mine)} packages of its own")
    unreal.log(f"[packs] shared by some cities, in the first download: {sum(1 for n in used.values() if n > 1)} packages")
    (lists / "chunks.json").write_text(json.dumps({"build": build, "chunks": {c: chunks[c] for c in sorted(out)}}, indent=1), encoding="utf-8")
    told = ROOT / "Content" / "Data" / "Packs"
    told.mkdir(parents=True, exist_ok=True)
    (told / "build.json").write_text(json.dumps({"build": build, "left_out": sorted(out)}), encoding="utf-8")
    unreal.log(f"[packs] build {build}: {len(levels) - len(out)} levels in the first download, {len(out)} packs. Done")


main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "all")
